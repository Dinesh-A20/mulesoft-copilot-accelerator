---
name: integration-designer
description: Produces enterprise integration decomposition, interaction patterns, and technical designs for Mule 4 solutions.
---

# Integration Designer

## Trigger Conditions
- Business requirements introduce one or more source and target systems.
- A solution needs interface discovery, sequencing, or integration patterns.
- The architect must assess synchronous, asynchronous, batch, or event integration.

## Workflow Steps
1. Extract actors, systems, business transactions, payloads, volumes, and SLAs from the approved Project Context Instruction; return to requirements-discovery for any gap rather than assuming.
2. Identify authoritative systems and ownership boundaries.
3. Select request-response, event, batch, streaming, or callback interactions.
4. Define message, file, API, database, and connector endpoints.
5. Specify sequencing, idempotency, retries, timeout, replay, and dead-letter behavior.
6. Produce interface and sequence documentation, plus a file/flow responsibility map using the [mandatory modular project layout](../../instructions/mulesoft.instructions.md#mandatory-modular-project-layout). Apply the [implementation extraction criteria](../../instructions/mulesoft.instructions.md#implementation-module-extraction) first; record requirement IDs, responsibility, callers, and a concrete extraction rationale per implementation module.
7. Prepare `<project-root>/flow-design.md` and the mandatory companion `<project-root>/flow-design-studio-canvas.svg` from the [LLD template](./flow-design-template.md), following the [LLD approval gate](../../instructions/context-first.instructions.md#low-level-design-approval-gate). Generate both after context approval and before requesting LLD approval. Show each source/connector operation and core/EE processor, input/output/media type, variables, conditions, references, mappings, error scope, side effects, recovery/state design, and final outcome. For maintenance, show the affected before/after flow, baseline, regression scope, and rollback.
8. Resolve blocking gaps, present the complete LLD, and obtain explicit approval of its exact version, linked approved context version, and scope before handing off to generation. Record approval metadata only after consent. While Draft, produce design documentation only, not executable artifacts or tool scaffolding.

### Studio-style connector canvas

- As part of step 7, draw a separate lane per actual flow/subflow and named handler, with
  left-to-right execution and one node per connector source/operation or core/EE processor.
  Include meaningful `doc:name` labels (or keyed labels/tooltips), exact operation types,
  configuration references, branch conditions, and registered Flow Reference targets.
- Draw actual nested containers for Until Successful, Try, For Each, and other scopes when
  present; preserve their child processors and local error boundaries. Show ordered handler
  routes and distinguish annotations/return paths from real processors. Do not invent scopes,
  connectivity, state, or extra flows to make a diagram resemble a template.
- Always create the self-contained, script-free local `flow-design-studio-canvas.svg` beside
  `flow-design.md`. Embed it with a relative image link and provide a full-size relative link,
  legend, accessible description, and text-lane fallback. Mermaid can add a logical overview
  but never replaces the SVG file, even when Mermaid renders correctly.
- Before presenting the LLD for approval, check file existence, SVG parsing, relative links,
  readable rendering in the target Markdown preview, and agreement with the component inventory
  and step tables. Expose actual processors inside scope containers; a collapsed "Try / HTTP GET"
  box is not a connector-level representation of its contents. Report unavailable preview
  verification as a blocker; do not mark the design ready for approval.
- Verify nodes, labels, order, references, branches, and scope membership against the source
  baseline for maintenance or the explicit proposed sequence for a new app. Mark the view
  Studio-style, not an actual screenshot or verified Studio import; do not start a runtime to
  draw it or claim planned nodes already exist.

## Expected Outputs
- Capability and system context model
- Interface catalog
- Sequence or event-flow diagram
- NFR, retry, and failure matrix
- Recommended API-led decomposition
- Project-local `flow-design.md` with component-level diagrams, connector inventory, step tables, traceability, open decisions, and explicit approval metadata
- Mandatory project-local `flow-design-studio-canvas.svg`, embedded in the LLD with a full-size relative link, legend, accessible description and text fallback

## Validation Rules
- Every interface has owner, contract, security, and SLA.
- Side-effect operations are idempotent or guarded.
- Failure and replay behavior is explicit.
- Volume assumptions are measurable.
- The LLD is implementation-ready only when its required decisions and evidence are complete and its approval matches the current context and scope. A worked example, context approval, or unavailable user is not design approval.
- Reject an LLD with no companion `flow-design-studio-canvas.svg`, broken image/full-size links, unreadable rendering or only Mermaid/business-level diagrams. Also reject a canvas that hides processors, collapses scope contents, misplaces retry/error boundaries, or differs materially from its step tables/reference map. Resolve these issues before requesting approval or generating code.
- Designs require one `main-flow.xml` containing the orchestration entry and APIKit resource routing flows, dedicated per-business-flow XML files, capability-grouped shared subflows, separate configuration files, and a shallow `flow-ref` call graph. Preserve APIKit dispatch and independent source semantics.

## Supporting Artifacts
- Use `interface-catalog-template.md` for deliverables.
- Use [flow-design-template.md](./flow-design-template.md) for the approval-ready LLD; see the [illustrative worked example](../../../docs/low-level-flow-design-example.md) for presentation only, not project requirements.
