# Project Context Instruction: Salesforce SQL Archive

| Field | Value |
| --- | --- |
| Status | Approved |
| Version | 1.6 |
| Approved by | @Dinesh-A20 |
| Approved on | 2026-12-29 |
| Project root | `salesforce-sql-archive/` |

> This document is the single source of truth for design, implementation, tests, configuration,
> deployment, and documentation. Artifacts must cite the requirement IDs below.

> Version 1.5 was approved by @Dinesh-A20 on 2026-12-29. Version 1.6 is approved and adds the
> permission-change behavior in FR-48. The approved design 1.2 and amendment 1.3 are linked to
> context 1.4. No technical artifacts implementing the record-page delta may be changed until a
> matching design is separately approved.
> The open items below remain blocking only for their stated deployment, live-validation, or runtime
> evidence gates.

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
| FR-07 | Retrieval pattern | Replace the synchronous Mule retrieval API with an asynchronous Salesforce Platform Event request and response workflow for LWC presentation |
| FR-08 | Source lifecycle | Retain Salesforce Accounts and Opportunities. Delete eligible, directly related Salesforce Tasks only after the Task is committed to SQL and its record/relationship reconciliation succeeds |
| FR-09 | Retrieval operations | Read the SQL archive without modifying it; temporary request/result records and response events in Salesforce are in scope. No restore or update of source Account, Opportunity, or Task records through retrieval |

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

## 3. Interface Contract (Event-Based Retrieval)

| ID | Operation | Request | Success result | Business outcomes |
| --- | --- | --- | --- | --- |
| FR-20 | Retrieve by Salesforce Id | Account or Opportunity Id; pagination applies to related Tasks | Selected archived object and directly related Tasks | Not found: empty `items` and `"No archived record found"` |
| FR-21 | Search archives | Name and/or a date range on the user's choice of Salesforce creation date or last-modified date; `page`, `pageSize`, and deterministic sort | Paged Account or Opportunity results; opening a parent provides its directly related Tasks in pages | No match or filtered empty result: empty `items` and `"No archived record found"` |

Additional contract decisions:

- **FR-22** Supported parent types for retrieval are `Account` and `Opportunity`.
- **FR-23** `pageSize` defaults to 25 and has a maximum of 100.
- **FR-24** Results use deterministic ordering, with the primary record `Name` and Salesforce `Id`
  as stable sort keys unless the selected endpoint's contract defines a date sort.
- **FR-25** The LWC calls an Apex `@AuraEnabled` controller. Authorized Salesforce-side processing
  initiates an event request; Mule subscribes outbound to Salesforce. The LWC must not hold a Mule
  secret.
- **FR-26** The response contains only fields allowed by the approved field inventory and caller
  authorization context.
- **FR-27** Include Salesforce LWC, Apex, event and protected temporary request/result components
  in the local source deliverable, in addition to the Mule changes. Deployment requires separate
  authorization.
- **FR-28** A completion notification carries an opaque request reference and status, not archive
  content. Salesforce-side processing verifies the requesting user's access before presenting the
  protected result.
- **FR-29** For initial local testing, the user sees a waiting message and is offered Retry after
  15 seconds. Retry first checks the original request and retries processing only if it failed;
  it must not start duplicate work merely because the screen timed out.
- **FR-30** When Mule is detected as unavailable, show the user a failure and permit retry after
  Mule is available. The design must distinguish a detected outage from a slow request.
- **FR-31** Event redelivery and retry must not create duplicate completed results for the same
  request. Recovery must account for the finite Salesforce replay window.
- **FR-32** Provide archive retrieval on Account and Opportunity record pages and a separate
  archive search screen.
- **FR-33** Search results show parents first. An authorized user can open a parent and page
  through all of its directly related archived Tasks rather than receiving all Tasks with the
  parent search results.
- **FR-34** Date-only search ranges use the requesting user's Salesforce time zone and are
  converted to UTC for comparison with archived timestamps. Each supplied start or end date
  includes the entire selected calendar day; either bound may be omitted.
- **FR-35** A name search matches parent names containing the entered text, without regard to
  uppercase or lowercase.
