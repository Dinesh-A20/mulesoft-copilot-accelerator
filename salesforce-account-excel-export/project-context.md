# Project Context Instruction: Salesforce Opportunity CSV Export

| Field | Value |
| --- | --- |
| Status | Approved |
| Version | 1.5 |
| Approved by | @Dinesh-A20 |
| Approved on | 2026-12-09 |
| Project root | `examples/salesforce-account-excel-export/` |

> Version 1.5 supersedes the explicitly replaced v1.4 Account-to-XLSX
> requirements below. The v1.4 requirements remain for history; unaffected
> approved security, trigger, and implementation constraints continue unless
> this context says otherwise.

## Current Approved Context (Version 1.5)

### 1. Business Context

- **BO-02** Replace the Account workbook export with a full snapshot of accessible
  Salesforce Opportunities in a new timestamped CSV on each manual request.
- Consumer: local user of the exported CSV.
- Success: every accessible Opportunity is included once per export with only the
  four requested fields; each successful invocation creates a distinct file.

### 2. Systems and Integration

| ID | Item | Requirement |
| --- | --- | --- |
| FR-21 | Source | Salesforce Opportunity records accessible to the existing integration identity. |
| FR-22 | Target | A new UTF-8 CSV file in the existing configured local output directory. |
| FR-23 | Trigger | Preserve the existing synchronous, on-demand HTTP POST pattern and serialized execution. |
| FR-24 | Selection | Retrieve all accessible Opportunities on every invocation; each file is a full snapshot, not an incremental delta. Do not apply a 1,000-record cap. |
| FR-25 | Output | Write a new `opportunity_<UTC yyyyMMdd_HHmmss>.csv` for each run. Add a collision-safe suffix rather than overwriting an existing export. |
| FR-26 | CSV shape | Include exactly the four mapped headers and fields in the order specified under DR-06–DR-09. Use standard CSV quoting/escaping. |
| FR-27 | Empty result | A successful run with zero records creates a header-only CSV. |
| FR-28 | State | Do not use the Account incremental watermark/checkpoint for Opportunity selection. Leave existing Account checkpoint entries untouched. |

### 3. Interface Contract

| ID | Method and path | Request | Success | Failure |
| --- | --- | --- | --- | --- |
| FR-20 | `POST /api/v1/exports/opportunities` | No body required; retain the existing optional correlation header and ingress access controls. | HTTP 200 after the CSV is completely written; JSON metadata contains `status: completed`, `mode: full`, `recordsExported`, `fileName`, and `correlationId`. The CSV is written to the configured directory and is not returned as the HTTP body. | Existing sanitized `EXPORT_FAILED` JSON and HTTP 500 for Salesforce, serialization, or file-write failures. Retain the existing 401/403 access-control outcomes. |

Do not return the obsolete workbook-only `recordsInserted`, `recordsUpdated`,
or `totalRows` fields.

### 4. Data and Mapping

| ID | Salesforce field | CSV header | Required | Rule |
| --- | --- | --- | --- | --- |
| DR-06 | `Id` | `Id` | Yes | Salesforce Opportunity identifier. |
| DR-07 | `Name` | `Name` | Yes | Null or missing value becomes an empty CSV field. |
| DR-08 | `StageName` | `StageName` | Yes | Null or missing value becomes an empty CSV field. |
| DR-09 | `CreatedById` | `CreatedById` | Yes | Null or missing value becomes an empty CSV field. |

The CSV header spelling and capitalization match Salesforce API field names, as
confirmed by the user. No additional fields or derived columns are included.
Classification is public, including `CreatedById`; no additional masking or
residency constraints apply. Timestamped files remain until manual cleanup.

### 5. Error Handling and Reliability

- **ERR-06** Salesforce query failure → sanitized HTTP 500; do not create or
  publish a partial CSV; no automatic retry; manual rerun is the recovery path.
- **ERR-07** Serialization or file-write failure → sanitized HTTP 500; do not
  publish a partial CSV and preserve all prior successful exports.
- **ERR-08** A successful response is emitted only after the final CSV file is
  completely written. Serialize overlapping requests as in the existing flow.
- Each run is a full snapshot; no incremental replay, deduplication, or
  checkpoint advancement is performed.

