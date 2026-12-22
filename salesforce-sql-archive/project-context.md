# Project Context Instruction: Salesforce SQL Archive

| Field | Value |
| --- | --- |
| Status | Draft |
| Version | 1.0 |
| Approved by | Pending — @Dinesh-A20 |
| Approved on | Pending |
| Project root | `salesforce-sql-archive/` |

> This document is the single source of truth for design, implementation, tests, configuration,
> deployment, and documentation. Artifacts must cite the requirement IDs below.

## 1. Business Context

- **BO-01** Objective: Transfer Salesforce Account and Opportunity data, including directly
  associated Task records, into Microsoft SQL Server and retain an operational archive.
- **BO-02** Objective: Make archived Account, Opportunity, and Task data available on demand to
  authorized Salesforce users through a Mule retrieval service used by an LWC and Apex.
- **BO-03** Success criteria: A supported initial load completes for up to 100,000 records per
  in-scope object; daily changes of up to 10,000 records are processed within 24 hours; archived
  Tasks are safely deleted from Salesforce only after SQL commit and reconciliation; and paginated
  retrieval meets the approved response target.
- Consumers / stakeholders: Authorized Salesforce users using an LWC, Salesforce Apex clients,
  integration operations/support, Salesforce data owners, and SQL Server database owners.
- Release boundary: Release 1 is a local development implementation. Production deployment is not
  in scope.

## 2. Systems and Integration

| ID | Item | Value |
| --- | --- | --- |
| FR-01 | Source system | Salesforce |
| FR-02 | Source objects | Account, Opportunity, and Tasks directly related to an in-scope Account or Opportunity |
| FR-03 | Archive target | Microsoft SQL Server hosted locally for release 1 |
| FR-04 | Transfer pattern | Initial full load followed by a daily, idempotent incremental synchronization |
| FR-05 | Transfer trigger | Scheduled batch, configured to run daily at 02:00 IST; also runnable manually for development and replay |
| FR-06 | Archive operations | Read Salesforce, upsert current SQL records, soft-delete SQL records that reflect deleted Salesforce records, and create failed-item replay records |
| FR-07 | Retrieval pattern | Synchronous, paginated Mule retrieval API called by Salesforce Apex for LWC presentation |
| FR-08 | Source lifecycle | Retain Salesforce Accounts and Opportunities. Delete eligible, directly related Salesforce Tasks only after the Task is committed to SQL and its record/relationship reconciliation succeeds |
| FR-09 | Retrieval operations | Read-only; no restore, write-back, or archive mutation through the retrieval interface |

### Archive-run semantics

- **FR-10** The first run performs a full load. Later runs retrieve records changed, created, or
  deleted since the last successfully committed synchronization watermark.
- **FR-11** A SQL record is uniquely identified by Salesforce object type plus Salesforce `Id`.
  Repeated processing must produce the same final archive state.
- **FR-12** Source records that Salesforce reports as deleted are retained in SQL with a soft-delete
  indicator and are never physically deleted by this integration.
- **FR-13** A Task deleted from Salesforce by this integration remains in SQL as an active archived
  record and is linked to its Account or Opportunity archive relationship.
- **FR-14** Successful records may remain committed when other records fail. A run with failed items
  is not recorded as fully successful until those failures are visible and available for replay.
- **FR-15** Task deletion must not occur for a failed, unverified, or incompletely reconciled Task.

## 3. Interface Contract (Retrieval API)

| ID | Method | Path | Request | Success response | Business outcomes |
| --- | --- | --- | --- | --- | --- |
| FR-20 | GET | `/v1/archive/{salesforceObject}/{salesforceId}` | Path identifies Account or Opportunity; pagination applies to related Tasks | `200 OK`, paged archive item containing the selected object and directly related Tasks | Not found: `200 OK` with empty `items` and `"No archived record found"` |
| FR-21 | GET | `/v1/archive/{salesforceObject}` | Search by name and/or supported date range; `page`, `pageSize`, and deterministic sort | `200 OK`, paged Account or Opportunity results with directly related Tasks for each returned object | No match or filtered empty result: `200 OK`, empty `items`, and `"No archived record found"` |

Additional contract decisions:

- **FR-22** Supported parent types for retrieval are `Account` and `Opportunity`.
- **FR-23** `pageSize` defaults to 25 and has a maximum of 100.
- **FR-24** Results use deterministic ordering, with the primary record `Name` and Salesforce `Id`
  as stable sort keys unless the selected endpoint's contract defines a date sort.
- **FR-25** The LWC calls an Apex `@AuraEnabled` controller. Apex calls Mule through an authenticated
  Salesforce Named Credential; the LWC must not hold a Mule secret.
- **FR-26** The response contains only fields allowed by the approved field inventory and caller
  authorization context.
- **ERR-10** Invalid object type, invalid pagination, or an unsupported date range returns a
  normalized client-error response.
