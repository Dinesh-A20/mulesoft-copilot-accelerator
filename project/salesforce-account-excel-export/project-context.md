# Project Context Instruction: Salesforce Account Excel Export

| Field | Value |
| --- | --- |
| Status | Approved |
| Version | 1.0 |
| Approved by | @Dinesh-A20 |
| Approved on | 2026-12-04 |
| Project root | `examples/salesforce-account-excel-export/` |

This approved context is the source of truth for the requested change. It
incorporates the user's discovery answers and supersedes the earlier
50-record-per-execution proposal.

## 1. Business Context

- **BO-01** Keep a local Excel workbook synchronized with Salesforce Account
  records by loading all available Accounts initially and upserting all changes
  since the last successful run on subsequent manual triggers.
- Consumer: local user of the workbook.
- Success: all eligible initial Accounts and subsequent changes are processed
  without a 50-record total cap; existing unrelated rows remain; failed runs
  are reported explicitly and recoverable through a manual rerun.

## 2. Systems and Integration

| ID | Item | Requirement |
| --- | --- | --- |
| FR-01 | Source | Salesforce Account records available to the configured integration identity. |
| FR-02 | Target | An XLSX workbook at `C:\Users\DineshA\OneDrive - CG Infinity\Desktop\sfAccTransfr.xlsx`. |
| FR-03 | Trigger | On-demand synchronous HTTP request; overlapping triggers are queued. |
| FR-04 | Initial load | On first use of this change, and when the configured workbook is missing or empty, retrieve all available Accounts and merge them by Account Id. |
| FR-05 | Incremental load | Each subsequent run processes all Accounts changed since the last successful watermark; pagination or internal batching must not impose a 50-record total limit. |
| FR-06 | Workbook update | Update existing Account rows in place, append new Accounts, and retain other rows, including rows for deleted or inaccessible Accounts. |
| FR-07 | Existing workbook | Merge the initial load into the configured target if it exists. Do not automatically migrate a different previous output file. Establish the new watermark after a successful initial write. |
| FR-08 | Concurrent source changes | No Account change may be skipped. Changes not captured in one run must remain eligible for a later run; replay must not create duplicate rows. |
| FR-09 | Watermark | Persist the watermark only after the workbook write succeeds. An empty successful query leaves the existing watermark unchanged. |
| FR-10 | Empty results | Preserve existing valid rows. For an empty workbook, produce the four headers and report zero fetched Accounts. |
| FR-11 | Existing duplicate IDs | Fail explicitly if the workbook contains duplicate Account Ids; do not replace the workbook or advance the watermark. |
| FR-12 | Blank IDs | Drop workbook rows with blank Account Ids, including placeholders. |
| FR-13 | XLSX size | If the resulting sheet would exceed 1,048,576 total rows including its header, fail without replacing the prior workbook or advancing the watermark. |

## 3. Interface Contract

| ID | Method and path | Request | Success | Failure |
| --- | --- | --- | --- | --- |
| FR-20 | `POST /api/v1/exports/accounts` | Manual request; retain existing API access controls and optional correlation header. | HTTP 200 after workbook write and applicable state commit; retain the JSON metadata response. Counts reflect the entire run, not a 50-record batch. | HTTP 500 and sanitized `EXPORT_FAILED` JSON for Salesforce, duplicate-ID, size-limit, file, and state failures. |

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
| DR-05 | `LastModifiedDate` and `Id` | Not exported as extra columns | Use to track incremental progress without skipping changes. |

Data classification: public, as confirmed by the user. Workbook contents are
public; do not change operating-system file permissions. No additional retention,
masking, or residency requirements apply.

## 5. Error Handling and Reliability

- **ERR-01** On a Salesforce or file-write failure, report HTTP 500, preserve the
  last valid workbook and prior watermark, and allow a manual retry. No automatic
  retries or notifications are required.
- **ERR-02** If the workbook is written but saving the watermark fails, report
  HTTP 500 and retain the prior watermark. A manual rerun safely replays changes
  without duplicate rows. The newly written workbook can remain in place.
- **ERR-03** Duplicate existing Account Ids or a resulting worksheet beyond the
  XLSX row limit fail before replacing the prior workbook or advancing state.
