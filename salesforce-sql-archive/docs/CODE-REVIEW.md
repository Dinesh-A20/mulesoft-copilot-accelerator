# Code review

## Passed

- One authored `src/main/mule` with modular `main/`, `implementation/`, and `config/`.
- APIKit registered routes are in `main-flow.xml` and delegate to dedicated business files.
- POM packages the pinned Salesforce, Database, HTTP, APIKit, and JDBC artifacts.
- Salesforce 12.1.1 operations were checked against the local Studio XSD.
- Task verification uses active-record absence, not `ALL ROWS`.
- Replay preserves `TASK_DELETE` operation identity and does not blindly upsert/delete an ambiguous
  Task outcome.
- Synchronization uses an explicit external field list, connector paging, staged identities, failed
  count, and unresolved-item reconciliation before watermark commit.
- OAuth token introspection precedes SQL retrieval access.
- Correlation headers are populated for success and normalized error paths.

## Validation

- Maven package passes with Java 17 and Maven 3.9.9.
- MUnit remains blocked locally by unavailable Mule EE embedded runtime BOM credentials.
- No live Salesforce, SQL, HTTP listener, deployment, commit, or push occurred.

## Remaining blockers

1. Approve and supply the exact Salesforce field inventory.
2. Configure non-production secrets/endpoints and OAuth provider evidence.
3. Execute MUnit in an entitled Mule EE environment and correct any runtime-only failures.
4. Run isolated SQL and controlled local HTTP/load evidence only after separate authorization.
5. Reconcile the approved 2/4/8-second operation retry requirement with a connector/runtime-supported
   backoff implementation. Current reconnection is finite but fixed-frequency.
