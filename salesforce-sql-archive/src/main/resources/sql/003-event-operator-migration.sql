-- Apply only through the approved database change process. This migration is additive and
-- preserves existing archive rows.
IF OBJECT_ID('dbo.archive_revision_state','U') IS NULL
BEGIN
  CREATE TABLE dbo.archive_revision_state (
    state_key varchar(32) NOT NULL PRIMARY KEY,
    current_revision bigint NOT NULL DEFAULT 0,
    updated_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME()
  );
  INSERT INTO dbo.archive_revision_state (state_key,current_revision) VALUES ('ARCHIVE',0);
END;
GO
IF OBJECT_ID('dbo.archive_cursor','U') IS NULL
CREATE TABLE dbo.archive_cursor (
  cursor_token uniqueidentifier NOT NULL PRIMARY KEY,
  cursor_kind varchar(24) NOT NULL,
  cursor_name nvarchar(255) NULL,
  cursor_date datetime2(7) NULL,
  cursor_id nvarchar(18) COLLATE Latin1_General_100_BIN2 NOT NULL,
  archive_revision bigint NOT NULL,
  binding_json nvarchar(4000) NOT NULL,
  expires_utc datetime2(7) NOT NULL,
  created_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO
IF COL_LENGTH('dbo.archive_record', 'created_utc') IS NULL
  ALTER TABLE dbo.archive_record ADD created_utc datetime2(7) NULL;
IF COL_LENGTH('dbo.archive_record', 'source_system_modstamp_utc') IS NULL
  ALTER TABLE dbo.archive_record ADD source_system_modstamp_utc datetime2(7) NULL;
IF COL_LENGTH('dbo.archive_record', 'archive_revision') IS NULL
  ALTER TABLE dbo.archive_record ADD archive_revision bigint NOT NULL
    CONSTRAINT DF_archive_record_archive_revision DEFAULT 0;
IF COL_LENGTH('dbo.archive_record', 'absence_attestation_scope') IS NULL
  ALTER TABLE dbo.archive_record ADD absence_attestation_scope nvarchar(128) NULL;
IF COL_LENGTH('dbo.archive_record', 'absence_attestation_utc') IS NULL
  ALTER TABLE dbo.archive_record ADD absence_attestation_utc datetime2(7) NULL;
GO

IF OBJECT_ID('dbo.archive_operator_job','U') IS NULL
CREATE TABLE dbo.archive_operator_job (
  command_reference nvarchar(128) NOT NULL PRIMARY KEY,
  run_id uniqueidentifier NOT NULL DEFAULT NEWID(),
  actor_id nvarchar(18) COLLATE Latin1_General_100_BIN2 NOT NULL,
  command_kind varchar(24) NOT NULL,
  selected_item_id uniqueidentifier NULL,
  command_expires_utc datetime2(7) NOT NULL,
  state varchar(24) NOT NULL,
  fence bigint NOT NULL DEFAULT 0,
  locked_by nvarchar(128) NULL,
  locked_utc datetime2(7) NULL,
  lease_expires_utc datetime2(7) NULL,
  outcome_summary nvarchar(500) NULL,
  created_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  updated_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT ck_archive_operator_kind CHECK (command_kind IN ('MANUAL_ARCHIVE','FAILED_ITEM_REPLAY','STATUS')),
  CONSTRAINT ck_archive_operator_state CHECK (state IN ('ADMITTED','RUNNING','COMPLETED','FAILED','RECONCILIATION_REQUIRED','EXPIRED','REJECTED'))
);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name='ix_archive_operator_job_ready'
  AND object_id=OBJECT_ID('dbo.archive_operator_job'))
CREATE INDEX ix_archive_operator_job_ready
  ON dbo.archive_operator_job(state,command_expires_utc,created_utc,command_reference);
GO

