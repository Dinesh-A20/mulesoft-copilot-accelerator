# Generated Project Checklist

- [ ] Requirements and assumptions are traceable.
- [ ] API-led architecture and API ownership are documented.
- [ ] RAML and examples validate.
- [ ] Maven project builds reproducibly.
- [ ] One authored `src/main/mule` per app. New and changed XML uses `main/`, `implementation/`, or `config/` according to its responsibility; generated build copies are not source roots.
- [ ] Every connector source, operation and Logger has an action-specific Studio `doc:name`; shared behavior is extracted by capability and the entry-to-implementation path is tested with only external boundaries mocked.
- [ ] Newly generated Logger expressions and isolated-runtime output follow the [logging standard](../.github/instructions/logging.instructions.md#generated-logger-presentation); collector compatibility is checked where authorized and available, or reported unverified.
- [ ] Secure properties and TLS are configured.
- [ ] No credentials or private values are source-controlled.
- [ ] DataWeave mappings cover null, date, and boundary cases.
- [ ] MUnit success, negative, timeout, retry, and replay cases exist.
- [ ] Build and isolated MUnit results are recorded; missing configuration and secure-property references are presented without collecting secret values.
- [ ] Required controlled runtime tests have scoped non-production authorization, readiness checks, bounded requests, and response/side-effect evidence; otherwise they are explicitly failed, blocked, or not run.
- [ ] Fixes have affected MUnit and authorized runtime retest evidence; final review and per-criterion results, risks, and next actions are reported in chat.
- [ ] Streaming, pagination, batching, pooling, caching, and retry limits are suitable.
- [ ] CI build, test, security, and deployment gates exist.
- [ ] Health, metrics, logs, alerts, rollback, and replay are documented.
