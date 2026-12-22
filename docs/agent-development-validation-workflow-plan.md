# Agent Development and Validation Workflow Plan

**Status:** Agent guidance implemented on 2026-12-07 at the user's request. This document is the
shared operating workflow for both architect agents. Runtime execution and acceptance scenarios
remain unverified; these instructions do not authorize any live test.

**LLD approval amendment (2026-12-22):** apply the separate
[LLD approval gate](../.github/instructions/context-first.instructions.md#low-level-design-approval-gate)
before technical generation. Static guidance checks do not prove agent or host enforcement.

## Objective

Extend both Mule architect agents so they continue from approved requirements through development,
testing, controlled runtime validation, fixes, and a final evidence-based report. The agents should
present the next required action when user input or authorization is needed and resume the workflow
after it is provided.

Completion means the approved, testable acceptance criteria have passed. It does not mean every
possible failure has been eliminated.

Use technical knowledge, repository evidence, and authoritative documentation as appropriate to
resolve implementation details without asking the user to research them. Disclose non-critical
defaults; verify factual claims and do not infer missing critical requirements or approvals.
For authorized implementation, track requested phases and prerequisites in session state, marking
work completed, pending, blocked, or explicitly deferred. After each phase or user response, continue
directly to the next safe, authorized phase through PR publication and review. Progress updates,
passing tests, and partial milestones are not stopping points; do not require the user to say "next."
Finish independent authorized work even when another task is blocked. Before pausing, state the
blocker, provide ordered scenario-specific manual steps and their expected results and side effects,
and ask for the exact input needed to resume. After the response, continue the remaining phases.
Do not wait indefinitely for external review or bypass any required approval, safety gate, or
read-only restriction.

After a controlled live test or other completed authorized change batch, immediately prepare the
local branch-and-commit proposal. Obtain explicit approval of the source revision, new branch, file
scope, and commit message; then create the branch, commit only the approved files, and verify the
result. Continue to the PR phase without waiting for another prompt. Local commit approval does not
authorize a push, PR creation, or merge; report policy restrictions and any outstanding checks.

## Scope and existing constraints

- Apply the workflow to the [solution architect](../.github/agents/mule-solution-architect.agent.md)
  for new applications and the [maintenance architect](../.github/agents/mule-maintenance-architect.agent.md)
  for existing applications, using their respective context and change-control gates.
- Preserve the [context-first workflow](../.github/instructions/context-first.instructions.md):
  obtain context and matching LLD approval before technical generation or changes; a defect already
  covered by both approved scopes may proceed without redundant approval.
- Keep isolated automated tests separate from controlled tests against real services. The existing
  agent guidance prohibits production systems, real credentials, and shared output files in
  autonomous local validation. The separate controlled integration-test phase must not weaken that
  isolated-test rule or bypass organizational policies.
- Keep ADO read-only restrictions and the GitHub restrictions except for the separately
  approval-gated PR workflow in the [GitHub MCP integration plan](./github-mcp-integration-plan.md#approved-pr-publication-workflow).
  This plan itself does not authorize remote writes, deployment, or production testing.

## End-to-end workflow

### 1. Discover and approve

1. Understand the business request, trigger, expected outcomes, error cases, security, and constraints.
2. Inspect existing project evidence when maintaining an application; ask about missing or conflicting
   requirements.
3. Prepare the Project Context or required delta and obtain explicit approval before applicable
   technical changes. Record the requirement IDs and acceptance criteria.
4. For maintenance, preserve read-only REVIEW and TROUBLESHOOT modes: return evidence and findings
   without modification, application startup, or live requests unless the user authorizes a transition
   to implementation and the applicable context gates are satisfied.

### 2. Design and approve the LLD

1. After context approval, prepare `<project-root>/flow-design.md` and the mandatory companion
   `<project-root>/flow-design-studio-canvas.svg` using the
   [LLD template](../.github/skills/integration-designer/flow-design-template.md).
2. Present end-to-end source/connector/processor steps, branches and references, mappings and
   variables, justified files, verified recovery capabilities, state decisions, and test scenarios.
   Embed the self-contained Studio-style SVG with relative image/full-size links, a legend,
   accessible description and text fallback. Show separate processor nodes inside actual scope
   containers; do not collapse Try/connector contents into one box. Verify file existence, SVG
   parsing, readable target-preview rendering and fidelity to the LLD before requesting approval.
   Missing SVG, broken links, unreadable rendering, Mermaid-only delivery or unavailable preview
   verification blocks the approval handoff and technical generation; report the blocker explicitly.
   For maintenance, show the scoped before/after design, source baseline, regressions, and rollback.
3. Resolve blocking gaps and obtain explicit approval of the exact LLD version, current approved
   context version, and scope. Record date and approver only after consent. Existing valid approval
   may be reused when it covers the change; review-only work remains read-only.
4. Until approval, produce design documentation and read-only evidence only, not RAML, DataWeave,
   tests, configuration, POM/artifact metadata, pipelines, or tool-generated scaffolding.
5. Recheck both approvals before technical generation and at handoffs. Material design changes
   require reapproval; changed requirements require context approval first. Retain all separate
   runtime-test, deployment, commit, push, PR, and merge permissions.

### 3. Develop and validate in isolation

1. Generate or update only modules, mappings, configuration, and error handling covered by both
   the approved context and LLD; direct generation skill/tool calls must perform the same check.
2. Build the application and run MUnit using sanitized fixtures, mocked dependencies, and isolated
   file and Object Store state.
3. Exercise the real entry-to-business orchestration path and the relevant success, failure, and
   boundary cases. For an HTTP contract, use the existing Mule-native loopback test where available.
4. Diagnose failures, apply focused fixes, and rerun affected tests. Do not weaken assertions or
   present unexecuted tests as passing.

### 4. Present runtime readiness and next actions

After required isolated checks pass, report the results and present the applicable next actions.
If they fail or cannot run, diagnose or report that blocker instead of treating validation as passed.

- Configure missing non-secret settings or secure-property **names and references**.
- Start the application in an approved test environment.
- Approve a bounded integration test and its expected side effects, or defer it.
- Resolve a specific blocker if the runtime, connector, or safe test environment is unavailable.

Do not require secure properties when they are not needed. If they are needed, ask the user to
configure them through an approved secret manager or secure-property mechanism. Never request secret
values in chat, print them, hardcode them, or put them in command arguments, logs, or test evidence.
Confirm readiness without reading or displaying the values.

### 5. Obtain authorization for controlled runtime testing

Before any real-system request or shared-file write, confirm:

- The non-production environment, application and endpoint or trigger, and permitted dependencies.
- The identity and approved secret-injection mechanism, without collecting credentials.
- The test data, expected requests, startup effects, output/state changes, and any required backup.
- The number of attempts, cleanup and recovery steps, and the user's explicit authorization.

Authorization for one test does not authorize unrelated systems, production use, repeated requests,
or deployment. If safe isolation, permissions, or policy approval are unavailable, report the
blocker rather than starting or invoking the application.

### 6. Start and test the running application

1. Start the application only through an approved runtime and secret-injection method. Verify readiness
   and identify processes started for this test.
2. For an HTTP endpoint, use a bounded, explicitly authorized `curl` request (`curl.exe` on Windows)
   with explicit connection and total timeouts, verified shell quoting, and no automatic retries or
   redirects. Readiness probes must also be authorized and non-mutating. Send requests against the confirmed
   target. Verify status, response contract, and relevant side effects; use approved secure
   authentication without exposing secrets in commands or output.
3. For non-HTTP integrations, validate the actual approved trigger instead of inventing an endpoint.
4. For file exports, verify the resulting file and relevant checkpoint behavior without exposing
   business records. Do not overwrite or reset existing state without authorization.
5. Record isolated MUnit, runtime, and controlled integration results separately. Clean up only
   temporary resources and processes started for validation, preserving any user-owned resources.

### 7. Fix and retest

1. Identify the failing stage and root cause using sanitized evidence.
2. Fix only behavior covered by approved requirements and LLD; perform context delta discovery and
   approval for changed requirements, and obtain design reapproval for material design changes.
3. Rerun affected MUnit tests, then repeat the relevant runtime test within the approved request and
   side-effect scope. Obtain renewed authorization when another request exceeds that scope.
4. Before each batch, set a finite attempt/time budget and keep any integration requests within the
   user's authorized budget. Reassess progress after each batch; continue with another bounded batch
   only when evidence of progress and remaining authorization support it. When repeated attempts
   make no progress, prerequisites are missing, or a retry could be unsafe, pause, report evidence and
   options, and ask the user how to proceed. Do not loop indefinitely or claim completion.

### 8. Final review and response

- Review changed modules, requirements traceability, security, error paths, and recovery behavior.
- Verify each **in-scope** acceptance criterion with available evidence. Report untested flows and
  environmental limitations explicitly.
- Summarize changes, test commands or actions, results, side effects, remaining risks, and next
  actions directly in chat.
- Mark the outcome successful only when required checks pass; otherwise report the blocker or failure.
- If the user defers a required runtime test, report the implementation as runtime-unverified rather
  than end-to-end complete. Do not claim every possible flow or failure mode is covered.

## Implemented changes

1. Updated both agent definitions with the sequence, readiness handoff, final review, and conditional
   runtime-testing phase.
2. Preserved isolated validation rules and defined the separate approval and safety
   boundary for controlled integration testing, including permitted `curl` use without exposing secrets.
3. Replaced the three-cycle stop rule with bounded cycles, progress checks, and escalation;
   never bypass safety stops or user authorization.
4. Aligned the full-project generation skill, README, and generated-project checklist. No application
   artifacts or MCP connection settings were changed.
5. Behavioral validation of NEW and maintenance paths, including read-only modes and projects without
   HTTP endpoints, remains pending. Documentation checks do not prove agent execution.

## Acceptance scenarios

| Scenario | Expected result |
| --- | --- |
| Incomplete or unapproved requirements | Ask for clarification and approval; do not generate or change technical artifacts. |
| Context approved, but LLD missing or Draft | Prepare/present design documentation only; do not generate technical artifacts, even through a direct skill/tool call. |
| LLD approval requested, but user unavailable, defers, or cancels | Keep design unapproved; do not infer consent or proceed with technical generation. |
| LLD context linkage is stale or implementation exceeds its scope | Reconcile the design and obtain applicable approval before changing technical artifacts. |
| Complete LLD explicitly approved | Record exact versions, scope, date and approver; continue authorized implementation without a redundant next prompt. |
| Legacy defect covered by context but no approved LLD | Obtain focused design approval before technical changes, without redesigning unrelated functionality. |
| Existing approved LLD covers a minor fix | Reuse valid approval; preserve approved boundaries and run affected regressions. |
| Read-only review has no approved LLD | Report the missing design and findings; do not generate implementation or demand approval merely to read. |
| Isolated MUnit failure | Diagnose, fix an approved defect, and rerun affected tests; report the actual result. |
| Secure properties missing | List names and approved setup method, not values; wait for confirmation. |
| Secure properties not required | Continue without an unnecessary credential prompt. |
| An implementation detail is documented or discoverable | Resolve it from available evidence; ask the user only for decisions or information that remain necessary. |
| A manual prerequisite blocks one task | Continue other authorized work, then give ordered steps, expected results, side effects, and the agent's next action. |
| A phase passes or a user supplies requested input | Continue the next authorized phase without asking the user to prompt again. |
| Runtime or safe test environment unavailable | Report the blocker; do not claim a runtime test passed. |
| HTTP test authorized | Verify readiness, execute only the approved bounded request, and check response and side effects. |
| Non-HTTP trigger | Validate the approved trigger; do not add an endpoint solely for testing. |
| Request fails or times out | Diagnose safely; do not retry an uncertain side-effecting request without checking its state and authorization. |
| Repeated failure with no progress | Pause with evidence and options; do not loop indefinitely. |
| In-scope checks pass | Report evidence and completion, distinguishing mocked and live results. |
| Read-only review | Report findings without changing artifacts or running an unauthorized live test. |
| PR publication or review is pending | Follow the publication approval gate; report pending human action and how to resume, without waiting indefinitely or claiming approval. |

Use synthetic fixtures and a disposable non-production environment for workflow validation. Report
each scenario as passed, failed, or not run; a written plan is not evidence that the agents executed it.

## Risks and rollback

- **Secrets or sensitive data:** use approved secret handling, minimal evidence, and sanitized logs.
- **Unintended side effects:** scope and authorize requests, backups, retries, and cleanup.
- **False success:** require observable evidence for each approved acceptance criterion.
- **Stalled retries:** use bounded cycles and user escalation rather than unlimited attempts.
- **Rollback:** revert only the approved agent and documentation changes if the workflow proves
  unsuitable; do not revert unrelated work or alter application data.