- **ERR-11** Downstream Salesforce, SQL Server, or archive service failures return a stable
  normalized error response without internal host, credential, stack, or SQL details.

## 4. Data and Mapping

| ID | Source field / concept | Target field / concept | Required | Rule / default |
| --- | --- | --- | --- | --- |
| DR-01 | Salesforce `Id` | `salesforce_id` | Yes | Business key, unique within object type |
| DR-02 | Salesforce object type | `object_type` | Yes | `Account`, `Opportunity`, or `Task` |
| DR-03 | Name / supported date fields | Indexed typed columns | As available | Used for approved name/date search and deterministic retrieval |
| DR-04 | `LastModifiedDate` / `SystemModstamp` | Modification timestamp | Yes when available | Preserved in UTC for synchronization and reconciliation |
| DR-05 | Task Account/Opportunity reference | Archive parent relationship | Yes for Task | Preserve `WhoId`, `WhatId`, or the applicable supported relationship needed to identify the direct Account/Opportunity parent |
| DR-06 | All other accessible, non-masked, non-encrypted supported fields | JSON overflow document | Yes where accessible | Preserve field name and value; do not silently omit a supported field |
| DR-07 | Source deletion state | `is_soft_deleted`, deletion timestamp | Yes where applicable | Soft-delete in SQL; never hard-delete |
| DR-08 | Archive run metadata | Run/correlation metadata | Yes | Record run Id, correlation Id, source operation, timestamps, status, and counts |

Data decisions:

- **DR-10** The SQL model uses typed, indexed core/search columns plus a JSON overflow document for
  all other supported fields. The overflow document is not the source of identity or relationship
  joins.
- **DR-11** Every currently accessible, supported Salesforce field is archived except masked,
  encrypted, inaccessible, formula/binary/compound, or otherwise API-unsupported values that are
  explicitly reported during field inventory.
- **DR-12** Inaccessible or unsupported fields are reported. They are not silently dropped.
- **DR-13** New or incompatible fields require a controlled field-inventory and context/schema
  change; the application must not silently auto-create or reinterpret production schema.
- **DR-14** SQL timestamps are UTC. The schedule is expressed as 02:00 IST.
- **DR-15** Data is internal and potentially sensitive. Release-1 test and demonstration data must
  be synthetic or sanitized.
- **DR-16** Retention: retained as the latest SQL version plus soft-delete state for release 1.
  Production duration is an approved production-governance open item.
- **DR-17** Null, missing, and empty values remain explicit in the JSON snapshot and typed mappings
  and follow the field inventory's nullability rules.

## 5. Error Handling and Reliability

- **ERR-01** Transient Salesforce or SQL Server failures are retried three times with 2, 4, and 8
  second backoff. Permanent or exhausted failures are persisted as failed items.
- **ERR-02** A processing batch is idempotent. Salesforce object type plus `Id` is the upsert key, so
  retries and replay cannot create duplicate logical archive rows.
- **ERR-03** Successful batches/records may remain committed when another batch/record fails.
- **ERR-04** Failed items include object type, Salesforce `Id`, run Id, correlation Id, failure
  category, bounded remediation-safe detail, retry count, and next replay state.
- **ERR-05** Authorized operators can replay failed items without reprocessing unrelated records.
- **ERR-06** A Task can be deleted from Salesforce only after its SQL transaction commits and
  record/relationship reconciliation verifies the archive.
- **ERR-07** A synchronization run is marked complete only after counts, Salesforce Ids, and
  Account/Opportunity/Task relationships reconcile. Known inaccessible-field reports do not silently
  count as omitted data.
- **ERR-08** Alerts and reconciliation summaries are sent to a configured operations email or
  monitoring channel. The exact owner/channel is a blocking deployment open item, not a local
  release-1 requirement.
- **ERR-09** The transfer job records partial success/warning status and exposes failed-item counts;
  it must not report an unqualified success while failures remain.

## 6. Non-Functional Requirements

- **NFR-01** Initial-load estimate: up to 100,000 Account, 100,000 Opportunity, and 100,000 Task
  records. The initial load must complete within 8 hours.
- **NFR-02** Incremental-load estimate: up to 10,000 changed records in total per day.
- **NFR-03** Frequency and maximum archive delay: daily at 02:00 IST, with at most 24 hours between
  a source change and SQL archive synchronization under normal operation.
- **NFR-04** Retrieval performance: p95 response time no more than 3 seconds for a valid request
  using local release-1 infrastructure and a normal 25-item page.
- **NFR-05** Pagination: default 25 items, maximum 100 items.
- **NFR-06** Availability, support hours, and RTO are not applicable to the local development
  release. They become blocking requirements before a production deployment.