- **FR-36** On the archive search screen, users can search Accounts only, Opportunities only,
  or both types together. Combined results identify each parent type.
- **FR-37** An archive search requires a name or at least one date bound; selecting a parent type
  alone is insufficient.
- **FR-38** When a requested archive page would exceed a verified safe delivery limit, return fewer
  records and make the remaining records available on later pages rather than silently dropping
  records. Normal pages retain the requested page size, subject to the available result count.
- **FR-39** When one archived record exceeds a verified safe delivery limit, retrieve it in smaller
  pieces so the authorized user can access all supported fields without silent truncation.
- **FR-40** An unfinished retrieval attempt times out five minutes after that attempt is accepted.
  Show a request-timeout failure and permit a safe retry of the original request. A timeout does not
  assert that Mule is unavailable, and a late outcome from the timed-out attempt must not overwrite
  a newer attempt.
- **FR-41** If archive changes during paging could affect the current results, stop that
  continuation and ask the user to restart the search rather than silently skipping or duplicating
  records.
- **FR-42** On an Account or Opportunity record page, the user selects **Retrieve archive** to
  retrieve archived Tasks for the current record. The record's identity and type come from the page;
  the user is not asked to enter an Id or select an object. Display Tasks only, not parent details.
- **FR-43** On an Account page, include Tasks directly related to that Account and Tasks directly
  related to its Opportunities, using the Opportunity–Account relationship stored in the SQL
  archive. Include an Opportunity's Tasks only if the caller is authorized to access that
  Opportunity under the existing archive security rules. On an Opportunity page, include only
  Tasks directly related to that Opportunity. Do not duplicate a Task in the result.
- **FR-44** Show each Task's archived Subject as its name and retain the other Task details currently
  displayed, subject to caller field access. If the Subject is empty, missing, or inaccessible,
  show the Task with `Subject unavailable` and its other permitted details.
- **FR-45** If the parent is not archived, show `No archived record found`. If the parent is archived
  but has no eligible Tasks, show `No archived Tasks found`. Show an error for a retrieval or
  access failure. If links cannot be reliably determined, show verified, authorized Tasks with a
  generic incomplete-list warning rather than reporting a complete result; do not reveal restricted
  Opportunities or their Task counts.
- **FR-46** Support continuation through all eligible Tasks using the existing default page size of
  25 and the approved bounded-page and archive-change rules. A page may be shorter when necessary
  under FR-38; it must not silently omit remaining eligible Tasks when relevant access remains
  unchanged, subject to FR-48.
- **FR-47** The separate archive search screen and existing retrieval callers retain their approved
  behavior; the new record-page scope must not silently change their results.
- **FR-48** If a relevant caller-access change that could affect the contextual Task results is
  detected during retrieval or continuation, stop the affected retrieval and tell the user to
  restart. A newly granted permission that is not detected during the retrieval may require a new
  retrieval before newly accessible Tasks appear. Do not expose restricted data or counts; existing
  caller and field authorization requirements remain in force.
- **ERR-10** Invalid object type, invalid pagination, or an unsupported date range returns a
  normalized client-visible validation error.
- **ERR-11** Downstream Salesforce, SQL Server, or archive service failures return a stable
  normalized user-visible error without internal host, credential, stack, or SQL details.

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
| DR-21 | Archived Task `Subject` | Record-page Task name | When present and authorized | Show the archived Subject; if empty, missing, or inaccessible, show `Subject unavailable`. This approves the Subject mapping only, not the remaining unapproved field inventory |
| DR-22 | Archived Opportunity `AccountId` | Record-page Account-to-Opportunity relationship | When reliably available | Use the relationship saved in the SQL archive, not the current live Salesforce relationship; distinguish an explicit null from missing or unverifiable data |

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
- **DR-18** For initial local testing, protected Salesforce result copies expire 15 minutes after
  becoming ready and are automatically cleaned up. An expired copy must not remain accessible
  while cleanup is pending. Removing a temporary copy must not delete SQL archive data. Longer-term
  retention remains a future decision.
