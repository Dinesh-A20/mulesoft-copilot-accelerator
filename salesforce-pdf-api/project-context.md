# Project Context Instruction: Salesforce Opportunity Closed Won PDF

| Field | Value |
| --- | --- |
| Status | Approved |
| Version | 1.2 |
| Approved by | Dinesh-A20 |
| Approved on | 2026-12-10 |
| Project root | `salesforce-pdf-api/` |

Current approved context: version 1.4, formed by applying the approved changes below to the
version 1.2 baseline in version order.

> This document is the single source of truth for design, implementation, tests, configuration,
> deployment, and documentation for this Ticket #6 work. Artifacts must cite the requirement IDs below.

## 1. Business Context
- **BO-01** Objective: Automatically generate and upload an audit PDF whenever a Salesforce Opportunity transitions to `Closed Won`.
- Consumers / stakeholders: Salesforce Opportunity users and records requiring a Closed Won document.
- Success criteria: For a qualifying event, a PDF is generated, uploaded to Salesforce Files, and linked to the originating Opportunity. Duplicate prevention is deferred for this local prototype.

## 2. Systems and Integration
| ID | Item | Value |
| --- | --- | --- |
| FR-01 | Source system and object/resource | Salesforce Opportunity |
| FR-02 | Target system and object/resource | Salesforce `ContentVersion`, `ContentDocument`, and `ContentDocumentLink` |
| FR-03 | Trigger / pattern | For local mocked development, use the supplied illustrative `OpportunityChangeEvent` payload: `ChangeEventHeader.changeType = UPDATE`, `changedFields` includes `StageName`, `StageName = Closed Won`, and `recordIds` identifies the Opportunity. The actual Salesforce event contract remains unconfirmed. |
| FR-04 | Operations | Subscribe to Opportunity change events, query Opportunity details, generate PDF, upload file, create Salesforce file link |

## 3. Interface Contract
This ticket is event-driven. The event payload or replayable Opportunity change must provide the Opportunity Id. If an event cannot be resolved to an existing Opportunity, the processing outcome is a logged source record not found failure.

| ID | Business outcome | Expected behavior |
| --- | --- | --- |
| FR-10 | Stage not transitioned to Closed Won | Ignore and do not generate a PDF |
| FR-11 | Event duplicate for the same Opportunity | Duplicate prevention is out of scope for the local prototype; repeated events may produce multiple PDFs |
| FR-12 | Salesforce query failure | Retry with backoff, log failure, and raise a normalized error |
| FR-13 | PDF generation failure | Retry with backoff, log failure, and raise a normalized error |
| FR-14 | Salesforce upload or link failure | Do not automatically retry the upload or link; log failure and raise a normalized error |

## 4. Data and Mapping
| ID | Source field | Target field | Required | Rule / default |
| --- | --- | --- | --- | --- |
| DR-01 | Opportunity Id | PDF filename identity | Yes | Use `Opportunity_<OpportunityId>_<timestamp>.pdf` |
| DR-02 | Opportunity fields | PDF label/value layout | Yes | Include every Salesforce Opportunity field returned for the queried record |
| DR-03 | Event change metadata and current stage | Closed Won transition decision | Yes | For the illustrative local test contract, process an `UPDATE` whose `changedFields` includes `StageName` and whose `StageName` is `Closed Won`; actual transition semantics require verification against the finalized Salesforce contract. |
| DR-04 | Generated PDF | `ContentVersion.VersionData` | Yes | Binary PDF |
| DR-05 | Opportunity Id and uploaded `ContentDocumentId` | `ContentDocumentLink.LinkedEntityId` and `ContentDocumentId` | Yes | Link the file to the originating Opportunity |

- Data classification: Salesforce business data; treat Opportunity fields as internal/sensitive and avoid logging field values.
- Retention: No generated PDF copy is retained locally after upload; Salesforce retains the uploaded file.

## 5. Error Handling and Reliability
- **ERR-01** Salesforce connectivity/query failure → bounded retry with backoff, structured error log, then raise the normalized error.
- **ERR-02** PDF rendering failure → bounded retry with backoff, structured error log, then raise the normalized error.
- **ERR-03** Salesforce upload/link failure → do not automatically retry either operation; log and raise the normalized error. An uncertain outcome may require manual investigation.
- **ERR-04** Unknown event payload → reject safely, log only non-sensitive identifiers, and do not create an unintended PDF.
- Idempotency / replay: Deferred for the local prototype. Repeated events or manual replay can create duplicate Salesforce files; do not treat the prototype as production-ready.

## 6. Non-Functional Requirements
- **NFR-01** Volume and frequency: Existing runtime limits apply; no separate volume target is defined.
- **NFR-02** Latency / throughput: No target is defined.
- **NFR-03** Availability, RTO/RPO, monitoring: Existing Salesforce connectivity and Mule runtime behavior applies; application logs only.

