# Implementation status

## Current status

- `project-context.md`: version 1.4, approved 2026-12-28.
- `flow-design.md`: version 1.2 was approved by @Dinesh-A20 on 2026-12-28 against Project Context
  v1.4. The approval authorizes implementation and isolated mocked validation. It does not authorize
  live tests, infrastructure changes, deployment, commit, push, or PR publication.
- The Studio-style canvas depicts the event, retrieval, operator, archive and replay workflows for
  v1.2; the historical v1.1 canvas is preserved separately.
- The Platform Event retrieval workflow, restricted operator dispatch, archive safety corrections,
  SQL migration, and Salesforce metadata/LWC sources are implemented for isolated validation.
  A local archive run succeeded; complete end-to-end retrieval and production readiness remain unverified.
- On 2026-12-28, @Dinesh-A20 approved the candidate source-field names for the local archive,
  subject to the documented exclusions. Actual integration-identity access and final field
  mappings still require verification; the separate v1.2 implementation design was approved later
  on the same date.
- On 2026-12-28, @Dinesh-A20 selected a privileged-full-scan-attestation rule for permanently
  purged parents. A single missing source query result remains insufficient; the affected identity
  must be absent from a complete privileged source inventory before deleted-archive authorization
  can apply.
- The draft v1.2 operator policy now requires the dedicated `Archive_Operator_Access` permission
  set at submission and dispatch. Profile or permission-set-group grants do not satisfy this
  privileged path; commands expire after 15 minutes and must be rechecked for active direct
  assignment and actor status.
- The approved operator page is implemented as the `archiveOperator` LWC source with protected
  commands, direct permission assignment checks, 15-minute expiry, and durable fenced SQL jobs.
- The scheduler must remain stopped and Task deletion disabled during local testing. Live tests,
  Salesforce deployment, and database changes require separate authorization.
- On 2026-12-28, separately authorized read-only checks could not authenticate as the archive
  Salesforce identity because its JWT properties were unresolved in this shell and the VS Code
  launch configuration; no Salesforce request was made. Anypoint Studio may have separate settings.
- The configured local SQL TCP port accepted a connection, but certificate-verified Windows
  authentication timed out, and a second client reported a TLS/SSL-related failure. The database
  metadata query did not succeed. TLS verification was not bypassed; the Mule SQL identity and
  precise failure cause remain unverified.
- After the user authorized another bounded read-only check, the archive JWT and SQL credential
  properties were not present in the current process or user environment, and the VS Code launch
  configurations had no environment entries or JVM arguments. Values were not displayed. No
  new authenticated connection was attempted; separate Studio settings have not been inspected.
  A new TCP-only SQL check succeeded but did not validate TLS or authentication.
- A sanitized comparison found that the requested Salesforce reference also uses JWT, and the
  SQL reference uses the dedicated Microsoft SQL Server connection for the same host, port and
  database. The sample uses a different JDBC driver version; its TLS behavior and archive-app
  authentication remain unverified. Reference credentials were not copied.
- A separately authorized SQL read-only connection attempt using the sample connection's login
  and .NET SQL client failed with a TLS/certificate error while certificate verification remained
  enabled. The query did not execute; SQL authentication and Mule/JDBC connectivity are not
  established by this result. A read-only local registry inspection found no certificate explicitly
  configured for the SQL instance matching the configured port; it did not identify the negotiated
  certificate or prove the exact cause of the failed handshake.
- On 2026-12-28, @Dinesh-A20 confirmed that the SQL Server configuration is complete. This is a
  user-reported configuration milestone, not yet successful Mule connectivity evidence. A fresh
  authorized, read-only connection test is still required to verify authentication, TLS trust,
  hostname validation, schema visibility and required procedure permissions.

## Latest non-production results (2026-12-29)

These supersede older statements elsewhere about pending deployment, migration or connectivity.

- LLD v1.3 amendment approved (local-only SQL certificate trust opt-out).
- SQL migration applied by the user; 9 archive tables and 11 procedures present, `mule_app` can
  execute all 11. The Mule app connects to SQL in Anypoint Studio with the local trust override.
- Salesforce metadata deployed to a Developer Edition org (40/40 components) with `NoTestRun`;
  4/4 Apex tests passed in the preceding validation run.
- Open before production: Apex coverage is below 75% for the controller, gateway, publish callback
  and cleanup batch.
- MUnit: 13/13 passing after a clean build using Mule EE 4.13.0 and Java 17.
- An authorized local manual archive completed with `SUCCESS` and zero failures. SQL reconciliation
  matched 373 Accounts, 35 Opportunities, and 3 related Tasks; all three object checkpoints were
  committed. The user confirmed the accessible data is synthetic or sanitized.
- The test Account, Opportunity, and Task were found in SQL. The test Task remains in Salesforce;
  Task deletion stayed disabled.