- **DR-19** For initial local testing, completed or failed Salesforce request records are retained
  for 15 minutes after processing finishes and then automatically cleaned up. Request cleanup must
  not delete SQL archive data.
- **DR-20** For the initial local release, exclude and report the FieldDefinition names listed in
  the field evidence below that were not exposed by the integration identity's object describe.
  Their absence is not attributed to a specific cause without further evidence.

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
- **NFR-04** Retrieval performance: p95 no more than 3 seconds for a valid request using local
  release-1 infrastructure and a normal 25-item page, measured from the user request until the
  event-based result is displayed. The separate initial-test user-visible waiting limit is 15
  seconds.
- **NFR-05** Pagination: default 25 items, maximum 100 items.
- **NFR-06** Availability, support hours, and RTO are not applicable to the local development
  release. They become blocking requirements before a production deployment.
- **NFR-07** Local release RPO is 24 hours, aligned to the approved daily synchronization.
- **NFR-08** Batch processing, pagination, streaming, connection pools, and bounded concurrency must
  support the stated volume without loading the entire dataset into memory.
- **NFR-09** Local operations use structured logs and reconciliation reports. Enterprise Anypoint or
  external collector compatibility is a future deployment open item.
- **NFR-10** Initial local retrieval testing targets one user at a time; production concurrency
  and capacity require a separate decision and validation.

## 7. Security

- **SEC-01** Only users assigned an approved Salesforce `archive-reader` permission set may use
  archive retrieval.
- **SEC-02** The LWC calls an Apex controller; Mule subscribes outbound to Salesforce rather than
  receiving an inbound Salesforce callout. The LWC receives no Mule credential. Event and temporary
  result access must be restricted; the integration identity alone does not establish user access.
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
- **SEC-12** For archived Tasks, an authorized archive reader who can access the parent Account or
  Opportunity may see its directly related Tasks, including Tasks that were previously restricted
  separately. Approved field filtering still applies.
- **SEC-13** If the parent Account or Opportunity has been deleted from Salesforce, retrieval of
  that archived parent and its Tasks requires a separate deleted-archive permission in addition
  to the archive-reader permission. This permission covers all deleted parent archives; approved
  field filtering still applies.
- **SEC-14** Account-page results may include a related Opportunity's archived Tasks only after
  the caller's access to both the Account and that Opportunity is established under the existing
  rules, including the deleted-archive permission where applicable. Authorization must precede
  user-visible pagination, counts, and display; do not disclose restricted Opportunity identities,
  Task details, or hidden counts through results, continuation, or warnings.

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
- **CON-04** The requested change includes Salesforce LWC and Apex source, event definitions, and
  protected temporary request/result components. Prepare Salesforce source in a Salesforce-specific
  subfolder of the archive project; deployment requires separate authorization.
- **CON-05** No credentials, tokens, private keys, or secret values are accepted in the repository
  or this context; production hostnames are also excluded.
- **CON-06** A Salesforce metadata/field inventory is a design input and must be captured before
  final SQL DDL is approved.
- **CON-07** During local testing, keep the archive scheduler stopped and Salesforce Task deletion
  disabled. Synthetic live tests require separately authorized, bounded data and operations.
- Explicitly out of scope: Account/Opportunity deletion, restoration or updates to source business
  records through retrieval, archival of Salesforce Events, Files, Attachments, Notes, email
  messages or other activity objects, historical version tables, analytics dashboards, production
  deployment, and production runbook commitments. Platform Events for retrieval are in scope.

## 10. Accelerator Defaults Applied

- One Mule Maven project with the mandatory `main/`, `implementation/`, and `config/` authored XML
  layout.
- The existing RAML/APIKit retrieval implementation belongs to context 1.0. Its retirement and
  the event contract require a separately approved component-level design for context 1.1.