### 6. Non-Functional Requirements

- **NFR-04** Expected volume is up to 1,000 Opportunities per run. This is an
  expectation, not a hard cap; process all accessible records if a run exceeds it.
- **NFR-05** Acceptable completion time is unknown. Measure and approve the
  completion-time target before release; this remains a release blocker.
- **NFR-06** Preserve the existing local-only availability/monitoring scope.

### 7. Security

- **SEC-01** Preserve the existing private ingress and API Manager Client ID
  Enforcement mechanism.
- **SEC-02** Preserve Salesforce JWT bearer authentication and secure
  configuration. Never include secret values in context, output, or logs.
- **SEC-04** Treat the selected Opportunity fields as public, as confirmed by the
  user; no additional masking or residency controls are required.

### 8. Deployment

- **DEP-01** Preserve local Windows execution and the existing configured output
  directory. CloudHub deployment and durable cloud storage are out of scope.

### 9. Constraints, Dependencies, and Out of Scope

- **CON-07** Task #5 replaces the Account-to-XLSX export with Opportunity-to-CSV;
  it does not add a second export.
- **CON-08** No XLSX generation/merge, Account export, incremental Opportunity
  export, or Object Store checkpoint behavior is in scope.
- **CON-09** Do not delete the previous Account workbook or legacy Account
  checkpoint entries as part of this change.
- **CON-10** Do not change ADO tickets or execute live Salesforce calls as part
  of isolated tests.
- Preserve the existing manual trigger, JWT connection, ingress access control,
  correlation behavior, and explicit error reporting unless separately approved.

### 10. Accelerator Defaults Applied

- Keep the existing Maven/runtime/connector versions and mandatory modular Mule
  layout.
- Use standard UTF-8 CSV with a header row and standard CSV quoting/escaping.
- Use UTC for the filename timestamp and a collision-safe suffix for same-second
  collisions.
- Keep existing correlation and structured logging conventions; do not log
  records or credentials.
- Use isolated MUnit tests with mocked Salesforce and a test-only output
  directory; do not call production systems.

### 11. Assumptions and Open Items

| Item | Owner | Blocking? | Resolution |
| --- | --- | --- | --- |
| Acceptable completion time for a 1,000-record Opportunity snapshot | User | Release blocker | Measure and approve before release. |
| Expected volume above 1,000 | User | No | Process all returned accessible records; 1,000 is not a hard cap. |

### 12. Acceptance Criteria

| ID | Requirement | Given / When | Then |
| --- | --- | --- | --- |
| AC-19 | FR-21, FR-24, DR-06–DR-09 | Salesforce returns multiple accessible Opportunities and the export is invoked. | The query covers all accessible Opportunities; the CSV has exactly `Id,Name,StageName,CreatedById` in that order and contains the corresponding Salesforce values only. |
| AC-20 | FR-24, NFR-04 | Salesforce returns more than 1,000 accessible Opportunities. | All returned records are included; the export does not truncate at 1,000. |
| AC-21 | FR-25 | Two successful runs occur, including runs in the same second. | Each run creates a distinct UTC-timestamped CSV in the configured directory; an existing file is not overwritten. |
| AC-22 | FR-27, FR-20 | Salesforce returns zero Opportunities. | A header-only CSV is created and HTTP 200 reports `recordsExported: 0`. |
| AC-23 | DR-07–DR-09 | A selected Salesforce value is null or missing. | The row is retained and that CSV field is empty. |
| AC-24 | FR-20, ERR-08 | A full snapshot completes and the CSV write succeeds. | HTTP 200 returns the agreed JSON metadata only after the final file is complete; no CSV body is returned. |
| AC-25 | ERR-06, ERR-07 | Salesforce, serialization, or file writing fails. | Return sanitized HTTP 500; publish no partial file; preserve prior successful exports; do not retry automatically. |
| AC-26 | FR-23, SEC-01, SEC-02 | The endpoint is invoked without valid ingress authorization or the Salesforce connection fails. | Preserve 401/403 ingress outcomes; a Salesforce connection failure returns sanitized HTTP 500; no credential is exposed. |
| AC-27 | FR-23, ERR-08 | Requests overlap. | Requests are serialized and each successful request writes a distinct file. |

