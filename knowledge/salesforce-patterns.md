# Salesforce Patterns

## Integration
Use SOAP or REST APIs, Composite, Bulk API 2.0, Platform Events, or Change Data Capture according to volume and latency.

## Authentication
Prefer OAuth2 connected app credentials in secure properties. Restrict profiles and connected app policies to least privilege.

## Bulk and Batch
Use Bulk API for large imports/exports. Poll with bounded waits and persist job and batch IDs for replay. Preserve Salesforce IDs.

## Resilience
Assess the pinned connector and operation using the [connector-first recovery standard](../.github/instructions/mulesoft.instructions.md#connector-first-recovery). Prefer supported bounded reconnection for covered connection failures. Rate limits need documented server retry guidance, not reconnection; retry only approved transient operation failures with finite budgets and replay safety. Do not retry validation or duplicate-detection failures.

## Idempotency
Use external IDs and deterministic keys for upserts. Store mapping of source keys to Salesforce IDs.

## Security
Encrypt secrets and logs; redact access and refresh tokens; restrict fields and objects per integration user.
