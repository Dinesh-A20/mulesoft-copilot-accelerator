# Local operations runbook

## Preconditions

Use synthetic or sanitized data. Configure secure values outside the repository. Apply
`001-create-archive-schema.sql`, `002-archive-procedures.sql`, and
`003-event-operator-migration.sql` only through an approved database-change action.

Keep these settings for isolated local tests:

- `salesforce.requestEvent.initial-state=stopped`
- `archive.schedule.initial-state=stopped`
- `archive.operator.poll.initial-state=stopped`
- `test.allow-task-delete=false`

Starting a source, enabling Task deletion, running a live connector test, or applying SQL/Salesforce
metadata requires separate authorization.

Run the Mule JVM in UTC (CloudHub's default). Locally, add `-M-Duser.timezone=UTC`; otherwise the
`datetime2` `*_utc` columns are written and read in local time.

Mule remembers each flow's started/stopped state between redeploys, and the remembered state overrides
a changed `initial-state` property. After changing one, run the app once with **Clear application data**
enabled in the Studio run configuration (this also clears local Object Store data, including replay IDs).

## Event retrieval recovery

1. Use the request reference to inspect protected Salesforce state; do not log request JSON or result
   pieces.
2. Confirm the request owner, operation, attempt generation, fence, state, and expiry.
3. `PROCESSING` before the five-minute deadline is not proof that Mule is down.
4. After timeout, authorize a retry as a new fenced attempt. Do not reuse an older attempt.
5. A ready or failed result expires for access after 15 minutes. The cleanup batch may delete it
   later; delayed cleanup never extends access.
6. Completion Platform Events contain only request reference and status. Polling the protected status
   is the fallback when notification delivery is unavailable.
7. After metadata deployment, run `salesforce/scripts/schedule-cleanup.apex` once in the authorized
   non-production Salesforce org. It idempotently registers the hourly cleanup batch; verify the
   scheduled job before release.

## Archive synchronization

1. Mule obtains a Salesforce server timestamp; it does not use local runtime time for coverage.
2. A committed watermark older than Salesforce deletion-log history is a coverage gap, not an
   opportunity to clamp the start date forward.
3. Active and deleted identities are processed per record and reconciled by exact identity sets.
4. SQL upserts reject stale source versions, and a restored active record clears old deletion markers.
5. Commit a watermark only after the complete source window and SQL outcomes reconcile.

## Task deletion

Delete only when all of these are true:

- The Task archive row and direct parent relationship are committed.
- The delete guard is explicitly enabled outside controlled local tests.
- Salesforce returns exactly one successful Delete result.
- A follow-up active-source query verifies absence.
- The SQL origin marker commits for the current run and relationship.

An ambiguous delete is retained as a failed/reconciliation item and is never blindly repeated.

## Operator commands

1. The restricted Salesforce page requires direct `Archive_Operator_Access` assignment.
2. A command expires after 15 minutes and is rechecked at dispatch.
3. Mule admits one durable SQL job by command reference; receipt does not mean completion.
4. The stopped dispatcher claims one fenced job and executes either a manual archive or one selected
   replay.
5. Revocation, actor deactivation, expiry, or stale fencing rejects the job without side effects.

## SQL TLS

The SQL connection uses the dedicated Microsoft SQL Server connection with encryption enabled,
certificate validation enabled by default, and `hostNameInCertificate` configured. Fix trust and
certificate identity problems in any shared or production environment.

Local exception (LLD v1.3): for a `localhost`, synthetic-data run only, the VM argument
`-M-Dsql.trustServerCertificate=true` skips the server certificate check. Traffic stays encrypted,
but the server's identity is not verified. Never set it for CloudHub or any shared environment.

## Rollback

Stop new event/operator admission and the relevant sources before reverting compatible Mule and
Salesforce versions. Preserve archive data, checkpoints, pending request ownership, and operator
jobs. Reconcile unknown SQL/Salesforce side effects before replay. Never restore an old database
backup over newer archive data without a reviewed data reconciliation.