CREATE OR ALTER PROCEDURE dbo.admit_archive_operator_job
  @command_reference nvarchar(128),
  @actor_id nvarchar(18),
  @command_kind varchar(24),
  @selected_item_id uniqueidentifier,
  @command_expires_utc datetime2(7)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  MERGE dbo.archive_operator_job WITH (HOLDLOCK) AS target
  USING (SELECT @command_reference command_reference) AS source
  ON target.command_reference=source.command_reference
  WHEN MATCHED THEN UPDATE SET updated_utc=SYSUTCDATETIME()
  WHEN NOT MATCHED THEN INSERT
    (command_reference,actor_id,command_kind,selected_item_id,command_expires_utc,state,run_id)
    VALUES
    (@command_reference,@actor_id,@command_kind,@selected_item_id,@command_expires_utc,
     CASE WHEN @command_expires_utc > SYSUTCDATETIME() THEN 'ADMITTED' ELSE 'EXPIRED' END,NEWID());
  SELECT command_reference,run_id,actor_id,command_kind,selected_item_id,command_expires_utc,state,fence
  FROM dbo.archive_operator_job
  WHERE command_reference=@command_reference;
END;
GO

CREATE OR ALTER PROCEDURE dbo.claim_archive_operator_job
  @worker_id nvarchar(128),
  @lease_seconds int
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRAN;
  DECLARE @command_reference nvarchar(128);
  UPDATE dbo.archive_operator_job
    SET state='RECONCILIATION_REQUIRED',
        locked_by=NULL,
        locked_utc=NULL,
        lease_expires_utc=NULL,
        outcome_summary='Worker lease expired; source and SQL side effects require reconciliation',
        updated_utc=SYSUTCDATETIME()
  WHERE state='RUNNING' AND lease_expires_utc < SYSUTCDATETIME();
  SELECT TOP (1) @command_reference=command_reference
  FROM dbo.archive_operator_job WITH (READPAST, UPDLOCK, ROWLOCK)
  WHERE state='ADMITTED'
    AND command_expires_utc > SYSUTCDATETIME()
  ORDER BY created_utc, command_reference;
  IF @command_reference IS NOT NULL
  BEGIN
    UPDATE dbo.archive_operator_job
      SET state='RUNNING', fence=fence+1, locked_by=@worker_id,
          locked_utc=SYSUTCDATETIME(),
          lease_expires_utc=DATEADD(SECOND,@lease_seconds,SYSUTCDATETIME()),
          updated_utc=SYSUTCDATETIME()
    WHERE command_reference=@command_reference;
  END;
  SELECT command_reference,run_id,actor_id,command_kind,selected_item_id,command_expires_utc,state,fence
  FROM dbo.archive_operator_job
  WHERE command_reference=@command_reference AND locked_by=@worker_id;
  COMMIT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.finalize_archive_operator_job
  @command_reference nvarchar(128),
  @fence bigint,
  @state varchar(24),
  @outcome_summary nvarchar(500)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  UPDATE dbo.archive_operator_job
    SET state=@state, locked_by=NULL, locked_utc=NULL, lease_expires_utc=NULL,
        outcome_summary=@outcome_summary, updated_utc=SYSUTCDATETIME()
  WHERE command_reference=@command_reference AND fence=@fence AND state='RUNNING';
  IF @@ROWCOUNT <> 1
    THROW 50003, 'Operator job fence no longer owns this command', 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.record_archive_absence_attestation
  @object_type varchar(16),
  @salesforce_id nvarchar(18),
  @scope nvarchar(128),
  @source_boundary_utc datetime2(7),
  @run_id uniqueidentifier
AS
BEGIN
  SET NOCOUNT ON;
  UPDATE dbo.archive_record
    SET absence_attestation_scope=@scope,
        absence_attestation_utc=@source_boundary_utc,
        run_id=@run_id,
        archive_revision=archive_revision+1,
        updated_utc=SYSUTCDATETIME()
  WHERE object_type=@object_type
    AND salesforce_id=@salesforce_id
    AND is_soft_deleted=0
    AND EXISTS (
      SELECT 1 FROM dbo.archive_run
      WHERE run_id=@run_id AND status IN ('RUNNING','WARNING')
    );
  IF @@ROWCOUNT <> 1
    THROW 50004, 'Archive absence attestation requires one active archive row and a valid run', 1;
  UPDATE dbo.archive_revision_state WITH (HOLDLOCK)
    SET current_revision=current_revision+1,updated_utc=SYSUTCDATETIME()
  WHERE state_key='ARCHIVE';
END;
GO