- Dedicated business flows and grouped common subflows, with independent event sources in entry
  flows and shared capability boundaries.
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
| Exact approved Salesforce field inventory and capability report | Salesforce data owner | Yes, before final SQL DDL and retrieval field mapping | A read-only describe using the confirmed integration identity returned 70 visible Account fields, 46 Opportunity fields, and 39 Task fields. The user chose to exclude and report the eight FieldDefinition names per object absent from describe for the initial local release. The queries do not establish caller-specific access or approve mappings of the visible fields |
| Operations alert email/channel and named monitoring owner | Operations owner | No for local release 1; yes before promoted deployment | Configure through properties later |
| Production retention, residency, legal hold, and TDE/key policy | Security/data-governance owner | No for local synthetic-data release; yes before production | Resolve in a future delta context |
| Production availability, RTO, support hours, network path, and collector compatibility | Operations/platform owner | No for local release 1; yes before production | Resolve in a future delta context |
| Temporary Salesforce request/result cleanup behavior | Salesforce and security owners | Yes, before design approval and implementation | User selected 15-minute retention for initial local testing; define cleanup scheduling, failures, and inaccessible expired copies without deleting SQL archive data |
| Salesforce metadata ownership and deployment process | Salesforce team | Yes, before deployment | User selected a Salesforce-specific subfolder within the archive project; confirm the owning team and deployment process |
| Salesforce request/result access, capacity, outage detection, and event replay behavior | Salesforce and security owners | Yes, before design approval and implementation | Verify permissions, safe caller authorization, storage limits, outage detection, replay/duplicate handling, and safe expiry |

### Read-only Salesforce field evidence

The following describes the confirmed integration identity's current view, not an approved
mapping or a guarantee of other users' access. The listed compound address values remain excluded
under DR-11; individual address components are listed as visible fields. The comparison below
identifies fields returned by FieldDefinition but not by this identity's object describe. Their
absence can have different causes and is not proof of a particular permission problem.

- **Account visible fields (70):** AccountNumber, AccountSource, Active__c, AnnualRevenue,
  BillingAddress, BillingCity, BillingCountry, BillingCountryCode, BillingGeocodeAccuracy,
  BillingLatitude, BillingLongitude, BillingPostalCode, BillingState, BillingStateCode, BillingStreet,
  CleanStatus, CreatedById, CreatedDate, CustomerPriority__c, DandbCompanyId, Description, DunsNumber,
  Fax, Id, Industry, IsDeleted, Jigsaw, JigsawCompanyId, LastActivityDate, LastModifiedById,
  LastModifiedDate, LastReferencedDate, LastViewedDate, MasterRecordId, NaicsCode, NaicsDesc, Name,
  NumberOfEmployees, NumberofLocations__c, OperatingHoursId, OwnerId, Ownership, ParentId, Phone,
  PhotoUrl, Rating, ShippingAddress, ShippingCity, ShippingCountry, ShippingCountryCode,
  ShippingGeocodeAccuracy, ShippingLatitude, ShippingLongitude, ShippingPostalCode, ShippingState,
  ShippingStateCode, ShippingStreet, Sic, SicDesc, Site, SLA__c, SLAExpirationDate__c,
  SLASerialNumber__c, SystemModstamp, TickerSymbol, Tradestyle, Type, UpsellOpportunity__c, Website,
  YearStarted.
- **Opportunity visible fields (46):** AccountId, Amount, CampaignId, CloseDate, ContactId,
  CreatedById, CreatedDate, CurrentGenerators__c, DeliveryInstallationStatus__c, Description,
  ExpectedRevenue, Fiscal, FiscalQuarter, FiscalYear, ForecastCategory, ForecastCategoryName,
  HasOpenActivity, HasOpportunityLineItem, HasOverdueTask, Id, IsClosed, IsDeleted, IsPrivate, IsWon,
  LastActivityDate, LastAmountChangedHistoryId, LastCloseDateChangedHistoryId, LastModifiedById,
  LastModifiedDate, LastReferencedDate, LastStageChangeDate, LastViewedDate, LeadSource,
  MainCompetitors__c, Name, NextStep, OrderNumber__c, OwnerId, Pricebook2Id, Probability, PushCount,
  StageName, SystemModstamp, TotalOpportunityQuantity, TrackingNumber__c, Type.
