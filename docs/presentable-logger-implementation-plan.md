# Presentable Mule Logger Output: Implementation Plan

**Status:** Repository guidance implemented. No generated application was changed; runtime output
and target collector compatibility remain unverified.

## 1. Objective

Make newly generated Mule application logs easier to read without sacrificing security,
correlation, operational usefulness, or compatibility with the approved logging environment.
Preserve the existing rules for approved Project Contexts and controlled changes.

## 2. Pre-implementation baseline

- Both [solution](../.github/agents/mule-solution-architect.agent.md) and
  [maintenance](../.github/agents/mule-maintenance-architect.agent.md) agents already instruct
  agents to generate multi-line log messages with an event title, an appropriate indicator, and
  DataWeave-generated JSON details. Existing applications are not to be retrofitted solely to
  satisfy that instruction.
- The shared [logging instructions](../.github/instructions/logging.instructions.md) require
  correlation, structured fields, redaction, and meaningful Logger `doc:name` labels, but do not
  describe the agents' multi-line output format or its operational validation.
- The [Mule project generator](../.github/skills/mule-project-generator/SKILL.md) checks Logger
  display names, but does not explicitly check the rendered multi-line message.
- These written rules are not proof that generated applications or their deployed logging
  pipelines produce the intended output. Investigating any specific existing project or the cause
  of a single-line rendering is separate from this plan.

## 3. Proposed presentation

Illustrative rendered message, using synthetic data:

```text
✅ Account export completed
------------------------------
{
  "correlationId": "example-request-001",
  "applicationName": "sample-export",
  "environment": "test",
  "flowName": "account-export-process",
  "source": "salesforce",
  "status": "success",
  "durationMs": 245,
  "recordsProcessed": 10
}
```

The title and indicator occupy their own line; the separator and formatted JSON details follow.
The entire example is a **multi-line text event containing JSON**, not a single valid JSON
document. Logger `doc:name` is a separate, static Studio label and is not the emitted message.
Field values and event types are examples, not mandatory additions to every application.

Use the applicable existing indicator for each approved event, such as success, warning, error,
retry, request, or response. The current agent instructions also cover startup, shutdown,
database, file, validation, connection, and authentication events where the approved context calls
for them. Do not invent additional events or log sensitive data to fill the format.

## 4. Scope and compatibility

- Apply the shared format to newly generated loggers for approved project work, consistent with
  the current agent guidance. Preserve existing loggers unless the user explicitly requests their
  modification and the applicable context/change-control requirements are met.
- Retain the appropriate existing severity, event purpose, correlation, security controls, and
  operational fields; include fields only when available, appropriate, and permitted. Do not
  fabricate values to populate the example.
- Serialize permitted details as JSON using DataWeave so quotes, newlines, and special characters
  are safely escaped. Bound logged fields and avoid logging entire payloads, untrusted free text,
  credentials, sensitive identifiers, or raw exception messages.
- A multi-line Logger message may be split into multiple records by a collector, increase log
  volume, or break single-line JSON parsers and alert queries. Confirm the target platform's actual
  collection, parsing, encoding, and retention requirements before adopting the format there.
- If the target requires single-line machine-readable JSON or cannot preserve multi-line events,
  do not silently change its parser or assume compatibility. Report the conflict and obtain an
  explicit decision on an approved compatible format before generating the affected logger.
  Any exception to the current agent rule must be reflected in the approved context and reconciled
  with the applicable instructions before implementation.
- Validate the current indicator characters in the target output encoding. Do not silently remove
  indicators or add logging infrastructure to work around an unsupported renderer.

## 5. Proposed repository changes

1. Update the shared logging instruction with the intended output structure, privacy requirements,
   event boundaries, and a link to a concise example. Keep the existing structured fields,
   `doc:name`, correlation, and redaction rules.
2. Update the Mule project generator skill to check both the generated Logger expression and the
   actual rendered output, not merely the Studio display name.
3. Align the solution and maintenance agents to reference the shared rule without duplicating
   conflicting standards. Preserve their existing generation-only behavior and indicators.
4. Update the full-project generation/review checklist where directly relevant, and inspect existing
   templates before changing them. Do not create a shared utility or logging dependency unless
   demonstrably needed by the approved implementation.
5. Add a short user-facing explanation of the format and the log-collector compatibility
   requirement. Do not claim that existing projects were migrated or runtime-tested.

## 6. Implementation approach

1. Confirm the intended project context, relevant log events, allowed fields, target runtime, and
   collector requirements. If they conflict with the current multi-line rule, pause for a decision.
2. Use the existing Mule Logger and DataWeave capabilities to produce the title, separator, and
   JSON details. Do not change event payloads, flow behavior, error handling, or transaction scope.
3. Ensure values are escaped through JSON serialization rather than manual string construction.
   Avoid logging unrestricted payloads, secrets, or personal data even in error and retry cases.
4. Validate the expression against the project's pinned Mule and DataWeave versions. Do not assume
   an expression is supported or multi-line output is preserved merely because the XML parses.
5. In an isolated environment, inspect the actual emitted event and, where authorized and
   available, its representation in the intended collector. Report those as separate checks.
6. Preserve existing apps and unrelated guidance. Existing-project logging changes require explicit
   user scope and the applicable approved context or delta.

## 7. Validation scenarios

Use synthetic inputs, existing test tooling, and isolated state. Record each result as **passed**,
**failed**, or **not run**, including the exact runtime and collector tested. No production
connection or real sensitive data is needed.

| ID | Scenario | Expected result |
| --- | --- | --- |
| LOG-01 | Generate a success event | Actual output contains a title/indicator on its own line, separator, and readable JSON details. |
| LOG-02 | Generate warning, error, and retry events | Correct event level and indicator are retained; only safe, relevant details appear. |
| LOG-03 | Value contains quotes, backslashes, or newlines | JSON details remain parseable and escaping does not create forged event boundaries. |
| LOG-04 | Sensitive payload, token, or personal data is present | None appears in the title, details, or Logger `doc:name`. |
| LOG-05 | Correlation and approved fields are available | Permitted values appear correctly; missing fields are not fabricated. |
| LOG-06 | Multiple requests run concurrently | Each event remains attributable to its own correlation ID, and collector behavior is checked for splitting/interleaving. |
| LOG-07 | Collector requires single-line JSON or lacks UTF-8 support | Conflict is reported and an approved compatible approach is required; no unsupported format is claimed. |
| LOG-08 | Existing application is not in approved change scope | Existing loggers and runtime behavior remain unchanged. |
| LOG-09 | Logger expression or serialization fails | Failure is surfaced and diagnosed; it is not reported as a successful validation. |
| LOG-10 | Generated Mule project builds and executes focused tests | XML, DataWeave, and affected MUnit checks pass; rendered logging is verified separately. |

Also validate representative log size, cost/retention impact, and the platform's multiline event
assembly where relevant. Static checks do not prove runtime output or collector compatibility.

## 8. Rollout, rollback, and completion

1. Reconcile the shared instruction, skills, agent references, and checklist without changing
   unrelated workflow rules.
2. Pilot generation in an approved test project with a confirmed logging target.
3. Run focused build/MUnit and actual output checks, then validate the collector when available and
   authorized. Record untested destinations explicitly.
4. Roll back only the approved guidance or project changes if needed; preserve unrelated work and
   existing observability configuration.

Completion requires the applicable guidance to agree, actual representative output to be verified,
and collector compatibility or its limitations to be reported. This plan alone is not that
verification.
