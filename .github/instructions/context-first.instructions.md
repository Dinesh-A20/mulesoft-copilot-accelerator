---
applyTo: "**"
---
# Context-First Delivery Instructions

## Purpose
Make an approved **Project Context Instruction** the single source of truth for every Mule project
creation or modification. Business requirements are captured, clarified, and approved before any
technical artifact is generated or changed.

## Scope
All new projects and all changes to flows, RAML, DataWeave, MUnit tests, configuration, deployment
descriptors, CI/CD, and documentation. Read-only explanations and reviews that change no artifact are
exempt, but reviews must check alignment with the approved context.

## Mandatory Workflow
1. **Accept** the requirement in natural language. Do not require technical details upfront.
2. **Analyze** it with the `requirements-discovery` skill against the critical-information checklist
   below. Read existing project files only to reduce questions; repository content is evidence to
   confirm, not an approved answer.
3. **Discover interactively** when any critical item is missing, ambiguous, or conflicting. Ask focused,
   grouped questions in business language; explain relevant options and consequences using the
   [clarifying questions guidance](../skills/requirements-discovery/SKILL.md#clarifying-questions).
   A recommendation is not an answer until the user confirms it.
4. **Repeat** discovery rounds until every critical item is answered, explicitly marked out of scope,
   or recorded as an open item the user accepts as blocking-later (it must not block the current
   deliverable).
5. **Generate and maintain** the Project Context Instruction from the
   [template](../skills/requirements-discovery/project-context-template.md), with stable requirement
   IDs.
6. **Confirm**: present the complete context and obtain explicit user approval. Record status
   `Approved`, version, date, and approver.
7. **Design and approve**: prepare the component-level LLD from the approved context and obtain
   separate explicit approval under the [LLD approval gate](#low-level-design-approval-gate).
8. **Build from both approvals**: generate flows, RAML, DataWeave, MUnit, configuration, deployment,
   CI/CD, and implementation documentation only within the approved context and LLD scope.
9. **Never assume** critical business or technical requirements. Stop and ask instead.
10. **Trace** every generated flow, test, configuration, and document to requirement IDs in the
   approved context. Anything that cannot be traced is out of scope until the context is updated.

No Mule XML, RAML, DataWeave, MUnit, properties, pipeline, or deployment artifact may be created or
modified while the context is `Draft`. Discovery itself produces only the context document.

## Low-level design approval gate

- For new applications and authorized technical maintenance, maintain one project-local
  `<project-root>/flow-design.md` and its mandatory companion
  `<project-root>/flow-design-studio-canvas.svg` using the
  [LLD template](../skills/integration-designer/flow-design-template.md). The approved Project
  Context remains authoritative for business requirements; the LLD describes how to implement them.
  Complete context approval before drafting a project-specific LLD.
- After context approval but before LLD approval, permit read-only evidence gathering and design
  documentation only: diagrams, mapping/contract tables, inventories, and test plans. Do not create
  or modify Mule XML, RAML, DataWeave, MUnit, POM/artifact metadata, properties, pipelines, deployment
  descriptors, or executable examples in chat or files. Tool-generated scaffolding is also gated.
- Show the complete end-to-end sequence, not only business boxes: source/trigger, registered
  flows and references, exact connector sources/operations, core/EE processors, branch conditions,
  payload/media-type and variable changes, mappings, side effects, and final outcomes.
- Include an Anypoint Studio-style connector canvas in the LLD, not just a logical/business
  diagram or tables. Use a labeled lane per actual flow/subflow and named handler, normally
  left-to-right with one source/operation/processor per node. Show exact operation types and
  meaningful Studio labels, connector config references, Choice routes, Flow Reference targets,
  nested scope boundaries, and ordered error-handler routes. Do not combine several processors
  into one "process data" box or draw a referenced flow's components inline as extra callers.
- Always generate the canvas as the local static file `flow-design-studio-canvas.svg` after
  context approval and before requesting LLD approval. Embed it in `flow-design.md` using a
  relative image link, with a full-size relative link, descriptive text/legend, and text-lane
  fallback. Mermaid is supplementary only, never a replacement for the SVG file.
  Keep SVG self-contained, without
  scripts, external resources, or embedded credentials. Label illustrations as Studio-style,
  not actual screenshots or proof of import/runtime execution. Preserve the same approved
  semantics across the canvas, step tables, references, and retry/error scope containers.
- Before requesting LLD approval, verify that the SVG exists, parses, renders readably in the
  target Markdown preview, and matches the component inventory, branch labels, references and
  scope contents. Show processors inside actual Try/For Each/retry containers, not one collapsed
  scope-and-operation box. Missing SVG, broken links, unreadable rendering or Mermaid-only
  delivery makes the LLD incomplete and blocks the approval handoff and technical generation.
  If preview verification is unavailable, report the blocker rather than claiming the check passed.
- Include pinned runtime/connector versions and evidence for operation/recovery support;
  configuration references, authentication mechanisms and secret-property names, supported timeout
  and finite recovery budgets, source acknowledgment/redelivery, partial failure, and replay safety.
  Distinguish external connectors from core processors. Never collect secret values or production
  hostnames. Resolve technical details from authorized evidence rather than asking users to guess.
- Include a justified file/flow inventory, requirement IDs, minimal module boundaries, a
  requirement-derived validation matrix, and relevant deployment/security constraints.
  Explicitly assess state ownership and Object Store necessity; do not generate it by default.
  When needed, define keys/values, persistence, retention/cleanup, sizing, concurrency, missing-key
  versus outage behavior, and uncertain-write reconciliation. Do not claim exactly-once guarantees.
- Record design version, status `Draft` or `Approved`, linked approved effective context version,
  scoped requirement IDs, date, and approver. For maintenance, include the relevant source baseline
  and uncommitted changes, before/after flow, impacted files, regression scope, and rollback.
  An existing approval is reusable only when it covers the requested change and current baseline.
- Present the complete LLD or an accessible complete document with a clear decision summary.
  Use the host's structured question interface to request approval of the exact design/context
  versions and scope, with Approve, Request changes, and Defer options. Do not preselect approval.
  Record `Approved` only after explicit user consent; context approval, a ticket, silence, an
  unavailable user, or a request to continue is not design approval.
- Missing, draft, stale, incomplete, or conflicting LLDs block technical generation. Resolve
  implementation-blocking gaps first; mark irrelevant sections not applicable with a reason.
  Accepted deferred items may remain only when they cannot affect the current deliverable.
- Recheck both approvals at every technical-generation entry point, including direct skill/tool
  use. Read-only reviews and explanations remain exempt and must report missing approvals.
  Nontechnical documentation corrections do not require a new LLD approval.
- For a material change to connectors, flow boundaries, mappings, side effects, state, recovery,
  or deployment assumptions, version the affected LLD as Draft and obtain approval again. Changed
  business behavior first requires context delta approval. A changed context version invalidates
  the old LLD linkage until reconciled and explicitly approved. Preserve prior approval history;
  do not rewrite it as approval of new content. Minor implementation details and defect fixes
  already within both approved scopes do not require repeated design approval.
- After approval, continue safe implementation and isolated validation without another "next"
  prompt. Design approval does not authorize live tests, deployment, commit, push, PR publication,
  or merge; retain their separate permissions and read-only provider restrictions.

## Critical Information Checklist
Each item must be confirmed by the user, marked not applicable, or marked out of scope:

- Business objective, consumers, and measurable success criteria.
- Source and target systems, objects/resources, and operations (read, create, update, upsert, delete).
- Trigger and integration pattern: API (methods, paths), schedule, event, file, or on-demand.
- Data fields, mappings, identity/business key, transformation and default rules.
- Business outcome semantics: not found, duplicates, empty results, partial failure, and the
  expected response or status for each.
- Volume, frequency, payload size, and latency or throughput expectations.
- Data classification (PII, financial, health), retention, residency, and masking needs.
- Authentication and authorization for consumers and downstream systems (secret values are never
  collected in the context; only the mechanism and secure property names).
- Error handling, retry, idempotency, replay, and notification expectations.
- Deployment target, environments, and promotion constraints.
- Availability, RTO/RPO, and monitoring expectations where they apply.
- Constraints, dependencies, ownership, and explicit out-of-scope items.

## Accelerator Defaults
Non-critical implementation choices may use repository standards without asking: modular file
layout, naming conventions, pinned Mule/connector/MUnit versions, logging structure, correlation IDs,
and test structure. List each applied default in the context's **Accelerator Defaults** section so
the user can see and override it during approval.

## Change Control
- Before any modification, load the approved context and identify affected requirement IDs.
- A change already covered by the approved context (for example, fixing a defect that violates an
  approved requirement) may proceed only when also covered by a valid approved LLD, citing the
  requirement IDs. Otherwise obtain scoped design approval before technical changes.
- A new or changed behavior requires delta discovery: update the context, increment its version, set
  status `Draft`, list impacted artifacts, and obtain approval before changing code.
- If the context and an artifact conflict, the approved context wins; report the conflict and ask
  before changing the context.
- A legacy context file without approval metadata is treated as a draft: confirm it with the user
  before building from it.

## Location and Naming
- Store the approved context at `<project-root>/project-context.md`; create the project folder with
  only this file during discovery if needed.
- After context approval, store the project-specific LLD at `<project-root>/flow-design.md`.
- Requirement IDs: `BO-nn` business objectives, `FR-nn` functional, `DR-nn` data/mapping,
  `NFR-nn` non-functional, `SEC-nn` security, `ERR-nn` error behavior, `DEP-nn` deployment,
  `CON-nn` constraints.

## Anti-Patterns
- Generating code, RAML, or tests before the context is approved.
- Silently filling a critical gap with a "reasonable" assumption or with values from another project.
- Asking technical questions the user cannot answer when a business question or a disclosed
  accelerator default would do.
- Collecting secrets, credentials, or production hostnames in the context.
- Generated artifacts without requirement IDs, or tests whose expectations are not in the context.

## Review Checklist
- [ ] Context status is `Approved`, with version, date, and approver.
- [ ] LLD is complete and `Approved`, with version, date, approver, current context linkage, and
  coverage of the requested implementation; generated components match its approved design.
- [ ] `flow-design-studio-canvas.svg` exists beside the LLD, is embedded and full-size linked
  with relative paths, and has passed parse, readability and design-fidelity checks before the
  approval handoff. Mermaid alone does not satisfy this gate.
- [ ] No critical checklist item is unanswered or assumed.
- [ ] Every flow, test, configuration, and document maps to requirement IDs.
- [ ] Traceability matrix is current; no artifact implements behavior outside the context.
- [ ] Changes since approval went through delta discovery and re-approval.
