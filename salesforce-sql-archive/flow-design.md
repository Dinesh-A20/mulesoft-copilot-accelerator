# Salesforce SQL Archive - Low-Level Flow Design

## Contextual Task retrieval: design v1.4 in progress

| Item | Value |
| --- | --- |
| Design version | 1.4 |
| Status | Draft - incomplete; not ready for approval or implementation |
| Approved effective context | 1.6, approved by @Dinesh-A20 on 2026-12-29 |
| Scope | FR-42–FR-48, DR-21–DR-22, SEC-14 and AC-36–AC-43, with existing retrieval security and recovery requirements |
| Mode | Scoped maintenance of the local application |
| Source baseline | Repository HEAD `2f94568de25e`; project source, Salesforce source, existing design and canvas are untracked; the approved context has uncommitted changes |
| Prepared | 2026-12-29 |
| Approved by / on | Not approved |

This section is a draft, not an implementation approval. The existing approved designs below remain
historical approvals of their own scopes and context versions. Do not change technical artifacts
for this delta until the complete matching design and canvas are approved.

### Draft Studio-style connector canvas

![Studio-style connector and processor canvas for v1.4](flow-design-studio-canvas.svg)

[Open the full-size v1.4 canvas](flow-design-studio-canvas.svg)

The illustration is a proposed Studio-style view, not an actual screenshot, import proof or
runtime evidence. Blue nodes are connectors, green nodes are Mule core/EE processors, gold dashed
boxes are scopes, red nodes are errors and purple nodes are Salesforce application logic. Each
registered Mule flow has its own lane; other existing business flows are represented by their
Flow Reference targets. Text fallback: Salesforce submits an opaque event; the existing Mule
listener delegates to the executor, which claims and routes it; the new contextual flow reads a
bounded revision-consistent SQL candidate batch; the executor stores protected pieces; the user's
Salesforce controller authorizes and assembles the page, asks Mule to check the revision, and
discloses only authorized Task cards. Errors are fenced and propagated. Existing search, by-Id,
fragment and operator branches remain separate.

### Requested behavior and current baseline

- **Current:** the deployed viewer asks for an operation, object and Salesforce Id. Its by-Id
  retrieval selects a page of Tasks directly related to the selected parent. Salesforce then
  authorizes the parent and filters permitted Task fields.
- **Desired:** on an Account or Opportunity record page, clicking Retrieve archive uses the page
  identity, shows only eligible Task cards, and does not request the Id or object. The separate
  search screen and existing retrieval callers retain their approved behavior.
- An Account page includes directly related Tasks and Tasks of authorized Opportunities linked to
  the Account by the archived relationship. An Opportunity page includes its own directly related
  Tasks. The Task Subject is displayed when available and authorized.
- No archived parent, no eligible Tasks, incomplete relationship evidence, and errors require the
  distinct outcomes in FR-45. An incomplete warning and all user-visible continuation metadata
  must not disclose restricted Opportunity identities or counts.
- Under FR-48, a detected relevant access change stops the affected retrieval and requires a
  restart. An undetected grant can require a new retrieval before newly accessible Tasks appear;
  authorization requirements remain unchanged.

### Evidence and design work remaining

| Area | Inspected baseline and required design resolution |
| --- | --- |
| Request lifecycle | `archive-request-event-main` delegates to `archive-request-execute-process`, which claims the protected request, routes the operation, writes fenced result pieces and finalizes. Preserve ownership, expiry, failure and retry semantics; define a compatible scoped operation and complete connector-level sequence. |
| Authorization and paging | Current SQL paginates direct-parent Tasks before `ArchiveConsumerController` performs user-context checks. For Account aggregation this is insufficient: design bounded authorization of both the Account and each Opportunity **before** observable pagination, with reauthorization before disclosure and no hidden counts, restricted identities or continuation side channels. Establish how the Salesforce caller's actual permissions are evaluated without treating the Mule integration identity as that user. |
| Scale and deadlines | The approved scope allows up to 100,000 records per object, bounded memory, default pages of 25, a five-minute request deadline and the stated latency target. Establish a feasible bounded scan and its limits, continuation state, safe delivery behavior, Salesforce transaction/governor limits and a measurable validation plan. A partial or timed-out scan must not appear complete. |
| Archived relationship | Existing Opportunity rows retain `AccountId` in `payload_json`; the existing mapper sets typed parent columns only for Tasks. DR-10 prohibits JSON as the source for relationship joins. Design a reliable indexed typed relationship and safe treatment of existing and newly archived rows, including explicit null versus missing or unverifiable data; specify migration, revision updates, concurrency, rollback and separately authorized execution. |
| Subject | Existing Task typed `name` is mapped from `Name`, while Task `Subject` remains in the archived payload. Design a compatible projection for existing and newly archived Tasks, field-access filtering and the `Subject unavailable` fallback without changing existing callers' results. |
| Incomplete evidence | Determine how to identify unreliable historical links and display a generic warning without revealing whether a restricted Opportunity exists. Define fail-safe behavior for malformed or unverifiable archive data and avoid misleading empty or complete results. |
| Salesforce page lifecycle | Define the record-page and App-page distinction, changes of record while a request is in flight, polling and completion cleanup, safe errors and continuation. Preserve the separate search experience. |
| Delivery and review | Complete the component inventory, exact registered flows/processors, contracts, recovery and state design, pinned-version evidence, test matrix, rollback, and a matching Studio-style SVG. Verify its links, fidelity and readability in the target Markdown preview before requesting separate design approval. |

Salesforce's [Apex execution limits](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/apex-gov-limits.html)
document a 50,000-row SOQL limit per transaction, below the approved per-object volume. The
[Queueable Apex guidance](https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/apex_queueing_jobs.htm)
also documents queue limits and edition-dependent chain-depth restrictions. Consequently, loading
or authorizing every Opportunity in a single transaction, or assuming an unlimited async chain,
is not an established solution. Any asynchronous alternative must demonstrate the correct caller
context, bounded processing and recovery within the approved timing and disclosure rules.

### Candidate page construction

The v1.2 protocol below already describes protected candidate batches and caller-context
authorization, but the inspected implementation currently finalizes its SQL result directly as
`READY`. The following extends that protocol for this delta; it is not evidence that the protocol
is implemented or verified.