- **ERR-04** Overlapping triggers queue rather than concurrently writing the
  workbook or rejecting the later request.
- **ERR-05** Do not treat unavailable storage, Salesforce errors, or malformed
  results as an empty successful export.

## 6. Non-Functional Requirements

- **NFR-01** Process all available initial Accounts and all eligible incremental
  changes per trigger, subject to the XLSX worksheet limit.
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
- **CON-04** Do not change ADO tickets or execute live Salesforce calls as part
  of isolated tests.
- **CON-05** Retain the existing synchronous request pattern and response fields;
  update existing contract descriptions and count bounds to match all-record
  execution.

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
| AC-01 | FR-04, FR-07, DR-01–DR-04 | The first run sees an existing target workbook and more than 50 eligible Salesforce Accounts. | Every eligible Account is merged by Id; existing unrelated rows remain, the four columns use the confirmed mapping, and the watermark is established only after the write. |
| AC-02 | FR-05, FR-06, FR-08, FR-20 | More than 50 Accounts have changed since the last successful run and a trigger completes. | All eligible changes are processed in that run, matching rows are updated in place, new rows appended, and the HTTP 200 counts describe the complete run. |
| AC-03 | FR-04, FR-08, FR-09 | Accounts change during a full or incremental run. | No change is skipped; changes not captured remain eligible for a later run and replay does not duplicate Ids. |
| AC-04 | FR-10, FR-12 | Salesforce returns no Accounts and the workbook has valid rows plus a blank-ID placeholder. | Valid rows remain, blank-ID rows are dropped, `recordsExported` is zero, and the watermark remains unchanged. |
| AC-05 | FR-10 | Salesforce returns no Accounts and the configured workbook is missing or empty. | The resulting workbook has the four headers and reports zero fetched Accounts. |
| AC-06 | FR-11, ERR-03 | The existing workbook contains duplicate Account Ids. | Return sanitized HTTP 500; preserve the prior workbook and watermark. |
| AC-07 | FR-13, ERR-03 | The resulting worksheet would exceed 1,048,576 rows including the header. | Return sanitized HTTP 500; do not replace the workbook or advance the watermark. |
| AC-08 | ERR-01, ERR-05 | Salesforce fails or a workbook write fails. | Return sanitized HTTP 500; preserve the last valid workbook and prior watermark; do not retry automatically. |
| AC-09 | ERR-02 | The workbook write succeeds but storing the watermark fails. | Return sanitized HTTP 500; retain the previous watermark; a later manual retry does not duplicate Account rows. |
| AC-10 | FR-03, ERR-04 | Two triggers overlap. | The later request waits for the current export and does not concurrently write or reject the request. |
| AC-11 | FR-06, CON-03 | A workbook row is absent from a Salesforce result, including because it was deleted or became inaccessible. | Preserve that row. |
| AC-12 | FR-07, DEP-01 | The configured target is absent while a differently named older workbook exists. | Do not automatically read or migrate the older workbook; run the configured target's initial load. |
| AC-13 | SEC-01–SEC-03 | The local export is configured and executed. | Keep the API's documented access mechanism and Salesforce JWT configuration, do not modify OS file permissions, and do not expose credentials in output or logs. |
| AC-14 | FR-04, FR-09 | A previously used configured workbook is missing or empty. | Run a new full load and commit its watermark only after the write; on zero results retain the prior watermark. |

## 13. Traceability Matrix

| Requirement | Flow / configuration | MUnit test | Documentation |
| --- | --- | --- | --- |
| BO-01, FR-01–FR-13, FR-20, DR-01–DR-05 | Pending approved implementation | AC-01–AC-14 pending implementation | Pending approved update |
| ERR-01–ERR-05, NFR-01–NFR-03, SEC-01–SEC-03, DEP-01, CON-01–CON-05 | Pending approved implementation | Relevant ACs pending implementation | Pending approved update |

## 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.0 | 2026-12-04 | Approved context for ADO task 3: replace the 50-record cap with full initial and complete incremental processing. | Mule flows/layout, DataWeave, RAML, file/state configuration, MUnit, README and directly related operational documents. | @Dinesh-A20 |