## 7. Security
- **SEC-01** Consumer authentication/authorization: The Salesforce Change Data Capture/platform event subscription is authenticated through the Salesforce OAuth JWT configuration.
- **SEC-02** Downstream credentials: Salesforce JWT uses secure runtime properties `salesforce.secure.consumer-key` and `salesforce.secure.private-key-store-password`. For local deployment, the operator supplies the external keystore through a runtime path; exclude it from source and application artifacts. CloudHub delivery remains to be confirmed. No secret values are stored in this context.
- **SEC-03** PDF logs and payloads: Do not log Opportunity field values, PDF content, or credentials.

## 8. Deployment
- **DEP-01** Current deliverable: local development and mocked testing only.
- **DEP-02** CloudHub 2.0 deployment and promotion to `dev`, `qa`, and `prod` are deferred until duplicate prevention, the event contract, and external keystore delivery are confirmed and approved.

## 9. Constraints, Dependencies, and Out of Scope
- **CON-01** Salesforce OAuth JWT must be available under the existing secure configuration mechanism.
- **CON-02** The PDF template is to be generated in Mule rather than supplied by an existing repository template.
- **CON-03** Related Account, Owner, and Opportunity line item records are out of scope for the PDF.
- Out of scope: Duplicate prevention for the local prototype, Account or ERP updates, API endpoints, manual export, and any PDF fields not available on the Opportunity record.

## 10. Accelerator Defaults Applied
- Modular layout per `.github/instructions/mulesoft.instructions.md`
- Lowercase kebab-case application, flow, subflow, and XML file names
- Entry and orchestration XML under `src/main/mule/main/`
- Business and shared flows under `src/main/mule/implementation/`
- Global and connector configurations under `src/main/mule/config/`
- DataWeave 2.0 for mappings
- MUnit tests for success, ignored events, and Salesforce/PDF/upload failure behavior
- Correlation IDs and structured application logs
- Mule and connector versions remain unless the build requires a compatible correction. MUnit 3.7.5 replaces 3.7.0 because the earlier version fails to start the Mule 4.13 test runtime.

## 11. Assumptions and Open Items
| Item | Owner | Blocking? | Resolution |
| --- | --- | --- | --- |
| Exact Salesforce CDC or platform event channel, payload, and transition semantics | Business/technical owner | No for mocked local development; yes for live integration | Illustrative sample provided; obtain the actual contract before a live subscription or deployment |
| Approved external keystore delivery mechanism for CloudHub 2.0 | Deployment/security owner | No for mocked local development; yes for CloudHub deployment | Pending confirmation; do not include private keys in application artifacts |
| Duplicate-safe upload and any required Salesforce idempotency mechanism | Salesforce owner | No for the local prototype; yes before production | Deferred by the user; confirm requirements and design before implementing |
| Retry count and backoff interval | Mule owner | No | Use the existing accelerator-safe bounded retry default |
| PDF layout/ordering for every Opportunity field | Business owner | No | Generate label/value rows dynamically in a readable layout |
| Retry timeout and rate limits | Salesforce/Mule owners | No | Existing runtime limits apply |

## 12. Acceptance Criteria
| ID | Requirement | Given / When | Then (expected result) |
| --- | --- | --- | --- |
| AC-01 | FR-03, FR-10 | An Opportunity event is received with `StageName` unchanged or not Closed Won | No PDF or Salesforce file is created |
| AC-02 | FR-03, DR-02 | An Opportunity changes from another stage to `Closed Won` | Opportunity Id is resolved and a PDF containing all returned Opportunity fields is generated |
| AC-03 | FR-11 | The same Opportunity event is delivered again | Duplicate prevention is not enforced in the local prototype; multiple PDFs are possible |
| AC-04 | DR-04, DR-05 | PDF generation succeeds | `ContentVersion` is created and linked through `ContentDocumentLink` to the Opportunity |
| AC-05 | FR-12 | Salesforce query fails | Retry occurs with backoff, failure is logged, and a normalized error is raised |
| AC-06 | FR-13 | PDF generation fails | Retry occurs with backoff, failure is logged, and a normalized error is raised |
| AC-07 | FR-14 | Salesforce upload or file link fails | The failed write is not automatically retried, failure is logged, and a normalized error is raised |
| AC-08 | BO-01 | Processing succeeds | Structured success log includes correlation Id, Opportunity Id, and Salesforce `ContentDocumentId` |

## 13. Traceability Matrix
| Requirement | Flow / config | MUnit test | Documentation |
| --- | --- | --- | --- |
| FR-03, FR-10, FR-11 | `main/opportunity-pdf-main-flow.xml`; `implementation/opportunity-pdf-process-flow.xml` | `opportunity-pdf-process-flow-test-suite.xml`: ignored events and repeated-event processing | `README.md` |
| FR-12, FR-13, FR-14 | `implementation/salesforce-opportunity-get-flow.xml`; `implementation/opportunity-pdf-render-flow.xml`; `implementation/salesforce-opportunity-upload-flow.xml`; `implementation/common-error-handlers.xml` | `opportunity-pdf-process-flow-test-suite.xml`: query and rendering retries; upload and link failures and failed write results | `README.md` |
| DR-01–DR-05 | `implementation/salesforce-opportunity-get-flow.xml`; `implementation/opportunity-pdf-render-flow.xml`; `implementation/salesforce-opportunity-upload-flow.xml` | `opportunity-pdf-process-flow-test-suite.xml`: mocked upload and link calls; dedicated PDF content, filename, and link-field assertions remain unverified | `README.md` |
| DEP-01, DEP-02 | `config/global-config.xml`; `src/main/resources/properties/{dev,qa,prod}.properties` | Deployment validation pending | `README.md` |

