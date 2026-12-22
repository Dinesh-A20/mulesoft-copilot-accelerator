---
applyTo: "**/*.{xml,raml,yaml,yml,properties}"
---
# MuleSoft Development Instructions

## Purpose
Set implementation standards for production-grade Mule 4 applications.

## Scope
Maven projects, Mule configurations, flows, connectors, configuration properties, transformations, and packaging.

## Mandatory Standards
- Create or modify Mule artifacts only from an approved Project Context Instruction under the [context-first workflow](./context-first.instructions.md); annotate flows with the requirement IDs they implement (for example, `doc:description="FR-10"`).
- Before technical generation or modification, also verify the matching approved component-level `flow-design.md` under the [LLD approval gate](./context-first.instructions.md#low-level-design-approval-gate); context approval alone does not authorize implementation.
- Use Maven and the Mule Maven Plugin.
- Use DataWeave 2.0; keep transformations maintainable and testable.
- Use APIKit for RAML contract implementation.
- Externalize all environment-specific values.
- Configure connection and HTTP timeouts.
- Follow the connector-first recovery assessment below before generating external connector configuration or operation retries.
- Use standard named global configurations.
- Include correlation ID propagation and structured logging.
- Catch and normalize all known and unknown errors.
- Apply the mandatory modular project layout below to every new application and every new or modified flow; monolithic placement is not an acceptable existing convention to preserve.

## Connector-first recovery

- For every external connector introduced or changed, inspect the pinned connector/runtime version,
  connection type, operation or source, and its supported schema and authoritative documentation.
  Record native reconnection support as supported, unsupported, or unverified; capture evidence and
  the applicable connection errors, startup versus runtime behavior, retry count/delay semantics,
  exhaustion behavior, and whether an operation is re-executed. Do not infer support from another
  connector or a generic reconnection element; do not generate guessed attributes. Use local
  connector metadata/docs where sufficient; external research retains its access/approval rules.
- Prefer connector-native, finite reconnection for covered transient connectivity failures when
  consistent with approved requirements. Put it at the connector-supported configuration location.
  Externalize supported settings and fit attempts, connection/operation timeouts, and delays within
  the approved end-to-end time budget. Do not generate reconnect-forever as a default.
- Re-establishing a connection is not a guarantee of safe business-operation replay. Reconnection
  does not by itself resolve throttling, business validation, authorization errors, or an ambiguous
  write timeout. Check operation idempotency, transaction boundaries, repeatable inputs, and
  partial side effects before allowing any mechanism to re-execute an operation.
- Do not wrap connectors or entire flows in `until-successful`, recursive `flow-ref` calls, or
  repeated handlers by default. Add an operation-level retry only for an identified transient
  failure not adequately covered by native recovery, with approved finite limits, delay/backoff
  where supported, explicit eligible errors, replay safety, and final error propagation. Honor
  documented server retry guidance for throttling; do not reconnect to solve a rate limit.
- Account for SDK/driver retries, connector reconnection, flow retries, and redelivery together.
  Avoid overlapping recovery layers; document any necessary combination and its maximum effective
  attempts and elapsed-time budget, including nested amplification. Unsupported native recovery
  is not automatic permission to add a loop. If support is unverified, report the gap and resolve
  it before generating recovery configuration; ask only for unresolved business recovery decisions.
- Record the assessment and selected owner of recovery in existing design/runbook or context
  traceability, mapped to approved error/NFR requirement IDs. Preserve an approved no-retry policy
  and existing application behavior; behavioral changes require the applicable delta approval.
- Validate the exact DSL with the project build. Test application failure handling and exhaustion
  in isolated MUnit, but do not claim a mocked connector operation proves native reconnection.
  Verify actual reconnect/replay behavior only in a separately authorized safe integration test;
  otherwise report it unverified.

## Naming Conventions
- Applications: lowercase kebab-case.
- Flows: `source-operation-purpose-main`.
- Business orchestration: `resource-operation-process`; system integrations: `system-resource-operation-system`. Preserve existing registered names.
- Subflows: `operation-purpose-process`.
- XML files: `main-flow.xml`, `<resource>-<operation>-flow.xml`, `common-<capability>-subflows.xml`, and `<technology>-config.xml`.
- Global configuration names: `<technology>-<purpose>-config`.
- Properties keys: lowercase dot notation, such as `salesforce.auth.host`.
- DataWeave files: purpose-oriented `.dwl` names.

## Mandatory modular project layout

Use [salesforce-pdf-api](../../salesforce-pdf-api/src/main/mule/) as the structural reference, not as a source of application-specific endpoints, connectors, or data. Resolve the application's own Maven root before scaffolding. Under its single `src/main/mule`, place entry points in `main/`, business flows, shared subflows and named error handlers in `implementation/`, and configuration-only XML in `config/`. Apply the same placement when adding or changing a flow in an existing app.

- **Studio display names:** Give every connector source and operation a concise `doc:name` describing its action and business object or destination (e.g. `Query exportable Salesforce opportunities`, `Write opportunity CSV`). Give every Logger a `doc:name` stating the exact event it records (e.g. `Log opportunity export row count`). Reject defaults such as `Query`, `Write`, `Logger`, or `Logger 2`. Bind `doc` to `http://www.mulesoft.org/schema/mule/documentation`; do not invent a `displayName` XML attribute or rename registered elements to label the canvas.
- Use one `main-flow.xml` per application for the primary entry/orchestration flow and APIKit resource routing flows. Keep these flows thin: accept and route the event, then invoke business functionality through `flow-ref` rather than implementing it inline.
- Place each business flow in its own dedicated XML file, with one top-level `<flow>` or non-shared business `<sub-flow>` per file. Do not combine independent operations into a single business XML file.
- For APIKit, keep the listener, router, and generated resource flows together in `main-flow.xml`; do not create separate route XML files. Preserve APIKit's required registered resource flow names. Each resource flow delegates through `flow-ref` to the corresponding business flow in its own XML file.
- Route only the requested operation. The main entry reaches business flows directly or through APIKit resource flows; it must not invoke every CRUD operation in sequence merely to demonstrate orchestration.
- Keep any additional required scheduler or event source in its own entry-flow XML file, delegating to business functionality with `flow-ref`. Do not remove, duplicate, or change trigger behavior to force unrelated sources into the main flow.
- Group only genuinely shared `<sub-flow>` definitions by capability in dedicated reusable files, such as `common-validation-subflows.xml`. Keep named reusable error handlers in `common-error-handlers.xml`; reference them as error handlers, not as flows.
- Put global elements, configuration-properties declarations, connector configurations, and Object Store definitions in configuration-only XML files such as `global-config.xml`, `http-config.xml`, and `object-store-config.xml`. These files must not contain business flows or subflows.
- Keep RAML, DataWeave, and environment/secure properties under their resource folders, and MUnit suites and fixtures under test folders. Use meaningful lowercase kebab-case filenames and create only the modules the application needs.
- A `flow-ref` references the registered flow/subflow name, not an XML filename. Keep the call graph shallow, explicit, and acyclic; avoid unnecessary pass-through wrappers other than required routing boundaries.

Example layout (illustrative, not a mandatory file list; business files repeat per required operation):

```text
src/
  main/
    mule/
      main/
        main-flow.xml
        opportunity-export-scheduler-flow.xml
      implementation/
        opportunity-export-flow.xml
        salesforce-opportunity-get-flow.xml
        common-validation-subflows.xml
        common-error-handlers.xml
      config/
        global-config.xml
        http-config.xml
        salesforce-config.xml
    resources/
      api/
      dwl/
      properties/
  test/
    munit/
      main-flow-test-suite.xml
      accounts-get-by-id-flow-test-suite.xml
    resources/
```

Reuse the existing source root; never append `src/main/mule` to a path already ending in it, register an IDE alias as another root, or scaffold from a packaged source copy under `target/`. Before and after generation, check the authored tree and any IDE source-root entries for duplicates within this application; exclude build outputs and independent Maven applications. If a second authored tree exists, compare contents and references before moving or deleting anything. Update `mule-artifact.json` when it explicitly lists `configs`, and verify the nested modules load through the Mule Maven build and MUnit. Do not copy them back to the root to fix loading.

Studio's Package Explorer can show source entries such as `src/main/java` alongside the physical `src` > `main` folder containing those same files. This is not a second source tree. Resolve the displayed entries to filesystem paths and inspect `.classpath` and `.project` before cleanup. Never delete the physical parent, exclude it through Eclipse resource filters, or remove valid source entries to hide this presentation. Use a Package Explorer view filter when the user wants fewer visible entries. Maven/MUnit packaged source mirrors are normal build outputs, may be recreated, and must not be deleted merely to fix the IDE presentation.

Before modifying a business flow co-located with other flows, extract the touched business flow into its dedicated file and update directly required orchestration/configuration boundaries and references. Move affected APIKit resource routing flows into `main-flow.xml`. Remove old definitions and update explicit config lists rather than duplicating them. Preserve public contracts, registered names, event variables, error scopes, transactions, concurrency, and source behavior. Do not bulk-refactor unrelated legacy functionality; report any remaining legacy layout outside the changed scope.

This layout is a blocking generation and review requirement, not a recommendation. Reject new or modified monolithic business flow files, separate APIKit route XML files, mixed configuration/business files, duplicate definitions, unresolved references, or unloaded modules. Multiple thin APIKit routing flows in `main-flow.xml` are required, not a monolithic-business-flow violation. Verify the main-to-business call path with an MUnit integration test that does not mock internal `flow-ref` calls.

### Implementation module extraction

- Decide which flows are necessary before applying the one-business-flow-per-file rule. That rule
  does not require a separate flow for each connector call, transformation, status, variable, or Logger.
  Keep cohesive steps of one business operation together in its dedicated business file.
- Before creating an implementation module, record its requirement IDs, responsibility, callers,
  and extraction rationale in the existing file/flow inventory. Extraction must serve an approved
  business operation, actual shared behavior, or a distinct processing, error, transaction, or
  execution boundary that would otherwise be obscured. Hypothetical future reuse is not sufficient.
- Keep simple response construction in its owning flow or error-handler branch by default. For
  example, setting a 404/405 status and payload does not justify a separate technical flow/file.
  Retain a separate module when a concrete reuse or boundary requirement justifies it.
- Create capability-grouped common subflow files only for genuinely shared behavior, and named
  reusable error-handler files only when needed. Do not scaffold empty, unused, pass-through,
  generic retry, logging, or validation modules merely to match an example or expected-output list.
- Do not use line counts, processor counts, or number of callers alone to accept or reject a module.
  Preserve required routing and independent source boundaries; do not merge unrelated business
  operations or inline business logic into main/config files to reduce the file count.
- These rules govern generation and scoped maintenance, not automatic cleanup of existing apps.
  Consolidate existing modules only within authorized scope and the applicable context approval;
  preserve contracts, error scope, transactions, variables, concurrency, and side effects. Update
  callers, explicit config lists, tests, and traceability, and run the Mule build and affected MUnit.

## Best Practices
- Follow the mandatory layout above and reuse capability-focused subflows.
- Disable auto-generated sample data and debug-only routes.
- Enrich only required fields.
- Reuse object stores, cache scopes, and connection pools.
- Configure size limits and streaming for batch and bulk operations.
- Preserve original IDs and business keys for idempotency.

## Anti-Patterns
- DataWeave logic embedded across many flows without reuse.
- Deeply chained flow-ref graphs.
- Infinite retries or duplicate side-effect sends.
- Hardcoded hostnames, credentials, queue names, or secrets.
- Catch-all handlers that hide cause and status.
- Shared mutable variables across async scopes.
- Multiple business flows in one XML file or business logic mixed with global configurations.

## Review Checklist
- [ ] Project builds reproducibly.
- [ ] Flows use clear names and no dead routes.
- [ ] Global settings are environment independent.
- [ ] Connector operations define size/time limits.
- [ ] Error paths return stable contracts.
- [ ] Logs exclude secrets and regulated payloads.
- [ ] New and modified flows follow the mandatory modular layout and have a working orchestration path.
- [ ] All required XML modules load, names are unique, and cross-file references resolve.
