---
applyTo: "**/*.{xml,properties,dwl,md}"
---
# Logging Instructions

## Purpose
Provide consistent operational observability across Mule applications.

## Scope
Logging categories, correlation, metrics, alarms, tracing, audit events, and sensitive-data handling.

## Mandatory Standards
- Propagate and log a correlation ID in every request and async continuation.
- Separate technical logs from business/audit events.
- Use structured fields: correlationId, applicationName, environment, flowName, source, status, durationMs.
- Redact passwords, tokens, keys, PII, PAN, and regulated values.
- Log error type, key business identifiers, and remediation-safe context.
- Use Anypoint monitoring/custom metrics for operational SLIs.

## Generated Logger presentation

- For newly generated Mule Loggers, put the event title and applicable indicator on its own line,
  followed by a clear separator and formatted DataWeave-generated JSON details on later lines.
  Do not put title and details on one line or build messages by concatenating strings. Apply this
  only to events required by the approved context; do not add or reformat existing Loggers solely
  to retrofit this standard without explicit user scope and the applicable context approval.
- Use the applicable indicator: 🚀 startup, ✅ success, ⚠️ warning, ❌ error, 🔄 retry,
  📥 request, 📤 response, 🔍 validation, or 🔐 authentication. Preserve event severity, purpose,
  correlation, and permitted operational fields; never invent missing values.
- Serialize bounded, allowlisted details as JSON so quotes, backslashes, and newlines are escaped.
  Do not log full payloads, untrusted free text, credentials, sensitive identifiers, or raw
  exception messages. Follow the approved data classification and security policy.
- This is a multi-line text event containing JSON, not a single JSON document. Confirm the target
  collector's event assembly, parser, encoding, volume, and retention requirements; verify the
  output in the actual target when authorized and available. If it requires single-line JSON,
  cannot preserve multi-line events, or cannot render indicators, report the conflict and obtain an
  explicit decision on a compatible format. Record any exception in the approved context and
  reconcile applicable instructions before implementation; do not silently change the parser.
- Check the rendered message in an isolated runtime as well as the Logger expression. Report
  unverified runtime or collector behavior; XML parsing alone is not proof of correct output.
  See the [illustrative output and validation scenarios](../../docs/presentable-logger-implementation-plan.md#3-proposed-presentation).

## Naming Conventions
- Every Logger needs a Studio display name (`doc:name`) that identifies the action or outcome being recorded, for example `Log Salesforce query timeout`. The label is static, not the log message; keep payloads, credentials and record identifiers out of both.
- Logger prefixes use stable kebab-case identifiers.
- Metric names use dot notation.
- Audit event names use past-tense business verbs.

## Best Practices
- Log start/end for long-running operations.
- Emit metrics for success, latency, retries, queue depth, and downstream failures.
- Set log levels by environment and category.
- Include dead-letter and replay identifiers.
- Retain audit data according to compliance policy.

## Anti-Patterns
- Full payload logging for every request.
- Secrets in logger expressions or transformed payloads.
- Random or missing correlation IDs.
- Catching failures before logging/metric emission.
- Debug logging enabled in production.

## Review Checklist
- [ ] Correlation ID is propagated end to end.
- [ ] Sensitive fields are redacted.
- [ ] Error logs support diagnosis without secret exposure.
- [ ] Business and technical events are separated.
- [ ] Key latency and failure metrics exist.
- [ ] Generated Logger output and target collector compatibility are verified or explicitly reported as unverified.