- **NFR-07** Local release RPO is 24 hours, aligned to the approved daily synchronization.
- **NFR-08** Batch processing, pagination, streaming, connection pools, and bounded concurrency must
  support the stated volume without loading the entire dataset into memory.
- **NFR-09** Local operations use structured logs and reconciliation reports. Enterprise Anypoint or
  external collector compatibility is a future deployment open item.

## 7. Security

- **SEC-01** Only users assigned an approved Salesforce `archive-reader` permission set may use
  archive retrieval.
- **SEC-02** The LWC calls an Apex controller; Apex authenticates to Mule using an OAuth 2.0
  client-credentials-enabled Named Credential. The LWC receives no Mule credential.
- **SEC-03** Mule authenticates to Salesforce with OAuth 2.0 JWT using an integration identity with
  least-privilege read/delete permissions required for release 1.
- **SEC-04** Mule authenticates to SQL Server through a configured Microsoft SQL Server connection
  with least privilege. The connection credential/identity is supplied externally; no value is
  stored in this context or source control.
- **SEC-05** Retrieval authorization enforces the approved field inventory and Salesforce
  object/field permission intent. Service identity access alone is insufficient to bypass caller
  authorization.
- **SEC-06** TLS 1.2 or higher is required for supported network connections.
- **SEC-07** Local SQL data-at-rest encryption is required if the database contains real or sensitive
  data. Release-1 project validation uses synthetic/sanitized data.
- **SEC-08** Masked, encrypted, and other inaccessible Salesforce fields are excluded and reported.
- **SEC-09** Logs and errors must not include credentials, tokens, full payloads, raw Task description,
  personal data, or internal database/SQL details.
- **SEC-10** Production secret-property names must follow secure-property naming and be managed in an
  approved external secret store or environment secret facility.
- **SEC-11** Production retention duration, residency region, legal hold, deletion policy, field
  masking beyond masked/encrypted-field exclusion, and SQL TDE/key management remain blocking open
  items before production deployment.

## 8. Deployment

- **DEP-01** Release-1 target: local Mule 4 runtime and local Microsoft SQL Server.
- **DEP-02** Environments: local development only. QA and production promotion are out of scope for
  release 1.
- **DEP-03** Build: Maven. CI: GitHub Actions for build, MUnit, and artifact checks.
- **DEP-04** No CloudHub 2.0, Runtime Fabric, remote database, or production deployment artifact is
  required or used in release 1.
- **DEP-05** External Salesforce connectivity is allowed only after the user separately authorizes
  controlled non-production testing and supplies secure settings outside this context.
- **DEP-06** Production deployment, availability, RTO, support ownership, network/private
  connectivity, alert owner/channel, and collector compatibility must be decided in a future
  context version.

## 9. Constraints, Dependencies, and Out of Scope

- **CON-01** Account and Opportunity records remain in Salesforce; only eligible related Tasks are
  deleted after verified archival.
- **CON-02** The Salesforce integration identity must have access to the approved object fields and
  query/delete operations; inaccessible fields cannot be assumed.
- **CON-03** The SQL Server must be reachable from the local Mule runtime in development and support
  the approved bulk/upsert/archive schema and data-at-rest protection.
- **CON-04** The Salesforce LWC and Apex controller are consumers of the Mule contract. Their
  implementation may be part of this delivery only if included after explicit delta approval; the
  baseline deliverable provides the service contract and integration evidence.
- **CON-05** No production credentials, hostnames, tokens, private keys, or secret values are
  accepted in the repository or this context.
- **CON-06** A Salesforce metadata/field inventory is a design input and must be captured before
  final SQL DDL is approved.
- Explicitly out of scope: Account/Opportunity deletion, restore or write-back, Events, Files,
  Attachments, Notes, email messages, other activity objects, historical version tables, analytics
  dashboards, production deployment, and production runbook commitments.

## 10. Accelerator Defaults Applied

- One Mule Maven project with the mandatory `main/`, `implementation/`, and `config/` authored XML
  layout.
- RAML 1.0 contract first, with Mule APIKit implementation and versioned resource ownership.
- Dedicated business flows and grouped common subflows, with an APIKit listener/router in
  `main-flow.xml`.
- DataWeave 2.0 for Salesforce-to-SQL and SQL-to-retrieval mappings.
- Stable UTC timestamp handling and explicit null/empty behavior.
- Connector timeouts, bounded concurrency, structured correlation IDs, and allowlisted logging.
- MUnit success, empty, duplicate/idempotency, timeout, downstream failure, partial-failure, replay,
  pagination, and Task-deletion-safety scenarios.
- Salesforce, SQL, and external side effects are mocked in automated tests; production systems are
  never accessed by MUnit.
- GitHub Actions runs immutable Maven build and MUnit validation for the project.

## 11. Assumptions and Open Items