### 13. Traceability Matrix

| Requirement | Flow / configuration | MUnit test | Documentation |
| --- | --- | --- | --- |
| BO-02, FR-21–FR-28, DR-06–DR-09, FR-20 | `src/main/mule/main/main-flow.xml`, `src/main/mule/implementation/opportunity-export-flow.xml`, `src/main/mule/config/global-configs.xml`, `src/main/resources/api/opportunity-export.raml`, `src/main/resources/dwl/opportunities-to-csv.dwl` | `src/test/munit/main-flow-test-suite.xml`, `src/test/munit/opportunity-export-test-suite.xml` | README, mapping specification, runbook |
| ERR-06–ERR-08, SEC-01, SEC-02, DEP-01 | Export flow and existing configuration | Main-flow failure, authorization, serialization, collision, and no-partial-file cases | README, runbook, security review |
| NFR-04–NFR-06, SEC-04, CON-07–CON-10 | Export flow and local configuration | Full snapshot above 1,000 records; no live Salesforce access | README, performance review, data classification |

### 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.5 | 2026-12-09 | Replace Account XLSX upsert with full Opportunity CSV snapshots per ADO Task #5. | Mule flows/configuration, RAML, DataWeave, MUnit, README and directly related operational documents. | @Dinesh-A20 |

### Version 1.5 verification

On 2026-12-09, Maven `clean verify` passed with Java 17.0.21, Mule Runtime
4.13.0, and MUnit 3.7.5: all 8 isolated MUnit tests passed with 84.21%
application coverage, exceeding the configured 50% gate. Salesforce responses
were mocked and tests used an isolated output directory; no live Salesforce
call was made. This does not verify the configured destination's filesystem
permissions or atomic-move behavior. The completion-time target in NFR-05
remains a release blocker.

## Previous Approved Baseline (Version 1.4; retained for change history)

The v1.4 Account-to-XLSX requirements below are historical. The requirements
explicitly replaced in the current context are no longer operative; unaffected
approved security, trigger, and implementation constraints continue unless the
current context says otherwise.

## 1. Business Context

- **BO-01** Keep a local Excel workbook synchronized with Salesforce Account
  records by loading all available Accounts initially and subsequently upserting
  created or modified Accounts on each manual trigger.
- Consumer: local user of the workbook.
- Success: all eligible Accounts are processed on the initial trigger and all
  eligible changes since the last successful export are processed on later
  triggers, without a 50-record total cap; existing unrelated rows remain and
  failed runs are reported explicitly and recoverable through a manual rerun.

## 2. Systems and Integration

| ID | Item | Requirement |
| --- | --- | --- |
| FR-01 | Source | Salesforce Account records available to the configured integration identity. |
| FR-02 | Target | An XLSX workbook at `C:\Users\DineshA\OneDrive - CG Infinity\Desktop\sfAccTransfr.xlsx`. |
| FR-03 | Trigger | On-demand synchronous HTTP request; overlapping triggers are queued. |
| FR-04 | Full load | On first use of this change, when the configured workbook is missing or empty, or when incremental history cannot cover the checkpoint, retrieve all available Accounts and merge them by Account Id. |
| FR-05 | Complete retrieval | On later triggers retrieve all accessible Accounts created or modified since the last successful export. Pagination or internal batching must not impose a 50-record total limit on either full or incremental runs. |
| FR-06 | Workbook update | Update existing Account rows in place, append new Accounts, and retain other rows, including rows for deleted or inaccessible Accounts. |
| FR-07 | Existing workbook | Merge into the configured target if it exists. A non-empty target must have an `Accounts` worksheet; otherwise fail without replacing it. The user will move the current incompatible workbook to a backup before the first live test. Do not automatically migrate a different previous output file. |
| FR-08 | Concurrent source changes | Changes not captured in one run remain eligible for a later incremental run; repeated exports must not create duplicate rows. |
| FR-09 | Watermark | Persist a checkpoint for the last successful export and advance it only after the workbook write succeeds. First use of this change must not rely on an older checkpoint. |
| FR-10 | Empty results | Preserve existing valid rows. For an empty workbook, produce the four headers and report zero fetched Accounts. |
| FR-11 | Existing duplicate IDs | Fail explicitly if the workbook contains duplicate Account Ids; do not replace the workbook. |
| FR-12 | Blank IDs | Drop workbook rows with blank Account Ids, including placeholders. |
| FR-13 | XLSX size | If the resulting sheet would exceed 1,048,576 total rows including its header, fail without replacing the prior workbook. |
| FR-14 | Reconciliation recovery | If Salesforce replication history no longer covers the last successful checkpoint, perform a full reconciliation rather than silently skipping changes. Account deletion synchronization remains out of scope. |

