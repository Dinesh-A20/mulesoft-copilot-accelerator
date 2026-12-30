-- Provisional release-1 DDL. Final field columns require the approved Salesforce field inventory.
CREATE TABLE archive_revision_state (
  state_key varchar(32) NOT NULL PRIMARY KEY,
  current_revision bigint NOT NULL DEFAULT 0,
  updated_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME()
);
INSERT INTO archive_revision_state (state_key,current_revision) VALUES ('ARCHIVE',0);
CREATE TABLE archive_cursor (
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
CREATE TABLE archive_sync_state (
  object_type varchar(16) NOT NULL PRIMARY KEY,
  committed_watermark datetime2(7) NULL,
  active_run_id uniqueidentifier NULL,
  active_run_started_utc datetime2(7) NULL,
  updated_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE TABLE archive_run (
  run_id uniqueidentifier NOT NULL PRIMARY KEY,
  correlation_id nvarchar(128) NOT NULL,
  candidate_watermark datetime2(7) NOT NULL,
  status varchar(16) NOT NULL,
  started_utc datetime2(7) NOT NULL,
  completed_utc datetime2(7) NULL,
  success_count int NOT NULL DEFAULT 0,
  failed_count int NOT NULL DEFAULT 0,
  deleted_task_count int NOT NULL DEFAULT 0
);
CREATE TABLE archive_run_object (
  run_id uniqueidentifier NOT NULL,
  object_type varchar(16) NOT NULL,
  expected_count int NOT NULL,
  created_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT pk_archive_run_object PRIMARY KEY (run_id, object_type),
  CONSTRAINT fk_run_object_run FOREIGN KEY (run_id) REFERENCES archive_run(run_id)
);
CREATE TABLE archive_record (
  object_type varchar(16) NOT NULL,
  salesforce_id nvarchar(18) COLLATE Latin1_General_100_BIN2 NOT NULL,
  name nvarchar(255) NULL,
  created_utc datetime2(7) NULL,
  last_modified_utc datetime2(7) NULL,
  source_system_modstamp_utc datetime2(7) NULL,
  parent_object_type varchar(16) NULL,
  parent_salesforce_id nvarchar(18) COLLATE Latin1_General_100_BIN2 NULL,
  payload_json nvarchar(max) CONSTRAINT ck_archive_payload_json CHECK (ISJSON(payload_json)=1) NOT NULL,
  is_soft_deleted bit NOT NULL DEFAULT 0,
  deleted_at_utc datetime2(7) NULL,
  archive_delete_verified_at datetime2(7) NULL,
  archive_delete_initiator varchar(16) NULL,
  absence_attestation_scope nvarchar(128) NULL,
  absence_attestation_utc datetime2(7) NULL,
  run_id uniqueidentifier NULL,
  archive_revision bigint NOT NULL DEFAULT 0,
  updated_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT pk_archive_record PRIMARY KEY (object_type, salesforce_id),
  CONSTRAINT ck_object_type CHECK (object_type IN ('Account','Opportunity','Task')),
  CONSTRAINT ck_parent_type CHECK (parent_object_type IS NULL OR parent_object_type IN ('Account','Opportunity'))
);
CREATE INDEX ix_archive_parent ON archive_record(parent_object_type,parent_salesforce_id,is_soft_deleted,last_modified_utc,salesforce_id);
CREATE INDEX ix_archive_search ON archive_record(object_type,is_soft_deleted,name,last_modified_utc,salesforce_id);
CREATE TABLE archive_run_item (
  run_id uniqueidentifier NOT NULL,
  object_type varchar(16) NOT NULL,
  salesforce_id nvarchar(18) NOT NULL,
  operation varchar(24) NOT NULL,
  outcome varchar(16) NOT NULL,
  reconciled bit NOT NULL DEFAULT 0,
  created_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT pk_archive_run_item PRIMARY KEY (run_id,object_type,salesforce_id,operation),
  CONSTRAINT fk_run_item_run FOREIGN KEY (run_id) REFERENCES archive_run(run_id)
);
CREATE TABLE archive_failed_item (
  failed_item_id uniqueidentifier NOT NULL PRIMARY KEY DEFAULT NEWID(),
  run_id uniqueidentifier NOT NULL,
  correlation_id nvarchar(128) NOT NULL,
  object_type varchar(16) NOT NULL,
  salesforce_id nvarchar(18) NOT NULL,
  operation varchar(24) NOT NULL,
  failure_category varchar(32) NOT NULL,
  remediation_detail nvarchar(500) NOT NULL,
  retry_count int NOT NULL DEFAULT 0,
  replay_state varchar(16) NOT NULL DEFAULT 'OPEN',
  locked_by nvarchar(128) NULL,
  locked_utc datetime2(7) NULL,
  created_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  updated_utc datetime2(7) NOT NULL DEFAULT SYSUTCDATETIME(),
  CONSTRAINT uq_failed_item_run_identity UNIQUE (run_id,object_type,salesforce_id,operation),
  CONSTRAINT fk_failed_run FOREIGN KEY (run_id) REFERENCES archive_run(run_id)
);
CREATE INDEX ix_failed_item_replay ON archive_failed_item(replay_state,created_utc,failed_item_id);