| Item | Owner | Blocking? | Resolution |
| --- | --- | --- | --- |
| Exact approved Salesforce field inventory and capability report | Salesforce data owner | Yes, before final SQL DDL | Generate from authorized metadata and approve as a controlled design artifact |
| Operations alert email/channel and named monitoring owner | Operations owner | No for local release 1; yes before promoted deployment | Configure through properties later |
| Production retention, residency, legal hold, and TDE/key policy | Security/data-governance owner | No for local synthetic-data release; yes before production | Resolve in a future delta context |
| Production availability, RTO, support hours, network path, and collector compatibility | Operations/platform owner | No for local release 1; yes before production | Resolve in a future delta context |
| Salesforce LWC/Apex source repository ownership | Salesforce team | Yes before coupled UI build | Baseline supplies Mule API; UI files remain separate unless delta-approved |

## 12. Acceptance Criteria

| ID | Requirement | Given / When | Then (expected result) |
| --- | --- | --- | --- |
| AC-01 | FR-04, FR-10 | A valid SQL archive has no synchronization watermark and the initial job runs | All accessible in-scope Accounts, Opportunities, and directly related Tasks are paged, archived, and reconciled within 8 hours for the approved estimate |
| AC-02 | FR-10, FR-11 | A previously archived record changes in Salesforce and the daily job runs | SQL updates the same logical row by object type plus Salesforce Id; no duplicate logical row is created |
| AC-03 | DR-10, DR-11 | Salesforce returns supported fields not represented by typed core columns | The values are stored in the JSON overflow snapshot, while identity/search fields remain typed and indexed |
| AC-04 | FR-08, FR-15 | A related Task and its parent records are read, committed, and reconciled | The Task is soft-safe in SQL and may be deleted from Salesforce only after commit and relationship verification |
| AC-05 | FR-15, ERR-01 | SQL fails or Task reconciliation does not complete | The Task is not deleted from Salesforce; failure/retry/replay state is recorded |
| AC-06 | FR-12 | A source Account or Opportunity is reported as deleted | The SQL record remains present with a soft-delete indicator and the API can apply the approved archive visibility rules |
| AC-07 | ERR-03, ERR-04 | One item in a run fails while other items succeed | Valid records commit, the failed item is persisted with run/correlation context, and the run is not reported as fully successful |
| AC-08 | ERR-05 | An authorized operator replays a previously failed item | The same idempotent business key is used, no duplicate logical record is created, and the replay outcome is recorded |
| AC-09 | FR-20 | A Salesforce caller requests an archived Account or Opportunity by valid Id | The service returns `200`, the selected object, and its directly related archived Tasks with pagination when needed |
| AC-10 | FR-21 | A Salesforce caller searches by supported name/date criteria | Results are paginated, deterministically ordered, limited to page size 25 by default and 100 maximum |
| AC-11 | FR-20, FR-21 | No archived match exists | The service returns `200`, an empty `items` collection, and `"No archived record found"` |
| AC-12 | SEC-01, SEC-05 | A caller lacks the Salesforce archive-reader authorization | The request is denied before archive content is returned |
| AC-13 | NFR-04 | A normal 25-item retrieval request runs against the local representative dataset | p95 response is 3 seconds or less |
| AC-14 | ERR-10 | The client sends an invalid object type, page size, or date range | A stable normalized client error is returned and no downstream write occurs |
| AC-15 | SEC-09, ERR-11 | Salesforce or SQL is unavailable or a connector times out | A bounded, normalized failure is returned; no secret, raw payload, stack trace, or internal hostname is exposed |
| AC-16 | DR-12, DR-13 | Metadata reports an inaccessible or newly changed field | The field is reported for review and is not silently omitted or auto-created in the SQL schema |
| AC-17 | NFR-01, NFR-08 | The archive is tested with representative maximum-volume fixtures or bounded isolated data | Processing is paged/streamed and does not require loading all records into one in-memory collection |

## 13. Traceability Matrix

| Requirement | Flow / config | MUnit test | Documentation |
| --- | --- | --- | --- |
| BO-01–BO-03 | To be generated after approval | To be generated after approval | README and runbook |
| FR-01–FR-26 | To be generated after approval | To be generated after approval | Architecture, API, and operations documents |
| DR-01–DR-17 | To be generated after approval | Mapping and fixture tests | Data model and mapping guide |
| ERR-01–ERR-11 | To be generated after approval | Failure/retry/replay suites | Recovery runbook |
| NFR-01–NFR-09 | To be generated after approval | Volume, paging, and timeout evidence | Performance and deployment guide |
| SEC-01–SEC-11 | To be generated after approval | Authorization and redaction suites | Security guide |
| DEP-01–DEP-06 | To be generated after approval | Build/deployment checks | README and local deployment guide |

## 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.0 | 2026-12-18 | Initial project context drafted from description and approved questionnaire responses | `salesforce-sql-archive/project-context.md` | Pending |