## 14. Change Log
| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.0 | 2026-12-10 | Initial Ticket #6 context | Salesforce Opportunity event flow, PDF, upload, tests, configuration, and deployment | Dinesh-A20 |
| 1.0 | 2026-12-10 | Salesforce JWT runtime configuration applied | Salesforce global configuration and environment properties | Dinesh-A20 |
| 1.1 | 2026-12-10 | Local mocked development using illustrative event; defer CloudHub and require an external keystore | Salesforce configuration, build artifacts, deployment, tests, and documentation | Dinesh-A20 |
| 1.2 | 2026-12-10 | Defer duplicate prevention and automatic upload/link retries for the local prototype | Salesforce upload, idempotency, tests, and documentation | Dinesh-A20 |

---

# VERSION 1.3 - CHANGES ONLY

| Field | Value |
| --- | --- |
| Status | Approved |
| Date | 2026-12-11 |
| Approver | Dinesh-A20 |
| Baseline | Version 1.2 |

## Proposed change and rationale

Expand **DEP-01** from mocked development only to one controlled local integration test against
an isolated non-production Salesforce sandbox. The purpose is to verify the CDC-to-PDF workflow
using synthetic data; this is not approval for production, CloudHub deployment, or ongoing live
processing. All other version 1.2 requirements remain in effect.

## Proposed requirements and acceptance

- **FR-03 / DR-03:** Use the standard `/data/OpportunityChangeEvent` channel, with Opportunity CDC
  enabled in the sandbox. Salesforce documents the change header and updated fields; the actual
  Mule connector event shape remains unverified. Permit this single exploratory test to verify it;
  an unexpected event must not be treated as a successful contract verification.
- **DEP-01 / SEC-01 / SEC-02:** Start the app locally against the isolated sandbox using the
  operator's secure JWT property mechanism and external keystore. Never record secret values or
  production hostnames in the context or evidence.
- **CON-04:** Use one existing synthetic Opportunity containing no sensitive business data.
  The sandbox owner confirms Opportunity updates can be isolated during the test. Stop the
  listener if isolation cannot be maintained.
- **AC-09:** After the listener is ready, perform at most one update changing the test Opportunity
  from a different stage to `Closed Won`. The agent may attempt the update through the user's
  authenticated sandbox browser; if access is unavailable, the user performs it. No additional
  update or retry is authorized without renewed approval.
- **AC-10:** Verify that the event is received and that a PDF containing the returned synthetic
  Opportunity fields is created and linked to that Opportunity. Record sanitized pass/fail
  evidence without copying field values, credentials, or PDF contents to the report. An
  inconclusive result, unexpected event, or uncertain write is not a pass and must not be replayed
  automatically.
- **ERR-03 / FR-11:** Salesforce file creation and linking remain without automatic retries;
  duplicate prevention remains deferred. The test can create additional files if events are
  duplicated. The user will clean up the test Opportunity and files manually after review.
- **CON-05:** Limit the listener to a proposed 10-minute test window, stop it after the attempt or
  a safety issue, and do not change unrelated records, delete data, deploy, or access production.

## Impacted artifacts and open items

- Local runtime settings, the application and its MUnit suite, and the README may require changes
  if a defect covered by the approved requirements is discovered.
- The target sandbox and synthetic Opportunity must be identified at execution time without
  storing secrets or production hostnames here. Browser access and secure property injection
  remain to be verified without exposing credentials.
- CloudHub keystore delivery, production event validation, and duplicate-safe upload remain
  deferred. The manual cleanup is not part of the agent's authorized actions.

---

# VERSION 1.4 - CHANGES ONLY

| Field | Value |
| --- | --- |
| Status | Approved |
| Date | 2026-12-11 |
| Approver | Dinesh-A20 |
| Baseline | Version 1.3 |

## Proposed change

- **DEP-01 / CON-04:** Use the displayed Salesforce Developer Edition as the isolated,
  non-production test org instead of a Salesforce sandbox. The owner confirms that Opportunity
  updates can be isolated during the test and that the selected Opportunity contains only
  synthetic data.
- All other version 1.3 conditions remain unchanged, including the single test update,
  10-minute maximum listener window, secure JWT setup, duplicate-file risk, and manual cleanup.
- Impacted artifacts: project context and local runtime configuration; application and test
  changes only if an approved defect is discovered.

---
