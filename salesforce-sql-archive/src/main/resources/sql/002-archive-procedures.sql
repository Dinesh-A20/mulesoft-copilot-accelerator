CREATE OR ALTER PROCEDURE dbo.begin_archive_object_run
  @object_type varchar(16),
  @run_id uniqueidentifier,
  @candidate_watermark datetime2(7)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  MERGE dbo.archive_sync_state WITH (HOLDLOCK) AS target
  USING (SELECT @object_type object_type) AS source
  ON target.object_type=source.object_type
  WHEN MATCHED AND target.active_run_id IS NULL THEN UPDATE SET
    active_run_id=@run_id,
    active_run_started_utc=@candidate_watermark,
    updated_utc=SYSUTCDATETIME()
  WHEN NOT MATCHED THEN INSERT (object_type,active_run_id,active_run_started_utc)
    VALUES (@object_type,@run_id,@candidate_watermark);
  IF NOT EXISTS (
    SELECT 1 FROM dbo.archive_sync_state
    WHERE object_type=@object_type AND active_run_id=@run_id
  )
    THROW 50002, 'An archive run is already active for this object type', 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.upsert_archive_record
  @object_type varchar(16),
  @salesforce_id nvarchar(18),
  @name nvarchar(255),
  @created_utc datetime2(7),
  @last_modified_utc datetime2(7),
  @source_system_modstamp_utc datetime2(7),
  @parent_object_type varchar(16),
  @parent_salesforce_id nvarchar(18),
  @payload_json nvarchar(max),
  @is_soft_deleted bit,
  @run_id uniqueidentifier
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRAN;
  MERGE dbo.archive_record WITH (HOLDLOCK) AS target
  USING (SELECT @object_type object_type, @salesforce_id salesforce_id) AS source
  ON target.object_type=source.object_type AND target.salesforce_id=source.salesforce_id
  WHEN MATCHED AND (
    target.source_system_modstamp_utc IS NULL
    OR @source_system_modstamp_utc >= target.source_system_modstamp_utc
  ) THEN UPDATE SET
    name=@name,
    created_utc=COALESCE(@created_utc,target.created_utc),
    last_modified_utc=@last_modified_utc,
    source_system_modstamp_utc=@source_system_modstamp_utc,
    parent_object_type=@parent_object_type,
    parent_salesforce_id=@parent_salesforce_id,
    payload_json=@payload_json,
    is_soft_deleted=@is_soft_deleted,
    deleted_at_utc=CASE
      WHEN @is_soft_deleted=1 AND target.deleted_at_utc IS NULL THEN SYSUTCDATETIME()
      WHEN @is_soft_deleted=0 THEN NULL
      ELSE target.deleted_at_utc
    END,
    archive_delete_verified_at=CASE WHEN @is_soft_deleted=0 THEN NULL ELSE target.archive_delete_verified_at END,
    archive_delete_initiator=CASE WHEN @is_soft_deleted=0 THEN NULL ELSE target.archive_delete_initiator END,
    absence_attestation_scope=CASE WHEN @is_soft_deleted=0 THEN NULL ELSE target.absence_attestation_scope END,
    absence_attestation_utc=CASE WHEN @is_soft_deleted=0 THEN NULL ELSE target.absence_attestation_utc END,
    run_id=@run_id,
    archive_revision=target.archive_revision+1,
    updated_utc=SYSUTCDATETIME()
  WHEN NOT MATCHED THEN INSERT
    (object_type,salesforce_id,name,created_utc,last_modified_utc,source_system_modstamp_utc,parent_object_type,parent_salesforce_id,payload_json,is_soft_deleted,deleted_at_utc,run_id,archive_revision)
    VALUES
    (@object_type,@salesforce_id,@name,@created_utc,@last_modified_utc,@source_system_modstamp_utc,@parent_object_type,@parent_salesforce_id,@payload_json,@is_soft_deleted,
     CASE WHEN @is_soft_deleted=1 THEN SYSUTCDATETIME() ELSE NULL END,@run_id,1);
  UPDATE dbo.archive_revision_state WITH (HOLDLOCK)
    SET current_revision=current_revision+1,updated_utc=SYSUTCDATETIME()
  WHERE state_key='ARCHIVE';
  COMMIT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.soft_delete_archive_record
  @object_type varchar(16),
  @salesforce_id nvarchar(18),
  @deleted_at_utc datetime2(7),
  @run_id uniqueidentifier
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRAN;
  UPDATE dbo.archive_record
    SET is_soft_deleted=1,
        deleted_at_utc=COALESCE(deleted_at_utc,@deleted_at_utc,SYSUTCDATETIME()),
        run_id=@run_id,
        updated_utc=SYSUTCDATETIME()
  WHERE object_type=@object_type
    AND salesforce_id=@salesforce_id
    AND archive_delete_verified_at IS NULL;
  IF @@ROWCOUNT > 0
    UPDATE dbo.archive_revision_state WITH (HOLDLOCK)
      SET current_revision=current_revision+1,updated_utc=SYSUTCDATETIME()
    WHERE state_key='ARCHIVE';
  COMMIT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.lock_failed_item_for_replay
  @failed_item_id uniqueidentifier,
  @command_reference nvarchar(128)
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRAN;
  UPDATE dbo.archive_failed_item
    SET replay_state='IN_PROGRESS', locked_by=@command_reference, locked_utc=SYSUTCDATETIME(),
        retry_count=retry_count+1, updated_utc=SYSUTCDATETIME()
  WHERE failed_item_id=@failed_item_id
    AND (
      replay_state='OPEN'
      OR (replay_state='IN_PROGRESS' AND locked_utc < DATEADD(MINUTE,-5,SYSUTCDATETIME()))
    );
  SELECT * FROM dbo.archive_failed_item WITH (UPDLOCK,HOLDLOCK)
    WHERE failed_item_id=@failed_item_id AND locked_by=@command_reference;
  COMMIT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.verify_task_delete
  @salesforce_id nvarchar(18),
  @run_id uniqueidentifier,
  @parent_object_type varchar(16),
  @parent_salesforce_id nvarchar(18),
  @source_absence_verified bit
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRAN;
  UPDATE t
    SET archive_delete_verified_at=SYSUTCDATETIME(),
        archive_delete_initiator='INTEGRATION',
        updated_utc=SYSUTCDATETIME()
  FROM dbo.archive_record t
  WHERE @source_absence_verified=1
    AND t.object_type='Task'
    AND t.salesforce_id=@salesforce_id
    AND t.is_soft_deleted=0
    AND t.parent_object_type=@parent_object_type
    AND t.parent_salesforce_id=@parent_salesforce_id
    AND t.run_id=@run_id
    AND EXISTS (
      SELECT 1 FROM dbo.archive_record p
      WHERE p.object_type=t.parent_object_type
        AND p.salesforce_id=t.parent_salesforce_id
        AND p.is_soft_deleted=0
    );
  IF @@ROWCOUNT <> 1
  BEGIN
    ROLLBACK;
    THROW 50001, 'Task archive verification did not identify exactly one eligible row', 1;
  END;
  COMMIT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.finalize_archive_object_run
  @run_id uniqueidentifier,
  @candidate_watermark datetime2(7),
  @object_type varchar(16),
  @complete bit,
  @failed_count int
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  BEGIN TRAN;
  IF @complete=1 AND @failed_count=0
  BEGIN
    UPDATE dbo.archive_sync_state
      SET committed_watermark=@candidate_watermark, active_run_id=NULL,
          active_run_started_utc=NULL, updated_utc=SYSUTCDATETIME()
    WHERE object_type=@object_type AND active_run_id=@run_id;
  END
  ELSE
  BEGIN
    UPDATE dbo.archive_sync_state
      SET active_run_id=NULL, active_run_started_utc=NULL, updated_utc=SYSUTCDATETIME()
    WHERE object_type=@object_type AND active_run_id=@run_id;
  END
  COMMIT;
END;
GO

CREATE OR ALTER PROCEDURE dbo.finalize_archive_run
  @run_id uniqueidentifier,
  @complete bit,
  @failed_count int
AS
BEGIN
  SET NOCOUNT ON;
  UPDATE dbo.archive_run
    SET status=CASE WHEN @complete=1 AND @failed_count=0 THEN 'SUCCESS' ELSE 'WARNING' END,
        completed_utc=SYSUTCDATETIME(),
        failed_count=@failed_count
  WHERE run_id=@run_id;
END;
GO
