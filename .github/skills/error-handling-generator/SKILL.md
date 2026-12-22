---
name: error-handling-generator
description: Generates normalized Mule error handling, retries, circuit breakers, dead letters, and replay behavior.
---

# Error Handling Generator

Before generating or changing handlers, recovery configuration, or tests, enforce the [LLD approval gate](../../instructions/context-first.instructions.md#low-level-design-approval-gate): verify the approved context and matching approved `flow-design.md` cover the request. Before design approval, produce failure/recovery design tables only.

## Trigger Conditions
- A flow lacks complete error handling.
- Downstream failures require normalization or retry.
- Operational replay or dead-letter handling is required.

## Workflow Steps
1. Inventory connector, HTTP, validation, mapping, and application errors.
2. Classify connection failures separately from operation, throttling, validation, authorization, and ambiguous-outcome failures. Assess each affected connector using the [connector-first recovery standard](../../instructions/mulesoft.instructions.md#connector-first-recovery).
3. Map technical errors to stable API error contracts.
4. Prefer supported finite connector reconnection for covered connectivity faults. Add operation retries, circuit breakers, or DLQ/replay only where justified by the failure and approved requirements; avoid overlapping recovery layers and whole-flow retries.
5. Add correlation, logging, metrics, and alert tags.
6. Generate MUnit negative and timeout scenarios.
7. Model expected missing-record outcomes separately from connector failures. For Object Store lookups, use an explicit absence default or narrowly handle `OS:KEY_NOT_FOUND` without exception-stack logging; emit a structured INFO business event and return the approved contract. Never treat store unavailability, timeouts, or permission failures as absent data.
8. Follow the [mandatory modular layout](../../instructions/mulesoft.instructions.md#mandatory-modular-project-layout): keep named reusable handlers in `common-error-handlers.xml` and group shared error/logging subflows in dedicated capability files, separate from connector configurations and business implementations.
9. Apply the [implementation extraction criteria](../../instructions/mulesoft.instructions.md#implementation-module-extraction): keep simple status/payload construction inside its owning error-handler branch; create separate error-response or logging subflows only with a documented reuse or boundary rationale.

## Expected Outputs
- Error handlers and, only where justified, extracted error subflows
- Error type mapping table
- Retry/DLQ configuration
- Stable response contract
- Recovery and replay runbook

## Validation Rules
- No stack trace or internal endpoint leaks.
- Recovery is bounded and owned at the appropriate layer; operation retries require a documented need beyond connector recovery, explicit eligible failures, replay safety, and a total attempt/time budget.
- Record connector/version evidence, native recovery support or gaps, operation re-execution semantics, and exhaustion behavior. Preserve no-retry requirements; never assume that reconnection makes a write safe to repeat.
- Dead-lettered records retain replay metadata.
- Each error response uses correlation ID.
- Missing data is not automatically an implementation defect. HTTP status and message follow the approved contract; do not silently replace an existing 404 contract with 200 or mask genuine infrastructure failures.
- Tests distinguish missing records from unavailable storage and verify that present records retain their original response.
- Modular extraction preserves local error scope, `on-error-continue`/`on-error-propagate` behavior, and transaction boundaries. Named handlers use error-handler references; `flow-ref` is reserved for flows/subflows.