## 3. Interface Contract

| ID | Method and path | Request | Success | Failure |
| --- | --- | --- | --- | --- |
| FR-20 | `POST /api/v1/exports/accounts` | Manual request; retain existing API access controls and optional correlation header. | HTTP 200 after workbook write and checkpoint persistence; retain the JSON metadata response with `mode` set to `full` or `incremental` as appropriate. Counts reflect the entire run, not a 50-record batch. | HTTP 500 and sanitized `EXPORT_FAILED` JSON for Salesforce, duplicate-ID, size-limit, file, and checkpoint failures. |

The existing JSON metadata includes `status`, `mode`, `recordsExported`,
`recordsInserted`, `recordsUpdated`, `totalRows`, `fileName`, and
`correlationId`. `fileName` identifies the configured output file.

## 4. Data and Mapping

| ID | Salesforce field | XLSX column | Rule |
| --- | --- | --- | --- |
| DR-01 | `Id` | Account Id | Business key for upsert. |
| DR-02 | `Name` | Account Name | Missing/null value becomes an empty string. |
| DR-03 | `Phone` | Phone | Missing/null value becomes an empty string. |
| DR-04 | `BillingCity` | Billing City | Missing/null value becomes an empty string. |
| DR-05 | Salesforce modification metadata | Not exported as extra columns | Use modification metadata for incremental selection and retain the existing four-column workbook. |

Data classification: public, as confirmed by the user. Workbook contents are
public; do not change operating-system file permissions. No additional retention,
masking, or residency requirements apply.

## 5. Error Handling and Reliability

- **ERR-01** On a Salesforce or file-write failure, report HTTP 500, preserve the
  last valid workbook and checkpoint, and allow a manual retry. No automatic
  retries or notifications are required.
- **ERR-02** If checkpoint persistence fails after the workbook write, report
  HTTP 500 and safely replay from the last successful checkpoint on manual rerun
  without duplicate rows.
- **ERR-03** Duplicate existing Account Ids or a resulting worksheet beyond the
  XLSX row limit fail before replacing the prior workbook.
- **ERR-04** Overlapping triggers queue rather than concurrently writing the
  workbook or rejecting the later request.
- **ERR-05** Do not treat unavailable storage, Salesforce errors, or malformed
  results as an empty successful export.

## 6. Non-Functional Requirements

- **NFR-01** Process all available Accounts initially and all eligible changes
  on subsequent triggers, subject to the XLSX worksheet limit.
- **NFR-02** Expected Account volume and completion-time target are unknown.
  The user accepted both as **release blockers** pending measurement and approval.
- **NFR-03** Availability, RTO/RPO, and monitoring targets are not applicable
  to this local-only change, as confirmed by the user.

## 7. Security

- **SEC-01** Retain the documented private ingress and client ID enforcement
  mechanism for the API; do not infer that public workbook contents make the API
  anonymous.
- **SEC-02** Retain Salesforce JWT bearer authentication and secure
  configuration. Do not collect, embed, or log credentials or private keys.
- **SEC-03** Preserve existing operating-system permissions for the local
  workbook; public classification does not authorize changing those permissions.

## 8. Deployment

- **DEP-01** Scope is local Windows execution using the configured XLSX path in
  FR-02. CloudHub deployment changes and durable cloud storage are out of scope.

## 9. Constraints, Dependencies, and Out of Scope

- **CON-01** Keep the four-column XLSX format; no CSV conversion is requested.
- **CON-02** Salesforce access is limited to the configured identity's available
  Accounts and field permissions.
- **CON-03** Retain rows for deleted or inaccessible Accounts; deletion
  synchronization is out of scope.