- **Task visible fields (39):** AccountId, ActivityDate, CallDisposition, CallDurationInSeconds,
  CallObject, CallType, CompletedDateTime, CreatedById, CreatedDate, Description, Id, IsArchived,
  IsClosed, IsDeleted, IsHighPriority, IsRecurrence, IsReminderSet, LastModifiedById, LastModifiedDate,
  OwnerId, Priority, RecurrenceActivityId, RecurrenceDayOfMonth, RecurrenceDayOfWeekMask,
  RecurrenceEndDateOnly, RecurrenceInstance, RecurrenceInterval, RecurrenceMonthOfYear,
  RecurrenceRegeneratedType, RecurrenceStartDateOnly, RecurrenceTimeZoneSidKey, RecurrenceType,
  ReminderDateTime, Status, Subject, SystemModstamp, TaskSubtype, WhatId, WhoId.
- **Account definitions absent from describe (8):** CompareName, CompareSite, OwnerAlias,
  UserRecordAccessId, RecordVisibilityId, ConnectionReceivedDate, ConnectionSentDate, Tier.
- **Opportunity definitions absent from describe (8):** StageSortOrder, PrimaryPartnerAccountId,
  UserRecordAccessId, RecordVisibilityId, ConnectionReceivedDate, ConnectionSentDate, ContractId,
  IqScore.
- **Task definitions absent from describe (8):** PrioritySortOrder, Type, ArchivedDate, Email, Phone,
  ActivityOriginType, ConnectionReceivedDate, ConnectionSentDate.

## 12. Acceptance Criteria

