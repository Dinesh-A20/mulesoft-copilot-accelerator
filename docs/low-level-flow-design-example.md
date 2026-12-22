# Low-Level Flow Design Example: Salesforce Opportunity to ERP Order

## 1. Document control and usage

| Field | Value |
| --- | --- |
| Document version | 0.1 |
| Status | Draft illustrative example; not approved for implementation |
| Prepared on | 2026-12-22 |
| Approved Project Context | Not supplied for this example |
| Requirement IDs | Must be taken from the target project's approved context |
| Approver / approval date | Not approved / not applicable |
| Purpose | Demonstrate the component-level document presented before code generation |

This is a reusable worked example, not a design for an existing application. The Salesforce
change-event source and ERP REST interface below are scenario assumptions, not confirmed project
requirements. Do not copy their behavior into an application without discovery and approval.
No application artifacts, connector settings, or deployment permissions are granted by this document.

The accelerator's [LLD approval gate](../.github/instructions/context-first.instructions.md#low-level-design-approval-gate)
uses this presentation style. Its [reusable template](../.github/skills/integration-designer/flow-design-template.md)
defines project-specific content; this example is not an approved LLD or permission to generate code.

Apply the [context-first workflow](../.github/instructions/context-first.instructions.md),
[modular layout](../.github/instructions/mulesoft.instructions.md#mandatory-modular-project-layout),
[module extraction criteria](../.github/instructions/mulesoft.instructions.md#implementation-module-extraction),
[connector-first recovery standard](../.github/instructions/mulesoft.instructions.md#connector-first-recovery),
[logging standard](../.github/instructions/logging.instructions.md), and
[security standard](../.github/instructions/security.instructions.md) when adapting this example.

## 2. Scenario and boundaries

The example receives a Salesforce Opportunity change event, retrieves current Opportunity and
line-item data, and submits an order to an ERP REST interface when the approved eligibility rule
matches. Redelivery must not create another order for the same approved business identity.

The exact eligibility rule is open: an event indicating a StageName change plus a currently
Closed Won record does not necessarily prove the historical transition was into Closed Won.
If transition-time values matter, confirm the event data or another authoritative history source.

- Pattern: illustrative event-driven system integration; not an Experience API.
- Source: Salesforce Opportunity change events, subject to entitlement and source support.
- Target: an ERP REST interface whose actual contract has not been supplied.
- API-led boundary: determine whether an existing System API owns either integration before
  introducing direct connector access. Do not generate extra API layers just to match this example.
- No inbound HTTP endpoint, APIKit router, or RAML is needed for this example's event-only entry.
- Deployment, volume, latency, record size, availability, RTO/RPO, and data classification remain open.

## 3. Connector and processor inventory

These are functional operation names, not verified connector XML element names.

| ID | Type | Connector / component | Source or operation | Purpose | Evidence status |
| --- | --- | --- | --- | --- | --- |
| C-01 | External connector | Salesforce | Supported change-event subscription source | Receive Opportunity changes | Version, source operation, channel, replay, and entitlement unverified |
| C-02 | External connector | Salesforce | Query | Retrieve Opportunity and related line items | Version, fields, relationship query, pagination, and permissions unverified |
| C-03 | External connector | HTTP Request | POST | Submit an ERP order | ERP contract, endpoint, authentication, statuses, and idempotency unverified |
| C-04 | External connector | HTTP Request | GET or contract-defined lookup | Reconcile an uncertain order creation | Lookup contract, consistency, and visibility delay unverified |
| P-01 | Mule Core | Flow Reference | Invoke registered business flow | Separate source ownership from business processing | Required architectural boundary |
| P-02 | Mule Core | Choice | Evaluate eligibility and outcomes | Explicit branches without separate technical-step files | Conditions depend on approved rules |
| P-03 | Mule Core | For Each | Process affected record IDs | Handle events referring to multiple records | Failure, ordering, and concurrency semantics require approval |
| P-04 | Mule Core | Set Variable | Capture required context | Preserve identity before connector results replace payload | Field selection and scope require finalization |
| P-05 | Mule EE processor | Transform Message / DataWeave | Map and validate contracts | Construct ERP request and normalize permitted results | Field rules require finalization |
| P-06 | Mule Core | Logger | Record bounded operational events | Correlation, completion, ignored event, and failure outcomes | Fields follow approved classification |

Object Store, a database connector, a queue connector, a generic retry flow, and a shared logging
flow are not included by default. If durable failure retention or reconciliation requires another
system, revise the design, inventory, and approval scope before implementation.

## 4. End-to-end component flow

```mermaid
flowchart TD
    A["E-01 Salesforce event source"] --> B["E-02 flow-ref: opportunity-order-sync-process"]
    B --> C["B-01 Capture allowed event context"]
    C --> D{"B-02 Event eligible?"}
    D -->|No| I["B-03 Log ignored event"]
    D -->|Yes| E["B-04 For Each affected record ID"]
    E --> F["B-05 Salesforce Query"]
    F --> G{"B-06 Current record valid and eligible?"}
    G -->|No| H["B-07 Approved skip or validation failure"]
    G -->|Yes| J["B-08 Set stable external reference"]
    J --> K["B-09 Transform to ERP order JSON"]
    K --> L["B-10 HTTP Request: submit order"]
    L --> M{"B-11 Classify outcome"}
    M -->|Created or verified matching duplicate| N["B-12 Record completion"]
    M -->|Permanent rejection| O["Approved actionable failure"]
    M -->|Ambiguous result| P["R-01 HTTP Request: reconcile by reference"]
    P --> Q{"R-02 Order outcome known?"}
    Q -->|Matching order exists| N
    Q -->|Absence authoritative and replay safe| R["R-03 Approved bounded retry or later replay"]
    Q -->|Still unknown| S["R-04 Pending reconciliation; no blind resubmission"]
```

The diagram shows per-record paths, not a complete acknowledgment protocol. Source success,
partial failure, redelivery, replay position, and durable failure ownership must be resolved
before this draft can become implementation-ready. No branch may silently discard a failure.

### Studio-style connector canvas (illustrative text view)

The Mermaid diagram above is a logical overview, not a substitute for this connector-level
view. A real project LLD must generate `flow-design-studio-canvas.svg` beside `flow-design.md`
after context approval and before requesting design approval, following the LLD template.
Embed that self-contained SVG with relative image/full-size links, a legend, accessible
description and text fallback; verify readable target-preview rendering and fidelity to the
component sequences. This illustrative text view alone does not satisfy the project LLD gate.

```text
ENTRY FLOW
  [Salesforce event source] -> [Flow Reference: business flow]

BUSINESS FLOW
  [Set Variable: event context] -> {Choice: eligible event?}
    NO  -> [Logger: ignored event]
    YES -> {For Each: affected ID}
             [Salesforce Query: Opportunity and line items]
               -> {Choice: record valid and eligible?}
                   NO  -> approved validation outcome (mechanism unresolved)
                   YES -> [Set Variable: external reference]
                       -> [Transform Message: ERP order JSON]
                       -> [HTTP Request: submit order]
                       -> {Choice/scoped error handling: classify ERP outcome}
                           CREATED / VERIFIED DUPLICATE -> [Logger: completion]
                           PERMANENT FAILURE -> approved failure outcome
                           UNKNOWN WRITE -> [HTTP Request: lookup by reference]
                               -> {Choice: reconciliation outcome}
                                   FOUND -> [Logger: completion]
                                   SAFE ABSENCE -> approved bounded recovery
                                   UNKNOWN -> approved pending-resolution owner
```

These are proposed components, not verified connector XML. Do not invent an Until Successful
container, acknowledgment operation, durable store, or new handler to fill the unresolved
outcomes; confirm those design decisions before requesting implementation approval.

## 5. Registered flow and processing sequence

### Entry: `salesforce-opportunity-events-main`

| Step | Component | Input -> output | Failure boundary |
| --- | --- | --- | --- |
| E-01 | C-01 Salesforce source | Platform event delivery -> Mule event | Source startup/runtime connectivity and replay ownership |
| E-02 | P-01 Flow Reference | Event -> `opportunity-order-sync-process` | Preserve business failure semantics back to source |

The entry contains no query, mapping, order-creation logic, or business retry loop.

### Business: `opportunity-order-sync-process`

| Step | Component | Processing / payload contract |
| --- | --- | --- |
| B-01 | Set Variable | Capture allowlisted event identity, entity, change information, and affected IDs; do not retain the entire event unless required |
| B-02 | Choice | Check approved event entity/change eligibility, including delete and irrelevant-change behavior |
| B-03 | Logger | Record an ignored-event outcome without full payload or sensitive identifiers |
| B-04 | For Each | Iterate affected IDs; define empty-list, per-record failure, ordering, and source-redelivery behavior |
| B-05 | C-02 Salesforce Query | Retrieve current Opportunity and required line items; preserve the current record ID independently |
| B-06 | Choice / validation processors | Check existence, stage eligibility, customer mapping, required fields, and permitted line-item values |
| B-07 | Inline outcome/error handling | Produce the approved skip or invalid-data result; no separate status-only flow |
| B-08 | Set Variable | Derive the contract-approved stable external reference; do not substitute a random correlation ID |
| B-09 | P-05 Transform Message | Convert validated source data into the ERP order request using the approved mapping |
| B-10 | C-03 HTTP Request | Submit order with external reference/idempotency mechanism; keep request identity unchanged on replay |
| B-11 | Choice plus scoped error handling | Classify accepted responses, verified duplicates, permanent rejection, transient failure, and unknown write outcome |
| B-12 | Logger / permitted result variables | Record completion and the permitted ERP reference; return a result that source handling can interpret |

Configure HTTP response validation consistently with this classification: statuses rejected by the
HTTP operation follow its error path, not a downstream Choice. Inspect connector error attributes
using the verified version; do not assume every HTTP outcome reaches B-11 as a normal payload.

### Reconciliation: inline scoped branch of the business flow

| Step | Component | Processing / condition |
| --- | --- | --- |
| R-01 | C-04 HTTP Request | Look up the order using the same stable external reference |
| R-02 | Choice | Validate both existence and identity; a duplicate/conflict response alone is not proof of success |
| R-03 | Approved recovery path | Retry/replay only after authoritative absence and safe idempotency are established, within the approved budget |
| R-04 | Explicit unresolved outcome | Preserve the uncertainty using the approved durable owner and operational process; do not report success or blindly POST again |

A lookup returning not found may reflect eventual consistency. Confirm ERP visibility guarantees
before interpreting it as permission to repeat a create. Reconciliation may be extracted later
only when an actual reuse or boundary requirement justifies another module.

## 6. Proposed files and reference map

These are hypothetical application-relative paths, not existing files or a mandatory scaffold.
Every row must receive approved requirement IDs before implementation.

| Path | Registered name / responsibility | Callers and rationale |
| --- | --- | --- |
| `src/main/mule/main/salesforce-opportunity-event-flow.xml` | `salesforce-opportunity-events-main`; own source and delegation | Runtime entry; preserve independent event-source boundary |
| `src/main/mule/implementation/opportunity-order-sync-flow.xml` | `opportunity-order-sync-process`; own cohesive order synchronization | Entry flow; one business operation, including inline validation and recovery branches |
| `src/main/mule/config/salesforce-config.xml` | `salesforce-config`; source/query connection | C-01 and C-02; shared connector settings only |
| `src/main/mule/config/erp-config.xml` | `erp-http-config`; ERP HTTP request configuration | C-03 and C-04; connection, TLS, authentication, timeout settings |
| `src/main/mule/config/global-config.xml` | Required property/secure-property declarations | Referenced by runtime configuration; generate only required declarations |
| `src/main/resources/dwl/opportunity-to-order.dwl` | Approved mapping | B-09; keep field rules separate from orchestration |
| `src/test/munit/opportunity-order-sync-test-suite.xml` | Isolated orchestration and negative scenarios | Test runner; exercise real entry-to-business references |

Reference graph:

```text
Salesforce source
  -> salesforce-opportunity-events-main
     -> opportunity-order-sync-process
        -> salesforce-config
        -> opportunity-to-order.dwl
        -> erp-http-config
```

The design proposes one implementation XML file, not one file per query, status, Logger, or
connector call. Use local error scopes where appropriate. Add `common-error-handlers.xml` only
if genuinely reusable named handlers are identified; reference handlers as handlers, not flows.
Record required Mule module loading metadata when an application uses explicit config lists.
POM, artifact metadata, properties, and logging configuration remain necessary packaging concerns;
the table is a flow-design inventory, not a complete Maven application scaffold.

## 7. Data mapping and variables

| Source concept | Proposed target concept | Rule requiring confirmation |
| --- | --- | --- |
| Opportunity identity | External order reference | Namespace, uniqueness scope, retention, and whether re-winning an Opportunity creates another order |
| Account/customer relationship | ERP customer reference | Authoritative mapping source and missing-customer behavior; never invent an ID |
| Opportunity currency | Order currency | Allowed currencies and mismatch policy |
| Product reference on line item | ERP product reference | Product mapping and unknown-product behavior |
| Quantity / unit price | Order line quantity / price | Types, precision, rounding, validation, discounts, tax, and null behavior |
| Approved source date | ERP order date | Business date definition and timezone; do not default silently |

Exact Salesforce fields, ERP JSON field names, types, required flags, defaults, and sanitized
request/response examples are approval blockers until supplied or verified.

| Proposed variable | Lifecycle / purpose |
| --- | --- |
| `eventContext` | Minimal allowlisted source context, retained while payload changes |
| `opportunityId` | Current record identity within iteration; do not rely on post-loop variables for aggregate results |
| `externalReference` | Stable business key used by both submit and reconciliation |
| `orderRequest` | Retain only if the confirmed replay mechanism requires a repeatable request |
| `erpOrderId` | Verified result reference where classification permits retention |

Use Mule correlation propagation for tracing; correlation identity and business idempotency
identity are separate. Confirm processor target-variable and iteration semantics against the
selected runtime before implementation.

## 8. Recovery, state, and consistency decisions

### Connector assessment

| Operation | Native reconnection | Required evidence before approval |
| --- | --- | --- |
| Salesforce source | Unverified | Pinned runtime/connector, startup vs runtime behavior, replay retention, source failure/redelivery semantics |
| Salesforce query | Unverified | Covered connection faults, attempts/delay semantics, operation replay, timeout and exhaustion |
| ERP submit / lookup | Unverified | HTTP connector version, driver/SDK behavior where applicable, response validation, reconnect/re-execution semantics |

Record authoritative local metadata/documentation references and bounded settings after
verification. Do not generate guessed XML, reconnect-forever defaults, or an `until-successful`
wrapper while support is unknown.

Approve connection/response timeouts, eligible errors, attempts, delays/backoff where supported,
and maximum elapsed time for each operation and the full event. Include redelivery and
reconciliation in the budget; reconnecting does not resolve throttling or make POST replay safe.

### State assessment

- Start with source-managed replay and ERP-enforced durable idempotency as candidates, not facts.
- Verify ERP atomic uniqueness/idempotency behavior, key retention, concurrent creates, and
  lookup consistency. A check-before-create sequence alone does not prevent duplicate orders.
- Generate no explicit Object Store unless an approved state need remains unmet.
- If selected, document keys/values, storage backend, persistence, expiry, cleanup, sizing,
  permissions, data classification, multi-replica behavior, and failure handling.
- Never interpret store unavailability as a missing key, and do not assume Object Store makes
  the ERP write and completion marker atomic.
- An ERP create may succeed while the response or subsequent completion recording fails.
  Reconciliation and safe replay must handle that gap; do not claim exactly-once processing.

### Failure matrix

| Failure | Design response | Open decision |
| --- | --- | --- |
| Invalid / irrelevant event | Approved validation failure or ignored outcome | Classification and permitted log fields |
| Missing Salesforce record / invalid order data | No ERP create; approved correction/skip path | Notification, retention, and source completion semantics |
| Covered transient connection fault | Verified bounded native recovery where appropriate, then explicit failure | Supported settings and end-to-end budget |
| Throttling | Honor documented server guidance within an approved bounded policy | Eligible statuses/errors and delay policy |
| Invalid credentials / authorization failure | Surface actionable failure; no default business-operation retry | Operational owner and notification |
| ERP permanent rejection | Capture sanitized actionable outcome; no blind retry | Status/error contract and correction process |
| ERP submit timeout / disconnected response | Treat write outcome as uncertain; reconcile | Lookup visibility and safe replay conditions |
| Multiple IDs with partial success | Preserve successful side effects without duplicating them on event replay | Stop/continue/aggregate behavior and durable failure owner |
| Unresolved reconciliation | Do not report completion or discard event | Durable holding mechanism, escalation, retention, and replay authority |

## 9. Security, observability, and deployment

- Confirm source/target authentication mechanisms, TLS requirements, least-privilege scopes,
  and secure property references. Do not place credentials or production hostnames here.
- Specify classification, residency, retention, masking, and allowable operational identifiers.
- Log bounded structured events with correlation and meaningful Studio component labels; never
  log full event/order payloads, raw errors, tokens, or sensitive customer details.
- Follow the multi-line Logger standard and verify actual rendering and collector compatibility
  where authorized. XML parsing is not evidence of runtime presentation.
- Confirm target platform, environments, replica/concurrency settings, source subscription
  ownership, resource limits, deployment recovery, and promotion constraints.
- Do not assume local disk durability, worker affinity, distributed locking, or cross-replica
  Object Store sharing. Verify the selected environment's guarantees.

## 10. Validation and requirement traceability

These are proposed scenarios, not tests executed or approved acceptance criteria.
Replace the requirement column with IDs and exact expectations from the approved context.

| Test ID | Scenario | Expected invariant to confirm | Requirement IDs |
| --- | --- | --- | --- |
| T-01 | Eligible event and valid data | Correct mapped order and permitted completion outcome | Pending |
| T-02 | Irrelevant change | No ERP create | Pending |
| T-03 | Event affects multiple IDs | Every required record follows the approved iteration policy | Pending |
| T-04 | Missing record / invalid data | No create; approved error/skip behavior | Pending |
| T-05 | Event redelivery | Stable business identity; no additional business order | Pending |
| T-06 | Concurrent duplicate submissions | Verified uniqueness/idempotency behavior prevents duplicate orders | Pending |
| T-07 | Connectivity and throttling | Correct eligible recovery, exhaustion, and bounded attempts/time | Pending |
| T-08 | Create succeeds but response is lost | Reconcile existing order without a duplicate POST | Pending |
| T-09 | Lookup temporarily reports absent | No premature replay that violates consistency rules | Pending |
| T-10 | Permanent rejection / invalid credentials | No repeated business retry; explicit failure | Pending |
| T-11 | Partial success across record IDs | Approved source redelivery and durable failure behavior | Pending |
| T-12 | Required state unavailable, if introduced | Infrastructure failure is not treated as missing state | Pending |

Use deterministic MUnit mocks at external boundaries and the real entry-to-business flow reference.
Verify allowed logging and contract assertions. MUnit mocks do not prove source replay, native
reconnection, ERP atomic idempotency, lookup consistency, or deployment persistence.
T-06 and other cross-system guarantees require separately authorized safe integration evidence;
report them unverified until demonstrated. Do not add a test HTTP endpoint to this event-only design.

## 11. Approval blockers and decision register

| ID | Decision / missing evidence | Blocks implementation? |
| --- | --- | --- |
| D-01 | Approved Project Context, application ownership, requirement IDs, and architecture boundaries | Yes |
| D-02 | Runtime/JDK/connector versions, source operation/channel, event schema, replay and acknowledgment semantics | Yes |
| D-03 | Eligibility/transition semantics, affected-ID handling, partial failures, ordering, volume, and latency | Yes |
| D-04 | ERP submit/lookup contracts, field mapping, authentication references, and response/error classification | Yes |
| D-05 | Idempotency scope, concurrent behavior, key retention, lookup consistency, and ambiguous-outcome policy | Yes |
| D-06 | Native recovery evidence, finite limits/timeouts, any justified operation retries, and exhaustion behavior | Yes |
| D-07 | Durable failure/reconciliation owner, notification, retention, replay authorization, and any Object Store need | Yes |
| D-08 | Data classification, security, deployment, availability, and approved acceptance criteria | Yes |

This document is complete as an illustrative LLD format, but intentionally not implementation-ready.
Do not treat unresolved items as approved defaults.

## 12. Design approval record and change control

Before generating technical artifacts for a real project, present the completed design and obtain
an explicit decision on its exact version and linked approved context:

| Field | Required record |
| --- | --- |
| Decision | Approve design / request changes / defer |
| Design version | Exact version reviewed |
| Context version | Exact approved effective context used |
| Scope | Flows, connectors, files, mappings, recovery/state design, and acceptance scenarios |
| Approver / date | Explicit approver and date; never inferred from silence or an unavailable user |

Material flow, connector, side-effect, state, or recovery changes require updated design approval.
Changed business requirements first require context delta approval. Minor implementation details
within approved boundaries do not inherently require a new design version.
Design approval is not permission to start live tests, deploy, commit, push, create a PR, or merge.
