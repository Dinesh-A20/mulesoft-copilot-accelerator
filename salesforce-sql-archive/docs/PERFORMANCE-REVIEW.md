# Performance and reliability review

Approved targets: 100,000 initial records per object within 8 hours, 10,000 daily changes, and p95
retrieval below 3 seconds for a 25-item page.

Implemented controls:

- Explicit approved field inventory; no `FIELDS(ALL)` query.
- Salesforce paging-provider consumption with bounded SQL/retrieval batches.
- SQL indexes for parent/Task retrieval and parent name/date search.
- Parent-object pagination and separate paged Task retrieval.
- SQL connection/query timeouts and finite connector reconnection.
- Staged run identities plus unresolved-item/failure reconciliation before watermark commit.
- Idempotent `(object_type, salesforce_id)` upsert and replay locking.
- Finite replay/timeout budgets; no blind replay of an ambiguous Task delete.

Unverified evidence:

- 100K-item throughput and 8-hour initial-load duration.
- 10K daily-change throughput and runtime memory.
- SQL query plans and representative p95 retrieval.
- Connector throttling behavior and retry amplification under real limits.
- Approved 2/4/8-second operation backoff; current connector-native reconnect is finite and fixed.
- Pool/concurrency sizing for the local SQL and Salesforce limits.

A representative isolated load test is required after the exact field inventory and non-production
connections are approved. No performance target is claimed as measured.
