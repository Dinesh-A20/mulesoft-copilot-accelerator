---
name: full-project-generator
description: Orchestrates requirements analysis through architecture, contracts, implementation, tests, deployment, and reviews.
---

# Full Project Generator

## Trigger Conditions
- A business requirements package asks for an end-to-end Mule application.
- A generated project must include architecture, implementation, tests, CI/CD, and operations.
- The `mule-solution-architect` agent needs a complete delivery workflow.

## Workflow Steps
1. **Approve context**: invoke requirements-discovery; run interactive discovery until no critical gap remains and obtain explicit approval of `<project-root>/project-context.md`. Stop here while it is `Draft`. All later steps use only the approved context.
2. **Design architecture**: invoke integration-designer and api-led-designer as applicable; prepare design documentation only and distinguish evidence from unresolved decisions.
3. **Design and approve LLD**: define component sequences, connector operations, contracts/mappings as tables, justified files, recovery/state, and tests in `<project-root>/flow-design.md`. Follow the [LLD approval gate](../../instructions/context-first.instructions.md#low-level-design-approval-gate): obtain explicit approval of the exact design/context versions and scope before step 4 or any other technical generation.
4. **Generate RAML**: invoke raml-generator and validate fragments/examples.
5. **Generate project**: invoke mule-project-generator and enforce the [mandatory modular layout](../../instructions/mulesoft.instructions.md#mandatory-modular-project-layout): APIKit entry and resource routing flows together in `main-flow.xml`, dedicated per-business-flow XML files, grouped common subflows, separate configurations, and explicit `flow-ref` delegation. Apply the [implementation extraction criteria](../../instructions/mulesoft.instructions.md#implementation-module-extraction) before creating flows; example layouts and skill output lists are not mandatory file lists.
6. **Generate mappings**: invoke dataweave-generator for source/target and reusable transformations.
7. **Generate error handling**: invoke error-handling-generator for normalization, retries, and replay.
8. **Generate tests**: invoke munit-generator for success, negative, edge, timeout, and downstream failures.
9. **Generate deployment**: invoke deployment-generator and target runtime skill.
10. **Generate CI/CD**: invoke ci-cd-generator for build, test, scan, and promotion workflows.
11. **Generate documentation**: invoke documentation-generator for README, API, runbook, and recovery.
12. **Review security**: invoke security-reviewer and stop on hardcoded secret or disabled TLS findings.
13. **Review performance**: invoke performance-reviewer for volume, streaming, pagination, pools, retries, and cache.
14. **Review code**: invoke code-reviewer and report merge-blocking findings.
15. **Validate in isolation**: build the project, run MUnit and available static checks, then follow the agent's autonomous local validation loop for the contract-defined endpoint or trigger. Diagnose and fix failures in bounded batches with progress checks and escalation; rerun affected tests without weakening assertions.
16. **Present readiness and test with authorization**: follow the [shared development and validation workflow](../../../docs/agent-development-validation-workflow-plan.md). Report missing settings and secure-property names/references, ask the user to configure secrets securely when required, and obtain scoped authorization before controlled non-production runtime testing. A bounded direct `curl` request is permitted for HTTP; use the actual trigger otherwise. Rerun affected MUnit and authorized runtime checks after fixes.
17. **Final review and report**: review the tested implementation and traceability, then report passed, failed, and unrun acceptance criteria, side effects, risks, and next actions in chat. Do not treat code generation or mocked tests alone as end-to-end completion.

## Expected Outputs
- Approved Project Context Instruction
- Approved component-level LLD in `flow-design.md`, linked to the approved context version
- Requirements traceability matrix
- Architecture and API-led design
- RAML and reusable fragments
- Maven Mule project
- DataWeave mappings/modules
- Error handling and replay design
- MUnit suites and fixtures
- Deployment descriptors and CI/CD workflows
- README and operational runbook
- Security and performance reports

## Validation Rules
- Check the generated or enhanced app against `salesforce-pdf-api`: one authored Mule root with `main/`, `implementation/`, and `config/`. Require action-specific connector and Logger `doc:name` labels and MUnit evidence for the changed orchestration.
- Validate newly generated Logger expressions and isolated-runtime output against the [shared logging standard](../../instructions/logging.instructions.md#generated-logger-presentation); report collector compatibility separately and do not claim unrun checks passed.
- Distinguish physical duplicate source trees from Studio source-folder entries and their physical parents. Never delete `src/main` or exclude required source resources to simplify Package Explorer; use view filters for presentation-only requests and preserve normal Maven/MUnit build mirrors.
- Technical generation does not start until the Project Context and matching LLD are both `Approved`; recheck validity at handoffs and do not assume critical requirements or approval.
- Every requirement ID maps to implementation, tests, and documentation, or to an explicit user-approved gap; no artifact implements untraced behavior.
- Project builds and MUnit suite completes or failure evidence is returned.
- New and modified flows must satisfy the mandatory modular layout, including safe extraction of touched business flows, consolidation of APIKit routes in main, loaded XML modules, and resolved cross-file references. Do not mark generation complete for a monolithic implementation.
- Include a main-to-business reference map and MUnit evidence for the real cross-file orchestration path; do not mock internal `flow-ref` calls in that integration check.
- Use MuleSoft-native implementation and validation artifacts, including MUnit and the Mule HTTP Request connector; do not generate standalone scripts or code in other languages as test clients.
- Direct `curl` commands are a narrow exception for separately authorized controlled runtime checks, not a replacement for Mule-native automated tests. Preserve isolated-test rules, secure configuration, production and remote-write restrictions, and finite request budgets.
- Contract-derived MUnit assertions check response and observable side effects; when safely available, an actual local listener is exercised over HTTP and its result is reported separately from flow-level mocked tests.
- Validation uses isolated test state and mocked external dependencies; blocked or unexecuted checks are reported, not presented as passing.
- If manual HTTP commands are supplied, verify their request bytes and shell quoting separately from MUnit when execution tools permit; use the same UTF-8 request fixtures and report any unverified manual checks.
- No hardcoded secrets, credentials, or private endpoints.
- API contracts have positive and error examples.
- Deployment is target-specific and promotion-safe.
- Security and performance gates include evidence.
