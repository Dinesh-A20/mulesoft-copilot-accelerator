---
name: mule-project-generator
description: Scaffolds Maven Mule 4 projects with modular flows, global configs, APIKit, properties, and packaging.
---

# Mule Project Generator

Before scaffolding or changing technical artifacts, enforce the [LLD approval gate](../../instructions/context-first.instructions.md#low-level-design-approval-gate): verify both the approved context and matching approved `flow-design.md`, including versions and requested scope. If either is invalid, return to discovery/design without creating POM, artifact metadata, properties, or Mule files.

## Trigger Conditions
- A new Mule application is approved from architecture and RAML artifacts.
- Existing project structure must align to enterprise accelerator conventions.

## Workflow Steps
1. Confirm `<project-root>/project-context.md` is `Approved`; derive artifact ID, domain, layer, API version, and runtime requirements from it. Stop and return to requirements-discovery if it is missing, draft, or does not cover the request.
2. Generate Maven project and mule-artifact metadata.
   Resolve paths from the target `pom.xml`, not the current editor folder. Reuse exactly one authored `src/main/mule` root; generate entries in `main/`, business/shared/error modules in `implementation/`, and globals in `config/`, including when enhancing a legacy application. Never clone `target/` or append a second source path.
3. Inventory filenames, registered flow/subflow names, responsibilities, and references using the [mandatory modular project layout](../../instructions/mulesoft.instructions.md#mandatory-modular-project-layout). Before scaffolding, apply the [implementation extraction criteria](../../instructions/mulesoft.instructions.md#implementation-module-extraction); record each implementation module's requirement IDs, callers, and extraction rationale. Scaffold one thin `main-flow.xml` containing APIKit routing flows, dedicated business-flow XML files, and only the shared-subflow/configuration/error-handler files actually needed.
4. Add secure/environment properties and APIKit routes.
5. Add connector dependencies and policy configuration placeholders. Before generating each external connection, complete the [connector-first recovery assessment](../../instructions/mulesoft.instructions.md#connector-first-recovery) for its pinned version and operation; prefer supported native reconnection over repeated flow retries.
6. Generate build scripts and project documentation.
7. Ensure all generated XML modules are loaded (including explicit `mule-artifact.json` config lists), validate against the pinned connector schemas, compile with the project's Mule Maven Plugin, and run MUnit across the orchestration path before declaring the project complete.

## Expected Outputs
- Complete Maven project structure
- Mule XML configurations
- `pom.xml` and `mule-artifact.json`
- Properties and secure properties scaffolds
- Build and run instructions
- File/flow responsibility inventory with requirement IDs, callers, extraction rationale, and main-to-business reference map

## Validation Rules
- Project builds on supported Mule and JDK versions.
- No credential or environment hostname is hardcoded.
- Flow references resolve; connector configs exist.
- Verify apparent Studio duplicates against physical paths and `.classpath` before cleanup. A physical `src/main` parent and its source-folder entries refer to the same files; retain both the directory and valid source entries. Address display-only duplication through Package Explorer view filters, not deletion or Eclipse resource exclusion.
- Inspect each generated connector source, operation and Logger for a meaningful Studio `doc:name`: identify what it reads, writes, publishes, or logs. Generic component names do not pass review.
- For newly generated Loggers, follow the [presentation and compatibility standard](../../instructions/logging.instructions.md#generated-logger-presentation). Validate expressions and actual isolated-runtime output, including safe JSON escaping and correlation; check collector assembly and encoding where authorized and available, and report unverified results.
- The mandatory layout applies to all new projects and every new or modified flow. Extract touched business flows from shared legacy XML files, consolidate affected APIKit resource flows in `main-flow.xml`, remove old definitions, and preserve behavior without refactoring unrelated functionality.
- Each business flow has its own XML file; shared subflows may be grouped by capability. Keep APIKit resource flows together with the listener/router in `main-flow.xml`, not in separate route files. Configuration files contain no business logic.
- APIKit routes in `main-flow.xml` delegate to their business modules through `flow-ref`; preserve generated registered names and use filesystem-safe business filenames. Reference names, not filenames, and do not call unrelated operations from main.
- All required files load, registered names are unique, and an integration test exercises main through the actual referenced business modules without mocking internal `flow-ref` calls. Layout violations block completion.
- Public contracts map to APIKit routes.
- APIKit resource flow names use its generated backslash path convention, such as `post:\v1\orders:api-config`, and contain no forward slashes or other invalid flow-name characters.
- Use only attributes supported by the pinned APIKit and connector schemas; each connector config has exactly one connection definition.
- Verify Maven `groupId:artifactId` uniqueness in the active workspace. Resolve duplicate project imports instead of arbitrarily renaming a published artifact.
- Keep configured output directory, file name, File Connector path, and API response filename consistent; never use a remote web URL as a filesystem directory.
- Incremental file sync flows: read the existing file inside a `try` that treats only `FILE:ILLEGAL_PATH` as "no file", materialize it to `application/java` before rewriting the same path, and serialize requests (`maxConcurrency="1"`, single replica) because file and watermark are per-instance state.
- Store watermarks in a persistent Object Store (`org.mule.connectors:mule-objectstore-connector`, `os` namespace) and commit them only after the target write succeeds; a missing or empty target forces an initial load instead of trusting a stale watermark.
- Document that files open in Excel on Windows are locked and make writes fail; the flow must not advance its watermark on that failure.

## Supporting Artifacts
- Use `templates/mule-project/` as the source scaffold.