- **CON-06** Rewriting XLSX does not preserve other worksheets, formulas, or formatting.
- **CON-04** Do not change ADO tickets or execute live Salesforce calls as part
  of isolated tests.
- **CON-05** Retain the existing synchronous request pattern and response fields;
  update the `mode` value, contract descriptions, and count bounds to match
  full and incremental execution.

## 10. Accelerator Defaults Applied

Subject to approval, use the repository's mandatory modular Mule layout, existing
registered names and routing, pinned project dependency versions, correlation
and logging conventions, isolated MUnit structure, and local secret handling.
These are implementation defaults, not user-confirmed business requirements.

## 11. Assumptions and Open Items

| Item | Owner | Blocking? | Resolution |
| --- | --- | --- | --- |
| Expected Account volume and acceptable completion time | User | Release blocker; not blocking discovery or draft implementation | Measure and approve targets before release. |
| Feasibility of safe file replacement and replay on the selected local filesystem | Implementer | Blocks a claim of successful validation | Verify with isolated tests; report a blocker if the guarantees cannot be met. |

## 12. Acceptance Criteria

| ID | Requirement | Given / When | Then |
| --- | --- | --- | --- |
| AC-01 | FR-04, FR-07, DR-01–DR-04 | First use sees a valid existing target workbook and more than 50 eligible Salesforce Accounts. | Every eligible Account is merged by Id; existing unrelated rows remain, the four columns use the confirmed mapping, and HTTP 200 returns mode `full`. |
| AC-02 | FR-05, FR-06, FR-08, FR-20 | More than 50 accessible Accounts are created or modified since the last successful export. | A subsequent trigger processes all eligible changes, updates matching rows, appends new rows, and returns HTTP 200 with mode `incremental` and counts for the complete run. |
| AC-03 | FR-04, FR-08 | Accounts change during a run. | Changes not captured remain eligible for a later incremental run and replay does not duplicate Ids. |
| AC-04 | FR-10, FR-12 | Salesforce returns no Accounts and the workbook has valid rows plus a blank-ID placeholder. | Valid rows remain, blank-ID rows are dropped, and `recordsExported` is zero. |
| AC-05 | FR-10 | Salesforce returns no Accounts and the configured workbook is missing or empty. | The resulting workbook has the four headers and reports zero fetched Accounts. |
| AC-06 | FR-11, ERR-03 | The existing workbook contains duplicate Account Ids. | Return sanitized HTTP 500; preserve the prior workbook. |
| AC-07 | FR-13, ERR-03 | The resulting worksheet would exceed 1,048,576 rows including the header. | Return sanitized HTTP 500; do not replace the workbook. |
| AC-08 | ERR-01, ERR-05 | Salesforce fails or a workbook write fails. | Return sanitized HTTP 500; preserve the last valid workbook; do not retry automatically. |
| AC-09 | FR-05, FR-09, ERR-02 | Checkpoint persistence fails after writing a workbook and the export is manually repeated. | Return HTTP 500 for the failed checkpoint, replay safely from the last successful checkpoint, and do not duplicate Account Ids. |
| AC-10 | FR-03, ERR-04 | Two triggers overlap. | The later request waits for the current export and does not concurrently write or reject the request. |
| AC-11 | FR-06, CON-03 | A workbook row is absent from a Salesforce result, including because it was deleted or became inaccessible. | Preserve that row. |
| AC-12 | FR-07, DEP-01 | The configured target is absent while a differently named older workbook exists. | Do not automatically read or migrate the older workbook; run the configured target's initial load. |
| AC-13 | SEC-01–SEC-03 | The local export is configured and executed. | Keep the API's documented access mechanism and Salesforce JWT configuration, do not modify OS file permissions, and do not expose credentials in output or logs. |
| AC-14 | FR-04, FR-09 | A previously used configured workbook is missing or empty. | Run a full load rather than relying on a previous checkpoint; on zero results return an empty workbook with headers. |
| AC-15 | FR-14 | Salesforce update history no longer covers the last successful checkpoint, including when it is older than 30 days. | Retrieve all accessible Accounts, merge without deleting other rows, and return mode `full` after the workbook and checkpoint succeed. |
| AC-16 | FR-05, ERR-05 | Salesforce reports its changed-ID limit for a requested replication interval. | Do not treat the incomplete result as success; process smaller intervals or explicitly fail without advancing the checkpoint. |
| AC-17 | FR-07 | The non-empty configured workbook has no `Accounts` worksheet. | Return HTTP 500 and preserve the workbook; the user moves the existing incompatible file to a backup before the first live test. |
| AC-18 | ERR-01, FR-09 | Salesforce or the workbook write fails after a previous successful export. | Return HTTP 500 and preserve the last valid workbook and checkpoint. |

