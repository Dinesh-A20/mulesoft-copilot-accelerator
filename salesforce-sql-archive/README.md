# Salesforce SQL Archive

Mule 4.9.4 and Salesforce metadata for the approved Project Context v1.4 and LLD v1.2. The
application archives Account, Opportunity, and directly related Task records in SQL Server and
returns protected archive results to Salesforce through Platform Events.

## Current implementation

- Outbound Mule Replay Channel Listener on `/event/Archive_Request_Event__e`; no public Mule retrieval
  endpoint.
- Salesforce Apex/LWC request ownership, permission checks, protected request/result state, five-minute
  attempt timeout, 15-minute result retention, and content-free completion event.
- The archive viewer presents returned records and related Tasks as labeled cards, with the original
  response available under Technical details.
- Bounded SQL search, by-Id/Task continuation, oversized-field fragments, and revision-aware cursors.
- Salesforce → SQL archive with source-server time, version-checked upserts, deletion-log gap
  protection, Task reconciliation, and safe replay.
- Restricted operator page for manual archive runs, status, and selected failed-item replay.
- Dedicated externalized Microsoft SQL Server connection with encryption and certificate validation.

The daily scheduler, operator dispatcher, and Salesforce event listener are stopped by default for
local testing. Task deletion remains disabled by `test.allow-task-delete=false`.

## Prerequisites

- Java 17 and Maven 3.9.x.
- Mule EE Maven repository access for MUnit.
- Microsoft SQL Server with the generated schema/migrations approved and applied separately.
- Non-production Salesforce JWT credentials and secure property values supplied externally.
- Deployment of the project-local `salesforce/` metadata to a non-production Salesforce org.

## Build and test

```text
mvn -B -ntp clean test -Dmunit.runtimeVersion=4.13.0
```

Packaging without MUnit:

```text
mvn -B -ntp -o -DskipTests -DskipMunitTests package
```

The current verified MUnit command uses Java 17 and Mule EE 4.13.0 for the embedded test runtime;
the application remains pinned to Mule 4.9.4.

Viewer formatting tests use Node.js:

```text
node --test salesforce\test\archive-viewer.test.cjs
```

Run this command from the `salesforce-sql-archive` directory. These tests do not replace validation in
Salesforce.

## Layout

- `src/main/mule/main/`: event and scheduler sources.
- `src/main/mule/implementation/`: dedicated request, retrieval, operator, archive, replay, and delete flows.
- `src/main/mule/config/`: Salesforce JWT and Microsoft SQL Server configurations.
- `src/main/resources/dwl/`: validated request and projection mappings.
- `src/main/resources/sql/`: baseline schema, versioned migration, and stored procedures.
- `src/test/munit/`: mocked event-to-business and synchronization coverage.
- `salesforce/`: Salesforce DX metadata, Apex gateway/controller, permissions, events, and LWCs.

## Secure configuration

Supply these values only through an approved external property or secret facility:

- `salesforce.secure.jwt.private-key-reference`
- `salesforce.secure.jwt.client-id`
- `salesforce.secure.jwt.keystore-password`
- `salesforce.secure.jwt.certificate-alias`
- `salesforce.jwt.principal`
- `salesforce.jwt.token-endpoint`
- `salesforce.jwt.audience-url`
- `sql.secure.archive.username`
- `sql.secure.archive.password`
- `sql.host`, `sql.port`, `sql.database`, and `sql.hostname-in-certificate`

Keep TLS certificate and hostname validation enabled. The only exception is the local opt-out in
[RUNBOOK.md](RUNBOOK.md#sql-tls). Never place credentials or production
hostnames in source control or logs.

See [IMPLEMENTATION-STATUS.md](IMPLEMENTATION-STATUS.md), [RUNBOOK.md](RUNBOOK.md), and
[docs/TRACEABILITY.md](docs/TRACEABILITY.md).
