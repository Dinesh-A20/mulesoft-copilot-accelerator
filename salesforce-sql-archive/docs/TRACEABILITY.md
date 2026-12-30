# Requirement traceability

| Approved scope | Implementation | MUnit/evidence | Status |
| --- | --- | --- | --- |
| FR-05, NFR-03 | `main/archive-sync-scheduler-flow.xml`, operator scheduler and dispatcher | orchestration suite | Implemented; sources remain stopped |
| FR-07, FR-28–FR-41 | `main/main-flow.xml`, request executor, retrieval and fragment flows; `ArchiveMuleGateway`, `ArchiveConsumerController`, events/LWC | event-to-business MUnit | Mule flow verified; Salesforce deployment/test unrun |
| FR-10–FR-15, ERR-01–ERR-09 | archive process, Salesforce/SQL modules, SQL procedures and migration | orchestration and Task-safety suite | Implemented; live connector behavior unrun |
| FR-12, FR-13 | deletion coverage query, gap guard, origin/absence markers | deletion and safety scenarios | Implemented; full org reconciliation unrun |
| FR-15, AC-04–AC-05 | Task-delete process and verification procedure | unsafe-precondition test | Implemented; no live deletion performed |
| ERR-04–ERR-05, AC-08 | replay entry/process, fenced SQL lock, operator admission | replay identity and revocation tests | Implemented; live SQL lock test unrun |
| FR-20–FR-26, AC-09–AC-14 | cursor-based search/by-Id retrieval, protected Salesforce response boundary | search, paging, validation and event-orchestration tests | Implemented with mocked external boundaries |
| DR-01–DR-20 | field mapping, canonical IDs, typed creation/modification columns, versioned JSON, SQL migration | mapping and fixture scenarios | Implemented; migration and org field capability unrun |
| SEC-01–SEC-13 | reader/operator/deleted-parent permissions, Apex caller checks, JWT, protected SQL properties, TLS | revocation/invalid-input/duplicate tests | Implemented; provider deployment and live trust unrun |
| NFR-01–NFR-10 | bounded pages/fragments, finite timeouts/reconnect ownership, stopped local sources | MUnit mocked coverage | Functional evidence verified; load/latency evidence unrun |
| DEP-01–DEP-06 | POM, mule artifact, Salesforce DX metadata, SQL migration, workflow | package and MUnit | Mule package and 9 MUnit tests pass; deployment not authorized |