## 13. Traceability Matrix

| Requirement | Flow / configuration | MUnit test | Documentation |
| --- | --- | --- | --- |
| FR-01–FR-10, FR-14, FR-20, DR-01–DR-05 | `account-export-process`, `AccountWorkbook.dwl`, persistent checkpoint store, `account-export.raml` | `main-flow-test-suite.xml`: full load, incremental update and append, 201 changed IDs in two batches, empty changes, expired checkpoint, overlapping requests; `account-export-test-suite.xml`: query and checkpoint selection | README, mapping specification, runbook |
| ERR-01–ERR-05, FR-11–FR-12 | `account-export-process`, `WorkbookFile.java` | `main-flow-test-suite.xml`: Salesforce and replication failures, duplicate IDs, simulated workbook replacement and checkpoint failures, checkpoint replay, overlapping requests | Runbook |
| FR-13, FR-07, NFR-01–NFR-03, SEC-01–SEC-03, DEP-01, CON-01–CON-06 | Export flow, helper, local configuration | Full XLSX row-limit boundary, incompatible worksheet, live paging and replication, persistent store restart, OneDrive ACL/atomic behavior and cancellation under load remain unverified. | README, performance review, runbook |

Version 1.2 verification: all nine isolated MUnit tests passed with MUnit 3.7.5
and the configured coverage gate; an MUnit scheduler thread remained active at
shutdown. The HTTP tests mock Salesforce and use only a test workbook. The
two-request test exercises contention and successful serialization in one runtime,
but does not prove cancellation or behavior under load. A simulated writer failure
does not prove the configured OneDrive filesystem's failure behavior. Live
Salesforce, actual connector paging, the real workbook, permissions, and the XLSX
row-limit boundary have not been tested.
Version 1.4 verification: offline Maven `verify` passed 16 isolated MUnit tests
with 92.31% application coverage using MUnit 3.7.5. Salesforce replication and
query operations were mocked and the workbook was test-only; the test for a
checkpoint write failure simulates the failure before the Object Store operation.
Mule again reported an active MUnit scheduler thread during shutdown. Live
Salesforce replication, returned timestamp timezone, paging, checkpoint survival
across runtime restart, the configured workbook and filesystem, exact row limit,
and cancellation under load remain unverified. Repository configuration keeps the
export disabled pending validation; a separately running Studio copy is unchanged.

## 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.0 | 2026-12-04 | Approved context for ADO task 3: replace the 50-record cap with full initial and complete incremental processing. | Mule flows/layout, DataWeave, RAML, file/state configuration, MUnit, README and directly related operational documents. | @Dinesh-A20 |
| 1.1 | 2026-12-04 | Use a Salesforce replication checkpoint and full reconciliation when update history is unavailable or the changed-ID limit is exceeded. | Salesforce flow, watermark/state configuration, DataWeave, MUnit, README and directly related operational documents. | @Dinesh-A20 |
| 1.2 | 2026-12-04 | Fetch all Accounts on every trigger, remove watermark and replication recovery, and return mode `full`. | Salesforce flow, DataWeave, Object Store configuration, RAML, MUnit, README and related documentation. | @Dinesh-A20 |
| 1.3 | 2026-12-07 | Initial full load followed by incremental created/modified Account exports and persistent checkpoint recovery. | Salesforce flow, DataWeave, persistent state configuration, RAML, MUnit, README and related documentation. | @Dinesh-A20 |
| 1.4 | 2026-12-07 | Perform full reconciliation when Salesforce change history no longer covers the last successful checkpoint. | Salesforce flow, checkpoint and recovery configuration, RAML, MUnit and operational documentation. | @Dinesh-A20 |