1. On a record page Salesforce supplies `recordId` and `objectApiName` to the component. Validate
   both in Apex and verify archive-reader permission. Establish live parent access in user mode or,
   for a deleted parent, the separate permission and authoritative deletion evidence before
   disclosing whether its SQL archive exists. An App page retains the separate existing search
   experience.
   Salesforce documents [record context](https://developer.salesforce.com/docs/platform/lwc/guide/use-record-context.html)
   and [object context](https://developer.salesforce.com/docs/platform/lwc/guide/use-object-context.html).
2. Introduce a distinct contextual-Task operation; do not broaden `GET_BY_ID`. The parent identity,
   owner, operation, page size and revision are bound to protected request/continuation state.
   Completion events and client-visible progress contain no candidate data or hidden counts.
3. Mule reads a bounded, deterministic SQL batch at the saved archive revision. For Opportunity
   pages the candidates are its direct Tasks. For Account pages they are the Account's direct
   Tasks and the direct Tasks of archived Opportunities whose verified typed Account relationship
   matches the Account. A Task identity appears at most once. Retain the Task's direct-parent
   identity and the archived evidence needed for authorization **inside protected state only**.
4. The running user's controller processes the staged batch in bounded transactions: authorize the
   page parent and each distinct Opportunity using a bulk, bound `USER_MODE` query and the
   existing deleted-parent rules. A live Opportunity's *current* `AccountId` is not used as the
   archived join. An old SQL soft-delete flag, or an inaccessible `USER_MODE` result, is not
   proof of current deletion: the separate deleted-parent permission also requires authoritative
   current soft-deletion evidence or a valid complete-inventory permanent-absence attestation
   under SEC-13. A failed authorization or evidence dependency is an error, not proof of no
   access or a deleted parent. Apply current Task field access, including Subject, before storing the
   authorized projection. Salesforce documents that
   [`USER_MODE` enforces sharing, CRUD, field access and restriction rules](https://developer.salesforce.com/docs/platform/secure-coding/guide/secure-coding-access-control-protect-from-crud-fls-vulnerabilities.html).
5. Continue staging and authorizing candidates under the same attempt and five-minute deadline
   until the page is filled, exhausted, or limited by a verified delivery budget. Determine
   `hasMore` from another **authorized** Task, not from SQL candidate counts. Save the last
   fully consumed candidate key only in owner-bound protected continuation state; leave the first
   deferred eligible Task unconsumed. A timeout, exhausted budget or failed dependency is an
   error, never a successful incomplete scan.
6. Recheck owner, parent, Opportunity and field access before releasing the authorized page.
   Recheck archive revision at continuation and disclosure; a conflicting archive change requires
   restart. A changed page context invalidates pending responses in the viewer. Keep retry and
   batch generations fenced, and do not reset the attempt deadline between batches.

The concrete candidate batch size, protected-state manifest, byte budget, SQL ordering (including
null timestamps), claim/reclaim behavior, cursor expiry, access-change detection and end-to-end
timing remain to be verified. In accordance with FR-48, detected changes that affect the result
must stop the retrieval; an undetected permission grant may require a fresh retrieval. A simple
recheck of only displayed Tasks cannot detect a newly visible previously consumed candidate.
No claim is made that the approved latency target can be met until representative bounded
validation exists.

#### Candidate state and disclosure boundaries

| State or datum | Internal role | Caller-visible behavior |
| --- | --- | --- |
| Candidate batch, hidden direct-parent identities and last scanned key | Protected server-side state, bound to owner, attempt, batch generation and archive revision. | Never returned to the browser or exposed in an event, logs, page counts or cursor payload. |
| `CANDIDATES_READY` / additional scans | Internal phases of the same request attempt; the current restricted `State__c` picklist does not contain `CANDIDATES_READY`. | Present a generic processing state, not the number of batches or filtered candidates. Ensure event/status APIs do not reveal internal phase transitions. |
| Page continuation | Opaque server-issued reference bound to user, parent, operation, page size, archive revision and expiry. It is not proof of authorization. | Expose only when at least one additional authorized Task is established. Recheck ownership and permissions before use; reject cross-user, expired, changed-parent and stale-revision references. |
| Authorized Task projection | Bounded set of permitted Task fields; retain hidden authorization evidence separately from the returned projection. | Return only after a fresh access check. Omit totals derived from raw SQL; an absent Subject does not remove the Task. |
| Relationship-quality evidence | A source-wide, permission-independent assessment is a candidate for determining whether the archive can establish all links. | No restricted ID, hidden count, per-Opportunity reason or access-filter outcome in a warning. A warning must not become an oracle; the exact privacy-preserving rule remains a design blocker. |

The existing permission-set source grants the Mule integration access to protected request/result
objects and does not grant those object permissions in `Archive_Reader_Access`. That does **not**
establish effective permissions in the target org: profiles, other permission sets, sharing and
administrative access can differ. The final design and deployment checks must establish that an
ordinary reader cannot directly access raw candidate records or pieces, even when the user owns
the request. Otherwise this protocol cannot safely stage candidates. This is a deployment/security
precondition, not a claim about the current org.

Read-only security metadata inspection of the non-production `archive-dev` org on 2026-12-29
found explicit read grants for each existing protected object in two profile-owned permission
sets and one other permission set. The named integration set has an explicit grant; the named
reader set does not. The one active principal directly assigned the named reader set also has
direct assignments to the integration set and to a permission set granting broad data access. This
does not identify the principal as an ordinary reader, prove effective access to specific records,
or account for permission-set groups, muting, sharing, and ownership. No access was changed. The
proposed candidate/ledger objects do not yet exist; their effective isolation and a representative
ordinary-reader boundary remain unverified and block implementation.

#### Candidate Mule module boundary

| Component | Proposed responsibility and sequence | Status |
| --- | --- | --- |
| `archive-request-event-main` | Existing Replay Channel Listener → `archive-request-execute-process` → existing outcome/error logging. | Preserve source, configuration and source semantics. |
| `archive-request-execute-process` | Existing event validation → protected claim → Choice. Add a contextual-Task route with a Flow Reference to the new business flow; stage bounded protected candidates with attempt and batch fencing instead of marking them user-ready before caller checks. Keep search, by-Id, fragment and operator routing compatible. | Proposed change. Detail the exact candidate-stage finalization, callback races, For Each contents and ordered failure handlers before approval. |
| `archive-contextual-tasks-process` | Validate bound parent, cursor, revision and batch limits → preserve request → read revision and parent in a consistent SQL snapshot → Choice for absent/present parent → select bounded, ordered Task candidates through indexed typed relationships → map protected candidate batch and next scan position. | Proposed new business flow for the distinct operation; not registered or implemented. Exact transaction, cursor persistence, duplicate handling, error types and timeout budgets remain open. |
| Caller-context Apex | Authorize page parent and each direct Opportunity parent, filter Task fields, assemble a page through bounded batches, recheck access/revision and return only the allowed projection. | Salesforce application logic, not a Mule processor or a trusted substitute for Mule's SQL snapshot. Protected state and completion handling need a complete state-transition design. |

The existing by-Id flow locks the archive revision row before reading the parent and Tasks,
whereas the upsert procedure updates the revision after changing a record. That opposite ordering
can create contention or deadlock; do not extend it to this operation without a documented,
bounded concurrency strategy. The earlier design discusses a possible SQL snapshot transaction,
but a read-only local database metadata query on 2026-12-29 reported compatibility level 170,
snapshot isolation `OFF`, and read-committed snapshot `OFF`. No database setting was changed.

The following optimistic read was considered and is **superseded** by the revision-first proposal
below. It does not require enabling snapshot isolation: read under
verified `READ COMMITTED`: read the committed revision without an update lock, fully materialize
the bounded parent/candidate result, then read the revision again. Reject the batch if the values
differ. All relevant archive mutations, including backfill, must increment that revision in the
same transaction as the mutation, and every batch and continuation must bind to the initial
revision. A further current-revision check is needed before disclosure. This avoids holding the
revision update lock during the read but is not yet a proven implementation: verify every writer,
pooled-connection isolation, materialization, lock/timeout behavior, revision monotonicity and
interleavings, including updates after the final check. No atomic cross-system snapshot or
guarantee of unchanged access is claimed.

The inspected `record_archive_absence_attestation` procedure updates an archive row and then the
global revision without an explicit transaction in its definition. A caller could supply a
transaction, but none is established by this source inspection.

The proposed resolution is a **separately executed SQL migration** that makes the attestation
change and revision increment one transaction and standardizes revision-first lock ordering for
the upsert, soft-delete, attestation and backfill writers. The contextual read takes a short
revision-first lock, reads the parent and bounded candidates in the same transaction, and releases
it before any Salesforce call. Relevant writes cannot commit during that read. Each subsequent
batch and final pre-disclosure check compares the stored revision; a mismatch fails with the
approved restart outcome. This removes the need to enable snapshot isolation, assuming all
relevant writers use the new protocol. Preserve procedure signatures, existing source-version
guards and transactional outcomes; verify nested/ambient transaction handling and deadlock
recovery with isolated SQL integration tests. Restrict direct mutations to governed procedures.
The Task deletion-verification procedure changes verification metadata but not the fields used
by this viewer; verify that invariant and its lock interactions as part of regression testing.
The revision-first approach replaces the optimistic read as the proposed design. It does not
assert an atomic Salesforce-and-SQL snapshot or prove deployment on the current database.

### Candidate archived-field handling

| Input | Proposed handling | Remaining evidence |
| --- | --- | --- |
| Opportunity `AccountId` | Backfill a validated, indexed typed Account relationship from the archived snapshot; preserve a separate status for linked, explicit null and unknown/unverifiable. Populate it on subsequent archive upserts. Retrieval joins only typed/indexed data, consistent with DR-10; it does not join directly through JSON. | Prove bounded, restartable backfill, revision changes, concurrent archive writes and rollback; separately authorize any SQL migration. |
| Missing, null, malformed or duplicate `AccountId` | A verified explicit JSON null means no Account; missing, malformed, duplicate or untrusted values are unknown, not null. Never guess a relationship from current Salesforce data. | Evaluate the fixed Account advisory proposed below against FR-45 and SEC-14; prove behavior under updates and incomplete backfill without an oracle for restricted Opportunities. |
| Task `Subject` | For this new operation only, project the archived value after validating its JSON representation; apply caller field access, then display `Subject unavailable` when missing, empty or inaccessible. Keep the existing `GET_BY_ID` mapping unchanged. | Prove duplicate-key and malformed-data handling, byte limits and behavior of old snapshots. Salesforce's [Task field reference](https://developer.salesforce.com/docs/platform/field-reference/references/field-reference/salesforce-field-reference-task.html) lists Subject with length 255. |

Microsoft documents that default-schema [`OPENJSON`](https://learn.microsoft.com/en-us/sql/t-sql/functions/openjson-transact-sql?view=sql-server-ver17)
returns property names and types, including type `0` for an explicit JSON null; a missing property
has no matching row. This supports a candidate migration check but does not validate any actual
row. The database compatibility level and duplicate-key handling must be verified before choosing
the migration implementation. Do not execute migration during design.

#### Candidate relationship migration and ordering

- Add a separate typed Opportunity-to-Account key and a relationship-quality state rather than
  repurposing the existing Task parent fields. A validated Account Id is `LINKED`; an explicit
  JSON null is `NO_ACCOUNT`; a missing, malformed, duplicate or unverified value is `UNKNOWN`.
  Design constraints must prevent a `LINKED` state without a valid Account Id and must keep
  non-Opportunity rows outside this relationship.
- A controlled, idempotent backfill reads each archived Opportunity snapshot and writes the typed
  relationship in bounded transactions. Each committed batch must coordinate with concurrent
  archive upserts and increment the same archive revision used by retrieval; a new upsert must
  not be overwritten by an older backfill observation. A partial or interrupted backfill remains
  visibly incomplete, never indistinguishable from a complete one. Confirm reconciliation and
  rollback before authorizing a migration.
- New archive upserts derive the relationship from the same source snapshot as `payload_json`
  and update both atomically. Missing or inaccessible relationship data remains `UNKNOWN`, not
  `NO_ACCOUNT`. Index selection and database grants need proof against the actual schema and
  volume; no schema or privilege change is authorized yet.
- Candidate Task ordering extends the existing modification-time/Id ordering to include an
  explicit null-time position and a case-sensitive Salesforce Id tie-breaker. The protected
  cursor must encode that complete key, including null state; using only a non-null timestamp
  would skip records. The query must deduplicate Task identities before limiting candidates.

For the migration design, the Opportunity relationship key uses the archive's existing
case-sensitive Salesforce-Id collation. Constrain `LINKED` to a non-null validated Account Id,
and `NO_ACCOUNT`/`UNKNOWN` to a null relationship key; prevent relationship state from being
assigned to non-Opportunity rows. Index the typed Account key and Opportunity Id for linked
rows, subject to SQL Server support and a verified query plan. Validation must distinguish an
explicit JSON null from a missing, duplicated, invalid or otherwise unverifiable `AccountId`.

The proposed backfill locks the global revision first in each bounded transaction, re-reads the
current archived snapshot under that transaction, updates only rows it actually classified, and
increments the global revision in the same commit when a relationship changes. A retry rereads
and reclassifies current state; it must not write a previously read stale snapshot over a later
upsert. A failed batch rolls back both classification and revision. Track completion separately
from the per-row quality states; interruption or incomplete inventory keeps the generic
incompleteness advisory and must not imply a complete migration.

The candidate writer migration preserves the existing procedure interfaces and source-version
conditions. Each writer first locks the existing global revision row, mutates archive data, and
advances the revision atomically when its existing semantics require it. A procedure started
without an ambient transaction owns its commit or rollback; one invoked within a caller's
transaction must not commit the caller's work. Its error path must account for both committable
and uncommittable transaction states and must not pretend that a savepoint can recover a doomed
transaction. The exact SQL Server `XACT_ABORT`, savepoint, connector transaction, deadlock and
retry behavior remains to be demonstrated in isolated integration tests before this is an
approved migration design.

### Draft implementation-level sequence

These are design decisions to be checked against the canvas and connector support before the
approval handoff; no implementation is authorized yet.

| Sequence | Component and operation | Input and resulting state / branch |
| --- | --- | --- |
| U1 | LWC `archiveViewer` | When Salesforce supplies an Account or Opportunity record context, hide object/Id/search controls; retain them on the App page. On click, capture the context generation and submit a contextual Task request. Reject late events, polls and results for a previous context. |
| U2 | `ArchiveConsumerController.submitRequest` | Check `Archive_Reader`, supported object and canonical record Id; check the parent in user mode. A non-visible parent may proceed to a protected evidence check only for a caller with deleted-archive permission; it is not treated as deleted on that basis alone. Create an owner-bound request and publish the opaque event after commit; disclose neither archive existence nor content before parent authorization. |
| M1 | `archive-request-event-main` | Salesforce Replay Channel Listener (`salesforce-config`) → Flow Reference `archive-request-execute-process` → existing allowlisted outcome Logger. Its existing `ANY` handler logs a safe error and propagates. |
| M2 | `archive-request-execute-process` | Transform event validation → Set Variable `requestEvent` → Salesforce Invoke Apex REST `CLAIM` → Set Variable `requestClaim` → Choice. Duplicate/terminal claims return existing idempotent outcome; invalid claim propagates. |
| M3 | Same flow, claimed branch | Choice retains existing `SEARCH`, `GET_BY_ID`, `FRAGMENT` and `OPERATOR` branches unchanged; new `CONTEXT_TASKS` branch sets the claimed request as payload and invokes `archive-contextual-tasks-process`. |
| B1 | `archive-contextual-tasks-process` | Transform validates phase, owner-bound parent, cursor, revision and bounded batch → Set Variable preserves request → Choice selects candidate read or final revision check. |
| B2 | Same flow, candidate branch | Try with one SQL transaction: DB Select locks revision row (`sql-archive-config`) → Choice rejects mismatch → DB Select parent → Choice absent/present. Present branch DB Select reads deduplicated ordered direct/archived-Opportunity Task candidates; absent branch produces an empty-parent marker. Transform constructs a bounded protected batch and cursor. End transaction before returning. |
| B3 | Same flow, final-check branch | DB Select reads the current revision; Choice returns a matching-revision acknowledgement or raises the restart error. This phase reads no Task content. |
| M4 | `archive-request-execute-process` | Transform into bounded protected pieces → Set Variable preserves pieces → For Each contains Salesforce Invoke Apex REST to store an idempotent fenced piece → Salesforce Invoke Apex REST finalizes the candidate batch or revision acknowledgement. Set Payload returns the safe outcome. Its `ANY` handler invokes fenced failure recording only for a current claim and propagates. |
| U3 | `ArchiveConsumerController.getStatus` | Owner-only caller-context status operation consumes one complete staged batch per transaction, checks the page parent and each distinct Opportunity using a bounded `USER_MODE` query, filters Task fields and appends permitted projections to protected state. If more work is needed, atomically fence and enqueue the next batch without returning candidate counts or internal phase. |
| U4 | Same controller | Continue until 25 eligible Tasks plus evidence of a further eligible Task, exhaustion, or verified delivery limit. Recheck previously observed Opportunity access in bounded chunks; restart on a detected change that could affect the page. Request B3 and recheck all page-parent and Opportunity/field access before returning the page. |
| U5 | LWC `archiveViewer` | Render Task cards only, with the authorized Subject or fallback, and permitted existing Task details. Show the distinct absent, empty, incomplete and error outcomes. Offer Next only when a further authorized Task exists. Preserve the App-page search and existing callers. |

Candidate batch and transport design ceilings: no more than 500 candidate Tasks and 96,000 raw
UTF-8 bytes per batch, split on byte boundaries into pieces of at most 6,000 bytes encoded as
Base64 (at most 8,000 characters, below the existing 10,000-character field). The SQL candidate
query returns only the Task-card fields, direct-parent authorization evidence and cursor keys,
not full archived payloads. Reduce the candidate count when the encoded manifest would exceed the
budget. The authorized response has its own verified byte budget; defer an eligible Task rather
than truncate it, and use the approved fragment path for an individually oversized field.
Validate actual heap, API/event quotas and latency before claiming the ceilings are safe.

The user-facing status remains `PROCESSING` during candidate and authorization scans. When the
five-minute attempt deadline is reached, fail that attempt and permit retry; it is not evidence
that Mule is unavailable. A retry may resume a durably committed, owner-bound scan checkpoint only
after rechecking the archive revision and all recorded permission decisions; otherwise it restarts
from the beginning. Stale batch generation, missing ledger, expired checkpoint, unknown write
outcome or permission/revision mismatch must not silently continue. Temporary state expires under
the approved 15-minute rules and is removed by protected cleanup; cleanup never mutates the SQL
archive. This may require multiple user-approved retries for a very large inaccessible candidate
set; it does not promise that every possible distribution completes in one five-minute attempt.

For Account pages, use a fixed, non-data-dependent advisory: “Some related archived Tasks may be
unavailable if historical links are incomplete.” The same advisory appears whether or not a
restricted Opportunity exists; it does not assert that a particular record is missing. This
conservative design avoids making a conditional warning an oracle for inaccessible data while
satisfying the requirement to warn when links are unreliable. An Opportunity page uses its
verified direct Task relationship; uncertain direct links require the same generic advisory.

### Protected protocol and caller authorization

The new operation is `CONTEXT_TASKS`; internal phases are not separate user operations. It accepts
the current Account/Opportunity type, canonical Id, requested page size and an optional opaque
continuation reference. Salesforce validates owner, type and access on submission and on every
subsequent read. The continuation binds the owner, operation, parent, page size, archive revision,
ordering key, permission-ledger generation and expiry. It is an identifier, not authorization.
Do not expose a SQL key, raw scan cursor, parent evidence, hidden count or permission-ledger entry.

#### Proposed contextual-phase fencing

The following protocol is specific to `CONTEXT_TASKS`; existing operation states and
`FINALIZE` behavior remain unchanged. Exact Salesforce field names and limits remain design
work, not implemented metadata.

| Phase | Durable transition and authorization boundary |
| --- | --- |
| Submit | An authenticated caller with `Archive_Reader` creates one owner-bound request with an immutable five-minute attempt deadline, attempt generation, batch generation and opaque reference. A pending candidate-read phase records the event UUID and an opaque per-dispatch token before publishing after commit. |
| Claim | Mule supplies the request reference and opaque per-dispatch token. Under a request-row lock, the gateway matches the current queued token, attempt, batch and unexpired deadline, and advances a monotonically increasing claim fence. Duplicate, stale or terminal events do not begin another worker. A new phase or retry uses a new token and fence. |
| Stage | Each candidate piece is keyed by request, attempt, batch, fence and sequence; repeating the identical piece is idempotent and conflicting data is rejected. Finalization checks the full ordered manifest, count, byte length, terminal marker and current fence before atomically recording an internal candidates-ready phase. It does not publish a user-ready result. |
| Consume | An owner-only status call locks the request, checks phase, deadline and complete manifest, and performs user-context parent/Opportunity and Task-field checks. In one Salesforce transaction it appends the allowed projection, records decisions, advances only the last consumed key and either queues the next candidate event or starts bounded ledger verification. A repeated status call for an already consumed batch cannot append again. |
| Verify / release | Ledger checks occur in bounded owner-context transactions. A detected relevant change stops the request with a safe restart outcome. After a fenced SQL revision check, reauthorize the page parent, disclosed Opportunity parents and fields before returning protected projections. The result reference is not authorization. |
| Fail / retry | A timeout or permanent failure records a safe failure and fences late callbacks and pieces. A retry is a new attempt with a new deadline and generation; reuse of a checkpoint is allowed only after the owner, revision, full ledger and manifest have been revalidated. Ambiguous writes are reconciled by their exact keys before retry. |

Candidate and ledger storage cannot be exposed through an `@AuraEnabled` raw-data method. The
proposed internal privileged storage boundary must first validate the request owner, operation,
generation and expiry, and return no raw candidates to the caller. User-mode record checks must
run in the actual caller's context rather than under the integration identity. Effective org
permissions and the boundary's sharing behavior need separate verification; a `with sharing`
controller or a permission-set source file alone is not proof of isolation.

The existing event has only a request reference, and its Mule validation currently permits a
missing delivered `EventUuid`. The existing gateway also does not compare the event UUID on
claim. Therefore the proposed contextual event adds an opaque per-dispatch token as an event
field, validates it in Mule and compares it against the current protected request under lock.
The token is a correlation/fencing value, not authorization or a bearer credential; it carries no
batch number or hidden count. Publish callbacks independently compare their event UUID with the
current stored UUID before changing status, so an old callback cannot fail a later dispatch.
Preserve existing-operation event behavior. Salesforce documents
[EventUuid availability for CometD API 52.0 and later](https://developer.salesforce.com/docs/platform/platform-events/guide/platform-events-event-uuid.html);
that alone does not establish how the pinned Mule listener exposes it. Verify the added event
field and callback ordering with isolated tests before relying on this protocol.

| Internal phase | Owner and action | Observable state / recovery |
| --- | --- | --- |
| Published / claimed | `ArchiveConsumerController` publishes the after-commit event; `ArchiveMuleGateway` atomically claims the matching attempt and batch and advances its fence. | `PROCESSING`; a duplicate or stale event cannot claim or replace the current generation. |
| Candidate read / staged | Mule reads one revision-bound SQL batch and writes a uniquely keyed manifest and Base64 pieces through the gateway. The gateway checks attempt, batch and fence and verifies the entire manifest before advancing. | `PROCESSING`; a missing, repeated-conflicting, out-of-order or expired piece is an error. Reconcile ambiguous writes by the same key before retrying. |
| Caller authorization | The owning user's status call processes the protected batch. A bulk user-mode query checks the distinct live Opportunity Ids; separately apply deleted-parent permission and authoritative current deletion or valid permanent-absence evidence. Archived deletion markers alone are insufficient. Save allowed projections and record each encountered Opportunity's authorization decision in protected bounded pieces. | `PROCESSING`; deny restricted parents without exposing their identities or counts. Distinguish an actual access denial from a query, evidence or storage failure. |
| Continue / verify | If the page needs more eligible Tasks, atomically persist the last fully consumed key and enqueue the next batch. Before finalizing a page or continuing one, re-evaluate the stored Opportunity decisions in bounded user-context chunks; a detected access change invalidates the page and requires restart. | `PROCESSING`; preserve the original attempt deadline. A newly eligible deferred candidate is not consumed. A user who abandons the screen does not cause an independent attempt to be restarted. |
| Revision check | After page assembly, enqueue a fenced revision-check phase for the same attempt; Mule reads the current SQL revision. Salesforce then rechecks access to the page parent and each disclosed Task's Opportunity immediately before returning. | On mismatch, return a safe restart error; never return stale candidates as a complete page. The systems do not provide a single cross-system atomic snapshot, so no guarantee about an access change after the final check is claimed. |
| Ready / expired | Store only permitted card projections and an opaque next reference. A ready/failed request remains available no longer than 15 minutes under DR-18/DR-19. | `READY`, a stable safe error, or expiry. Protected candidate/ledger pieces remain inaccessible directly and are asynchronously cleaned without deleting SQL archive data. |

If a scan or authorization recheck reaches the five-minute deadline, the current attempt fails.
The checkpoint is only a possible retry optimization, not permission to extend that attempt:
retry rechecks the owner, current access, ledger and revision, starts a new fenced attempt, and
continues only when the saved state is complete and consistent. Otherwise it restarts or fails
explicitly. A full history of permissions cannot be obtained atomically across Salesforce and
SQL; rechecking each encountered Opportunity detects changes at its check point, not changes that
occur afterward. Authorization is checked again for every disclosed Task. The continuation
contract cannot guarantee detection of every grant between bounded rechecks. Under FR-48, a
detected relevant change causes restart, and a fresh retrieval may be needed after an undetected
grant. Restricted data remains subject to current authorization checks before disclosure.

Candidate and permission-ledger pieces are service-only, scoped by request, attempt, batch,
piece kind and sequence. A ledger entry contains an archived Opportunity Id, the decision and the
minimum archived deleted-parent evidence required to repeat the check; it is never sent to the
browser. The per-request ledger is bounded by the approved 100,000-Opportunity archive scope and
the org's verified storage and field limits. A capacity check fails the request explicitly if the
ledger cannot be stored; it must not discard entries or publish a short page as complete.
Retention and permissions are enforced on every read even if cleanup is delayed. Effective access
to the underlying Salesforce objects must be checked before deployment.

### Mapping and user-visible outcomes

| Source / state | Contextual result | Rule |
| --- | --- | --- |
| Page record context | Request type and Id | Salesforce-injected `recordId` and `objectApiName`; only Account and Opportunity accepted. |
| Archived Task identity and current card fields | Task card | Stable Task Id, object type, timestamps, soft-delete flag and archive revision only when permitted by the established field policy; no parent card or restricted-parent identifier. |
| Archived `Subject` | Task card name | Present, valid and field-readable Subject; otherwise `Subject unavailable` for empty, absent or inaccessible Subject. Malformed/unverifiable data is a safe error rather than silent corruption. |
| Parent absent from SQL | `No archived record found` | Only after caller access to the Salesforce page parent has been established. If parent access cannot be established, return a safe access/state-verification error instead. |
| Parent present, no eligible Tasks after scan | `No archived Tasks found` | Display after authorized candidate exhaustion, not after an empty or restricted batch. Display the generic Account advisory independently. |
| Retrieval failure or current access failure | Stable safe error | No SQL, credentials, internal endpoint, raw payload, restricted identity or hidden count. |
| Archived relationship not proven | Generic advisory | Uncertain Account links are not inferred from Salesforce's current relationship; verified, authorized Tasks remain displayable. |
| Next page | Opaque continuation | Present only after finding another eligible Task; bound to current user, parent, revision, page size and expiry. |

### Proposed impacted files and validation

| File / component | Change and rationale |
| --- | --- |
| `src/main/mule/main/main-flow.xml` | Existing event source and error handler remain the single entry; exercise the real reference path. |
| `src/main/mule/implementation/archive-request-execute-flow.xml` | Add only the contextual route, fenced candidate-piece staging and revision-check dispatch; retain other operation branches. |
| `src/main/mule/implementation/archive-contextual-tasks-flow.xml` | New single business flow for the distinct contextual Task retrieval operation, including bounded SQL snapshot and revision-check branches. |
| `src/main/resources/dwl/` | Add request validation and candidate mapping needed by the new flow; preserve existing by-Id response mapping. |
| `src/main/resources/sql/` | Add versioned migration for typed archived Opportunity relationship, index, bounded backfill and revision-first atomic writer updates; preserve existing procedure signatures and prior migration history. Execution requires separate authorization. |
| `mule-artifact.json` | Register the new flow in the existing explicit config list. |
| `salesforce/force-app/main/default/classes/ArchiveConsumerController.cls`, `ArchiveMuleGateway.cls`, `ArchivePublishCallback.cls` | Owner-context authorization and paging, protected batch fencing/manifests, and publication-generation handling. Preserve existing non-contextual callers. |
| `salesforce/force-app/main/default/objects/` and permission sets | Add the opaque contextual dispatch-token event field, necessary contextual operation/phase values and protected ledger/piece metadata; existing records and reader/integration permission boundaries must remain compatible. |
| `salesforce/force-app/main/default/lwc/archiveViewer/` | Add record-context behavior and Task-only rendering; retain the App-page search experience and protect against stale page responses. |
| Existing MUnit, Salesforce Apex and viewer tests; project README/runbook | Requirement-derived isolated tests and directly affected usage, migration and rollback guidance. |

Connector evidence: the project pins Mule 4.9.4, Salesforce Connector 12.1.1, Database Connector
1.16.8, Microsoft JDBC 12.6.1.jre11 and MUnit 3.7.5. Salesforce JWT uses the existing
`salesforce-config` and external `salesforce.secure.jwt.*` properties; SQL uses
`sql-archive-config` and external `sql.secure.archive.*` properties. The existing listener's
[replay-channel behavior](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-processing-events)
and the connector's [Invoke Apex REST operation](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-reference)
must be checked with the pinned artifacts. The Database Connector documents
[query timeout and bounded fetch](https://docs.mulesoft.com/db-connector/1.16/database-connector-select);
the candidate Select uses the existing three-second SQL query-timeout property, a finite fetch,
and an SQL-side row limit. The current Salesforce read timeout is 30 seconds; three native
reconnect attempts at two-second frequency are configured for both connectors. Reconnection is
not proof that an operation was replayed. Keep one retry owner per failure class; apply the
approved 2/4/8-second retry budget only to identified, replay-safe transient operations, reconcile
unknown writes first, and never retry validation or authorization errors. All work remains bounded
by the five-minute request deadline. Validate actual connector error classifications and timing;
do not claim the p95 three-second target or live recovery without separately authorized evidence.

| Requirement / acceptance | Isolated validation plan |
| --- | --- |
| FR-42, AC-36 | Record-context injection, click-only submission, Task-only rendering, unsupported page, record switch while prior request is in flight. |
| FR-43, DR-22, SEC-14, AC-37–AC-38 | Direct Task, accessible/restricted archived Opportunity, moved current Salesforce relationship, unrelated Task, deleted-parent permission, deduplication and unknown/null/duplicate relationship evidence. |
| FR-44, DR-21, AC-39 | Authorized Subject, empty/missing Subject, denied field access, malformed data and other permitted Task fields. |
| FR-45, AC-40 | Parent not archived, no eligible Tasks, unavailable SQL/Salesforce, access failure and a generic non-oracular warning. |
| FR-46, FR-38–FR-41, AC-41 | More than 25 eligible Tasks interspersed with restricted ones; null/tied sort keys, byte-limit deferral, oversized field, empty candidate batches, archive revision changes, timeout/retry and no hidden counts or duplicate/omitted authorized Tasks when relevant access remains unchanged. |
| FR-48, SEC-14, AC-43 | A detected relevant grant or revocation stops the affected retrieval and returns a safe restart message; an undetected grant can require a fresh retrieval. Authorization is rechecked before disclosure and restricted identities, Task details and counts are not exposed. |
| FR-47, AC-42 | Existing search, `GET_BY_ID`, fragment and operator contracts, event source, protected-result authorization, archive synchronization and replay regressions. |
| ERR-01–ERR-06, FR-31 | Fenced duplicates, stale callbacks, missing/duplicate pieces, safe retry ownership, ambiguous writes, migration concurrency, rollback and Task-delete safety with external systems mocked. |

The existing `ArchiveConsumerController.authorizeParentAndFields` accepts an archived soft-delete
flag as deletion evidence. That flag alone does not establish current deletion under the design's
SEC-13 evidence rule. The new contextual path must not reuse that fallback as proof of
authorization; it must fail closed when current evidence is unavailable. Changing existing
`SEARCH`, `GET_BY_ID`, or `FRAGMENT` behavior is outside FR-47 and is not authorized by this
design. Whether authoritative evidence can be obtained within the approved bounded workflow
remains an implementation-blocking design question.

The existing replay flow uses Salesforce Connector `Query All`. Salesforce documents that
[QueryAll can return soft-deleted records but cannot return them after permanent removal](https://developer.salesforce.com/docs/atlas.en-us.api_rest.meta/dome_limits/resources_queryall.htm).
It is a candidate source check, not proof that the integration identity has complete visibility,
that a missing result means deletion, or that a historical absence attestation is still valid.
If a later design uses an Apex callout for evidence, Salesforce documents that
[callouts cannot normally follow uncommitted DML in the same transaction](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/apex-callouts-wsdl2apex-testing-dml.html);
that design must sequence or separate transactions without weakening ownership and fencing.

#### Candidate current parent-state verification

The following is a design alternative, not a selected or diagrammed processor sequence. It must
be reconciled with the canvas and verified before approval:

1. For a bounded SQL candidate batch, collect the page-parent and direct Opportunity-parent
   identities in protected state. Mule releases the SQL transaction before source checks. Validate
   object type and Salesforce Id syntax before constructing any source query; never interpolate
   unchecked archived content.
2. In bounded chunks, the integration identity uses Salesforce `Query All` to obtain only the
   parent identity and `IsDeleted`, including active and soft-deleted rows. Carry the protected
   check outcome with its batch generation and observation time; do not expose source records,
   filtered IDs, counts or per-parent outcomes in browser data, events or logs.
3. Independently query active visibility in the requesting user's context. A currently visible
   parent follows the normal reader and field checks. A source-confirmed active parent that the
   caller cannot access is ineligible even if the caller has deleted-archive permission. A
   source-confirmed soft-deleted parent requires that separate permission and approved field
   checks. An absent, inconclusive or failed source check is not proof of deletion.
4. A permanently absent parent can be eligible only with the separately approved
   complete-privileged-inventory attestation, a current absence check, and a proven rule for
   attestation scope, freshness and invalidation. An old archive marker or an incomplete inventory
   cannot supply that rule. Until the rule and required privileged visibility are established,
   return a safe verification failure instead of claiming no Task exists or disclosing data.
5. Before returning a page, recheck current caller access and the source evidence needed for its
   disclosed parents; reject a detected restore, access change or evidence failure. Salesforce and
   SQL do not offer a shared atomic snapshot, so these checks establish observations at their
   respective times rather than a guarantee against changes afterward.

The repository proves that the pinned connector is configured to invoke `Query All` elsewhere,
not that the target integration identity can see every relevant Account and Opportunity, that
the proposed bounded query completes under its limits, or that the attestation meets the
freshness rule. Those remain explicit preconditions and isolated/live evidence gates.

Run focused Mule/MUnit orchestration tests without mocking internal Flow References, Apex tests
using distinct users and permission sets, and existing viewer tests. Real sharing, SQL migration,
capacity, native reconnection, throughput, full data reconciliation and browser behavior require
separately authorized non-production evidence. Rollback restores the previously deployed Mule and
Salesforce versions and stops the contextual entry point first; revert additive schema/procedure
changes only through an independently reviewed migration after preserving archive rows and
reconciling in-flight requests. Existing search, archive rows and Task-delete safety must survive
rollback. No live migration, deployment or testing is authorized by design approval.

### Required regression cases

- Direct Account Task plus accessible and restricted Opportunity Tasks: show only eligible Tasks,
  once each, and disclose no restricted identity or hidden count.
- More than 25 eligible Tasks interspersed with restricted candidates, including empty candidate
  batches and a delivery-limited page: continuation yields all eligible Tasks without duplicates.
- Opportunity page, missing parent, empty Tasks, invalid identity, denied access, Subject fallback,
  unavailable source and incomplete historical links produce their distinct approved outcomes.
- Archive revision or relevant permissions change during assembly or between pages; stale results
  and inaccessible fields are never disclosed, and unsafe continuation is restarted or fails.
- Duplicate events, stale fences, out-of-order pieces, record-page navigation and timeout do not
  append stale data or turn incomplete work into success. Existing search and `GET_BY_ID` callers
  retain their previous contract.

Deployment, SQL migration, live testing and enabling Task deletion require separate authorization;
context approval alone does not grant them. No new runtime or deployment evidence is claimed here.

### Implementation-blocking design evidence

| Area | Remaining work before design approval |
| --- | --- |
| Deleted-parent access | Define and verify an authoritative current-deletion or valid permanent-absence evidence path, including restore races. The existing archived flag alone is insufficient. Preserve existing caller contracts under FR-47. |
| Protected state and fencing | Specify concrete object fields, service-only access, manifest validation, phase/generation transitions, callback races, expiry and recovery. Confirm ordinary readers cannot directly read raw candidates despite other effective org permissions. |
| SQL migration and consistency | Complete the indexed relationship schema, resumable backfill, revision-first transaction and ambient-transaction behavior for every relevant writer; define rollback and prove lock/revision interleavings. Migration execution remains separately authorized. |
| Delivery budgets and recovery | Establish safe serialized-byte, heap, governor, storage and connector limits; map actual error types to bounded, replay-safe recovery and reconcile the p95 target without treating a timeout as success. |
| Canvas | Verify the proposed sequence, branch wiring and scope membership against the completed inventory. The embedded SVG rendered in VS Code Markdown preview, but labels were too small in the available pane. Its full-size link opened the SVG, and a sampled region was readable at 100% zoom. This does not verify the entire canvas or establish overall design fidelity; both remain blocking. |

## Historical design v1.2 and amendment v1.3

## Amendment v1.3: local SQL certificate check opt-out

| Item | Value |
| --- | --- |
| Design version | 1.3 |
| Status | Approved |
| Approved effective context | 1.4 (unchanged) |
| Requirement IDs | SEC-06 |
| Drafted | 2026-12-29 |
| Approved by / on | @Dinesh-A20 / 2026-12-29 |

- **Change:** `sql-archive-config` reads `trustServerCertificate` from the property
  `sql.trustServerCertificate`, default `false`. `encrypt=true` is unchanged.
- **Scope:** only a local, non-production run may set it to `true`, using a VM argument.
  CloudHub and any shared or production environment keep the default.
- **Risk:** with `true`, traffic is encrypted but the SQL Server's identity is not verified,
  so an impersonating server could receive the SQL credentials and archive data. Use only with
  `localhost` and synthetic data.
- **Impact:** `sql-archive-config.xml`, `application.yaml`, README and RUNBOOK. No flow,
  mapping or canvas change.
- **Validation:** mocked MUnit suite, then a local SQL connection test.
- **Rollback:** remove the VM argument.

## Approved control and maintenance scope

| Field | Value |
| --- | --- |
| Design version | 1.2 |
| Status | Approved |
| Approved effective context | 1.4, approved 2026-12-28 by @Dinesh-A20 |
| Scope | Event-based retrieval and Salesforce source; existing archive safety and regression scope remain to be reconciled |
| Requirement / acceptance scope | BO-01–BO-03; FR-01–FR-41; DR-01–DR-20; ERR-01–ERR-11; NFR-01–NFR-10; SEC-01–SEC-13; DEP-01–DEP-06; CON-01–CON-07; AC-01–AC-35 |
| Mode | Scoped maintenance of the existing local application |
| Source baseline | Repository HEAD `2f94568de25e`; the project POM, Mule source, existing design, and canvas are untracked; the approved context has uncommitted changes |
| Prepared / updated on | 2026-12-28 |
| Approved by / on | @Dinesh-A20 / 2026-12-28 |

Approval decision: approve Project Context v1.4 and this exact LLD v1.2 scope. This approval permits
implementation and isolated mocked validation. It does not authorize live tests, SQL or Salesforce
infrastructure changes, deployment, commit, push, pull-request publication, or merge.

This approved design authorizes implementation and isolated mocked validation. It does not authorize
live tests, infrastructure changes, deployment, commit, push, or publication. The prior approved v1.1 design is preserved below
as historical evidence and is linked to context 1.0, not the v1.2 scope. Its HTTP retrieval contract,
canvas, and implementation assumptions must not be treated as the proposed v1.2 design.

## Proposed event-retrieval boundary

- Salesforce LWC and Apex accept the user's request, enforce archive-reader permissions, and
  initiate a Platform Event request. Account and Opportunity record pages and a separate search
  screen are in scope. Search returns parents first; opening a parent retrieves paged Tasks.
- For local manual runs and selected-item replay, the user chose a restricted Salesforce
  administrator page on 2026-12-28. This is a choice of operator interface for FR-05 and ERR-05,
  not approval of this design or permission to run a live operation.
- Mule subscribes outbound using Salesforce Connector's Replay Channel Listener, reads the SQL
  archive, and returns a protected temporary result through Salesforce. A completion event contains
  only an opaque request reference and status, never archive content.
- A page that exceeds a safe delivery limit uses fewer records and later pages. An individual
  oversized record is retrieved in pieces, without silently omitting supported fields.
- If an archive change could affect an in-progress paged search, reject its continuation and ask
  the user to restart rather than silently skipping or duplicating records.
- Salesforce-side processing must recheck the user's current permissions, parent access, and
  permitted fields before returning a result. The separate deleted-archive permission and the
  approved parent-based Task access rule apply.
- A request still running after 15 seconds is not automatically considered failed or duplicated.
  An unfinished attempt times out after five minutes and may then be safely retried; timeout does
  not prove Mule is down. Result copies and completed/failed request records have the context's
  15-minute retention rules.
- The SQL archive remains authoritative for archived records; cleanup of Salesforce temporary data
  must not delete archive rows. The daily scheduler and Task deletion stay disabled during local tests.

The registered flow names, connector/processor sequences, contracts, access checks, error paths,
retry ownership, state transitions and recovery boundaries in this v1.2 section are the proposed
implementation baseline. Build-time connector DSL checks and controlled runtime evidence remain
validation steps after approval; they do not reinterpret the approved business or security behavior.

### v1.2 Studio-style connector canvas

The following is a Studio-style illustration of the proposed v1.2 components, not an Anypoint
Studio screenshot, import proof, runtime evidence, or approval.

![Studio-style connector and processor canvas for v1.2](docs/flow-design-studio-canvas-v1.2.svg)

[Open the full-size v1.2 canvas](docs/flow-design-studio-canvas-v1.2.svg)

Legend: blue indicates a connector/source, green indicates a core or Enterprise Edition processor,
gold dashed containers identify scopes, and red indicates failure or reconciliation. Arrows are
ordered execution or a registered `Flow Reference`; branches inside scopes are alternatives. The
SVG is self-contained, contains no scripts, credentials, or external resources, and keeps referenced
flows in separate lanes rather than expanding them inside callers.

Text fallback: Salesforce publishes an opaque request event; Mule's Replay Channel Listener claims
the protected request, selects the retrieval or authorized operator operation, reads bounded SQL
candidates, writes fenced protected pieces through restricted Apex, and finalizes a content-free
signal. User-facing Apex rechecks ownership, parent access, deleted-parent evidence, object access
and field access before disclosure. The archive lane obtains source coverage, processes bounded
active and deleted identities, applies version-safe SQL upserts, verifies committed records and
Task relationships, performs guarded Task deletion, reconciles exact coverage, and advances only a
safe checkpoint. Selected-item replay uses the same record and deletion rules under a fenced claim.

## Working design: event retrieval

The following is a proposed design, not an approved implementation. It narrows the v1.2 delta;
the archive synchronization and replay lanes below still require component-level reconciliation
against the actual source before the updated canvas can represent the complete application.

### Trust boundaries and ownership

| Boundary | Proposed responsibility | Constraints and evidence still required |
| --- | --- | --- |
| Salesforce LWC | Collect criteria, show request state, subscribe to completion notifications, and request authorized result pieces through Apex. | The browser never receives an integration credential or an unfiltered result. Notification loss must not lose the saved result. |
| Salesforce user-facing Apex | Check `archive-reader`, request ownership, current parent visibility, deleted-parent permission, object access, and each field's read permission. Create or retry only the caller's request. | A request reference is an identifier, not authorization. Recheck at every result or fragment read; access changes must take effect before disclosure. |
| Salesforce operator page and Apex | Permit an authorized operator to request a manual archive run, inspect safe failure summaries, or replay a selected failed item. | Require the dedicated `Archive_Operator_Access` permission set at submission and bind the actor, command reference and short command expiry into protected state. Dispatch rechecks the active user and the exact direct permission-set assignment; profile or group grants do not satisfy this release-1 operator policy. |
| Salesforce internal Apex REST | Provide a narrow, integration-identity-only interface for atomic request claim, protected result writes, status changes, and notification scheduling. | Confirm API/class permissions, OAuth scopes, lock behavior, bounded requests, and connector support with this org before deployment. Ordinary archive readers must not be able to call this interface or directly read the protected storage. |
| Mule retrieval process | Consume one request event, obtain the saved request and processing claim, read SQL, and submit bounded protected result pieces. | No public Mule listener is required. SQL archive data is read-only for retrieval; Mule's integration identity is not evidence of the requesting user's access. |
| SQL Server | Own the current archive, source synchronization state, and archived record/Task relationships. | SQL query parameters must be validated and bound. Retrieval must not update or delete archived records. Creation-date search needs schema/migration work. |

### Candidate access and permission matrix

This matrix describes the minimum intended access by role, not an instruction to grant permissions
now. Salesforce metadata names, precise OAuth scopes, object/field permissions and SQL grants remain
unverified until the final design and the actual non-production org/database are assessed.

| Principal | Access intended for the proposed workflow | Boundaries / remaining verification |
| --- | --- | --- |
| Salesforce archive reader | Approved `archive-reader` permission; access to the user-facing LWC/Apex entry point and to the relevant Salesforce parent records, objects and permitted fields. | Recheck sharing, restriction rules, object/field access and request ownership when displaying results; do not grant direct access to other users' protected state. If completion uses a Platform Event, verify its least-privilege subscription access. |
| Deleted-archive reader | Archive-reader access plus the separate deleted-archive permission. | This extra permission is intentionally broad across deleted parent archives under SEC-13. It is effective for a permanently purged parent only when a privileged, complete Salesforce inventory has produced a current absence attestation for that identity. A single missing query result is never sufficient. |
| Archive operator | The dedicated `Archive_Operator_Access` permission set and access to the restricted administrator page for manual runs, safe status and selected-item replay. | Ordinary reader access or a supplied token is not operator authorization. Submitter and dispatch-time checks are mandatory; only a current direct assignment to an active user can authorize execution. |
| Mule Salesforce integration identity | Authorized access to the connected app and Salesforce API using JWT; read the approved Account, Opportunity and Task fields; receive the proposed request event and access only the required internal Apex interface. | Confirm event, class, OAuth, record and field access against the actual non-production org. Task delete permission is relevant only when the separately authorized delete capability is enabled; deletion remains disabled during local tests. No broad administrator permission is presumed. |
| User-facing Salesforce application | Publish the request notification and deliver protected results through the approved user-context checks; notify the caller if the selected completion mechanism requires it. | Exact event publish/subscribe permissions, Apex execution identity, protected-state sharing and cleanup privileges are not finalized. Archive readers must not be able to read or alter raw protected state directly. |
| Mule SQL identity | Connect to the intended database with certificate-validated TLS and the least read/write or procedure-execution privileges required by its approved archive, state and retrieval operations. | Derive exact grants from the finalized schema and ownership model. Retrieval is read-only with respect to archived data; runtime access is not assumed to require database-owner or schema-change privileges. |
| SQL / Salesforce administrators | Provision approved metadata, identities, permissions, certificates and database changes only when separately authorized. | Deployment, SQL migration and privilege changes are not authorized by this design; no credentials or private keys should be supplied in chat. |

The user confirmed that an encrypted properties file is not currently available and wants to use
the non-production Salesforce org and configured Microsoft SQL Server connection. This does not
select or verify a secret-injection mechanism. Values must remain outside source control and must
be supplied through an approved facility before authenticated checks.

On 2026-12-28, the user identified the existing `sf-xl-integration` and `sample_db` applications as
connection references. A sanitized local inspection found that the former uses the Salesforce JWT
connector and regular YAML properties, while the latter uses the Database Connector's Microsoft
SQL Server connection type. Both reference configurations contain literal sensitive values; do
not copy those literals, the keystore or private material into this project. The current archive
generic JDBC connection already targets the same configured SQL destination and requires
certificate and hostname verification. The user prefers the dedicated Microsoft SQL Server
connection type, so evaluate that type in this design while preserving the existing `sql-archive-config`
reference, external credential properties and validated TLS. The reference application's TLS
behavior is not established by the absence of explicit TLS attributes.

The [Database Connector 1.16 reference](https://docs.mulesoft.com/db-connector/1.16/database-documentation)
documents the Microsoft SQL Server connection type and custom connection properties. A candidate
uses the SQL Server driver's encryption and certificate-validation properties with this type, but
the precise pinned-plugin DSL, driver behavior, trust material, connection/retry behavior and
transaction semantics must be checked before approval. Do not copy a connector example that
disables encryption or certificate validation.

| SQL Server connection item | Candidate archive-project setting | Evidence / validation |
| --- | --- | --- |
| Connection type and config reference | Microsoft SQL Server connection; retain `sql-archive-config` so existing flow references remain valid. | Database Connector 1.16 documents the type. The reference project uses Connector 1.16.8, matching this project. |
| Host, port and database | Retain the archive project's existing externalized properties. | A value-redacted comparison confirmed that all three match the reference project. A TCP check succeeded, but this does not establish a working database login. |
| Instance name | Leave unset unless independently verified to be required for the configured target. | The reference connection does not specify it; do not infer it from another SQL instance. |
| User and password | Retain externally supplied archive credential properties; never copy literal credentials into this project. | The reference stores literal values. The user must rotate exposed passwords and provide replacements privately. |
| Driver | Retain Microsoft JDBC 12.6.1.jre11 unless compatibility evidence supports an approved change. | The reference uses 7.0.0.jre8. A successful connection with one driver is not proof of the other's TLS or runtime behavior. |
| TLS | Require encryption and certificate/hostname validation, with trusted material configured for the actual SQL host. | The 1.16 reference documents custom connection properties; confirm exact pinned-plugin syntax and driver behavior. An authorized certificate-verified SQL login failed before the read-only query; no SQL authentication success is established. |
| Reconnection | Preserve the named configuration and evaluate finite, safe reconnection against ERR-01 before choosing settings. | A connector-type change must not silently multiply retries or alter transaction semantics. |

The internal Apex REST boundary is proposed to provide Salesforce-side atomic state transitions,
not an inbound Mule API. Salesforce Connector 12.1 documents **Invoke Apex Rest Method** and JWT
connections in its [configuration guide](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-config-topics)
and [reference](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-reference).
The locally cached 12.1.1 connector contains an Apex REST operation class. Its exact DSL, deployed
Apex metadata discovery, access controls, and runtime behavior remain to be verified.

### Proposed request lifecycle and duplicate handling

This lifecycle and its five-minute deadline apply to **retrieval attempts**. A manual archive
operation can run much longer; its durable job and authorization model are specified separately
below and must not inherit the retrieval timeout.

1. The user-facing Apex transaction validates the request and its owner, persists protected request
   state, and queues a request event containing only an opaque request reference and attempt/batch
   generations. Immediate publish rejection is an error, not success; the asynchronous publish
   outcome must be reconciled.
2. The single Mule Replay Channel Listener receives the event and calls the internal Salesforce
   operation to claim that request. The claim is a Salesforce transaction that locks the request,
   verifies its state, and returns a fenced attempt identifier. A duplicate delivery must not
   create a second active attempt or a second committed result.
3. Mule performs the approved read-only SQL operation and sends bounded result pieces with the
   request reference, attempt identifier, and piece sequence. The Salesforce receiver validates
   ownership of the current attempt and makes repeated writes of the same piece idempotent.
4. Each bounded retrieval candidate batch is staged for caller-context authorization before the
   result can become ready. For a search, if more candidates are needed, user-facing Apex queues a
   subsequent bounded batch under the same request attempt and deadline. Only a filled, exhausted,
   or delivery-limited authorized page can be finalized. A final Salesforce transaction verifies
   completeness, marks the result ready, establishes its expiry, and queues a content-free
   notification. A notification failure cannot erase a ready result; the controller can still
   check the original request.
5. The LWC uses the notification as a signal only. Apex rechecks the caller and permissions before
   returning each authorized result or record fragment. After 15 seconds, Retry checks the same
   request; it must not start another attempt merely because processing is still pending.
6. On a confirmed processing failure, a retry transitions the original request to a new fenced
   attempt. A stale worker or a redelivered event from an older attempt cannot publish a new
   completion. Unknown write outcomes are reconciled by reading request/piece state before any
   repetition. A crash, expired event, or unavailable status store is not silently treated as success.

Salesforce's documented `FOR UPDATE` lock is held only during a Salesforce transaction; it must
not be assumed to remain held across a Mule call, SQL operation, or Salesforce callout. Lock
contention, claim expiry and recovery need bounded policies. See Salesforce's
[locking documentation](https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/langCon_apex_locking_statements.htm).
The design must not claim exactly-once delivery: logical deduplication depends on the durable
request, attempt fencing, and result-piece checks, not on event replay IDs alone.

| Proposed state / event | Atomic transition or permitted behavior | Race or recovery rule |
| --- | --- | --- |
| `PUBLISH_PENDING` | The request is persisted and its event publication is queued after commit. | Queue acceptance is not final publication. A successful delivery can reach Mule before the success callback updates request state. |
| `PUBLISH_PENDING` or `QUEUED` → `PROCESSING` | Salesforce locks the request and grants one bounded claim with an attempt identifier and fencing token. | An event delivered before its success callback may be claimed. A late callback must not overwrite `PROCESSING` or a later state. |
| Publish failure → `FAILED` | Mark the matching still-unclaimed attempt failed when the final publish callback reports failure, or when initial queueing is rejected. | Compare the event/attempt identity and current state under the same lock; do not fail a newer retry or an already claimed request. |
| `PROCESSING` → `CANDIDATES_READY` | Stage one complete, bounded retrieval candidate batch and its revision/cursor under the current claim; signal the owning screen without publishing content. | The candidate batch is not an authorized response. A stale claim cannot replace it; an absent viewer is governed by the same five-minute deadline. |
| `CANDIDATES_READY` → `PUBLISH_PENDING` | The caller-context controller authorizes a batch and, if the page is not complete, atomically queues a subsequent batch for the same attempt. | A monotonically increasing batch generation fences late events and callbacks. Do not start a new user-requested attempt or reset its deadline. |
| `CANDIDATES_READY` → `READY` | After caller-context checks, commit a complete authorized retrieval result and ready/expiry timestamps under the current attempt; queue a content-free notification. | Repeating a piece or finalize request must reconcile prior state. A stale attempt or batch cannot append, replace, finalize or report a later attempt. Reauthorize at disclosure. Operator receipts use a separate lifecycle. |
| `PROCESSING` → `FAILED` | Record a stable failure when a bounded processing attempt has genuinely failed and its failure status is durably committed. | Unknown write outcome is reconciled first. A 15-second wait or missing heartbeat alone does not establish that processing or the application has failed. |
| `FAILED` → `PUBLISH_PENDING` | An authorized Retry checks the original request, starts a new attempt, and queues a fresh event. | One lock and generation check prevent concurrent user retries; late events/callbacks from older attempts do not change the new one. |
| Five-minute attempt deadline → `FAILED` | A locked state transition fences the timed-out attempt and records a request timeout, permitting retry of the original request. | A late worker or callback cannot overwrite a later attempt. Timeout is not labeled proof that Mule is unavailable. The exact scheduling and safe transition mechanism remain to be verified. |
| `READY` or `FAILED` → expired | Block access at the appropriate 15-minute deadline; clean up protected copies asynchronously. | A delayed or failed cleanup is surfaced and retried; it does not extend user access or delete SQL archive rows. |

For the deadline, use the Salesforce-side attempt acceptance time as the authoritative start.
The proposed status-read, claim, piece-write and finalize operations each lock/read the current
attempt and refuse to advance it once the deadline is reached. The user-facing screen checks
the original status by the deadline; the status transaction marks an overdue attempt timed out
before offering retry. A scheduled recovery sweep is still needed for requests whose users have
left. Its schedule and Salesforce availability must not be misrepresented as a guarantee that a
background job executes at an exact instant. These details require isolated Apex tests.

Lease duration, renewal/reclaim policy, the recovery-sweep schedule,
and notification callback recovery are still unresolved. A re-delivered event after a worker crash
may recover an existing attempt only after the previous claim is fenced out; it is not permission
to start another user-requested retry. Salesforce callback identity and any durable piece keys must
be specified so that ambiguous writes can be checked without storing credentials or raw payloads
in logs.

### Proposed Mule flow/reference map

| Proposed registered name | Entry or caller | Planned component sequence | Requirement IDs | Status |
| --- | --- | --- | --- | --- |
| `archive-request-event-main` | Salesforce Replay Channel Listener | Replay Channel Listener [`salesforce-config`] → Set Variable for request reference and replay metadata → Flow Reference `archive-request-execute-process` → allowlisted outcome Logger. Propagate a failure unless a durable, recoverable terminal outcome is confirmed. | FR-05, FR-07, FR-28–FR-31, SEC-02, SEC-09 | Proposed; one shared source for retrieval and operator requests avoids assuming independent sources can safely share replay state. Replay settings and named error-handler routes remain open. |
| `archive-request-execute-process` | `archive-request-event-main` | Transform and validate envelope → Salesforce Invoke Apex Rest Method: claim request [`salesforce-config`] → Choice on claim → Flow Reference to the applicable retrieval or authorized operator operation → bounded result transforms → Salesforce Invoke Apex Rest Method: store/finalize result. Failure branches must reconcile ambiguous writes and report a safe status. | FR-05, FR-20–FR-31, FR-38–FR-39, ERR-05, ERR-10–ERR-11 | Proposed; processor-level scopes, attempt fencing, chunk protocol and recovery budgets remain open. |
| `archive-operator-request-process` | Claimed operator command | Recheck the active actor, direct operator assignment and 15-minute command expiry → Choice for failure summaries, one selected replay or one manual archive → persist the appropriate bounded read or durable operator job → return a safe operator receipt. | FR-05, FR-14, ERR-04–ERR-05, CON-07 | Proposed distinct privileged operation. Durable job table and recovery transactions remain to be verified; an accepted command is not proof the job completed. |
| `archive-operator-dispatch-main` | Separate local Scheduler, initially stopped | Scheduler → Flow Reference `archive-operator-dispatch-process`; poll only explicitly admitted operator jobs, never create a daily archive run. | FR-05, ERR-05, CON-07 | Candidate independent source; start only after separate authorization. Exact scheduling, concurrency and recovery remain unverified. |
| `archive-operator-dispatch-process` | `archive-operator-dispatch-main` | Claim one durable operator job → Choice on job kind → Flow Reference to archive or selected-item replay → fenced status update or recoverable failure. | FR-05, ERR-04–ERR-05, NFR-01 | Candidate separate execution boundary for long-running work; SQL fencing and crash recovery remain unverified. |
| `archive-get-by-id-process` | Claimed by-Id or Task-page request | Validate approved request → DB Select parent [`sql-archive-config`] → Choice not found/found → DB Select bounded related Task candidates when requested → Transform result pieces. | FR-20, FR-23–FR-26, FR-33, FR-38–FR-39 | Existing name, proposed modification; no current Salesforce event caller. |
| `archive-search-process` | Claimed search request | Validate criteria and cursor → DB Select bounded Account/Opportunity candidates [`sql-archive-config`] → Choice exhausted/candidates → Transform candidate pieces and continuation. Salesforce user-facing Apex must filter candidate access before disclosure. | FR-21–FR-26, FR-33–FR-38 | Existing name, proposed modification; exact authorized paging algorithm remains open. |
| `archive-record-fragment-process` | Claimed oversized-record fragment request | Validate request ownership context and record/field continuation → DB Select bounded field fragment [`sql-archive-config`] → Transform fragment metadata and bytes → return to owning request process. | FR-39, SEC-05, AC-33 | Proposed separate business operation; exact SQL JSON/Unicode semantics and field authorization require validation. |

The proposed fragment operation is separate because a single oversized record must be retrievable
across independently authorized requests, rather than as an in-memory page transformation. Any
module retained or added must appear in the final file inventory and have an actual caller. The
final connector canvas must depict each processor, its scope and handler, and the unchanged or
changed archive lanes; this table is not a substitute for that canvas.

### Approved v1.2 event-flow component sequence

The following step IDs define proposed order and observable boundaries; connector attribute names,
transaction scopes, sizes, retry placement and final error types are not yet approved.

| Step | Registered flow and processor | Input and state | Result / branch |
| --- | --- | --- | --- |
| E1 | `archive-request-event-main`: Salesforce Replay Channel Listener | Event envelope from one configured request channel; connector owns replay checkpoint. | Deliver an event to E2; no archive payload is logged. |
| E2 | Set Variable `Preserve event reference and replay metadata` | Event envelope. | Preserve bounded request reference and replay metadata independently of payload replacement. |
| E3 | Flow Reference `archive-request-execute-process` | Preserved event reference. | Invoke the request orchestrator; only an independently authorized operator command may reach archive or replay writes. |
| E4 | Logger `Log archive request outcome` | Safe outcome category and correlation. | Log no record data, credentials, raw events or SQL details; end source flow. |
| E5 | Source/flow error handler `On Error Propagate` | Failure without confirmed durable handling. | Propagate rather than acknowledging unrecorded work as success; native redelivery behavior needs pinned-runtime validation. |
| O1 | `archive-request-execute-process`: Transform Message `Validate request event reference` | Event envelope. | A valid bounded reference, or a permanent invalid-event failure handled without SQL access. |
| O2 | Salesforce Invoke Apex Rest Method `Claim archive request` [`salesforce-config`] | Request reference and event/attempt correlation. | Protected Salesforce state returns a claim, a terminal/duplicate state, or an explicit failure; an uncertain result is reconciled before another claim. |
| O3 | Choice `Route claim outcome` | Claim result. | A valid claim enters O4; a duplicate/terminal result ends without new work; an unavailable/unknown claim propagates or follows its recorded failure route. |
| O4 | Choice `Route requested operation` | Validated operation and fenced attempt. | Search calls `archive-search-process`; parent/Task retrieval calls `archive-get-by-id-process`; fragment retrieval calls `archive-record-fragment-process`; a separately authorized operator command calls `archive-operator-request-process`; any other value is rejected. |
| O5 | Transform Message `Prepare bounded result pieces` | One operation result and stable continuation. | Ordered, bounded protected pieces and completeness metadata; no user-visible response is created here. |
| O6 | For Each `Store protected result pieces` | Bounded pieces. | Each iteration contains O7; transaction, maximum piece size/count and lease renewal remain to be specified. |
| O7 | Salesforce Invoke Apex Rest Method `Store protected result piece` [`salesforce-config`] | Request, attempt/fencing token, piece key and bounded content. | Idempotent write or reconciled existing piece; a stale attempt cannot overwrite an accepted piece. |
| O8 | Salesforce Invoke Apex Rest Method `Finalize protected result or candidate batch` [`salesforce-config`] | Manifest and current fenced claim. | The Salesforce transaction verifies completeness and stages retrieval candidates, or records an operator receipt; it queues a content-free signal. A receipt does not mean an archive job completed. The user-context controller authorizes retrieval candidates before readiness. An ambiguous response must be reconciled. |
| O9 | Error scope and Salesforce Invoke Apex Rest Method `Record recoverable request failure` | Safe category, request and current attempt. | Record a failure only where the state is known and the attempt remains current. If failure recording or reconciliation fails, propagate the error rather than emitting success. Exact nested scopes and handler ordering remain open. |

| Step | Retrieval processor | Input and state | Result / branch |
| --- | --- | --- | --- |
| S1 | `archive-search-process`: Transform Message `Validate archive search` | Claimed criteria, timezone-converted date bounds, requested page size and optional continuation. | Reject invalid or empty criteria before SQL; preserve validated values. |
| S2 | DB Stored Procedure `Read bounded archive search candidates` [`sql-archive-config`] | Bound criteria, revision and ordering continuation. | A bounded, consistent ordered candidate batch with a key for each candidate, or explicit revision mismatch. Return only bounded search summaries, not complete unchecked JSON documents. |
| S3 | Choice `Check archive search revision` | S2 result. | Mismatch raises a safe restart outcome; otherwise S4. Do not equate inaccessible candidates with a completed empty search. |
| S4 | Transform Message `Prepare search candidate result` | Candidate batch and continuation. | Protected candidate data for O5; Salesforce caller-context checks happen before the browser sees data. |
| G1 | `archive-get-by-id-process`: Transform Message `Validate parent and Task page request` | Claimed parent type, ID and Task continuation. | Reject invalid types, IDs and bounds before SQL. |
| G2 | DB Stored Procedure `Read archived parent and Task candidates` [`sql-archive-config`] | Bound parent identity, revision and bounded Task continuation. | Bounded parent/Task candidate data or a definite no-row result, with revision/continuation metadata. Oversized field content must use the fragment path; do not materialize an unchecked whole JSON document in Mule. |
| G3 | Choice `Check parent and revision` | G2 result. | Restart on revision mismatch; return the approved no-record result if absent; otherwise G4. |
| G4 | Transform Message `Prepare parent and Task result` | Parent and bounded Task candidates. | Protected pieces; parent access, deleted-parent permission and field access are verified in Salesforce before disclosure. |
| F1 | `archive-record-fragment-process`: Transform Message `Validate field fragment request` | Claimed parent/Task identity, permitted field identifier and fragment continuation. | Reject invalid or unsupported fields and stale/altered continuation. |
| F2 | DB Stored Procedure `Read bounded archived field fragment` [`sql-archive-config`] | Bound identity, field, revision and fragment position. | One size-bounded fragment with type/order metadata, or a safe restart/error. |
| F3 | Transform Message `Prepare authorized fragment candidate` | F2 result. | Protected fragment for O5. Caller-context field and parent authorization are rechecked before delivery. |

| Step | Operator processor | Input and state | Result / branch |
| --- | --- | --- | --- |
| A1 | `archive-operator-request-process`: Transform Message `Validate operator command` | Claimed protected command, operation, active submitting user, direct `Archive_Operator_Access` assignment and command expiry. | Reject invalid, expired or unsupported commands and missing/removed operator assignment without creating a SQL job. The dispatch-time protected claim repeats the same current-state check. |
| A2 | Choice `Route operator command` | Authorized command kind. | A failure-summary/status read goes to A3; a manual run or selected replay goes to A4. No other command is accepted. |
| A3 | DB Stored Procedure `Read bounded operator status` [`sql-archive-config`] | Authorized status request and bound page/job identity. | Safe, bounded status/failure summary; no raw source record or internal error detail. |
| A4 | DB Stored Procedure `Admit one operator job` [`sql-archive-config`] | Stable command reference, authorized actor, 15-minute command expiry and selected item when applicable. | Atomically create or find one durable SQL job before expiry. Re-check the same reference when the prior outcome is ambiguous. A job receipt is not a completion outcome. |
| A5 | Transform Message `Prepare operator receipt` | Known status or admitted job identity. | Return only an authorized, bounded result to the protected request/result process. |
| D1 | `archive-operator-dispatch-main`: Scheduler `Check admitted operator jobs` | Separate local scheduler, initially stopped. | Invoke D2 only when explicitly enabled; never create a job merely by polling. |
| D2 | Flow Reference `archive-operator-dispatch-process` | Scheduler event. | Delegate to the operator dispatcher, not directly to every business operation. |
| D3 | `archive-operator-dispatch-process`: DB Stored Procedure `Claim one admitted job` [`sql-archive-config`] | One dispatcher iteration. | Atomically return no work, a fenced job claim, or an explicit SQL failure. |
| D4 | Choice `Route claimed operator job` | Claimed kind, fence, actor, command expiry and current direct permission-set assignment. | Manual archive invokes D5; selected replay invokes D6. Missing assignment, expired command/assignment, disabled actor, invalid claim or ineligible work is rejected without side effects. |
| D5 | Flow Reference `salesforce-sql-archive-process` | Fenced manual archive run identity. | Run only the archive process; scheduler state and local Task-delete safety guard remain unchanged. |
| D6 | Flow Reference `archive-failed-item-replay-process` | Fenced selected failed-item identity and verified operator context. | Replay only the selected item; a supplied string is not authorization. |
| D7 | DB Stored Procedure `Record fenced operator outcome` [`sql-archive-config`] | Current job identity, fence and reconciled outcome. | Persist a terminal result only for the current owner. Unknown side effects require reconciliation, not success. |
| D8 | Ordered error handler | Failure and current claim. | Persist safe failure or reconciliation-needed state when possible; propagate if durable classification fails. Exact routes and retry budgets are open. |

Proposed orchestration file boundaries are the existing `archive-search-flow.xml` and
`archive-get-by-id-flow.xml`, plus the primary event entry in the existing `main/main-flow.xml`,
one event-request orchestration flow, and one
fragment-retrieval flow, a privileged operator-command flow and an independently sourced operator
dispatcher under the mandatory `main/` and `implementation/` layout. Salesforce request/result
objects, Apex controllers, publication callbacks, cleanup and LWC components belong in the
approved Salesforce-specific source subfolder.
Durable operator job dispatch, exact filenames and module loading remain to be finalized alongside
the complete archive-flow inventory.

### Preliminary contracts, state and safety invariants

| Data or state | Proposed ownership and behavior | Remaining evidence |
| --- | --- | --- |
| Request | A protected Salesforce record stores opaque request identity, owner, validated operation/criteria, state, current attempt and completion time. The request event carries only the reference and attempt/batch generations; these identifiers are not credentials. | Exact schema, atomic transitions, request retention on nonterminal/outage paths, quotas and Salesforce permissions. |
| Result pieces | Protected Salesforce records, uniquely identified by request, attempt and ordered piece number; record status becomes ready only after all expected pieces are committed. | Safe character/byte limits, encoding boundaries, Apex heap and DML budgets, access isolation, incomplete-attempt cleanup and org capacity. |
| Continuation | Opaque server-validated continuation tied to owner, request/criteria and ordering; resume after the last fully consumed candidate, not the requested page size or the end of a fetched batch. Archive changes that could affect the results invalidate continuation and require the user to restart. | Detect archive changes safely around each read; no skipped records, unsupported arbitrary page jumps or unauthorized-count leakage. |
| Replay checkpoint | Salesforce Connector's local persistent Object Store, distinct from business request/result state. One listener is intended in the local release. | Verify exact source attributes, startup recovery, missing store vs store outage, 72-hour expiry handling and failed-event behavior on pinned 12.1.1. |
| Search dates | User-facing Apex converts the inclusive selected local calendar days in the current user's Salesforce time zone to UTC bounds. SQL uses a lower-inclusive and next-day upper-exclusive interval. | DST, missing boundaries and date rollover tests; migration of `CreatedDate` from existing archive JSON to a typed, indexed UTC column. Missing or invalid archived values require explicit reconciliation, not silent omission. |
| Search names | Use a parameterized literal substring comparison that ignores case, with deterministic parent ordering and an explicit ID tie-breaker. | Confirm SQL collation, escaping of wildcard characters, `NULL` name ordering and field access before applying a name filter. |
| Deleted parents | A separate deleted-archive permission supplements `archive-reader`; ordinary parents require current caller access. | Establish reliable deleted-state evidence and distinguish inaccessible, stale, restored and deleted parents; fail closed when unknown. |
| Expiry and cleanup | Enforce the approved 15-minute expiry at every read independently of deletion; cleanup removes Salesforce temporary records only. | An automatic cleanup schedule, finite failure handling, orphan cleanup and operational visibility; no claim that a delayed job deletes at the exact expiry instant. |

For active parents, the proposed user-facing authorization check must run in the actual caller's
context and enforce sharing, object permissions and restriction rules. `UserRecordAccess` alone is
insufficient: Salesforce explicitly states that it does not consider restriction rules, limits
queries to 200 record IDs, and can filter records the running user cannot read. See the
[UserRecordAccess reference](https://developer.salesforce.com/docs/platform/object-reference/references/standard-objects/object-userrecordaccess.html).
User-mode parent queries and their behavior for each supported object remain subject to Apex tests.
When authorization removes candidate rows, the response must not expose unauthorized counts or
incorrectly report that no matching record exists while unexamined candidates remain.

Explicit user-mode operations are a candidate for active-parent checks; Salesforce documents that
they enforce sharing, CRUD, field permissions and restriction rules in its
[secure-coding guidance](https://developer.salesforce.com/docs/platform/secure-coding/guide/secure-coding-access-control-protect-from-crud-fls-vulnerabilities.html).
Do not depend on version-sensitive Apex default execution modes. User-mode behavior for the
selected API version, objects, permissions and restriction rules still requires isolated tests.

A parent invisible to the caller is not automatically deleted. Conversely, an archive row marked
deleted may have since been restored. Before applying the broader deleted-parent permission, the
design must establish current authoritative deletion state and distinguish hidden, restored,
purged and unknown records; a stale soft-delete marker or a missing user-mode query result is not
sufficient. Salesforce's [QueryAll reference](https://developer.salesforce.com/docs/platform/api-rest/guide/resources-queryall.html)
states that soft-deleted records may be returned but permanently removed records can no longer be
queried. It does not establish that every inaccessible or permanently purged record can be
classified. Fail closed on unknown state and resolve this coverage gap before approving the
design; do not silently claim SEC-13 is met.

| Candidate current evidence | Required authorization outcome | Remaining evidence |
| --- | --- | --- |
| Caller-context check establishes an active, visible parent. | Apply archive-reader, object/field, current parent-access and request-ownership checks; apply SEC-12 for directly related Tasks. | Verify actual user-mode query behavior and restriction rules. |
| A verified privileged source check establishes an active parent that the caller cannot access. | Deny that parent even if the caller has the deleted-archive permission. | Prove privileged identity visibility and prevent its results from leaking to the caller. |
| A verified privileged source check returns the parent as currently soft deleted. | Apply archive-reader, separate deleted-archive and approved field checks before disclosure. | Verify authoritative identity, record access, `IsDeleted` semantics and behavior during restore/delete races. |
| A completed privileged, complete active-and-deleted source inventory attests that the archived identity is absent, while the current archive relationship and identity remain valid. | Apply archive-reader, separate deleted-archive and approved field checks only after the caller is reauthorized and the attestation is still current for the approved resynchronization period. Never disclose a record from a failed or partial inventory. | Validate the inventory identity boundary, full-visibility identity permissions, source/boundary fencing, and invalidation when a later authoritative restore or active source result appears. |
| A single source query returns no parent, a stale SQL row says deleted, or authoritative visibility/completeness cannot be established. | Do not infer deletion or present protected content; return a safe authorization/state-verification failure, not a fabricated no-record success. | Fail closed. A missing result does not become a permanent-absence attestation until the complete inventory and reconciliation rules above succeed. |
| Source check or authorization dependency fails or times out. | Return a bounded, normalized failure; never treat an outage as proof the parent was deleted or as a successful empty result. | Verify actual connector errors, deadline and retry behavior. |

On 2026-12-28, @Dinesh-A20 selected the privileged-full-scan-attestation rule for permanently
purged parents. The selected rule preserves SEC-13 without equating a single missing result with
deletion: a complete, privileged Salesforce inventory must attest absence, and that attestation
must be invalidated by later active, restored, or soft-deleted source evidence.

The current SQL `archive_record` table has `last_modified_utc` but no typed creation-date column.
The current search is a one-type, last-modified filter with offset pagination, and current by-Id
retrieval returns parent/Task summaries. Those are source-baseline observations, not v1.2 behavior.
The final maintenance design must include schema migration/backfill, rollback and tests, rather than
assuming the existing SQL contract already satisfies FR-21 and FR-34–FR-39.

### Candidate paging and change-detection design

The following is a candidate for FR-38 and FR-41, not verified SQL or an approved schema:

1. Maintain one SQL archive revision that changes in the **same transaction** as every insert,
   update or deletion of an archive row, including changes made outside the normal upsert procedure.
   A database trigger is one candidate; its transaction, permission, failure and performance
   behavior must be tested. A retrieval request never increments this revision.
2. Read the revision and bounded candidate rows in one short, consistent SQL snapshot. Each
   continuation carries the revision and the last **fully consumed** stable ordering key, not an
   offset computed from the requested page size or the end of a pre-fetched batch. An inaccessible
   candidate can be consumed without presentation; an authorized candidate deferred because the
   page is full or over budget must remain unconsumed for the next page. Preserve the configured
   page number only as presentation metadata. Protect continuation state against alteration and
   bind it to the request owner and criteria.
3. If the stored revision differs from the current revision when continuing, return a stable
   `SEARCH_RESTART_REQUIRED` outcome rather than silently continuing. Recheck after the SQL read
   before finalizing a page using a fresh read outside the original snapshot; rereading inside the
   same snapshot cannot observe a later commit. If a change occurs after that check, the next
   continuation must detect the newer revision. A record split across requests must likewise not
   combine fragments from different archive revisions.
4. Salesforce user-facing Apex checks each candidate in the caller's context before presentation.
   A candidate rejected by access checks cannot be returned or counted as an authorized result.
   If a batch contains no authorized rows but unexamined candidates remain, continue bounded
   examination rather than incorrectly reporting no match. The exact continuation orchestration,
   including its interaction with the five-minute request deadline, is not yet resolved.

The revision mechanism must cover direct SQL writes as well as application procedures, maintain
atomicity with those writes, and avoid using unprotected mutable names as the sole cursor key.
Snapshot isolation, required SQL Server configuration, concurrent updates, nullable names, ties,
the final revision recheck, and 100,000-record throughput all require evidence. If a consistent
snapshot or a reliable revision cannot be guaranteed, fail safely rather than claiming the
no-skip/restart requirements are met. Enabling database options or deploying schema changes is a
separately authorized action.

Database Connector 1.16's documented connection-isolation enumeration does not list SQL Server
`SNAPSHOT`; do not invent that connector setting. A candidate is a SQL stored procedure that uses
snapshot isolation internally, materializes only a bounded result before ending its transaction,
and returns after restoring the calling session's isolation. Microsoft documents restoration of
the prior isolation level after a stored procedure returns in its
[transaction-isolation reference](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-transaction-isolation-level-transact-sql).
The database must have snapshot isolation enabled, and pooled-connection reuse, streaming/result
lifetime, revision rechecks and failure paths still require verification on the pinned driver and
connector. No database setting has been changed.

### Candidate protected-state and page protocol

This section selects a bounded direction for the local design, not verified Salesforce metadata
or an approved implementation. Names and limits are provisional until schema, org quotas, heap,
transport, pinned-connector behavior and synthetic-data tests are verified.

| Protected state | Proposed minimum contents | Access and lifetime |
| --- | --- | --- |
| Request | Opaque reference, owner user ID, validated operation and criteria, original time-zone identifier and converted UTC bounds, state, attempt and batch generations, acceptance/deadline, current claim fence, outcome category, completion/expiry times, and revision/cursor references. | Only dedicated Salesforce service logic and the integration identity may access storage directly. The user-facing controller checks current owner and permissions on every operation. Do not copy criteria or source values into events or logs. |
| Candidate/result piece | Request reference, attempt and batch generation, unique ordered piece key, protected encoded content, piece byte length and state. A manifest records the expected keys and lengths for the same generation. | Dedicated Salesforce service logic and the integration identity only. Pieces from an old attempt or batch cannot be attached to a current manifest. Expiry is enforced on reads even if cleanup has not run. |
| Continuation | Owner, search criteria and time-zone binding, archive revision, ordering keys for the last consumed candidate, remaining task/fragment position as applicable, and expiry. | Stored server-side behind an opaque reference; users cannot change or reuse another owner's cursor. It is not a bearer authorization credential. |
| Publication record | Event UUID, request/attempt/batch identity, publication purpose and last known queue/callback outcome. | Bounded service-only state supports callback races and reconciliation. It contains neither result content nor credentials. |

For initial sizing, investigate **at most 16 KiB of raw UTF-8 per protected piece** and **at most
16 pieces per staged batch**. Base64 produces at most 21,848 characters for a full piece, below the
documented default 32,768-character long-text field limit, but record overhead, encoding, Apex heap,
DML, transaction and response limits still require verification. The local org's configured field
length, edition limits, remaining storage and event allocations must be checked before approval.
These are provisional safety ceilings, not proof that a 256 KiB user response is safe or that the
three-second p95 target is achievable. The eventual user-visible page budget must include the
actual serialized response and envelope, and may be lower.

The page-construction protocol is:

1. Salesforce validates type, criteria and permitted search fields in the current user's context.
   A name filter must not be used as an oracle for a field the user cannot read. Deny a selected
   object type or filter when the necessary object/field permission is absent rather than querying
   hidden values on the user's behalf.
2. Mule retrieves one bounded ordered candidate batch at the saved revision. Its manifest records
   each candidate's stable key; a fetched batch's final key is not itself the page cursor.
3. The owning screen calls user-facing Apex after each candidate-ready signal or status check.
   Apex rechecks request ownership, archive-reader permission, object/field access and parent
   visibility in the actual user context, then processes candidates in order. Parent-inaccessible
   candidates are consumed without disclosing their fields or counts. For Tasks, apply the
   approved parent-based rule and current Task field filtering.
4. An authorized candidate is consumed only if its permitted projection fits both the remaining
   item count and verified response-size budget. If it does not fit, leave that candidate as the
   first eligible candidate for the next page. If a single record itself is too large, produce
   an authorized fragment entry instead of discarding it. Exact presentation and the size used
   for that entry must remain stable across continuation.
5. If the page is not full, not delivery-limited and SQL has more candidates, the same request
   attempt queues the next batch; its original five-minute deadline is unchanged. Empty
   unauthorized batches cannot be reported as a final no-match. The loop is bounded per batch,
   by org limits and by that deadline; exhaustion or an unavailable dependency is an explicit
   error, never a successful partial result masquerading as complete.
6. Before disclosure, recheck current authorization and the relevant revision. If permissions
   changed during assembly, remove newly unauthorized content and continue bounded examination
   when needed to satisfy the page contract. Restart when an identified access change could make
   previously consumed candidates newly visible; a complete way to detect such changes remains
   unverified. If relevant archive data changed, return the approved restart outcome instead of
   mixing revisions. When exhausted with no authorized matches, return the approved empty result
   without exposing hidden-row counts.

Search ordering must be deterministic across Account and Opportunity: normalized Name, parent
type and Salesforce ID form a candidate key, with explicit null-name ordering and a verified
case-insensitive SQL collation. The exact collation and whether it meets the user's intended
case-insensitive semantics remain open. Salesforce IDs are compared with case-sensitive semantics.
The authoritative continuation is the last fully consumed key, including filtered candidates;
an eligible but deferred record is never skipped. Arbitrary numbered-page jumps are not implied
by the `page` display field.

For oversized records, the provisional fragment contract addresses one approved field at a time
with request owner, parent/Task identity, source revision, field identity, field type and the
next fragment position. The controller checks the current parent and field permissions both
before initiating a fragment and before releasing it. SQL must return bounded data on verified
Unicode character boundaries and preserve null, missing, empty and scalar type semantics. The
client appends pieces in order, treats an identical retransmission as already applied, rejects
conflicting, stale or out-of-order pieces, and renders text as data rather than executable markup.
Each fragment has its own bounded request; the design must
not require materializing an arbitrarily large record or reconstruct a value across revisions.
SQL JSON path safety, duplicate keys, surrogate pairs, field-level response bounds and real Apex
heap behavior remain blocking verification items. SQL-side parsing and JDBC streaming must also
be measured: limiting the number of rows or splitting a value only after an unbounded JSON document
has reached Mule does not establish a memory bound.

### Candidate claim, publication and expiry recovery

- Each claim locks the protected request, verifies the current attempt and batch generations,
  checks the deadline and commits a new monotonically increasing fencing value. Lock and state
  changes remain inside one short Salesforce transaction; no network callout occurs while relying
  on that lock. Salesforce documents that a `FOR UPDATE` lock is released on a callout and that
  contention can wait up to ten seconds before failing. See
  [Salesforce locking statements](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/langcon-apex-locking-statements.html).
- For retrieval, a provisional 60-second claim lease, capped by the attempt deadline, must be renewed by a
  current worker before expiry. Reclaim increments the fence; a stale worker may neither write
  pieces nor finalize. This duration is a design candidate, not an org/runtime guarantee: the
  operation timeouts, renewal point, crash recovery trigger and prevention of overlapping retry
  amplification must be established before approval.
- Each publication is tied to request, attempt, batch and event UUID. Salesforce states that
  `EventUuid` must be initialized before publication for callback correlation and that callbacks
  run asynchronously as the Automated Process user; see
  [Salesforce's callback guidance](https://developer.salesforce.com/blogs/2024/08/track-platform-event-publishing-using-apex-callbacks).
  An old success/failure callback cannot change a newer attempt, batch or already-claimed state.
  Queue acceptance is not final publication. Callback, event and protected state are reconciled
  without assuming their arrival order.
- A user status check atomically expires an overdue attempt before permitting retry. A scheduled
  cleanup/recovery process handles abandoned attempts and temporary pieces; access checks enforce
  expiry regardless of job timing. Salesforce documents that one Scheduled Apex job cannot run
  more often than hourly and limits scheduled jobs per org; see
  [Apex Scheduler](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/apex-scheduler.html).
  Do not depend on an hourly job to make the five-minute timeout visible or promise physical
  cleanup at an exact minute. Its actual setup, quota, failure alerting and delayed execution are
  unverified.
- A source delivery with missing/expired protected state must not recreate archive work. Connector
  replay checkpoints and request state are separate: loss, unavailability, retention expiry and
  recovery must be distinguished. A five-minute request timeout or late notification is not proof
  that Mule is down. Confirmed listener-outage evidence and safe recovery after the connector's
  replay window remain unresolved.

### Operator page and long-running jobs

The selected Salesforce administrator page is a separate capability from the archive-reader
screen. Its initial controls are limited to the approved manual archive run, safe failure
summaries and replay of one selected failed item. Apex must establish an authenticated Salesforce
user and require a dedicated operator privilege when accepting a command and disclosing operator
status. An event containing a request reference, an arbitrary supplied operator token, or the Mule
integration identity does not establish that authority. Release 1 uses one dedicated
`Archive_Operator_Access` permission set with direct assignment, no muting dependency and a
short-lived command. At submission, user-mode Apex calls
`FeatureManagement.checkPermission('Archive_Operator')`, verifies the active user, and stores the
actor Id and 15-minute command expiry in protected state. At dispatch, the internal Apex service
rechecks that the actor is active and still has a direct, unexpired assignment to the exact
permission set. Profile grants and permission-set-group grants are deliberately out of policy for
this privileged path, because the dispatch-time check would otherwise have to reproduce every
Salesforce permission aggregation and muting rule.

The candidate uses the existing single inbound Salesforce event subscription for command
notifications, with no public Mule endpoint. It keeps operator command state separate from
retrieval results and never includes credentials or archive data in the event. The operator
receives an acceptance receipt followed by job status; an accepted or duplicated command is not
a completed archive run. Safe displayed failure summaries must not expose raw payloads, secrets,
stack traces, hostnames or SQL internals.

The initial load has an eight-hour objective, so the five-minute **retrieval** attempt timeout
must not terminate or duplicate it. A command needs a stable unique identity and a durable SQL
job/run record before its acceptance is acknowledged. Re-delivery or an ambiguous write must
reconcile that identity instead of launching another run. Run ownership must be fenced and
recoverable after a crash; job status must distinguish queued, running, reconciled, failed and
unknown outcomes. A manual run remains an explicit operator action, and a background mechanism
must never start one merely because the daily archive scheduler is stopped.

One candidate avoids holding the single event listener for the full initial load:

1. The event request flow validates the protected operator command. A SQL stored procedure
   atomically inserts or returns one durable job keyed by the command reference. A uniqueness
   constraint prevents two jobs for a repeated command; an uncertain result is queried by that
   same reference before any retry. The Salesforce receipt is written only after SQL confirms
   the job exists. No distributed transaction between Salesforce and SQL is assumed.
2. A separate local Mule Scheduler, **initially stopped**, polls only already admitted operator
   jobs. Starting it for live work requires separate authorization. It is not the daily archive
   scheduler, and it must not create a job merely by polling. The scheduler calls one dedicated
   dispatcher flow with bounded concurrency.
3. The dispatcher atomically claims one queued job using a SQL-owned lease and monotonic fence,
   then routes only that job to the existing archive business flow or selected-item replay flow.
   The job is visibly running, not completed, until reconciliation and a fenced terminal SQL
   update succeed. A status request from the operator page reads a bounded, safe summary through
   the authenticated event workflow.
4. On restart or expired ownership, the dispatcher must reconcile uncertain SQL/Salesforce side
   effects and source coverage before takeover. It must not clear an active owner's claim, repeat
   a possibly completed Task delete, or let a stale worker update a newer job. Non-reconcilable
   work remains explicitly blocked for operator review.

The candidate does not assume that a Salesforce privilege can be checked for another user simply
by calling `FeatureManagement.checkPermission` as the integration identity. Salesforce documents
that this check concerns the running user; see its
[custom-permission guidance](https://developer.salesforce.com/docs/atlas.en-us.securityImplGuide.meta/securityImplGuide/custom_perms_overview.htm).
Therefore, user-facing Apex performs the running-user check at admission, while dispatch queries
the exact direct permission-set assignment and user state for the stored actor. A removed
assignment, expired assignment, disabled actor, expired command or inactive command state blocks
dispatch. A command accepted before revocation is not grandfathered; dispatch must stop it safely.

Scheduler startup and polling bounds, exact SQL transaction/fencing semantics, job recovery,
resource limits and status refresh remain to be verified against the pinned components. Do not
implement fire-and-forget execution and treat an acknowledgement as durable work. The chosen
design must preserve the stopped daily scheduler and disabled Task deletion in
local tests. Actual Salesforce or SQL writes and live runs require separate authorization even
after LLD approval.

### Pinned operation evidence and limits

| Component | Pinned version / evidence | Supported or still unverified |
| --- | --- | --- |
| Mule runtime and MUnit | POM pins Mule 4.9.4 and MUnit 3.7.5. Earlier mocked tests ran on 4.13.0; the 4.9.4 embedded-runtime dependency was unavailable offline. | The pinned runtime's complete build and tests remain unverified. Studio's installed runtime is not proof of the pinned runtime. |
| Salesforce Replay Channel Listener | Connector 12.1.1; [12.1 replay documentation](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-processing-events). | Platform Event subscriptions and local persistent replay state are documented. Exact source DSL, startup behavior, event acknowledgment, auth/permissions and replay recovery require validation against the pinned connector and deployed metadata. |
| Salesforce Invoke Apex Rest Method | Connector 12.1.1; its cached plugin contains `InvokeApexRestMethodOperation`; [12.1 configuration guide](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-config-topics) and [reference](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-reference). | The operation and JWT connection are documented. The reference says its include-null-values configuration defaults to false. The chosen Apex REST class/method metadata, authorization, request shape, explicit-null behavior, error types and timeout behavior remain unverified. |
| Salesforce Get Server Timestamp and Get Updated | The [12.1 connector reference](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-reference) documents the `get-server-timestamp` and `get-updated` operation names. The local 12.1.1 plugin JAR contains their implementation classes. | The reference describes a UTC DateTime timestamp and a Get Updated Result, with object type, start and end dates for the latter. It lists operation read timeouts, reconnection strategies and errors, but does not prove bounded ID materialization or this application's runtime/permissions behavior. Validate the precise attributes and build against the pinned plugin. |
| Salesforce Query, Get Deleted and Delete | Connector 12.1.1; existing source uses these operations. The source documents the token endpoint, principal, keystore and secret-property references without embedding values. | Compilation and actual operation/error semantics for this project's pinned runtime remain to be tested. The separate test project's successful JWT check is not an archive-app connection test. |
| Database Select and stored procedures | Database Connector 1.16.8; JDBC driver 12.6.1.jre11. [Database Select documentation](https://docs.mulesoft.com/db-connector/1.16/database-connector-select) describes fetch size, max rows and query timeout. | Driver-specific streaming, query cancellation, transaction behavior, compatible SQL features and SQL TLS hostname/certificate trust remain unverified. Fetch size alone is not a byte bound. |
| SQL JSON field extraction | Microsoft documents `OPENJSON` with `nvarchar(max)` values and compatibility level 130 or higher in its [reference](https://learn.microsoft.com/en-us/sql/t-sql/functions/openjson-transact-sql). | A bounded, field-aware fragment query is a candidate only. Verify SQL Server compatibility, duplicate keys, type/null fidelity, Unicode boundaries, stable ordering and performance before selecting it. |
| Salesforce timeout recovery | [Delayed Queueable Apex](https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/v68.0/apex-queueing-jobs.html) specifies a minimum delay, not execution at an exact deadline. | An asynchronous job may help clean up abandoned attempts but cannot alone guarantee a five-minute user-visible timeout. The status/claim/finalize deadline checks and backup sweep need implementation-specific tests. |

The existing Salesforce request read timeout is 30 seconds; that is not evidence that the
three-second p95 target is met. Connector-native fixed-frequency reconnection, operation retry,
listener redelivery, Salesforce callbacks and the five-minute request deadline must be accounted
for together. Per-operation connection/read/query timeouts and the maximum effective attempt
budget remain blocking design decisions, not assumed defaults.

The connector documentation distinguishes a highest-**received** replay ID from successfully
processed work. Failed-event replay must be explicitly configured and can override the ordinary
replay option; simply resuming from the last received ID is not a failure-recovery guarantee.
The same documentation warns that exhausting the Salesforce daily event delivery allocation can
cause continuous reconnect attempts without quota-specific backoff. The final design must detect
and surface quota exhaustion, stop unsafe retry amplification and define authorized recovery;
ordinary 2/4/8-second transient retry must not be presented as fixing exhausted allocation.
Exact behavior remains unverified for the pinned local configuration.

### Recovery ownership and budget

The approved ERR-01 specifies three retries at 2, 4 and 8 seconds for transient Salesforce/SQL
failures: at most four operation attempts and 14 seconds of delay before including connection,
operation and reconciliation time. This is a requirement, not evidence that the present
fixed-frequency connector configuration implements it. The table identifies proposed ownership
and unresolved support; it does not authorize an `Until Successful` wrapper or guessed connector
settings.

| Boundary / error | Candidate safe handling | Budget / remaining verification |
| --- | --- | --- |
| Salesforce authentication, denied object/field/operation permission, invalid input | Treat a known permanent error as a failure; do not retry as a connectivity problem. Return a normalized result without secrets or payloads. | Verify actual connector error types and permission behavior; stop before SQL or source mutation where authorization fails. |
| Salesforce or SQL read: classified transient failure | Re-execute only the bounded read when its inputs, cursor, revision and source window are still valid. | Three retries at 2/4/8 seconds under ERR-01; prove supported retry ownership and account for connector/driver reconnects so attempts do not multiply. Timeouts and complete elapsed budget remain open. |
| Salesforce protected-state or SQL write: timeout / unknown result | Read durable request, piece, command or row state by the same idempotency key before attempting another write. If the result cannot be established, leave it explicitly unresolved. | Do not blindly replay a possibly committed write. Determine which retry is safe and how its reconciliation consumes the finite deadline and ERR-01 budget. |
| Task deletion: response missing, partial or ambiguous | Do not infer success from an absent query result alone. Preserve the committed archive, classify the uncertainty and require verified reconciliation before another deletion. | Keep deletion disabled in local tests. Exact per-result connector semantics and authorized recovery remain unverified. |
| Event source disconnect / replay | Resume from verified durable replay state, deduplicate against the protected request/job, and propagate work that has no recorded outcome. | Connector failed-event replay and startup/acknowledgment behavior require pinned-runtime testing. The 72-hour retention window is finite; beyond-window recovery must not silently report success. |
| Event allocation exhausted or malformed event | Surface allocation exhaustion and stop unsafe reconnect amplification; reject or quarantine malformed data without disclosing it or repeatedly creating jobs. | Quota exhaustion is not a transient condition solved by a fixed retry interval. Quarantine, source control and operational alert mechanisms remain open. |
| Temporary Salesforce state / SQL store unavailable | Distinguish missing state from an unavailable store. Do not recreate state, extend expiry or report completed processing when ownership or a write outcome is unknown. | Define finite timeouts, access-failure and recovery paths; a cleanup delay never makes an expired result accessible. |

FR-40 requires a retrieval attempt to time out at five minutes. If a transient failure occurs too
close to that deadline, three retries with the required 14 seconds of delay cannot all complete
within that same attempt. A candidate is to start a retryable operation only when the remaining
time covers its worst-case initial attempt, all three retries, delays and any required bounded
reconciliation. If that reserve is unavailable, do not start the operation; retain the pending
request and let its approved five-minute deadline produce the timeout. The source must have a
trustworthy deadline for this admission check, while Salesforce independently validates the
authoritative deadline and fence. This may time out a request that could have completed quickly;
it must be validated against the approved behavior and latency target.

This approach is not yet a proof: operation/connect/read/lock timeouts, connector-native retries,
event delay, reconciliation and deadline-clock behavior must all have verified upper bounds. If
they cannot be bounded, the conflict requires a user decision and context reconciliation before
approval. The design must not silently drop an already-started required retry, extend the approved
timeout, or allow an old attempt to publish into a newer one. Archive jobs have a separate
long-running lifecycle.

### Archive safety evidence and provisional correction boundaries

| Existing source behavior | Required correction boundary | Evidence and unresolved design work |
| --- | --- | --- |
| `archive-sync-flow.xml` clamps an old or missing deleted-record watermark to 29 days before the run, then passes that start to `salesforce-deleted-record-page-query-process`. | Do not advance a watermark past an unverified deletion gap. Preserve a safe checkpoint, surface an explicit incomplete/reconciliation state, and require a verified resynchronization when Salesforce can no longer cover the gap. | Salesforce documents at most 15 days of `getDeleted()` history, possibly less after purge; `startDate`/`endDate` ignore seconds, the interval must exceed one minute, and `EXCEEDED_ID_LIMIT` is possible. See [getDeleted](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getdeleted.html). The source's 29-day clamp is not evidence that the whole interval is available. |
| The active-record window uses `LastModifiedDate` with `vars.runStartUtc` generated by the local runtime, then advances the watermark to that local time. | Obtain a source-authoritative coverage boundary, capture system-driven and backdated updates, and never advance beyond Salesforce's proven coverage. Keep the approved `LastModifiedDate` field for user-facing date search rather than conflating it with replication progress. | Salesforce documents that `SystemModstamp` can be later than `LastModifiedDate` and that the replication API uses the former when available. It documents `getServerTimestamp()` for synchronization and `getUpdated()` coverage semantics; see [timestamp differences](https://help.salesforce.com/s/articleView?id=000386977&language=en_US&type=1), [getServerTimestamp](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getservertimestamp.html) and [getUpdated](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getupdated.html). Exact connector support, source permissions and bounded ID processing remain unverified. |
| The current deleted-record flow returns `getDeleted()` output, while run finalization can commit the requested run-start watermark. | Track and reconcile authoritative deletion coverage rather than equating a requested end time with completed coverage. Revisit overlapping boundaries idempotently; keep active and deleted progress safe when either fails. | Salesforce says `latestDateCovered` can precede `endDate` and should be used as the next deletion-query start. See [GetDeletedResult](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getdeleted-getdeletedresult.html). Exact connector output and persistent-state migration still require verification. |
| Active-record `For Each` uses a configurable batch size while the contained mapper expects one record. | Ensure every source record is mapped and reconciled as one record; preserve bounded streaming and per-record failure identity. | Confirm the selected connector's page/stream behavior and exact scope structure before specifying the final processor lanes and MUnit cases. |
| The current per-object run lock is cleared during finalization, but a crash before finalization can leave `active_run_id` set. | Define recoverable, fenced run ownership so a crashed run cannot block future runs forever and a stale run cannot later advance state. | The lock lease, authoritative clock, takeover checks and uncertain-write reconciliation are not yet designed. |
| The current SQL upsert overwrites a matching row without comparing source versions. A failed-item replay can overlap a regular run. | Prevent an older replay or delayed source record from replacing a newer committed archive value; preserve correct deletion/restore semantics. | Define supported Salesforce source-version ordering, equal-version handling and SQL transaction behavior before modifying the upsert or replay flows. |
| The current upsert can set `is_soft_deleted=0` while retaining the old deletion timestamp and Task integration-deletion marker. The later soft-delete procedure excludes rows with that marker. | Reconcile a verified restoration and later deletion as distinct source lifecycle events; do not let an old integration marker misclassify a later external deletion. | Define source-version evidence, marker reset and concurrent restore/delete handling without claiming that the current SQL state is authoritative. |
| The current mapper serializes the payload after `objectType` has been added and the Task query requests the nested `What.Type` relationship. | Distinguish approved Salesforce field snapshots from Mule control and relationship-helper values, retaining all approved scalar fields without exposing synthetic fields as source fields. | Specify the final field-by-field projection and validate null/missing behavior before altering the mapper or snapshot schema. |
| End-of-run reconciliation compares aggregate counts, but a matching total does not prove that the correct Salesforce IDs and Task parent relationships were reconciled. | Reconcile the actual expected identity/operation set and relationships, not just totals; report incomplete data when a source identity cannot be verified. | Specify bounded staging, set comparison and source-window races before relying on a successful run or watermark advance. |
| Failed-item replay marks a lock `IN_PROGRESS` but the existing process has failure paths that do not visibly release it. | Give replay claims a finite, recoverable lifecycle; do not unlock another active operator's claim or repeat an uncertain Salesforce deletion without reconciliation. | Specify the SQL transaction, lease/fencing, exhaustion and operator recovery rules before changing procedures or flows. |
| The replay entry flow has no event source or production caller in the authored application, and its business flow checks only that an `operatorToken` string is nonempty. The scheduler is the only authored caller of the main archive process. | Provide a usable, authenticated and authorized local manual archive and selected-item replay mechanism under FR-05 and ERR-05. A nonempty caller-supplied string is not authorization. | The user selected a Salesforce operator page; secure entry, identity verification, job dispatch, permissions and recovery still need design. The scheduler remains stopped during local testing. |
| A Task delete is verified after the operation, but the current flow does not inspect the connector's per-record delete result before checking absence. A missing or inaccessible source record is not by itself proof of a safe prior integration deletion. | Require committed archive and parent reconciliation before a delete; check the exact delete result and distinguish a confirmed integration deletion from external deletion or unknown authority. | Preserve source audit/marker evidence, validate partial and ambiguous connector outcomes, and keep Task deletion disabled in local tests. |
| When Task deletion is disabled, the existing delete flow raises an error rather than classifying an already archived Task as retained in Salesforce. | Permit the approved local no-delete validation mode to archive and reconcile eligible Tasks without performing Salesforce deletion; make the skipped side effect explicit. | Define its run outcome and MUnit assertions without weakening the verification required when deletion is separately enabled. |

If a deletion interval is outside available history or an API limit cannot be safely subdivided,
the provisional plan is to stop advancement and raise a reconciliation issue. A full pull is not,
by itself, proof that each missing archived record was deleted rather than hidden by permissions;
the authoritative comparison and operator resolution remain design blockers. No blind hard-delete
or soft-delete classification is authorized.

### Candidate synchronization coverage and checkpoint design

The following is a design proposal for FR-04, FR-10–FR-15 and ERR-01–ERR-07, not a claim that the
existing flow has these properties:

1. A manual or daily trigger obtains one durable, fenced run identity. Read an authoritative
   Salesforce server timestamp as the intended source boundary, not the laptop clock. Check
   `replicateable`, relevant object access and approved field inventory before starting each
   object's work. Loss of required access is a failure, not evidence that records were deleted.
2. Keep separate per-object **active-change** and **deletion** coverage checkpoints. Do not copy
   the old single watermark into either new checkpoint as though its history were verified.
   Migration requires evidence of the old source window; otherwise mark the object as needing
   reconciliation and do not silently advance it.
3. For an empty initial archive, capture the Salesforce source boundary before scanning active
   records. Stream bounded pages, retain each record's source identity/version, and reconcile
   changes and deletions occurring while the scan runs. A record deleted or purged before its
   contents can be captured is an explicit incomplete/reconciliation case, not a successful
   initial load. A nonempty archive with no reliable checkpoint is not automatically a new,
   empty archive.
4. For subsequent runs, a candidate is Salesforce `getUpdated()` for changed IDs, followed by
   bounded retrieval of the corresponding current source records; use `getDeleted()` separately
   for deletion identities. Persist and process each window's IDs and results in bounded units.
   Deduplicate overlapping windows by object and canonical record ID without treating a missing
   or inaccessible source read as deletion. Handle restored, newly deleted and previously
   integration-deleted Tasks using explicit source and archive evidence.
5. Advance each coverage checkpoint only after its complete source interval and associated SQL
   outcomes are reconciled. Use the returned `latestDateCovered`, not the requested end, as the
   next safe continuation where Salesforce documents it. Overlap boundaries as required by the
   API and process repeated IDs idempotently; if the API reports no forward coverage, a gap,
   an invalid interval or unresolved items, retain the previous safe checkpoint and surface
   the condition. SQL row changes, reconciliation and checkpoint commits require documented
   atomicity and fence checks.
6. Preserve independent active/deletion progress only if doing so cannot mask a failed interval;
   the overall object/run must not be reported fully successful until the approved identity,
   count and parent-relationship checks pass. Recovery must not allow an expired worker to commit
   a checkpoint or overwrite newer source data.

Salesforce documents a maximum 30-day lookback for `getUpdated()` and up to 600,000 returned IDs;
`getDeleted()` has a different, at-most-15-day history that can be shorter. Both use UTC and
document minute-level interpretation of time arguments. See
[getUpdated](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getupdated.html)
and [getDeleted](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getdeleted.html).
Window partitioning must handle these precision and limit rules without assuming a one-second
subdivision is effective. If a valid minimum window still exceeds a safe memory or API limit,
use a verified bounded recovery method or stop with an explicit reconciliation failure; never
skip part of the window. Salesforce says `latestDateCovered` may be delayed by long-running source
transactions; the 24-hour objective remains to be measured, not assumed.

The [12.1 connector reference](https://docs.mulesoft.com/salesforce-connector/12.1/salesforce-connector-reference)
documents Get Updated as returning a Get Updated Result and Get Server Timestamp as returning a UTC
DateTime; the local 12.1.1 plugin JAR contains their implementation classes. The
[GetUpdatedResult reference](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getupdated-getupdatedresult.html)
describes the changed-ID array and `latestDateCovered`. This is evidence for the candidate
operations, not proof of their exact runtime representation, permissions, streaming or bounded
memory. Fetching a whole large ID array and splitting it later does not establish a bounded design.
The connector reference lists connectivity, timeout, insufficient-permission and other errors and
a connectivity reconnection strategy; it does not establish safe business retries or the required
2/4/8-second schedule.

Both replication calls return only records visible to their Salesforce identity. Salesforce's
[getUpdated documentation](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getupdated.html)
states that replication of all organization data needs sufficiently broad visibility; it does not
prove that this integration identity has it. Verify required object, record, field and sharing
coverage with the org owner before claiming the archive is complete, without assuming that a broad
administrator profile is required or granting it by default. Salesforce also documents that a
high-volume delete log can be purged after two hours, even though its maximum history is 15 days.
The daily schedule therefore cannot guarantee that all deletion evidence remains available: a
purged interval must surface as incomplete and require a verified resynchronization, not a silently
advanced checkpoint. See [getDeleted](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getdeleted.html)
and [GetDeletedResult](https://developer.salesforce.com/docs/platform/api/guide/sforce-api-calls-getdeleted-getdeletedresult.html).

#### Deletion coverage and recovery decision

The following narrows the proposed deletion lane; it does not establish that the pinned connector
exposes the SOAP response or faults in these exact shapes. Validate those separately before approval.
Salesforce's documentation says `getDeleted()` respects sharing, can return
`INVALID_REPLICATION_DATE` after the delete log is purged, and returns
`earliestDateAvailable`, `latestDateCovered` and individual IDs with deletion times. It directs
clients to perform a full pull after a purge. Its description of `earliestDateAvailable` does not
by itself prove that an absent record is deleted or how every fault is represented by Mule.

| Condition | Candidate handling | Observable outcome |
| --- | --- | --- |
| Object is not confirmed replicable or the integration identity's required visibility is not established. | Do not treat the replication response as a complete organization-wide deletion inventory. | Mark coverage unverified and block successful checkpoint advancement. |
| Valid deletion response, covered interval and reconciled items. | Preserve the returned coverage metadata and reconcile every returned ID under the current object fence; advance only to a validated `latestDateCovered` in the same fenced checkpoint transaction. | Report the verified covered range, not the requested end time. |
| Invalid replication date, missing or inconsistent coverage metadata, unknown response shape, or a gap that cannot be established as covered. | Preserve the previous safe checkpoint; mark deletion synchronization incomplete and initiate operator-visible reconciliation. Do not retry the same invalid interval as a transient connectivity failure or clamp it forward. | Report a coverage gap, not a successful incremental run. |
| Full source pull following a gap. | Compare identities with the archive only after proving the source inventory is complete for the object's required visibility and the scan boundary. Investigate every archive identity absent from that inventory against authoritative evidence. | Do not automatically soft-delete absent identities or authorize deleted-archive access from absence alone. Keep unresolved identities and the affected recovery state explicit. |
| Complete source inventory or individual state cannot be established. | Retain archive data and checkpoint; require reconciliation rather than guessing that missing records were deleted. | A full pull is a recovery step, not proof that historical deletion evidence has been reconstructed. |

Focused validation must cover a successful empty interval, delayed `latestDateCovered`, invalid
replication date after purge, unavailable or malformed coverage metadata, insufficient visibility,
and a full pull where an archived identity is absent. A later restore or a permission change must
not make a stale deletion marker sufficient for disclosure. These scenarios require isolated tests
and, separately, authorized org evidence; they have not been run.

### Candidate archive and replay processor lanes

These are proposed v1.2 maintenance lanes, not a depiction of the existing XML or verified connector
DSL. Processing scopes, parameters, lease timeouts and error types remain open. The updated canvas
must show each processor in its actual branch/scope; this table alone does not satisfy that gate.

| Step | Flow / processor and scope | Input, condition and outcome |
| --- | --- | --- |
| AS1 | `archive-sync-scheduler-main`: Scheduler `Start daily archive at 02:00 IST` | Independent daily source; stopped for local tests. |
| AS2 | Transform Message `Prepare scheduled run identity` | Allocate correlation and a run identity; do not use the local clock as a source coverage boundary. |
| AS3 | Flow Reference `salesforce-sql-archive-process` | Invoke only the archive process. A manual operator job invokes the same process through its own dispatcher. |
| AP1 | `salesforce-sql-archive-process`: Salesforce Get Server Timestamp [`salesforce-config`] | Retrieve a UTC source timestamp; the operation name is documented, while pinned-runtime behavior remains unverified. |
| AP2 | Transform Message `Prepare archive run context` | Preserve source boundary, run identity, correlation and the ordered Account/Opportunity/Task types. |
| AP3 | DB Stored Procedure `Create or reconcile archive run` [`sql-archive-config`] | Create or reconcile the durable run by its idempotent identity; an ambiguous prior write must not create another run. |
| AP4 | For Each `Synchronize approved object types` | Process one object at a time; the nested scope contains AP5–AP20. |
| AP5 | Set Variable `Preserve archive object type` | Preserve the current object independently of payload changes. |
| AP6 | DB Stored Procedure `Acquire fenced object ownership` [`sql-archive-config`] | Claim object/run ownership or report a conflicting/unknown owner; an expired owner needs safe recovery. |
| AP7 | DB Select `Read verified source checkpoints` [`sql-archive-config`] | Read separate active and deletion coverage and any migration/reconciliation state. |
| AP8 | Choice `Classify initial or incremental source work` | Empty archive with no checkpoint follows AP9; a verified checkpoint follows AP10–AP12; ambiguous pre-existing state fails for reconciliation. |
| AP9 | Flow Reference `salesforce-record-page-query-process` | Initial branch: retrieve bounded active-record pages from the approved field projection, anchored to the source boundary. |
| AP10 | For Each `Process bounded active-change windows` | Incremental branch: process finite, checkpointed windows; window-generation and splitting remain unverified. Its children include AP11–AP12. |
| AP11 | Salesforce Get Updated [`salesforce-config`] | Request changed identities for the selected window; validate coverage and API limits before using the result. The operation name is documented, but pinned-runtime representation and memory behavior are unverified. |
| AP12 | Flow Reference `salesforce-record-page-query-process` | Retrieve current approved records for bounded identity groups; missing, inaccessible or deleted source records require explicit classification. |
| AP13 | For Each `Process one active source record` | Each branch feeds bounded records here or invokes the same shared subflow per record; actual processor placement must preserve streaming and not materialize the full dataset. |
| AP14 | Flow Reference `archive-record-upsert-process` | Map, version-check, commit and reconcile one source record via the shared lane AR1–AR7. No Task deletion is embedded in the shared subflow. |
| AP15 | Choice `Handle reconciled Task` | For a Task with verified committed record/parent state, invoke AP16; a failed reconciliation must not enter the delete flow. |
| AP16 | Flow Reference `salesforce-task-delete-process` | Apply the guarded Task lane TD1–TD8; in local no-delete mode retain the source Task and record that the side effect was skipped. |
| AP17 | DB Stored Procedure `Record active item outcome` [`sql-archive-config`] | Durably record the exact identity, operation and reconciled/retained result under the current object fence. |
| AP18 | Flow Reference `salesforce-deleted-record-page-query-process` | Retrieve deleted identities for a valid window; coverage must be validated before any checkpoint advancement. |
| AP19 | For Each `Reconcile one deleted source identity` | Read current evidence/marker, then classify confirmed external deletion, confirmed integration Task deletion, restored state or unknown. Each database read, Choice and stored-procedure mutation must be shown separately in the final lane. |
| AP20 | DB Stored Procedure `Reconcile and commit safe object coverage` [`sql-archive-config`] | Check exact expected identities, relationships, failures, source coverage and current fence; commit only safe checkpoints or record incomplete/reconciliation state. |
| AP21 | DB Stored Procedure `Finalize archive run` [`sql-archive-config`] | After AP4, record the aggregate terminal state; a local no-delete outcome is explicitly labeled and never claimed as completed Salesforce deletion. |
| AP22 | Transform Message `Prepare archive run outcome` | Return the safe, bounded status and correlation, not Salesforce record values. |
| AP23 | Logger `Log archive run outcome` | Emit only approved safe operational fields; no raw payload, credentials or Task description. |
| AP24 | Ordered object/item error handlers | Persist a safe failure or reconciliation-needed state when possible; propagate when durable failure reporting itself fails. Exact `Try` scope placement and error-type order remain open. |

| Step | Shared archive-record lane | Input and outcome |
| --- | --- | --- |
| AR1 | `archive-record-upsert-process`: Set Variable `Preserve source record identity` | Capture validated source object/ID before mapping so a later mapping error cannot reuse a previous record identity. |
| AR2 | Transform Message `Map approved Salesforce fields` | Build typed values, approved JSON snapshot, relationship and source version; preserve null/missing/empty semantics. |
| AR3 | DB Stored Procedure `Commit version-checked archive record` [`sql-archive-config`] | Atomically upsert/stage under the run fence, preventing an older replay from overwriting newer source state. |
| AR4 | DB Select `Verify committed record and direct parent` [`sql-archive-config`] | Verify the persisted identity/version and required Task parent relationship. |
| AR5 | Choice `Classify archive reconciliation` | Return a verified result, report a stale record requiring safe reconciliation, or raise a failure. No source deletion occurs here. |
| AR6 | Transform Message `Prepare reconciled record result` | Return bounded identity and reconciliation state to the actual caller. |
| AR7 | Ordered error handler | Propagate validation, SQL or unknown-outcome errors to the caller; never fabricate a successful record. |

The shared subflow is justified by actual callers in the initial/incremental archive paths and
selected-item replay. Its SQL transaction and version rule must be identical across those callers;
Task deletion stays in the archive/replay-specific boundary so shared mapping does not introduce a
side effect.

| Step | Task-delete lane | Input and outcome |
| --- | --- | --- |
| TD1 | `salesforce-task-delete-process`: Choice `Check reconciled Task and local delete guard` | Reject an invalid/unreconciled Task. When deletion is disabled, return a documented retained-in-Salesforce outcome without calling Salesforce Delete. |
| TD2 | Set Variable `Preserve verified Task identity` | Preserve the committed Task, parent and fence before payload replacement. |
| TD3 | Salesforce Delete [`salesforce-config`] | Enabled branch only: attempt the exact verified Task deletion. |
| TD4 | Choice `Classify Salesforce delete result` | Inspect the exact per-record response; permanent, partial or ambiguous outcomes fail/reconcile rather than being assumed successful. |
| TD5 | Salesforce Query [`salesforce-config`] | After a confirmed successful delete response, verify the expected source state under the approved identity. |
| TD6 | Choice `Check authoritative deletion evidence` | An unexpected active or unknown source result cannot create an integration-origin marker. |
| TD7 | DB Stored Procedure `Record verified integration deletion` [`sql-archive-config`] | Write the marker only for the matching committed Task/parent and current fence. |
| TD8 | Transform Message `Prepare Task outcome` | Return confirmed deletion or explicit retained/failed state; no record data in logs. |

| Step | Selected-item replay lane | Input and outcome |
| --- | --- | --- |
| RP1 | `archive-failed-item-replay-process`: Choice `Validate authorized replay command` | Require the selected failed item and verified operator context; a nonempty supplied token is not authorization. |
| RP2 | DB Stored Procedure `Claim selected failed item` [`sql-archive-config`] | Obtain a finite fenced replay claim; distinguish missing, busy and unavailable state. |
| RP3 | Salesforce Query All [`salesforce-config`] | Reread only the selected source identity when supported; inaccessible/missing is not proof of deletion. |
| RP4 | Choice `Classify authoritative replay outcome` | Route verified active data to RP5; reconcile evidence-backed deletion separately; send unknown Task deletion or source state for operator review. |
| RP5 | Flow Reference `archive-record-upsert-process` | Reuse the version-checked shared mapping/commit lane without automatically deleting a Task. |
| RP5a | Choice `Check selected Task-delete replay eligibility` | Only an explicitly selected failed Task-delete item with verified current record/parent state and a reconciled prior outcome may enter the Task-delete lane. Local tests retain the no-delete guard. Unknown prior deletion requires reconciliation, not another blind delete. |
| RP5b | Flow Reference `salesforce-task-delete-process` | For an eligible authorized Task-delete replay, apply the same enabled/disabled guard and deletion-evidence checks as TD1–TD8. |
| RP6 | DB Stored Procedure `Finalize fenced replay outcome` [`sql-archive-config`] | Mark only the current claim complete, failed or needing reconciliation; an old owner cannot release a newer claim. |
| RP7 | Ordered error handler | Persist a safe failure/claim outcome where possible; surface an unavailable state store instead of reporting success. |

### Candidate field mapping and identity migration

The sanitized describe evidence recorded in context v1.4 reports 70 Account, 46 Opportunity and
39 Task fields visible to the identity used for that check. The metadata reports two Account
compound `address` values, no binary values and no fields flagged as calculated or encrypted in
that response. Excluding those two compound values leaves **68, 46 and 39 candidate scalar
fields**, respectively, before any additional masked, inaccessible, unsupported or owner-review
exclusions. Individual address components are candidates; exclude a compound value by its actual
type, not merely because a scalar field reports a compound parent. These counts are evidence for
design review, not an approved final field inventory or proof of the archive application's
credentials and caller-specific permissions.

| Source concept | Candidate SQL / retrieval handling | Evidence and unresolved decisions |
| --- | --- | --- |
| Object type and Salesforce `Id` | Use object type plus a validated canonical 18-character Salesforce ID as the archive identity, relationship key, replay identity and cursor tie-breaker. | Existing `BIN2` columns distinguish different byte/case representations; Salesforce says 15-character IDs are case-sensitive and API integrations use 18-character IDs. See [Salesforce ID guidance](https://help.salesforce.com/s/articleView?id=000385066&language=en_US&type=1). Verify supported Salesforce-native normalization and invalid/mismatched IDs before migration; do not generate duplicate rows for the 15- and 18-character forms. |
| `Name` on Account/Opportunity | Preserve the source value in the indexed name column and the approved snapshot. Use the verified case-insensitive search/cursor rules without modifying the original displayed case. | Name is present and non-null in the sanitized describe for these objects; SQL collation, non-ASCII behavior and permission checks still need tests. Task has no `Name` in that evidence. |
| `CreatedDate` | Add a typed UTC creation timestamp for eligible source records and backfill existing rows from validated snapshot data. | The current schema has no typed creation-date column. Missing, invalid or ambiguous historic values must be reported and reconciled; do not silently omit those rows from a purportedly complete creation-date search. |
| `LastModifiedDate` and `SystemModstamp` | Preserve both supported source values in UTC; use `LastModifiedDate` for the approved user-selected last-modified filter and a separately verified source version/coverage mechanism for synchronization. | The current mapper indexes only `LastModifiedDate`. Ordering, equality/tie behavior and deleted/restore conflict resolution remain unverified. |
| Task `WhatId`, `What.Type`, `WhoId` and `AccountId` | Preserve approved source fields in the snapshot and resolve the direct Account/Opportunity parent into typed relationship columns. Store an explicit source/relationship outcome when the parent cannot be established. | The existing query filters on `What.Type` and mapper uses `WhatId`; verify which source relationships meet the approved direct-parent rule, including missing/inaccessible parents and relationship changes. Do not infer direct parentage from an indirect Account association. |
| Other approved scalar values | Preserve supported source field names, types and values in JSON and apply caller-specific field filtering before disclosure. | Keep null, missing, empty, numeric precision, date/time and Unicode distinctions; do not serialize synthetic Mule control fields as Salesforce fields. Source serialization, metadata drift and Apex/SQL type handling need isolated tests. |
| Deleted state | Retain rows and record an evidence-backed source-deletion, integration-deletion, or complete-inventory absence attestation. | A missing result or old SQL marker is not sufficient to classify a parent as currently deleted or authorize SEC-13 access. A complete privileged inventory may attest absence for a permanently purged parent; incomplete visibility, concurrent restoration, and failed attestations remain fail-closed cases. |

Backfill and normalization require a non-destructive migration with counts, uniqueness/collision
checks, reversible metadata changes and a verified backup. A collision, malformed timestamp,
missing field or unprovable deletion state must stop affected migration or search readiness with
an explicit reconciliation report; it must not be silently overwritten. Final field-level
mapping, SQL collation and safe migration are still required before design approval
or technical implementation.

#### Candidate field inventory and representation

The candidate names are the complete **visible field lists** in
[Project Context, section 11](project-context.md#11-assumptions-and-open-items), except the two
compound Account fields `BillingAddress` and `ShippingAddress`. The separately listed names absent
from describe are not candidates. Individual address components remain candidates. This is a
reviewable source allowlist, not proof of the archive app's current identity, object access,
field sensitivity, or authorization to store or disclose all fields. In particular, the candidate
lists include descriptions, contact details and financial fields; masked, encrypted, inaccessible
or otherwise excluded values must not be silently admitted merely because a name appears here.
On 2026-12-28, @Dinesh-A20 confirmed authority to approve these 68 Account, 46 Opportunity and
39 Task candidate field names for local archive storage and authorized retrieval, subject to the
stated exclusions. This approves the source allowlist only; it does not establish current access
for the archive identity, finalize field mappings or authorize Salesforce/SQL changes.

| Object | Candidate count and Salesforce type counts | Review boundary |
| --- | --- | --- |
| Account | 68: boolean 1, currency 1, date 2, datetime 5, double 5, id 1, int 1, phone 2, picklist 16, reference 7, string 22, textarea 3, url 2. | Two compound `address` values excluded; verify the scalar components and current metadata. |
| Opportunity | 46: boolean 7, currency 2, date 2, datetime 6, double 1, id 1, int 3, percent 1, picklist 6, reference 9, string 7, textarea 1. | Confirm sensitive values and current object/field access. |
| Task | 39: boolean 6, combobox 1, date 3, datetime 5, id 1, int 4, picklist 9, reference 7, string 2, textarea 1. | Task descriptions remain excluded from logs regardless of any approved storage/retrieval decision; verify parent relationship and field permissions. |

| Salesforce type | Candidate archive and retrieval representation | Evidence still needed before final mapping |
| --- | --- | --- |
| `id`, `reference` | Preserve each approved Salesforce field under its source API name in the protected JSON snapshot; separately store validated archive and direct-parent identity where applicable. | Canonical 15/18-character handling, allowed reference targets, SQL collation and collisions. |
| `boolean`, `int` | Preserve a JSON boolean or number under the source API name; never use an empty string or zero as a substitute for missing/null. | Source and consumer type/range behavior and SQL/Apex serialization tests. |
| `currency`, `double`, `percent` | Preserve as a JSON number under the source API name without silently rounding or formatting it as a display string. | The recorded inventory lacks precision, scale and transport details. Establish supported numeric bounds and a lossless conversion strategy or explicitly report unsupported values. |
| `date` | Preserve the Salesforce calendar date without a time-zone shift. | Verify source and consumer serialization and nullable/missing handling. |
| `datetime` | Preserve the represented instant in UTC; separately index approved creation and last-modified timestamps after verified conversion. | Precision, UTC offset conversion, invalid historical values and indexed-column backfill. |
| `string`, `textarea`, `phone`, `url`, `picklist`, `combobox` | Preserve the permitted source text and its API field name; render it as data, not executable markup. | Field lengths, Unicode/fragment boundaries, picklist API values, masking, access and storage/heap limits. |

For every type, the final mapping must distinguish null from an absent field and an empty value,
and must document any unsupported field rather than silently dropping it. The sanitized inventory
used here contains field names, type, calculated/encrypted indicators, compound parent, nullability
and filterability, but not all precision, scale or length metadata needed to finish this mapping.
Further metadata/mapping validation remains open; source-allowlist approval is not approval of
the complete mapping or component-level design.

### Initial validation matrix

All scenarios below are **unrun**. MUnit must mock external Salesforce/SQL boundaries but exercise
real internal flow references; Apex/LWC checks must also be isolated from production data.

| Requirement | Design scenario | Required observation |
| --- | --- | --- |
| FR-28–FR-31, SEC-01–SEC-05 | Duplicate request event; publish callback failure; result owner differs; user permission revoked after request. | One logical completion; no archive content in the event; only the currently authorized owner can retrieve a permitted result. |
| FR-29–FR-30 | Request pending after 15 seconds; confirmed failure; listener unavailable vs slow processing. | Retry first reads original state; no duplicate work for pending requests; outage is not inferred solely from delay. |
| FR-40 | Request attempt remains unfinished for five minutes; an old worker finishes after a retry begins. | Report a request timeout, allow a safe retry and reject the stale worker's completion without claiming Mule was down. |
| FR-21, FR-33–FR-37 | Search either/both parent types using case-insensitive literal name and optional inclusive local-date bounds, including a DST transition; no filters. | Correct authorized parents; Task pages on parent open; empty criteria rejected before SQL. |
| FR-38–FR-39 | Page exceeds the delivery budget; one record exceeds a piece budget; repeat or reorder a fragment request. | Every eligible record and permitted field is available through bounded pages/pieces without skips, duplicates, corruption or unauthorized disclosure. |
| FR-41 | Archive data changes after a page is read and before the next continuation. | Reject the affected continuation with a restart instruction rather than returning a silently inconsistent page. |
| DR-18–DR-20 | Read after expiry; cleanup job delayed or failed; excluded Salesforce field appears in metadata. | Expired temporary results remain inaccessible; cleanup does not delete SQL archive rows; exclusions are reported and not silently mapped. |
| FR-05, ERR-05, CON-07 | An unauthorized user submits or inspects an operator command; a permitted operator submits one selected replay or manual run; a privilege is revoked before dispatch. | Unauthorized actions and disclosure are denied; only a verified command may reach the selected operation. Revocation behavior must be demonstrated by the completed design. |
| FR-05, NFR-01, FR-31 | A manual archive command is redelivered, the worker crashes after an ambiguous handoff, or an initial load runs beyond five minutes. | One durable job identity is reconciled, its receipt is not reported as completion, and the retrieval timeout does not terminate an eight-hour archive operation. |
| FR-10–FR-15, ERR-01–ERR-07 | Active batch, long deletion gap, replay failure and verified/unverified Task deletion. | No skipped deletion interval or unsafe watermark advancement; replay lock is recoverable; no Task is deleted before committed reconciliation. |
| FR-10–FR-15, ERR-05–ERR-07 | A stale replay races a newer update; a restored Task is subsequently externally deleted; two different identity sets have the same count. | Newer source data is not overwritten; an old integration-deletion marker does not classify the later external deletion; matching totals alone never authorize checkpoint advancement. |
| FR-05, ERR-05, CON-07 | Replay a failed Task-delete item with the local deletion guard disabled, then classify an ambiguous earlier delete result. | The source Task is retained in local no-delete mode; an ambiguous prior delete does not trigger a blind repeat or a false success marker. |
| FR-10–FR-11, DR-04 | Source time differs from local time; `SystemModstamp` advances without the corresponding `LastModifiedDate`; `latestDateCovered` lags; an overlapping window repeats an ID. | Source coverage rather than local time governs progress; updates are not missed or duplicated, and a delayed/incomplete window cannot advance the safe checkpoint. |
| DR-01, DR-03, DR-10–DR-13 | An identity has 15- and 18-character forms; a historic creation date is missing; a candidate compound or inaccessible field occurs. | Identity normalization cannot create duplicate archive rows; unresolved dates and fields are reported, not silently omitted or invented. |
| NFR-04, NFR-08 | Representative 25-item local page, maximum approved volumes and oversized fields. | Measure end-to-end p95 ≤ 3 seconds on normal data and bounded resource use; a mocked test is not runtime or load evidence. |

### Provisional file and flow inventory

Paths are relative to the project root and describe proposed work only. New files are not
authorized until the exact design is approved. A module is included only for its actual operation,
execution boundary or independent source; the final list may change as blockers are resolved.

| Path / capability | Registered role and callers | Requirement IDs and inclusion rationale | Change |
| --- | --- | --- | --- |
| `src/main/mule/main/main-flow.xml` | Replace the HTTP listener/APIKit routes with `archive-request-event-main`, called by the single Salesforce event source. | FR-07, FR-28–FR-31; primary entry for asynchronous requests. | Change existing |
| `src/main/mule/main/archive-sync-scheduler-flow.xml` | `archive-sync-scheduler-main` delegates the daily trigger to `salesforce-sql-archive-process`. | FR-05, CON-07; independent existing daily source, stopped in local testing. | Preserve source; revise only if needed for approved safety |
| `src/main/mule/main/archive-operator-dispatch-flow.xml` | `archive-operator-dispatch-main` calls the operator job dispatcher. | FR-05, ERR-05; separate, initially stopped source for previously admitted manual jobs. | Proposed new |
| `src/main/mule/implementation/archive-request-execute-flow.xml` | `archive-request-execute-process`, called by the event entry, claims and routes protected requests. | FR-07, FR-28–FR-31; transaction and error boundary shared by actual retrieval/operator calls. | Proposed new |
| `src/main/mule/implementation/archive-operator-request-flow.xml` | `archive-operator-request-process`, called by the request executor, handles authorized status and admission. | FR-05, ERR-04–ERR-05; distinct privileged command boundary. | Proposed new |
| `src/main/mule/implementation/archive-operator-dispatch-flow.xml` | `archive-operator-dispatch-process`, called by the operator dispatcher source, claims and runs a single admitted job. | FR-05, ERR-05, NFR-01; durable long-running execution and recovery boundary. | Proposed new |
| `src/main/mule/implementation/archive-record-fragment-flow.xml` | `archive-record-fragment-process`, called by the request executor for a fragment request. | FR-39, SEC-05; independently authorized bounded record-fragment operation. | Proposed new |
| `src/main/mule/implementation/archive-search-flow.xml`, `archive-get-by-id-flow.xml` | Existing registered search and by-ID processes, called by the request executor. | FR-20–FR-26, FR-33–FR-41; approved distinct retrieval operations. | Change existing |
| `src/main/mule/implementation/archive-sync-flow.xml` and existing Salesforce active/deleted query, Task-delete and failed-item replay flows | Existing archive processes, called by the daily source or admitted operator job. | FR-04–FR-15, ERR-01–ERR-07; preserve real archive/replay behavior while correcting documented safety gaps. | Change affected existing flows |
| `src/main/mule/implementation/common-archive-record-subflows.xml` | Candidate shared `archive-record-upsert-process`, called by active archive processing and selected-item replay. | FR-10–FR-11, ERR-05–ERR-07; share the same source mapping, version guard and committed-record verification without automatically deleting Tasks. | Proposed new; exact name and contract not finalized |
| `src/main/mule/main/archive-failed-item-replay-flow.xml` | Existing `archive-failed-item-replay-main`; currently has no authored source or caller. | ERR-05; assess compatibility before retiring this unused wrapper in favor of the authorized dispatcher. | Candidate retirement, subject to caller verification |
| `src/main/mule/config/salesforce-config.xml`, `sql-archive-config.xml`, `global-config.xml` | Existing connector and property configurations, referenced by the affected flows. | SEC-03–SEC-06, ERR-01; preserve externalized secrets and TLS while verifying operation and recovery support. | Change only where required |
| `src/main/mule/config/http-config.xml`, `api-auth-config.xml`, `implementation/common-auth-subflows.xml`, `src/main/resources/api/archive-api.raml` | Existing synchronous retrieval-only listener, authentication and contract resources. | FR-07; candidate removal only after proving no shared references remain. | Candidate retirement |
| `mule-artifact.json` | Explicit Mule module list and secure property references. | FR-07, SEC-03–SEC-04; update entries atomically with approved module changes. | Change existing |
| `src/main/resources/dwl/` | Existing source and retrieval mappings, plus only mappings needed by the approved operations. | DR-01–DR-20, SEC-05; preserve values, validation and field filtering. | Change affected existing mappings; new names not finalized |
| `src/main/resources/sql/001-create-archive-schema.sql`, `002-archive-procedures.sql`, and a separately versioned migration | Baseline schema/procedures and non-destructive upgrade for existing local SQL data. | DR-01–DR-20, FR-10–FR-15, FR-41; preserve existing archive rows and support verified migration/rollback. | Review baseline; propose new migration |
| `src/test/munit/archive-orchestration-test-suite.xml`, `archive-retrieval-test-suite.xml` | Existing orchestration and retrieval suites. | FR-05, FR-07, ERR-01–ERR-11; exercise actual internal references with external systems mocked. | Change and add only required tests |
| Salesforce-specific source subfolder | LWC reader and operator page, Apex controllers/services, Platform Event and protected-state metadata, permissions, cleanup and isolated tests. | FR-25–FR-32, SEC-01–SEC-05; Salesforce presentation and protection boundary. | Proposed new; exact package paths and metadata/API version unresolved |
| `README.md`, `RUNBOOK.md`, `IMPLEMENTATION-STATUS.md`, project CI workflow | Setup, local operations, current status and build/test evidence. | DEP-01–DEP-05, NFR-09; describe the approved implementation and distinguish isolated from live evidence. | Update after implementation or for nontechnical status correction |

### Maintenance impact and rollback

| Existing file / capability | Proposed impact | Required regression or rollback evidence |
| --- | --- | --- |
| `src/main/mule/main/main-flow.xml`, `config/http-config.xml`, `config/api-auth-config.xml`, `implementation/common-auth-subflows.xml`, `src/main/resources/api/archive-api.raml` | Retire the existing synchronous retrieval listener, routes and their exclusively used authentication/configuration resources as required by FR-07; do not introduce a public Mule event endpoint. | Confirm no remaining callers or shared uses before removing anything; reconcile explicit Mule config lists and run packaging and MUnit. Restoring the old HTTP interface is rollback only and requires re-establishing its prior approved security controls. |
| `implementation/archive-search-flow.xml`, `archive-get-by-id-flow.xml`, associated DataWeave and retrieval MUnit | Replace HTTP-attribute assumptions with validated claimed event requests; add user-authorized, size-bounded search, by-Id and Task/fragment continuation. | Exercise real internal flow references and contract outcomes, duplicate delivery, authorized filtering, pagination, fragments and errors. |
| `implementation/archive-sync-flow.xml`, `salesforce-deleted-record-query-flow.xml`, `archive-failed-item-replay-flow.xml`, `salesforce-task-delete-flow.xml`, SQL procedures and orchestration MUnit | Reconcile source against the approved archive requirements and the safety issues above; keep scheduler stopped and Task deletion disabled during local tests. | Verify per-record batches, complete deletion coverage, no unsafe watermark advancement, lock recovery and deletion reconciliation. No SQL or Salesforce write is authorized by this design approval. |
| `src/main/resources/sql/001-create-archive-schema.sql` and migration/procedure resources | Design a non-destructive creation-date backfill, search indexing and archive-revision mechanism. Do not silently drop prior archive rows or reinterpret incompatible JSON. | Validate backfill and rollback on isolated synthetic data, restore a database backup on failed migration, and prove that any rollback does not erase archive records. Actual database migration requires separate authorization. |
| Salesforce-specific source subfolder and Mule event entry/orchestration modules | Add the LWC, Apex, event and protected-state components after exact LLD approval. Deployment to an org is a separate action. | Isolated Apex/LWC checks and MUnit first; deployment, permissions, quotas, live connectivity and synthetic-record boundaries require explicit authorization and separate evidence. |

Rollback must stop the new event subscription and prevent concurrent processing before reverting
application and Salesforce changes. Preserve SQL archive data, replay/checkpoint state, pending
request ownership and existing user work; reconcile in-flight attempts rather than assuming an
event can be replayed after its retention window. A concrete versioned rollback sequence and
handling of already-created Salesforce temporary records remain to be designed.

Candidate local rollback order, subject to the final component and migration design:

1. An authorized operator disables new archive/replay admission and retrieval requests, then stops
   the dispatcher and event source without enabling the daily scheduler or Task deletion.
2. Record the deployed artifact, Salesforce metadata and SQL migration versions and a bounded
   inventory of queued, running and unknown requests/jobs. Fence old workers, wait for or explicitly
   reconcile any in-flight side effect, and do not infer that a timed-out Task delete failed.
3. Preserve a verified SQL backup and migration ledger. Compare live archive/checkpoint changes to
   the backup before any restore; restoring an old database over newer archive data is not an
   acceptable default rollback. Apply only a reviewed reverse migration that preserves compatible
   records and checkpoints, or halt and escalate if no lossless reversal exists.
4. Revert the Mule and Salesforce versions as a compatible pair only after reconciling protected
   request/job state. Retain protected Salesforce temporary records under their existing access
   and expiry rules until an authorized cleanup; do not make expired records accessible or delete
   SQL archive data as temporary-state cleanup.
5. Keep the historical HTTP retrieval interface disabled unless its security and operational
   controls are separately restored, verified and authorized. Rollback does not approve an
   unauthenticated or otherwise unsafe endpoint.
6. With isolated, synthetic data and separate authorization for live activity, verify startup,
   expected source state, identity/permission checks and a bounded recovery scenario. Publish the
   actual outcome and unresolved reconciliation items; do not call the rollback successful based
   only on artifact deployment.

The exact scripts, dependency versions, data reconciliation procedure, ownership and recovery
time remain open. No rollback, database restore or deployment is authorized by this design approval.

## Evidence and remaining validation gates

| Item | Evidence or unresolved work | Gate |
| --- | --- | --- |
| Event replay | One Replay Channel Listener owns the channel; persistent replay state is connector-owned, while protected request, attempt, batch and piece keys provide logical duplicate protection. Failed work is not acknowledged as complete without a durable terminal outcome. | Post-approval MUnit/build validation must prove the pinned source DSL, redelivery and restart behavior. A missing event beyond 72 hours follows explicit operator reconciliation, not silent success. |
| Event publication | Protected request state is committed before event publication. Queue acceptance, callback success/failure and Mule's claim are reconciled by event UUID, attempt and batch generation under state locking. | Implement callback and late-callback fencing exactly as specified; validate in isolated Salesforce tests after approval. |
| Notification UI | A completion event is a signal only. The status-read fallback remains authoritative when `empApi` is unavailable, disconnected or limited to a one-user browser channel. | Validate LWC behavior in the target browser during separately authorized UI testing. |
| Identity and fields | The approved source allowlist is fixed for local implementation. Missing, masked, encrypted, inaccessible or unsupported values are reported and fail or degrade only according to their approved field rule. | The actual Mule JWT identity, object visibility and org field capabilities must be validated after approval; the separate test identity is not proof. |
| Protected data and state | Salesforce protected request/result state, claims, fences, bounded pieces, 15-minute result expiry and asynchronous cleanup are the selected owners. SQL owns archive and operator-job state. Mule Object Store is used only by the Replay Channel Listener connector as its replay store, not by application business state. | Final metadata names and exact Apex contracts are implementation details constrained by this design. |
| Result size | Pages and records are bounded before protected Salesforce storage. Oversized fields use ordered, independently authorized fragments; SQL must limit extracted Unicode characters rather than materialize an unchecked document in Mule. | Post-approval tests must verify org heap, Apex field capacity, SQL JSON behavior and surrogate-pair boundaries. |
| Paging and authorization | Candidate SQL batches use stable revision/cursor metadata. Salesforce user-context Apex removes unauthorized candidates and queues bounded continuation only until the authorized page is complete. Revision changes force a restart instruction. | Post-approval MUnit and Apex tests must prove no skips, duplicates or disclosure. |
| Outage detection | A pending request does not prove Mule is unavailable. The five-minute deadline, explicit terminal Salesforce state and scheduled recovery are the selected status evidence. A delayed notification alone is not an outage. | Post-approval runtime tests verify status, timeout and recovery presentation. |
| Existing archive safety | Implementation must correct grouped-record mapping, source-authoritative coverage, per-identity version ordering, replay fencing, Task-delete reconciliation and identity-set comparison while preserving the approved source. | These are required implementation changes, not optional follow-up work. |
| Runtime and SQL TLS | The pinned Mule runtime is 4.9.4; earlier mocked MUnit evidence used 4.13.0. On 2026-12-28, the user confirmed SQL configuration is complete after an earlier certificate-verified connection failed. | Run a fresh authorized read-only SQL check to verify authentication, hostname/certificate trust, schema visibility and required grants before claiming live readiness. |
| Retry budget | ERR-01 has one retry owner per eligible failure class: native reconnection for its supported connection errors, or one bounded application retry branch for the classified transient operation error. Unknown writes reconcile before retry. | The implementation must compile against supported connector attributes and assert a maximum of three delays at 2/4/8 seconds without nested amplification. |
| Canvas and preview | The historical v1.2 event, retrieval, operator, archive, Task-delete and replay canvas is preserved at `docs/flow-design-studio-canvas-v1.2.svg`; v1.1 is preserved at `docs/flow-design-studio-canvas-v1.1.svg`. | XML parsing, relative links, component presence and browser rendering passed on 2026-12-28 for the then-current v1.2 canvas. |

On 2026-12-28 the user authorized bounded, read-only Salesforce and local SQL checks. The archive
project's Salesforce JWT property values were unresolved in this shell and its VS Code launch
configuration, so no Salesforce authentication or metadata request was attempted. This does not
establish what may be configured separately inside Anypoint Studio. The configured local SQL TCP
port accepted a connection, but a Windows-authenticated SQL metadata attempt timed out; a second
client reported TLS/SSL-related failure. The database metadata query did not succeed. Neither
result proves that the configured Mule SQL identity works, nor does the second client's sanitized
error conclusively identify the certificate cause. Certificate verification remained enabled;
no credential values were requested from the user or displayed, and no business records,
SQL changes or Salesforce writes were requested.

The v1.2 connector canvas has replaced the historical canvas at the project root. The historical
v1.1 illustration is preserved in `docs/flow-design-studio-canvas-v1.1.svg` for approval history.
Final handoff still requires target-preview verification and explicit approval of this exact design.

---

# Historical baseline - Low-Level Flow Design v1.1

## 1. Control and scope

| Field | Value |
| --- | --- |
| Design version | 1.1 |
| Status | Approved |
| Approved effective context version | 1.0, approved 2026-12-18 by @Dinesh-A20 |
| Requirement IDs / acceptance IDs | BO-01–BO-03; FR-01–FR-26; DR-01–DR-17; ERR-01–ERR-11; NFR-01–NFR-09; SEC-01–SEC-11; DEP-01–DEP-06; CON-01–CON-06; AC-01–AC-17 |
| Mode | New application; local release-1 implementation |
| Source baseline | No existing application; repository accelerator standards and approved questionnaire responses |
| Prepared / updated on | 2026-12-18 |
| Approved by / on | @Dinesh-A20 / 2026-12-18 |

Revision 1.1 addresses the version-1.0 review without changing the approved business scope:
deleted-record discovery, failed-item replay, Task deletion verification, watermark and end-of-run
reconciliation, caller authorization, Task pagination, connector-level retry behavior, and explicit
entry/test coverage.

This is design documentation only. It does not authorize executable Mule generation, live testing,
deployment, commits, or publication.

## 2. Boundaries and end-to-end design

The application has two independently owned entry patterns:

1. A daily Scheduler at 02:00 IST invokes a bounded, paged synchronization process. Salesforce is
   authoritative for current Account, Opportunity, and directly related Task data. SQL Server is
   authoritative for the archive snapshot, soft-delete state, reconciliation, failed-item replay,
   and synchronization watermark.
2. A thin HTTP/APIKit listener serves authorized Salesforce Apex retrieval requests. Apex authenticates
   through a Named Credential, and the Mule service returns only the approved Account, Opportunity,
   and Task field projection from SQL.

The LWC and Apex controller are consumers. Release 1 does not generate the Salesforce UI unless a
later delta explicitly adds it. No write-back or restore route exists.

```mermaid
flowchart TD
  S[Scheduler 02:00 IST] --> A[archive-sync-scheduler-main]
  A --> B[salesforce-sql-archive-process]
  B --> C[Read or initialize SQL sync state]
  C --> D[Query active and deleted records in bounded pages]
  D --> E[Stage run identities and map each record to SQL]
  E --> F[SQL upsert in finite transaction]
  F --> G{Commit and reconciliation passed?}
  G -->|No| H[Persist failed item and warning status]
  G -->|Yes, eligible verified Task| I[Delete Task in Salesforce]
  G -->|Yes, Account or Opportunity| J[Continue next item]
  I --> K{Authoritative absence verified?}
  K -->|No or unknown| H
  K -->|Yes| J
  J --> L[End-of-run ID and relationship reconciliation]
  L --> M2{Complete and reconciled?}
  M2 -->|Yes| M3[Commit candidate watermark]
  M2 -->|No| H
  H --> M[Retain prior watermark and persist replayable failures]
  M3 --> M4[Completed run summary]

  X[Authorized Apex request] --> N[main-flow HTTP listener and APIKit]
  N --> O{Route}
  O -->|GET by Id| P[archive-get-by-id-process]
  O -->|GET search| Q[archive-search-process]
  P --> R[SQL select parent and paged related Tasks]
  Q --> S2[SQL paged search]
  R --> T[Transform approved API response]
  S2 --> T
  T --> U[200 with data, or 200 empty items and no-record message]
```

### Deleted-record interpretation

Active-record query and deleted-record discovery are separate Salesforce system operations.
A deleted record is not assumed to have been deleted by this integration.

- A Task deleted by this integration first receives a SQL `archive_delete_verified_at` marker and a
  matching `initiated_by = INTEGRATION` audit value after Salesforce absence is verified.
- A later deleted-record page retains such a Task as an active archive item when the marker matches.
- An externally deleted Account, Opportunity, or Task without that verified marker is soft-deleted
  in SQL and is never hard-deleted.
- A disagreement between the deleted-record page and marker classification is a failed item for
  review. No delete marker or watermark advance is inferred from the disagreement.

This implements the approved distinction between FR-12 and FR-13 without adding a business rule.

### API-led ownership

The local release is represented by one deployable `salesforce-sql-archive-api`, because splitting
layers into separately deployed applications would add unsupported networking and operational
overhead without another consumer or reusable system boundary. Inside that deployable:

- Retrieval is the Experience-facing capability and exposes a Salesforce-consumer contract.
- Archive orchestration is a Process capability and owns run/reconciliation semantics.
- Salesforce and SQL connector access are System capabilities isolated in connector/configuration
  modules and do not expose vendor models to the retrieval contract.
- If additional consumers, promotion environments, or independent scaling are approved, the
  capabilities can be extracted into separate applications under a later design revision.

### Anypoint Studio-style connector canvas

The view below is a Studio-style illustration of planned connector/processors, not an actual
screenshot or verified Studio import.

![Historical Studio-style connector and processor canvas for approved v1.1](docs/flow-design-studio-canvas-v1.1.svg)

[Open the historical full-size Studio-style canvas](docs/flow-design-studio-canvas-v1.1.svg)

Legend: blue = source/connector boundary; green = core/EE processor; gold = scope/branch; red = error
or failure outcome. Arrows preserve registered flow references and ordered processing. The SVG is
self-contained and has no scripts, external resources, credentials, or executable content.

Text lane fallback:

```text
Scheduler entry
  Scheduler -> Set variables: run context -> Flow Reference: salesforce-sql-archive-process

Archive process
  Set payload/variables -> DB Select watermark
    -> Flow Reference: salesforce-deleted-record-page-query-process
    -> Try
       -> Flow Reference: salesforce-record-page-query-process
       -> For Each page/record
          -> Transform Salesforce record
          -> DB stage source Id for run reconciliation
          -> DB upsert archive record
          -> Choice: reconciliation passed?
             YES Task -> Flow Reference: salesforce-task-delete-process
             NO / uncertain -> DB insert failed item
       -> DB update run summary
    -> DB end-of-run reconciliation
    -> Choice complete? -> commit candidate watermark / retain prior watermark
    -> Logger: run completion
  On Error Continue -> Logger -> DB record failed run -> Rethrow to Scheduler/alert adapter

Salesforce query subflow
  Salesforce Query/Query More [salesforce-config] -> Choice page empty? -> Return approved page

Task deletion subflow
  Salesforce Delete Task [salesforce-config] -> Salesforce Query verification by Id
  -> Choice absent? -> DB persist verified deletion marker; otherwise failed-item branch

Failed-item replay entry and process
  Authorized local operator invocation -> DB select and lock one failed item
  -> Re-read source/deletion authority -> reuse normal operation/reconcile branches
  -> Choice verified? -> mark replayed / retain open failure

HTTP entry and router
  HTTP Listener [http-listener-config] -> APIKit Router [archive-api-config]
  GET routes -> Flow Reference: archive-get-by-id-process / archive-search-process
  Router errors -> named error handler

Get-by-Id process
  Validate OAuth service token + path + Task pagination -> DB Select parent -> Choice found?
    NO -> Transform empty 200 response
    YES -> DB Select paged Tasks -> Transform API response

Search process
  Validate OAuth service token + filters/parent pagination -> DB Select paged matching records
  -> Transform parent summaries; selected item is fetched by Id for paged Tasks

Shared API error handler
  Request validation -> 400
  Unauthorized/forbidden -> 401/403
  DB/connector timeout -> 500/503 stable error
```

## 3. Connector and processor inventory

Versions are pinned from the accelerator runtime baseline and locally cached artifacts. Runtime
operation-level connector schemas are still to be compiled and validated during implementation.
The approved design does not claim live connector or external-system validation.

| ID | External connector / core or EE processor | Pinned version | Source or operation | Config reference | Requirement IDs | Support evidence |
| --- | --- | --- | --- | --- | --- | --- |
| C-01 | Mule runtime | 4.9.4 | Scheduler and core flows | N/A | FR-04, FR-05, NFR-01–NFR-03 | Accelerator template `templates/mule-project/pom.xml` |
| C-02 | Salesforce Connector | 12.1.1 | Query, Query More, QueryAll/delete discovery if emitted by the compiled schema, Query by Id, Delete | `salesforce-config` | FR-01, FR-08, FR-10, FR-12–FR-13, ERR-01, SEC-03 | Artifact cached locally with `QueryAll` class evidence; XML operation/attributes and deleted-record result semantics require compile-time verification before generation |
| C-03 | Database Connector | 1.16.8 | Select, Insert, Bulk Insert/Update, Stored Procedure where DDL design requires | `sql-archive-config` | FR-03, FR-06, DR-10, ERR-02–ERR-07 | Connector artifact cached locally; final SQL statements constrained by DDL approval |
| C-04 | Microsoft SQL Server JDBC Driver | 12.6.1.jre11 | Microsoft SQL Server connectivity | `sql-archive-config` | FR-03, SEC-04, SEC-06 | Driver artifact cached locally |
| C-05 | HTTP Connector | 1.12.4 | HTTPS Listener | `http-listener-config` | FR-07, FR-20–FR-26, SEC-01–SEC-06 | Connector artifact cached locally |
| C-06 | APIKit router | Runtime-provided module, version resolved with runtime-compatible dependencies | Validate/route RAML | `archive-api-config` | FR-20–FR-24, ERR-10 | Contract operation to be generated and built from approved RAML |
| P-01 | Mule Core Flow Reference | N/A | Invoke registered flow/subflow | N/A | FR-05, FR-07 | Mandatory modular orchestration boundary |
| P-02 | Mule Core Scheduler | N/A | Poll daily at configured time | N/A | FR-05, NFR-03 | Time zone `Asia/Kolkata` externalized |
| P-03 | Mule Core Try | N/A | Localize connector transaction/error scope | N/A | ERR-03–ERR-06 | Scope contains individually listed operations |
| P-04 | Mule Core For Each | N/A | Process bounded page batches and collect per-record outcomes | N/A | NFR-08, ERR-03 | Batch size bounded in configuration |
| P-05 | Mule Core Choice | N/A | Branch on found/empty, object type, Task eligibility, commit/reconcile state | N/A | FR-08, FR-15, FR-20–FR-24 | Exact conditions defined below |
| P-06 | Mule EE Transform Message | N/A | Field projection, JSON overflow, API response, normalized errors | N/A | DR-10–DR-17, SEC-09 | DataWeave 2.0 |
| P-07 | Mule Core Logger | N/A | Start, page, warning, completion, and failure events | N/A | NFR-09, SEC-09 | Multi-line presentation/collector compatibility to be runtime-verified |
| P-08 | Set Variable / Set Payload | N/A | Preserve run, watermark, parent, batch, and page context | N/A | ERR-04, ERR-07 | No unbounded source payload retained in variables |
| P-09 | Mule Core Until Successful / Try | N/A | One operation-specific retry boundary only for errors outside connector reconnection | N/A | ERR-01 | Must not wrap native reconnect errors; nested retries prohibited |

Secure property placeholders:

- `salesforce.secure.jwt.private-key-reference`
- `salesforce.secure.jwt.client-id`
- `sql.secure.archive.username`
- `sql.secure.archive.password`
- `archive.secure.api.client-id`
- `archive.secure.api.client-secret`

Names identify secret locations only; values and production hostnames must never be in the repository.

Retry ownership is classified before execution:

- Native connector reconnection owns eligible connection-establishment failures.
- A finite application retry scope owns only separately classified transient operation failures, such
  as throttle, deadlock, or known 5xx/timeouts after a connection exists.
- A connector operation never has both mechanisms for the same failure class. There is no nested
  `Until Successful` around a natively retried operation.
- The approved three retries with 2/4/8-second delays apply once to the owning mechanism. The
  implementation will compile-verify supported reconnection attributes before coding.

## 4. Per-flow component sequence

### `archive-sync-scheduler-main`

Caller/source: configured Scheduler in `src/main/mule/main/archive-sync-scheduler-flow.xml`.
Responsibility: initialize run metadata and delegate once. Requirement IDs: FR-04–FR-05,
NFR-03, NFR-09.

| Step | Connector operation / processor | Input and media type | Variables / target changes | Condition or transformation | Output / side effect | Next / error scope |
| --- | --- | --- | --- | --- | --- | --- |
| S1 | Scheduler | Trigger event; no body | Set `runId`, correlation and scheduled UTC instant | Fixed daily 02:00 IST expression | One run event | S2 |
| S2 | Set Variables | Trigger | Capture only bounded run context | Disallow overlapping run if supported by state/status lock | Variables | S3 |
| S3 | Flow Reference `salesforce-sql-archive-process` | Run context | Event survives call | None | Run summary | Logger, then terminate |
| S4 | Logger `Log archive run accepted` | Summary | None | Allowlisted metrics only | Structured run event | End |

### `salesforce-sql-archive-process`

Caller: `archive-sync-scheduler-main`; file `implementation/archive-sync-flow.xml`.
Requirement IDs: FR-10–FR-15, ERR-01–ERR-09, NFR-01–NFR-08.

| Step | Connector operation / processor | Input and media type | Variables / target changes | Condition or transformation | Output / side effect | Next / error scope |
| --- | --- | --- | --- | --- | --- | --- |
| A1 | DB Select sync state | Run context | Per-object `committedWatermark`, candidate `runStartUtc`, cursor and active-run lock | Select SQL-owned state row; reject overlapping active run | Watermark or initial-load flag | A2 |
| A2 | DB Insert/Update run header | Run context | `runId` | Set `RUNNING`, start time | Durable run header | Try A3–A9 |
| A3 | Flow Reference `salesforce-record-page-query-process` | Object type, committed watermark, `runStartUtc`, page cursor | `activePage` | Query active records in `(watermark, runStartUtc]` | Page and next cursor | A4 |
| A3D | Flow Reference `salesforce-deleted-record-page-query-process` | Object type, committed watermark, `runStartUtc`, delete cursor | `deletedPage` | Query the matching deleted-record window and classify marker origin | Deleted page and next cursor | A4 |
| A4 | For Each bounded page batch | Java/DataWeave collection, max batch size property | Per-item variables | Parent records before Tasks when a new parent relationship is possible | One outcome per item | A5 |
| A5 | Transform `salesforce-to-archive-record.dwl` | Salesforce JSON-like object | Preserve `objectType` + `salesforceId` | Typed core mapping plus JSON overflow; unsupported fields reported | SQL command parameters | Try A6 |
| A5S | DB stage run item | Object type, Salesforce Id, expected operation | `archive_run_item` | One staged row per encountered source identity before mutation | Reconciliation identity | A6 |
| A6 | DB upsert | Typed params and JSON | No target replacement | SQL merge on object type plus Id; transaction per bounded batch/item policy | Commit state and updated timestamp | A7 or record error |
| A7 | DB reconciliation select | Archive identity and relationship | Reconcile result | Confirm expected row, fields, and valid parent relationship | Verified / not verified | A8 |
| A8 | Choice Task eligible for deletion? | Verified result | Preserve Task Id | `objectType == Task && verified && archived parent valid` | Task branch or continue | D1 or A9 |
| A9 | DB update run counts | Per-item outcome | Metrics variables | Count success, failed, skipped, deleted | Run summary | Next cursor / completion |
| A10 | DB end-of-run reconciliation | Staged identities, archive rows, markers and failed items | Candidate metrics | Compare staged, committed, soft-deleted, integration-deleted and failed identities; verify relationships | Complete or warning | A11 |
| A11 | Choice fully reconciled? | Reconciliation result | Preserve committed watermark | Every source identity is resolved and no failed/unclassified item remains for the window | Commit or retain watermark | A12 |
| A12 | DB commit watermark and run status | Candidate + result | `completedWatermark` | Advance to `runStartUtc` only after a complete result; otherwise retain the prior watermark | SQL-state outcome | A14 |
| A13 | DB failed-item insert/update | Exhausted item and bounded category | Preserve run, correlation, operation and target watermark | Unique `(runId, objectType, sourceId, operation)`; no raw payload/SQL detail | Durable failed item | Continue valid items |
| A14 | Logger `Log archive run completion` | Run summary | None | `SUCCESS` only when reconciled; otherwise `WARNING` with failed count | Bounded completion event | End |

The committed watermark advances only after both active and deleted-record windows finish and
end-of-run reconciliation is complete. A warning leaves the committed watermark unchanged, so the
next run may revisit committed records; the object-type/Id upsert makes this safe. Page cursors are
run-local diagnostics, not committed watermarks. SQL state is never claimed to be exactly-once atomic
with Salesforce Task deletion.

### `salesforce-record-page-query-process`

Caller: `salesforce-sql-archive-process`. Requirement IDs: FR-01, FR-10, DR-11–DR-17.

| Step | Connector operation / processor | Input | Variables / target changes | Condition | Output / side effect | Next / error scope |
| --- | --- | --- | --- | --- | --- | --- |
| Q1 | Salesforce Query | SOQL built from approved field inventory | Preserve cursor/object type | Full-load or `LastModifiedDate > watermark`; page size bounded | Page payload | Q2 |
| Q2 | Choice page empty? | Salesforce page | None | Empty versus records | Approved page or terminal result | Return / query-more |
| Q3 | Salesforce Query More, only if connector exposes it for the selected operation | Page locator | Cursor target updated | Next page locator present | Next page | Q2 |
| Q4 | Field-capability validation | Page metadata plus field inventory | Unsupported field report target | Disallowed or inaccessible values | Approved records and visible unsupported report | Return / failure |

The final SOQL field list is generated from an approved metadata inventory. Formula, compound,
binary, or unsupported fields are not guessed in the design-to-code transition.

### `salesforce-deleted-record-page-query-process`

Caller: `salesforce-sql-archive-process`. Requirement IDs: FR-12–FR-13, ERR-06–ERR-07.

| Step | Operation / processor | Input | Variables / target | Condition / rule | Output / side effect | Next |
| --- | --- | --- | --- | --- | --- | --- |
| X1 | Salesforce QueryAll/delete-discovery operation | Object type, committed watermark, `runStartUtc` | Deleted cursor | Only the compiled, verified deleted-record query syntax; bounded page | Deleted-record page | X2 |
| X2 | DB Select deletion marker | Deleted-record Ids | Marker target | Bulk lookup, not one query per record | Integration-origin marker or absent/inconsistent | X3 |
| X3 | Choice classify deletion | Source deletion plus SQL marker | None | Verified integration Task stays active; no marker means soft-delete; disagreement fails | `RETAIN_ACTIVE`, `SOFT_DELETE`, or failed | X4 / failed item |
| X4 | DB stage and apply archive deletion state | Classification | None | Preserve integration marker; external deletion sets `is_soft_deleted` and time | Reconciled archive state | Return |

The exact Salesforce query form is an implementation-blocking connector compile check. If QueryAll
does not expose the required operation or result semantics for version 12.1.1, design work returns
for revision before code generation; the design does not silently substitute another API contract.

### `salesforce-task-delete-process`

Caller: archive process only after archive reconciliation. Requirement IDs: FR-08, FR-13–FR-15,
ERR-01, ERR-06, AC-04–AC-05.

| Step | Connector operation / processor | Input | Variables / target changes | Condition | Output / side effect | Next / error scope |
| --- | --- | --- | --- | --- | --- | --- |
| D1 | Salesforce Delete | Verified Task Salesforce Id | Preserve archive verification result | Task only; no Account/Opportunity branch | Salesforce delete side effect | D2 |
| D2 | Salesforce Query by Task Id | Task Id | None | Check authoritative source absence | Empty or record | D3 |
| D3 | Choice deletion verified? | Query result | Outcome target | Empty means deleted; record means uncertain/failure | Verified deletion outcome | Success / failed item |
| D4 | DB transaction: persist verified deletion marker and count | Verified outcome | Run and Task Id | Set `archive_delete_verified_at`, `initiated_by = INTEGRATION`, and run outcome atomically in SQL | Durable origin marker | Return to A9 |

If D2 times out, D3 is not evaluated and no marker is written. Replay first reconciles authoritative
absence before considering another Delete call.

### `archive-failed-item-replay-main` and `archive-failed-item-replay-process`

Local entry: an authorized operator invokes `archive-failed-item-replay-main` through the local
Mule Studio/runtime control path with a failed-item Id. This is a real operational entry, not an HTTP
test endpoint. Requirement IDs: ERR-04–ERR-05, AC-08. A production invocation mechanism is deferred
with the approved production boundary.

The entry sets a replay correlation Id and flow-references the process. The process locks one eligible
item, reads its operation type (`ACTIVE_QUERY`, `SOFT_DELETE`, `ARCHIVE_UPSERT`, `TASK_DELETE`), and
uses the same system/reconciliation flows as normal synchronization. It does not replay a stored raw
payload as source authority; it re-reads the current Salesforce record or authoritative deletion
state.

| Replay state | Behavior | Terminal rule |
| --- | --- | --- |
| `OPEN` | Select and lock one item; increment attempt count | Remains open on uncertain outcome |
| `IN_PROGRESS` | Re-read, execute one bounded idempotent branch, and reconcile | Concurrent replay cannot acquire the same lock |
| `REPLAYED` | Matching archive/reconciliation state verified | Terminal with audit timestamp |
| `PERMANENT` | Validation/authorization cannot be repaired by technical replay | Terminal reason; never silently succeeds |

### `main-flow`

Caller: HTTP Listener and APIKit. Responsibility: own one HTTPS listener, router, and all generated
APIKit route flows. Files stay together in `src/main/mule/main/main-flow.xml`.

Registered route flows:

- `get:\archive\(salesforceObject)\(salesforceId):archive-api-config`
- `get:\archive\(salesforceObject):archive-api-config`

Each route only validates route-level context and invokes one business flow; APIKit error routing
uses `common-error-handlers.xml`.

### `archive-get-by-id-process`

Caller: APIKit by-Id route. Requirement IDs: FR-20–FR-26, SEC-01–SEC-09, NFR-04–NFR-05.

| Step | Connector operation / processor | Input and media type | Variables / target changes | Condition | Output / side effect | Next |
| --- | --- | --- | --- | --- | --- | --- |
| G1 | Validate service authorization and request | OAuth token plus path/query semantics | `objectType`, `salesforceId`, `taskPage`, `taskPageSize` | Valid service client; object type, Id syntax, Task page bounds, supported sort | Authorized valid request | G2 |
| G2 | DB Select parent | Parameters | Parent target | Allowed projection only | Parent or none | G3 |
| G3 | Choice found? | Parent result | None | `size == 0` | Empty response or Tasks query | G4 / G5 |
| G4 | Transform empty response | No DB match | None | Fixed message | `200 application/json` empty items | End |
| G5 | DB Select paged Tasks | Parent object type/Id, `taskPage`, `taskPageSize <= 100` | One bounded Task page target | Direct relationship, approved soft-delete visibility, stable Task modified time/Id order | Task page metadata plus results | G6 |
| G6 | Transform API response | Parent plus Task page | None | Apply field allowlist; no raw JSON leakage | `200 application/json` contract | End |

### `archive-search-process`

Caller: APIKit search route. Requirement IDs: FR-21–FR-26, NFR-04–NFR-05. Search returns parent
summaries; selecting a result calls the by-Id endpoint to obtain explicitly paged Tasks.

| Step | Connector operation / processor | Input and media type | Variables / target changes | Condition | Output / side effect | Next |
| --- | --- | --- | --- | --- | --- | --- |
| R1 | Validate filters | Query string | Store allowlisted `name`, date range, page/pageSize | At least one filter, date from <= to, pageSize <= 100 | Valid search parameters | R2 |
| R2 | DB Select parent page | Parameters | Page target | SQL uses indexed name/date/Id columns; deterministic sort | Parent records and total count | R3 |
| R3 | Choice page empty? | Parent page | None | Zero rows | Empty response or parent response mapping | R4 / R5 |
| R4 | Transform empty response | No rows | None | Fixed message | `200 application/json` empty items | End |
| R5 | Transform API response | Parent summaries | None | Preserve deterministic parent order and expose selection Id/type | `200 application/json` parent contract | End |

## 5. File inventory and references

| Application-relative path | Registered names / role | Callers | Requirement IDs | Extraction / inclusion rationale | New / changed |
| --- | --- | --- | --- | --- | --- |
| `src/main/mule/main/main-flow.xml` | HTTP listener, APIKit router, registered GET routes | LWC/Apex through HTTP | FR-07, FR-20–FR-26, SEC-01–SEC-06 | One required primary API entry and route dispatch file | New |
| `src/main/mule/main/archive-sync-scheduler-flow.xml` | `archive-sync-scheduler-main` | Mule Scheduler | FR-04–FR-05, NFR-03 | Independent non-HTTP source belongs in its own entry file | New |
| `src/main/mule/implementation/archive-sync-flow.xml` | `salesforce-sql-archive-process` | Scheduler entry | FR-10–FR-15, ERR-01–ERR-09 | Cohesive archive orchestration, safe state, and partial failure | New |
| `src/main/mule/implementation/salesforce-record-page-query-flow.xml` | `salesforce-record-page-query-process` | Archive process | FR-01, DR-11–DR-17 | Separates Salesforce pagination/field capability from SQL orchestration; bounded system ownership | New |
| `src/main/mule/implementation/salesforce-deleted-record-query-flow.xml` | `salesforce-deleted-record-page-query-process` | Archive process | FR-12–FR-13, ERR-06–ERR-07 | Separates delete-discovery semantics and marker classification | New |
| `src/main/mule/implementation/salesforce-task-delete-flow.xml` | `salesforce-task-delete-process` | Verified Task branch | FR-08, FR-15, ERR-06 | Isolates the only destructive external side effect | New |
| `src/main/mule/main/archive-failed-item-replay-flow.xml` | `archive-failed-item-replay-main` | Authorized local operator invocation | ERR-04–ERR-05 | Explicit local replay entry without adding an unauthorized public API | New |
| `src/main/mule/implementation/archive-failed-item-replay-flow.xml` | `archive-failed-item-replay-process` | Replay entry | ERR-04–ERR-05 | Locks and replays one failed item through normal idempotent system branches | New |
| `src/main/mule/implementation/archive-get-by-id-flow.xml` | `archive-get-by-id-process` | APIKit route | FR-20, FR-23–FR-26 | One retrieval operation per dedicated business file | New |
| `src/main/mule/implementation/archive-search-flow.xml` | `archive-search-process` | APIKit route | FR-21, FR-23–FR-26 | One search operation per dedicated business file | New |
| `src/main/mule/implementation/common-error-handlers.xml` | Shared API/Scheduler named handlers | Main and business flows | ERR-10–ERR-11, SEC-09 | Reused normalized errors and allowlisted logging | New |
| `src/main/mule/config/global-config.xml` | Properties, scheduler, object declarations as required | All modules | DEP-01–DEP-05 | Configuration-only environment boundaries | New |
| `src/main/mule/config/salesforce-config.xml` | `salesforce-config` | Query/delete flows | SEC-03, SEC-08 | Isolated Salesforce credentials and timeouts | New |
| `src/main/mule/config/sql-archive-config.xml` | `sql-archive-config` | Sync/retrieval flows | SEC-04, SEC-07, NFR-08 | Isolated SQL connection, pool, timeout | New |
| `src/main/mule/config/http-config.xml` | `http-listener-config` | Main listener | SEC-02, SEC-06 | Isolated listener and TLS references | New |
| `src/main/resources/api/archive-api.raml` | `/v1/archive` contract | APIKit main | FR-20–FR-26 | Contract-first retrieval surface | New |
| `src/main/resources/dwl/salesforce-to-archive-record.dwl` | Record projection | Archive process | DR-01–DR-17 | Reusable source-to-archive mapping | New |
| `src/main/resources/dwl/archive-to-api-response.dwl` | Approved response projection | Retrieval processes | FR-20–FR-26, SEC-05 | Shared output allowlist and no-match semantics | New |

Reference map:

```text
archive-sync-scheduler-main
  -> salesforce-sql-archive-process
     -> salesforce-record-page-query-process
     -> salesforce-deleted-record-page-query-process
     -> salesforce-task-delete-process (verified Task branch only)

archive-failed-item-replay-main
  -> archive-failed-item-replay-process
     -> normal active/deleted/upsert/delete reconciliation branches

HTTP/APIKit route
  -> archive-get-by-id-process
or
  -> archive-search-process

Both capabilities -> sql-archive-config
Sync queries/deletes -> salesforce-config
```

No generic retry, logging wrapper, cache, Object Store, message queue, or utility flow is included.
Mule application configuration loading must include all nested XML files explicitly if
`mule-artifact.json` lists authored configs.

## 6. Contract and field mapping

| Source field / type | Target field / type | Null / required | Validation, precision, timezone, enum rule | Requirement IDs |
| --- | --- | --- | --- | --- |
| Salesforce `Id` | `salesforce_id nvarchar(18)` + response `id` string | Required | Preserve case-sensitive 15/18-character source identity; unique with object type | DR-01, ERR-02 |
| Object discriminator | `object_type varchar(16)` | Required | Enum `Account`, `Opportunity`, `Task` in SQL; retrieval path accepts parent `Account` or `Opportunity` | DR-02, FR-22 |
| Account/Opportunity `Name` | `name` indexed `nvarchar` + response `name` | Nullable only if source schema permits | Configured max length from field inventory; exact/partial search only on approved index | DR-03, FR-21 |
| `LastModifiedDate` / selected date | UTC `datetime2` | Required where source supplies | ISO-8601 UTC in API; never convert from local by string replacement | DR-04, DR-14 |
| Task parent relationship | `parent_object_type`, `parent_salesforce_id` | Required for in-scope Task | Must resolve to an archived Account or Opportunity before eligible deletion | DR-05, FR-15 |
| Other accessible supported fields | `payload_json nvarchar(max)` validated JSON | Preserve null/missing explicitly per inventory | Field names are approved, values bounded, not indexed, and excluded from logs | DR-06, DR-11–DR-17 |
| Source deletion | `is_soft_deleted bit`, `deleted_at_utc datetime2` | Defaults false/null | SQL update only; physical delete is forbidden | FR-12, DR-07 |
| Integration-origin Task deletion | `archive_delete_verified_at`, `archive_delete_initiator` | Marker only after verified absence | Prevents integration-deleted Tasks from being misclassified as external soft-delete | FR-13, ERR-06 |
| Run/correlation state | `archive_run`, `archive_run_item`, `archive_failed_item`, `archive_sync_state` rows | Required for operation | Bounded categories/details; unique run/item Id; committed and candidate watermark separated | DR-08, ERR-04–ERR-09 |

The final RAML response includes version, request page metadata, `items`, `message` for no results,
and object projections. It excludes internal SQL keys, failed-item details, secret-property names,
raw connector errors, and fields absent from the approved inventory.

## 7. Recovery and error matrix

| Source / operation | Eligible failures | Native reconnection / re-execution | Additional retry | Finite budget and timeout | Exhaustion / final outcome | Requirement IDs |
| --- | --- | --- | --- | --- | --- | --- |
| Salesforce active/delete discovery | Connection failure | Connector reconnection owns eligible connectivity failure | None for the same failure | 3 reconnect retries at 2/4/8 seconds; finite request timeout | Failed page/run; no Task deletion | ERR-01–ERR-03 |
| Salesforce active/delete discovery | Throttle, known transient 5xx/timeout after established connection | Not a reconnection error | One application retry scope only for classified operation failure | 3 retries at 2/4/8; same bounded source filter/cursor | Persist failed item/page and warning; retain watermark | ERR-01–ERR-03 |
| SQL upsert | Connection failure | DB connector reconnection owns the connection class | None for same failure | 3 reconnect retries at 2/4/8; finite connection timeout | Reconcile by key after reconnect; no Task delete while uncertain | ERR-01–ERR-06 |
| SQL upsert | Deadlock/retryable database status | Re-execution is safe only after key reconciliation | One application retry scope, never nested with reconnect | 3 retries at 2/4/8 plus finite query timeout | Failed item; no Task delete; uncertain write reconciled by key | ERR-01–ERR-06 |
| SQL reconciliation select | Connection/read timeout | DB reconnect or one read-only operation retry, selected by error class | Exclusive owner as above | 3 retries at 2/4/8 | Leave source Task; retain watermark and mark failure | FR-15, ERR-06 |
| Salesforce Task Delete | Connection/timeout with unknown outcome | Do not retry Delete first; query authoritative Id state | Re-delete only if absence check proves still present and eligibility remains valid | At most 3 complete query/delete/verify cycles at 2/4/8 | If absent, write marker; if present/unknown, failed item; archive remains | ERR-01, ERR-06 |
| SQL failed-item insert | Connection/database unavailable | Reconnect only for connection class; unique item key | One finite operation retry only when separately classified | 3 retries at 2/4/8 plus connector timeout | Run cannot report clean success; visible structured failure | ERR-04, ERR-09 |
| Failed-item replay | Any transient class above | Reuses exactly the same classified normal operation branch | Same single retry owner; never retry stored payload | Per-operation budget; replay attempt itself persisted | Remains `OPEN` or becomes `PERMANENT`; no duplicate logical record | ERR-05, AC-08 |
| Retrieval SQL Select | Timeout/connectivity | Read-only retry may use DB reconnect for connection class | No nested application retry for same error | End-to-end target <=3s p95; externalized finite operation timeout | Stable `500/503`; correlation only, no SQL details | ERR-11, NFR-04 |
| Request validation/auth | Invalid filter, page, user context | Not retryable | None | Immediate | `400`, `401`, or `403` normalized response | ERR-10, SEC-01–SEC-05 |

Unknown SQL writes are resolved by selecting the business key and comparing the expected modified
timestamp/relationship before any replay. A Task delete timeout is followed by an authoritative
Salesforce query; a connector error alone is not evidence that deletion occurred.

## 8. State and Object Store decision

| State need / requirement ID | Alternatives | Selected owner / justification | Key/value and volume | Persistence / cleanup | Failure / concurrency |
| --- | --- | --- | --- | --- | --- |
| Per-object synchronization watermark — FR-10 | Mule Object Store, file, database table | SQL `archive_sync_state`, because archive and recovery have one owner | One row per object: committed watermark, candidate run-start, active lock and run-local cursor | Persistent; committed value changes only after complete end-of-run reconciliation | Concurrent run rejected; missing row means initial load; DB outage blocks sync, never means an empty state |
| Durable run identity and reconciliation — ERR-04, ERR-07, ERR-09 | Logs only, queue, database | SQL `archive_run` plus `archive_run_item` | One run row; one bounded staged identity/outcome row per encountered source item | Run retention follows future governance | Staged identities and failed count prove completeness before watermark commit |
| Durable partial outcomes — ERR-04, ERR-09 | Application logs only, queue, database table | SQL `archive_failed_item` | One row per unique run/object/Id/operation failure | No automatic deletion in release 1 | Unique item key; authorized replay locks exactly one item |
| Failed-item replay position — ERR-05 | Manual SQL and source cursor | SQL replay table/status, invoked by an authenticated manual operational trigger only | Item Id / attempts / state | Persistent and status transitions only | Reuse original object key and idempotent upsert; no exactly-once claim |
| In-memory page | Full record collection | No durable store; bounded local event variables and connector paging | Up to approved finite page/batch size | Cleared after page | Back-pressure by sequential or bounded concurrency; no shared mutable async state |

Object Store is explicitly not selected. Local SQL Server is available for release-1 state, and
Object Store would create a second state/recovery authority without improving correctness.

## 9. Security, observability and deployment

- Apex enforces the Salesforce `archive-reader` permission set before invoking Mule. Mule validates
  the OAuth 2.0 client-credentials service token, content/route contract, and approved field
  allowlist. It does not trust a caller-supplied user Id or permission header, and it exposes only the
  two read contracts rather than a generic archive proxy.
- Named Credential client credentials and JWT private-key references resolve outside source code.
- SQL authentication resolves `sql.secure.archive.*` values from secure local/deployment properties.
- Field responses are allowlisted. JSON overflow never passes directly to an API response.
- TLS 1.2+ is used. Local development with real/sensitive data requires SQL encryption at rest;
  test runs use synthetic or sanitized data.
- Every generated Logger has an action-specific Studio `doc:name`. Events include correlation Id,
  application name, flow, environment, run/page status, bounded counts, duration, and error
  category. Record contents, Task text, SQL, hosts, credentials, and raw exception messages are not
  logged.
- The repository's multi-line JSON Logger format is adopted, subject to a local isolated-runtime
  render check. Enterprise collector compatibility is intentionally unverified and remains a
  pre-production item.
- Connector timeouts, SQL pool size, batch size, page size, and bounded concurrency are properties,
  not constants embedded in flows.
- Release-1 deployment is local only. CI performs Maven build and MUnit. No production resource,
  replica, autoscale, RTO, support, or CloudHub/RFT configuration is claimed.

## 10. Validation and traceability

| Requirement / acceptance ID | Design step / file | Sanitized scenario | Expected result | MUnit isolation / fixture plan | Separate evidence |
| --- | --- | --- | --- | --- | --- |
| FR-04, AC-01 | Scheduler + archive sync flow | 100K-item mocked pages, no watermark | Paged initial load; <=8h target assessed by representative benchmark, not asserted from a single test | Mock Salesforce and SQL; real XML file references | Local benchmark authorization after approval |
| FR-10–FR-11, AC-02 | Upsert step A6 | Existing Account changed twice | Same archive key updated; no duplicate logical row | Deterministic Salesforce and DB fixtures | SQL isolation test with representative local DB |
| FR-15, AC-04–AC-05 | D1–D4 | SQL reconcile pass/fail | Delete only after pass; failed Task remains in Salesforce | Mock Salesforce Delete and Query; do not mock internal `flow-ref` | Controlled non-production connector test separately authorized |
| FR-12–FR-13, AC-06 | Deleted-record X1–X4 | Integration-deleted Task, externally deleted Task, deleted Account | Integration Task remains active; external Task and Account soft-delete; inconsistent marker fails safely | Mock QueryAll result, DB marker lookup and writes; real internal references | Connector compile and isolated non-production test |
| ERR-07, FR-10 | A10–A12 | One missing staged Id or failed item at end of run | Candidate watermark is not committed; prior watermark remains; run is WARNING | Assert end-of-run SQL inputs and no watermark update | Local SQL reconciliation evidence |
| DR-10–DR-13, AC-03, AC-16 | Mapping A5, `salesforce-to-archive-record.dwl` | Known typed field plus new supported/unsupported field | Core column mapped; supported extra in JSON; unsupported reported, never silently omitted | Mapping boundary fixtures, including null/long values | Final metadata field inventory |
| FR-12, AC-06 | SQL soft-delete mapping | Source-deleted Account/Opportunity | SQL row retained, soft-delete set; no hard delete statement | Assert update parameters | Review generated SQL |
| ERR-03–ERR-05, AC-07–AC-08 | A13 and replay entry/process | Two valid items, one failure, concurrent replay, Task-delete timeout replay | Partial commit; one lockable failed row; current source re-read; no duplicate/unsafe second delete | External mocks; real internal orchestration references | Local SQL locking/transaction test |
| FR-20, AC-09, NFR-05 | By-Id route and process G1/G5 | Synthetic Account Id with 125 related Tasks, pages 1 and 2 | 200 parent plus at most 100 stable Tasks and page metadata; correct next page | MUnit real APIKit route to business flow; assert default 25 and max 100 | Authorized local HTTP smoke |
| FR-21, AC-10–AC-11 | Search route and process | Name/date page with and without match | Stable page; 200 empty and fixed message | MUnit with full query/pagination assertions | Local SQL query plan check |
| SEC-01–SEC-05, AC-12 | Main/auth validation | Missing token, invalid service client, valid Apex service call, forged caller permission header | 401/403 when invalid; valid service call uses route/field allowlist; forged headers ignored | Mock OAuth boundary; verify no trust in caller headers and no generic SQL route | Separately authorized Apex integration |
| NFR-04, AC-13 | Retrieval processes | Representative 25-item page | Expected p95 <=3s measured under controlled conditions | Functional tests do not claim performance by themselves | Local load test separately run and reported |
| ERR-10, AC-14 | API validation | Invalid object/page/date | Stable 400; downstream DB not called | Verify mock not called | N/A |
| ERR-11, AC-15 | Shared handler | Salesforce/SQL timeout | Stable 500/503 with no sensitive detail | Connector error mocks and exact payload assertions | Isolated local runtime |
| NFR-08, AC-17 | Scheduler and For Each | Multiple pages at bounded maximum | No full dataset variable; batch/page boundaries proven | Fixtures and assertions on operation counts | Runtime memory observation |
| ERR-01 | Retry matrix | Connectivity, throttle, deadlock, unknown Delete outcome | Exactly one retry owner per class; three 2/4/8 retries; no nested retry invocation | Error-type-specific external mocks and operation-count assertions | Connector schema/reconnection evidence |

Every MUnit orchestration test that covers an entry flow must use the actual `flow-ref` modules.
Only external connector boundaries are mocked. Test suites are required for:

- `archive-sync-scheduler-main` to archive process,
- `archive-failed-item-replay-main` to replay process,
- both real APIKit GET routes to their dedicated business flows,
- the full active/deleted query to upsert/soft-delete/reconcile/delete branch,
- Task delete verification and marker persistence,
- final watermark commit versus retain-on-warning, and
- single-owner retry behavior and exhausted failure outcomes.

Live tests are not authorized by this design.

## 11. Maintenance impact and rollback

New application; maintenance impact is not applicable. Release rollback assumptions:

- Build once and retain the tested Mule artifact.
- Stop a local run before downgrading; never roll back a schema that invalidates archive JSON or
  object keys without a migration plan.
- Watermark rollback is unsafe by itself because Task records may already have been deleted. Recovery
  uses failed-item visibility, SQL origin markers, and idempotent reruns from the still-committed
  watermark, not a blind watermark rewind.
- DDL changes must be forward-compatible or include reviewed migration and rollback SQL.
- No deployment or live rollback is performed in this design phase.

## 12. Open decisions and approval

| Item | Missing evidence / decision | Owner | Blocks current implementation? | Accepted deferral |
| --- | --- | --- | --- | --- |
| Salesforce field inventory and object relationship metadata | Required actual accessible field list, lengths, types, and Task relationship behavior | Salesforce owner | Yes — must be resolved before final DDL and mappings | No |
| Connector operation XML/XSD evidence for pinned versions | Compile-time verification of QueryAll/delete discovery, reconnection, operation-specific errors, and Delete/Query forms | Implementation team | Yes, before executable generation; if unsupported, return LLD for revision | None |
| Local replay operator path | Exact local Studio/runtime control mechanism for invoking the approved replay flow with one failed-item Id | Implementation/platform owner | Yes, before replay capability is generated | Reuses approved manual/local operation; no public API introduced |
| Exact local HTTPS certificate and trust approach | Local listener certificate/property model | Platform owner | No for documentation; yes before live local HTTPS test | Synthetic self-signed/local trust only if separately authorized |
| Alert email/channel and operations owner | Deployment-specific endpoint and recipient | Operations owner | No for local synthetic-data implementation; yes before promoted run | Approved by context |
| Production governance/deployment | Retention, residency, legal hold, TDE, availability, RTO, support, collector | Governance/operations | No, production out of scope | Explicitly deferred by approved context |
| LWC/Apex repository scope | Coupled UI artifact ownership | Salesforce team | No for Mule service; yes for UI generation | Context covers service only |

Approved by @Dinesh-A20 on 2026-12-18: **Design version 1.1 linked to Project Context version 1.0**
and the local release-1 Mule archive/retrieval scope defined above. This approval records design
consent only and does not authorize live tests, infrastructure changes, deployment, commit, push,
PR creation, or merge.