| ID | Requirement | Given / When | Then (expected result) |
| --- | --- | --- | --- |
| AC-01 | FR-04, FR-10 | A valid SQL archive has no synchronization watermark and the initial job runs | All accessible in-scope Accounts, Opportunities, and directly related Tasks are paged, archived, and reconciled within 8 hours for the approved estimate |
| AC-02 | FR-10, FR-11 | A previously archived record changes in Salesforce and the daily job runs | SQL updates the same logical row by object type plus Salesforce Id; no duplicate logical row is created |
| AC-03 | DR-10, DR-11 | Salesforce returns supported fields not represented by typed core columns | The values are stored in the JSON overflow snapshot, while identity/search fields remain typed and indexed |
| AC-04 | FR-08, FR-15 | A related Task and its parent records are read, committed, and reconciled | The Task is soft-safe in SQL and may be deleted from Salesforce only after commit and relationship verification |
| AC-05 | FR-15, ERR-01 | SQL fails or Task reconciliation does not complete | The Task is not deleted from Salesforce; failure/retry/replay state is recorded |
| AC-06 | FR-12 | A source Account or Opportunity is reported as deleted | The SQL record remains present with a soft-delete indicator and retrieval applies the approved archive visibility rules |
| AC-07 | ERR-03, ERR-04 | One item in a run fails while other items succeed | Valid records commit, the failed item is persisted with run/correlation context, and the run is not reported as fully successful |
| AC-08 | ERR-05 | An authorized operator replays a previously failed item | The same idempotent business key is used, no duplicate logical record is created, and the replay outcome is recorded |
| AC-09 | FR-20 | A Salesforce caller requests an archived Account or Opportunity by valid Id | The completed result contains the selected object and directly related archived Tasks with pagination when needed |
| AC-10 | FR-21, FR-33, FR-34 | A Salesforce caller searches by name and/or a date-only range on the selected creation or last-modified date and opens a returned parent | The date range uses the caller's Salesforce time zone; parent results are paginated and deterministically ordered, limited to page size 25 by default and 100 maximum; the user can page through all directly related Tasks for the selected parent |
| AC-11 | FR-20, FR-21 | No archived match exists | The completed result contains an empty `items` collection and `"No archived record found"` |
| AC-12 | SEC-01, SEC-05 | A caller lacks the Salesforce archive-reader authorization | The request is denied before archive content is returned |
| AC-13 | NFR-04 | A normal 25-item event-based retrieval runs against the local representative dataset | p95 from the user request until the result is displayed is 3 seconds or less |
| AC-14 | ERR-10 | The client sends an invalid object type, page size, or date range | A stable normalized client error is returned and no downstream write occurs |
| AC-15 | SEC-09, ERR-11 | Salesforce or SQL is unavailable or a connector times out | A bounded, normalized failure is returned; no secret, raw payload, stack trace, or internal hostname is exposed |
| AC-16 | DR-12, DR-13 | Metadata reports an inaccessible or newly changed field | The field is reported for review and is not silently omitted or auto-created in the SQL schema |
| AC-17 | NFR-01, NFR-08 | The archive is tested with representative maximum-volume fixtures or bounded isolated data | Processing is paged/streamed and does not require loading all records into one in-memory collection |
| AC-18 | FR-27, FR-28, SEC-01, SEC-05 | An authorized user requests a result and a completion notification arrives | The notification contains no archive content; the protected result is returned only after user access is verified |
| AC-19 | FR-29 | A local test request is not ready within 15 seconds | The user sees a waiting/timeout message; Retry checks the original request and retries processing only if it failed |
| AC-20 | DR-18 | A local test result has been ready for 15 minutes | Its temporary Salesforce copy is inaccessible and automatically cleaned up; the SQL archive is unchanged |
| AC-21 | DR-19 | A local test request finished processing 15 minutes ago | Its Salesforce request record is automatically cleaned up; the SQL archive is unchanged |
| AC-22 | FR-30 | Mule is detected as unavailable for a request | The user sees a failure and can retry after Mule becomes available; a slow request is not treated as a confirmed outage |
| AC-23 | FR-31 | The same request event is delivered again or processing is retried | Processing does not create duplicate completed results for that request |
| AC-24 | FR-32 | An authorized user opens an Account or Opportunity record page or the archive search screen | The relevant archive retrieval action is available |
| AC-25 | SEC-01, SEC-05, SEC-12 | An archive reader can access a parent but a related Task previously had a separate restriction | The archived Task is available under the parent-based rule, subject to approved field filtering |
| AC-26 | SEC-01, SEC-13 | An archive reader requests an archived parent deleted from Salesforce | The result is accessible only when the caller also holds the separate permission covering all deleted parent archives |
| AC-27 | FR-34 | A caller searches with a start date, an end date, or both | Records on each supplied boundary day are included according to the caller's Salesforce time zone; records outside supplied boundaries are excluded, and an omitted boundary does not restrict that side |
| AC-28 | DR-20 | The initial local release's field inventory and mappings are prepared | Each listed field absent from the integration identity's object describe is excluded from archive mappings and reported as unavailable; no unverified cause is asserted |
| AC-29 | FR-35 | An authorized caller searches for `north` and a visible archived parent is named `Northwind` | That parent is eligible for the paged search results |
| AC-30 | FR-36 | An authorized caller selects Accounts only, Opportunities only, or both for a search | Results contain only the selected types; combined results identify each parent's type |
| AC-31 | FR-37 | A caller searches without a name or either date bound | The search is rejected with a user-visible validation error and no archive query is made |
| AC-32 | FR-38 | A page with multiple eligible records would exceed a verified safe delivery limit | The result contains fewer records within the limit and allows the caller to retrieve the remaining records on later pages without omission |
| AC-33 | FR-39 | One eligible archived record exceeds a verified safe delivery limit | The authorized caller can retrieve its pieces and access all supported fields without silent truncation |
| AC-34 | FR-29–FR-31, FR-40 | A retrieval attempt remains unfinished five minutes after acceptance, or a late result arrives after a retry | The caller sees a timeout and may safely retry the original request; the timeout is not reported as proof Mule is down, and the old attempt cannot overwrite the new one |
| AC-35 | FR-38, FR-41 | The archive changes in a way that could affect an in-progress paged search | The next continuation does not silently skip or duplicate records; the user is told to restart the search |
| AC-36 | FR-42 | An authorized user opens an Account or Opportunity record page and selects Retrieve archive | The current record is used without an Id or object input; only related Task cards are displayed |
| AC-37 | FR-43, DR-22, SEC-14 | An Account has a directly related Task, Tasks on one accessible archived Opportunity, Tasks on a restricted Opportunity, and an unrelated Task | The direct and accessible-Opportunity Tasks appear once each; restricted and unrelated Tasks and their counts are not disclosed |
| AC-38 | FR-43 | An Opportunity has a directly related archived Task and another Opportunity has a separate Task | The first Opportunity's page shows its own Task and not the other Opportunity's Task |
| AC-39 | FR-44, DR-21, SEC-05 | A Task Subject is available and permitted, or is empty, missing, or inaccessible | The permitted archived Subject appears as its name; otherwise `Subject unavailable` appears while other permitted details remain |
| AC-40 | FR-45 | The current parent is not archived, has no eligible Tasks, or retrieval/access fails | The viewer distinguishes `No archived record found`, `No archived Tasks found`, and a safe error respectively |
| AC-41 | FR-45, FR-46, FR-48 | Some relevant archived relationships cannot be reliably determined or more than 25 eligible Tasks exist, and relevant access remains unchanged | Verified authorized Tasks are shown with a generic incompleteness warning when needed; continuation reaches all eligible Tasks without duplicates, omissions, or restricted-data leakage |
| AC-42 | FR-47 | An existing search or retrieval caller executes as before | Its previously approved behavior remains unchanged |
| AC-43 | FR-48, SEC-14 | A relevant access change affecting an in-progress contextual retrieval is detected, or a permission grant is not detected during that retrieval | A detected change stops the affected retrieval with a safe restart message; a missed grant may require a fresh retrieval to show newly accessible Tasks. Restricted Task details, Opportunity identities, and hidden counts are not exposed |

