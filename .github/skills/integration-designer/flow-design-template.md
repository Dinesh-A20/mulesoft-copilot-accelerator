# {Project Name} - Low-Level Flow Design

## 1. Control and scope

| Field | Value |
| --- | --- |
| Design version | {version} |
| Status | Draft |
| Approved effective context version | {version from project-context.md} |
| Requirement IDs / acceptance IDs | {approved IDs covered by this design} |
| Mode | {new application / scoped maintenance} |
| Source baseline | {maintenance revision and relevant worktree changes, or not applicable} |
| Prepared / updated on | {date} |
| Approved by / on | Not approved |

Use only approved requirements. Replace placeholders before requesting approval; identify
nonapplicable sections explicitly. Do not copy scenario assumptions from the worked example.
This document contains design documentation, not executable Mule artifacts.

## 2. Boundaries and end-to-end diagram

Describe consumers, source/target systems, ownership and any existing System APIs, integration
pattern, actual trigger, expected outcomes, and out-of-scope behavior. Do not invent an HTTP
endpoint or extra API layer for a non-HTTP integration.

Provide a Mermaid or text diagram showing every required branch, call/reference, error path,
partial failure, replay/reconciliation path, and completion outcome. For maintenance, show the
affected before/after design and distinguish unchanged behavior.

### Anypoint Studio-style connector canvas

After context approval, always create `flow-design-studio-canvas.svg` beside this document,
before requesting LLD approval. Embed that file here, with a labeled lane per actual flow/subflow and handler.
Use one source, connector operation, or core/EE processor per node, meaningful Studio labels,
operation types, config references, branch labels and registered Flow Reference targets.
Draw actual scope containers around their child processors and show ordered handler routes.
Do not replace several processors with one business box or invent wrappers to simplify drawing.

![Studio-style connector and processor canvas](flow-design-studio-canvas.svg)

[Open full-size Studio-style canvas](flow-design-studio-canvas.svg)

Include a legend, accessible SVG description and a text-lane fallback. Keep SVG self-contained
and script-free, with no external resources or credentials. Verify the file exists, parses,
has working relative links and renders readably in the target Markdown preview. Check every
node, branch, reference and nested scope against the inventory and step tables; show scope
children individually rather than collapsing a Try and its connector into one box.
Missing SVG, broken links, unreadable rendering or unavailable preview verification blocks the
approval handoff; report the gap rather than presenting an incomplete LLD as ready.
An optional Mermaid logical overview is supplementary. Label the canvas as a Studio-style
illustration, not an actual screenshot, verified import, or evidence of runtime execution.
For maintenance, verify it against the inspected source and show proposed changes separately.
Keep this view consistent with sections 3 to 7, including every connector's recovery scope.

## 3. Connector and processor inventory

| ID | External connector / core or EE processor | Pinned runtime and connector version | Source or operation | Config reference | Requirement IDs | Support evidence |
| --- | --- | --- | --- | --- | --- | --- |
| {ID} | {type and name} | {versions, or N/A for processor dependency} | {verified operation} | {name or N/A} | {IDs} | {local schema/docs reference; supported/unsupported/unverified} |

Verify operation names and capabilities; do not guess XML attributes. Identify source startup
and runtime behavior. Include authentication mechanisms, TLS requirements and secure-property
names/references without credentials, sensitive payloads, or production hostnames.

## 4. Per-flow component sequence

Repeat this table for each required registered flow/subflow and relevant handler.

Registered name: {name}. Responsibility: {purpose}. Caller/source: {name}. Requirement IDs: {IDs}.

| Step | Connector operation / processor | Input payload and media type | Variables / target changes | Condition or transformation | Output / side effect | Next step / error scope |
| --- | --- | --- | --- | --- | --- | --- |
| {step ID} | {exact verified operation or processor} | {contract} | {lifecycle} | {rule} | {contract and effect} | {branch/reference/handler} |

State how each reference resolves to a registered name, how data survives payload replacement,
and how processing terminates. Describe source acknowledgment, replay position/redelivery,
multiple-record handling, transactions, ordering, concurrency, and back-pressure where applicable.
Clarify which failures reach normal response classification versus connector error scopes.

## 5. File inventory and references

