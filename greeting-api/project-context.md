# Project Context Instruction: Greeting API

| Field | Value |
| --- | --- |
| Status | Approved |
| Version | 1.1 |
| Approved by | @Dinesh-A20 |
| Approved on | 2026-12-10 |
| Project root | `greeting-api/` |

This context is the source of truth for the project. Implementation, tests, configuration, and documentation must trace to its requirement IDs.

## 1. Business Context

- **BO-01** Demonstrate new Mule project generation with a simple greeting API.
- Consumer: a developer testing locally.
- Success: the local endpoint produces the agreed 200, 400, and 500 outcomes, and MUnit verifies representative cases without external calls.

## 2. Systems and Integration

| ID | Item | Value |
| --- | --- | --- |
| FR-01 | Source | A local developer supplies a name in an HTTP request. |
| FR-02 | Target | The API returns a JSON response to the caller. |
| FR-03 | Trigger and pattern | On-demand HTTPS request to a local API. |
| FR-04 | Operation | Read the supplied name and return a greeting; no stored resource or external system. |
| FR-05 | Success logging | After building a successful greeting and discarding the name variables, emit one INFO business event with status `GREETING_RESPONSE_COMPLETED`, correlation ID, application, environment, flow, source, and duration. Preserve the existing request-completion log. Never log the supplied name, query parameters, or response body. Invalid names and transformation failures do not emit this business event. |

## 3. Interface Contract

| ID | Method | Path | Request | Success response | Business outcomes |
| --- | --- | --- | --- | --- | --- |
| FR-10 | GET | `/greeting` | One `name` query parameter. | HTTP 200, JSON `{"message":"Hello, Ada!"}` for `name=Ada`. | Missing, blank, overlength, or repeated `name` returns ERR-01. |

Only this route and method are in scope. Resource lookup and its not-found outcome are not applicable; other routes and methods are out of scope.

## 4. Data and Mapping

| ID | Source field | Target field | Required | Rule |
| --- | --- | --- | --- | --- |
| DR-01 | `name` query parameter | `message` | Yes | Trim leading and trailing whitespace; accept 1-100 characters after trimming; return `Hello, {name}!`. |

- **SEC-03** Treat names as personal data. Process them in memory only; do not persist or log them. Processing and data residency are local to the developer's runtime.
- Empty results and partial failures are not applicable to this single-name operation. Duplicate `name` parameters are rejected under ERR-01.

## 5. Error Handling and Reliability

- **ERR-01** Missing, blank, overlength, or repeated `name`: HTTP 400, JSON `{"error":"A single name of 1 to 100 characters is required."}`.
- **ERR-02** Unexpected failure: HTTP 500, JSON `{"error":"Internal server error."}`; do not expose technical details.
- The operation has no external side effects. Downstream retries, replay, notifications, and persistent idempotency state are out of scope.

## 6. Non-Functional Requirements

- **NFR-01** Local functional demonstration only. Production volume, frequency, payload-size targets, latency, throughput, availability, RTO/RPO, and monitoring targets are out of scope.
- **NFR-02** MUnit tests use sanitized fixtures and do not call external systems.

## 7. Security

- **SEC-01** Only a local developer uses the API; bind to loopback and do not expose it publicly. Authentication and authorization are not required for this local demo.
- **SEC-02** Use HTTPS with a local test certificate; do not collect or commit secret values. No downstream credentials are required.
- **SEC-03** Apply the name privacy and retention rules in section 4.

## 8. Deployment

- **DEP-01** Local Mule runtime and MUnit only. Cloud environments, production deployment, environment promotion, and CI/CD are out of scope.

## 9. Constraints, Dependencies, and Out of Scope

- **CON-01** Maintain the existing project under `greeting-api/`. For the PR workflow test, include the reviewed application source baseline because the directory is untracked; exclude credentials, TLS stores, build outputs, and unrelated agent changes. Publication requires separate explicit approval.
- **CON-02** No external system integrations, stored data, production deployment, or public access.
- **CON-03** A compatible Mule runtime and Maven/MUnit tooling are required to execute the validation; Maven was not found on PATH during discovery. Build and test success must not be claimed without execution.

## 10. Accelerator Defaults Applied

- RAML 1.0, APIKit, and the repository's modular Mule layout: entry and routing, business implementation, and configuration in separate modules.
- Repository naming conventions, action-specific Studio labels, correlation IDs, structured logging without personal data, and MUnit test structure.
- The project template specifies Mule 4.9.4 and Mule Maven Plugin 4.6.2; compatible connector and MUnit versions must be pinned and verified during implementation.

## 11. Assumptions and Open Items

| Item | Owner | Blocking? | Resolution |
| --- | --- | --- | --- |
| Maven was not found on PATH. | Implementation | Blocks build and MUnit execution if no compatible installation is available. | Locate an existing installation or report the validation blocker; do not report unexecuted tests as passing. |