## 13. Traceability Matrix

| Requirement | Flow / config | MUnit test | Documentation |
| --- | --- | --- | --- |
| BO-01–BO-03 | To be generated after approval | To be generated after approval | README and runbook |
| FR-01–FR-41 | Existing artifacts require review and delta design approval | To be generated after approval | Architecture, event contract, and operations documents |
| FR-42–FR-48, DR-21–DR-22, SEC-14 | To be designed after context approval | AC-36–AC-43, after design approval | Record-page retrieval and operations documentation |
| DR-01–DR-20 | Existing artifacts require review and delta design approval | Mapping and fixture tests | Data model and mapping guide |
| ERR-01–ERR-11 | To be generated after approval | Failure/retry/replay suites | Recovery runbook |
| NFR-01–NFR-10 | To be generated after approval | Volume, paging, and timeout evidence | Performance and deployment guide |
| SEC-01–SEC-13 | To be generated after approval | Authorization and redaction suites | Security guide |
| DEP-01–DEP-06 | To be generated after approval | Build/deployment checks | README and local deployment guide |

## 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.0 | 2026-12-18 | Initial context approved after discovery; controls local release-1 Mule and SQL archive implementation | `salesforce-sql-archive/project-context.md` | @Dinesh-A20 |
| 1.1 | 2026-12-28 | Replace synchronous retrieval with Salesforce Platform Events and protected temporary results; include Salesforce source | Context, LLD/canvas, retrieval flows, Salesforce metadata/source, contracts, tests, and documentation | @Dinesh-A20 |
| 1.2 | 2026-12-28 | Variable-sized pages and fragmented records when safe delivery limits prevent a full response | Context, retrieval design, Salesforce source, contracts, and tests | @Dinesh-A20 |
| 1.3 | 2026-12-28 | Five-minute timeout and safe retry for unfinished retrieval attempts | Context, retrieval design, Salesforce source, event contract, and tests | @Dinesh-A20 |
| 1.4 | 2026-12-28 | Restart behavior when archive changes affect an in-progress paged search | Context, retrieval design, Salesforce source, contracts, and tests | @Dinesh-A20 |
| 1.5 | 2026-12-29 | Current-record Task viewer, authorized Opportunity Task inclusion, archived relationship semantics, and Task Subject | Context, LLD/canvas, Salesforce viewer/controller, retrieval/SQL contract and implementation, tests, documentation (impacts to be confirmed in design) | @Dinesh-A20 |
| 1.6 | 2026-12-29 | Restart contextual retrieval on a detected relevant access change; a missed permission grant may require a fresh retrieval | Context, LLD/canvas, contextual retrieval and Salesforce viewer/controller, authorization and paging tests, user guidance | @Dinesh-A20 |