| Application-relative path | Registered names / role | Callers | Requirement IDs | Extraction / inclusion rationale | New / changed / unchanged |
| --- | --- | --- | --- | --- | --- |
| {path} | {responsibility} | {callers} | {IDs} | {actual reuse, operation, or necessary boundary} | {status} |

Include a shallow reference map and module-loading requirements. Keep simple technical steps
with their owner; add no speculative common, retry, logging, or validation files.

## 6. Contract and field mapping

| Source field / type | Target field / type | Required / null behavior | Validation, default, precision, timezone, enum rule | Requirement IDs |
| --- | --- | --- | --- | --- |
| {source} | {target} | {rule} | {explicit approved rules} | {IDs} |

Document identity/business keys, source query and pagination semantics, target operations,
request/response and error contracts, and sanitized illustrative values. Use tables rather
than executable RAML, DataWeave, or configuration while the design is Draft.

## 7. Recovery and error matrix

| Source / operation | Eligible failures | Native reconnection evidence and re-execution semantics | Additional retry justification | Finite attempts, delays, timeouts and total budget | Exhaustion / final outcome | Requirement IDs |
| --- | --- | --- | --- | --- | --- | --- |
| {operation} | {errors} | {covered errors; startup/runtime; supported settings} | {none, or replay-safe reason} | {approved supported settings} | {propagate/continue and observable outcome} | {IDs} |

Account for driver/SDK, connector, application, source redelivery, and reconciliation together.
Specify missing-data, validation, authorization, throttling, partial-failure and ambiguous-write
outcomes; unknown write outcomes require safe reconciliation, not blind replay.

## 8. State and Object Store decision

| State need / requirement ID | Existing owner and alternatives | Selected owner / justification | Key/value and volume | Persistence, expiry and cleanup | Concurrency, failure and replay behavior |
| --- | --- | --- | --- | --- | --- |
| {need or explicit none} | {source/connector/ERP/cache/database/etc.} | {choice or N/A} | {allowlisted design} | {verified guarantees} | {missing vs unavailable; uncertain side effects} |

Object Store is not mandatory. If selected, verify backend/deployment and cross-replica behavior,
permissions, retention, capacity and recovery. Do not assume a state marker is atomic with an
external write or guarantees exactly-once processing.

## 9. Security, observability and deployment

Record approved data classification, residency, retention, masking, allowed log fields,
correlation, authentication/authorization, environment secret resolution, runtime target,
resource/concurrency limits, availability and recovery requirements where applicable.
Describe meaningful Studio component labels and required Logger events/collector compatibility.
List evidence to verify separately; do not claim runtime validation from document review.

## 10. Validation and traceability

| Requirement / acceptance ID | Design step / file | Scenario and sanitized input | Expected response, error or side effect | MUnit isolation / fixture plan | Separate integration evidence needed |
| --- | --- | --- | --- | --- | --- |
| {IDs} | {steps/files} | {scenario} | {approved concrete expectation} | {mock external boundaries, not internal orchestration} | {native recovery/replay/consistency/etc. or N/A} |

Cover success, negative, boundary, partial failure, applicable retry/idempotency and state
scenarios. Define native trigger tests without adding test endpoints. Keep live-test
authorization separate; mark all unexecuted tests unrun.

## 11. Maintenance impact and rollback

For maintenance, identify changed contracts/flows/configuration/tests, compatibility risks,
preserved behavior, migration/state implications, regression scope and rollback procedure.
For a new app, describe release rollback assumptions or mark maintenance-only items N/A.

## 12. Open decisions and approval

| Item | Missing evidence / decision | Owner | Blocks current implementation? | Accepted deferral and reason |
| --- | --- | --- | --- | --- |
| {ID} | {specific gap} | {role} | {yes/no} | {explicit acceptance only if nonblocking} |

Resolve implementation-blocking gaps before approval. Present the complete design and ask
Approve / Request changes / Defer for this exact design version, context version and scope.
Do not preselect approval or infer it from context approval, silence or an unavailable user.
After explicit consent, record status Approved, approver, date and versions; preserve approval
history when preparing a subsequent draft. A material design or context change requires the
applicable reapproval; minor details already within both approved scopes do not.

Design approval does not authorize live tests, infrastructure changes, deployment, commit,
push, PR creation or merge.