## 12. Acceptance Criteria

| ID | Requirement | Given / When | Then |
| --- | --- | --- | --- |
| AC-01 | FR-10, DR-01 | GET `/greeting?name=Ada` | HTTP 200 and JSON `{"message":"Hello, Ada!"}`. |
| AC-02 | DR-01 | A name with leading or trailing whitespace is supplied. | HTTP 200; the greeting uses the trimmed name. |
| AC-03 | DR-01, ERR-01 | The name is missing, blank, longer than 100 characters after trimming, or repeated. | HTTP 400 and the exact ERR-01 JSON body. |
| AC-04 | DR-01 | A single valid name is exactly 100 characters after trimming. | HTTP 200 with the full trimmed name in the greeting. |
| AC-05 | ERR-02 | An unexpected internal failure occurs. | HTTP 500 and the exact ERR-02 JSON body, with no technical details. |
| AC-06 | SEC-01, SEC-02 | The application is run for the local test. | It listens on loopback over HTTPS using a local test certificate and requires no authentication. |
| AC-07 | SEC-03, NFR-02 | The representative tests run. | No name is persisted or logged, and no external system is called. |
| AC-08 | BO-01, NFR-02 | MUnit runs against the agreed cases. | Representative 200, 400, and 500 outcomes are verified. |
| AC-09 | FR-05, SEC-03 | A valid greeting succeeds. | The success business logger executes exactly once and the existing 200 response remains unchanged; the event contains operational metadata only. |
| AC-10 | FR-05, ERR-01, ERR-02 | The name is missing or the greeting transformation fails. | The success business logger does not execute; the existing 400 or 500 response is preserved. |

## 13. Traceability Matrix

| Requirement | Flow / config | MUnit test | Documentation |
| --- | --- | --- | --- |
| FR-05, AC-09, AC-10, SEC-03 | `src/main/mule/implementation/greeting-process-flow.xml` | Success, missing-name, and injected-failure cases in `src/test/munit/main-flow-test-suite.xml` | `README.md` |
| BO-01, FR-01 through FR-04, FR-10 | `src/main/mule/main/main-flow.xml` (`http-greeting-api-main`, `get:\greeting:greeting-api-config`); `src/main/mule/implementation/greeting-process-flow.xml` (`greeting-process`); RAML in `src/main/resources/api/greeting-api.raml` | `AC-01-greeting-success-over-https`, `AC-02-trim-name-before-greeting` in `src/test/munit/main-flow-test-suite.xml` | `README.md`; `docs/architecture.md`; `docs/runbook.md` |
| DR-01, ERR-01, ERR-02 | `src/main/mule/implementation/greeting-process-flow.xml`; `src/main/mule/implementation/common-error-handlers.xml`; `src/main/mule/implementation/common-error-response-subflows.xml`; `src/main/resources/dwl/greeting-response.dwl` | `AC-03-missing-name-is-invalid`, `AC-03-blank-name-is-invalid`, `AC-03-overlength-name-is-invalid`, `AC-03-repeated-name-is-invalid`, `AC-04-exactly-100-characters-is-accepted`, `AC-05-unexpected-failure-is-sanitized` in `src/test/munit/main-flow-test-suite.xml` | `README.md`; `docs/architecture.md`; `docs/runbook.md` |
| NFR-01, NFR-02, SEC-01 through SEC-03, AC-06, AC-07 | `src/main/mule/config/http-config.xml`; `src/main/mule/main/main-flow.xml`; `src/main/mule/implementation/common-error-response-subflows.xml`; `src/main/mule/implementation/common-observability-subflows.xml`; `src/main/resources/properties/greeting-api.yaml`; `src/main/resources/log4j2.xml`; project-scoped `.gitignore` | All listener tests in `src/test/munit/main-flow-test-suite.xml` use loopback HTTPS, sanitized names, and no external system; no persistence connector exists and all Logger expressions omit request data | `README.md`; `docs/architecture.md`; `docs/runbook.md`; `docs/security-review.md`; `docs/performance-review.md` |
| DEP-01, CON-01 through CON-03 | `pom.xml`; `mule-artifact.json`; project-local configuration and TLS references; all generated files remain under `examples/greeting-api/` | MUnit build/test command and local runtime prerequisite documented; execution evidence is reported in delivery status | `README.md`; `docs/runbook.md`; `docs/security-review.md` |

## 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.1 | 2026-12-10 | Add privacy-safe success business logging; record the existing root and approved source-baseline scope for the PR workflow test. All other requirements remain unchanged. | Context, greeting business flow, existing MUnit suite, README. | @Dinesh-A20 |
| 1.0 | 2026-11-30 | Initial context approved. | New project under `examples/greeting-api/`. | @Dinesh-A20 |