- An authorized `GET_BY_ID` request through the Salesforce controller returned the synthetic
  Account and its related Task from SQL. This verifies the controller-to-Mule retrieval path,
  not the Lightning page.
- The user reported `READY` and a displayed result for the synthetic Account in the Salesforce
  archive viewer. The displayed field contents and related Task were not independently inspected.
- The user also reported successful Opportunity retrieval. The viewer presentation change for
  record and Task cards was deployed to the test org with user approval; deployed source matches
  the local component. The user confirmed the formatted card appeared after a hard refresh.
- An earlier run completed with a warning and left three open window failures; an earlier failed
  operator job remains `RECONCILIATION_REQUIRED`. These historical records were not modified.
- Incremental synchronization, search, replay, and Task deletion are not yet verified end to end.

## Historical approved basis for the existing implementation

- `project-context.md`: version 1.0, approved 2026-12-18.
- `flow-design.md`: version 1.1, approved 2026-12-18.

## Implemented

- Maven Mule 4.9.4 project with Java 17 metadata and Salesforce Connector 12.1.1.
- Verified Salesforce Connector 12.1.1 JWT, active query, `get-deleted`, delete, and active-record
  verification DSL based on its local Studio XSD.
- Database Connector 1.16.8 SQL upsert, soft-delete, replay, reconciliation, and watermark flows.
- Dedicated Microsoft SQL Server connection, certificate validation, baseline DDL/procedures,
  additive event/operator migration, and Microsoft JDBC driver 12.6.1.
- Platform Event source, protected request claim/piece/finalize/failure operations, cursor-based
  retrieval, oversized-field fragments, operator dispatch, and callback-aware Salesforce metadata.
- MUnit suites covering real event entry-to-business references and mocked external boundaries.
- Repository-level GitHub Actions workflow for build and MUnit.

## Historical validation evidence

- Maven package: passing with Java 17 and Maven 3.9.9:
  `mvn -B -ntp -o -DskipMunitTests -DskipTests package`.
- Artifact:
  `target/salesforce-sql-archive-api-1.0.0-SNAPSHOT-mule-application.jar`.
- XML/SVG parse and `git diff --check`: passing.
- MUnit: 12 tests passed, 0 failures, 0 errors, 51.95% application coverage using Mule EE 4.13.0
  via `-Dmunit.runtimeVersion=4.13.0` and Java 17. The application package remains pinned to minimum
  Mule 4.9.4.
- Local SQL: both DDL scripts were applied through the existing SSMS test connection. Verification
  found 6 archive tables and 7 archive procedures.
- Salesforce test organization: OAuth JWT token exchange and a bounded read-only Account query
  succeeded with HTTP 200. No record mutation or Task deletion was performed.
- Scheduler remains stopped by the local `archive.schedule.initial-state` property; Task deletion is
  additionally guarded by `test.allow-task-delete=false`.
- A synthetic Salesforce Account, Opportunity, and directly related Task were created for the
  bounded test; their IDs are retained only in session state.
- Anypoint Studio import is verified as a linked project to this repository. Studio's existing Run
  action reused a stale `salesforce-pdf-api-test` launch configuration, so no application was
  started through that action. The direct local launcher failed before Mule startup with
  `spawn EINVAL`; the standalone Mule package still builds successfully.

## Historical evidence checklist

1. Complete the mapping and capability review of the Salesforce field inventory recorded in the
   approved v1.4 context; the visible-field list alone does not approve the final mapping.
2. Configure non-production Salesforce JWT properties through the approved secret facility. The
   SQL infrastructure configuration was user-confirmed complete, but the Mule-facing SQL property
   injection and successful authenticated connection remain unverified. The former inbound OAuth
   introspection gate is not the proposed v1.4 retrieval boundary.
3. Confirm the Mule EE 4.9.4 embedded-runtime entitlement and run the pinned-runtime MUnit command
   when that BOM is available. Current MUnit evidence uses 4.13.0.
4. Run a fresh, authorized read-only SQL connectivity check with the user-completed configuration.
   Verify authentication, certificate trust, hostname validation, schema visibility and the
   least-privilege procedure grants. Do not report the setup as runtime-ready until this succeeds.
5. Verify the outbound Salesforce and SQL TLS trust configuration and separately authorize any
   live non-production test. The proposed event workflow does not require an inbound Mule HTTPS route.
6. Verify connector-native reconnection and operation-level retry behavior against the pinned
   Salesforce/SQL connectors. The current connection retry settings are finite and mocked MUnit
   evidence does not prove native reconnect or the approved 2/4/8-second operation backoff.

7. Apply the generated Salesforce DX metadata and SQL migration only in an explicitly authorized
   non-production environment, then compile Apex and run isolated Salesforce tests.

At the time of this historical checklist, no Task deletion, Salesforce deployment, SQL migration,
commit, push, or PR publication had been performed.
