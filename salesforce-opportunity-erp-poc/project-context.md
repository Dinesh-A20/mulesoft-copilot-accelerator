# Project Context Instruction: Salesforce Opportunity to ERP POC

| Field | Value |
| --- | --- |
| Status | Approved |
| Version | 1.3 |
| Approved by | Kamal Kishore |
| Approved on | 2026-12-02 |
| Project lead | Kamal Kishore |
| Project sponsor | Purusottam Kaushik |
| Requirements baseline | Agentic MuleSoft POC v1.0, 2026-11-28 |
| Project root | `salesforce-opportunity-erp-poc/` |

This approved document is the source of truth for the POC. Implementations and tests must align to it; a behavior change requires delta discovery and re-approval before affected artifacts change. Values below reflect confirmed answers where available; unverified items remain open and are called out as gates.

## 1. Business Context

- **BO-01 (source BR-001)** Convert an eligible Salesforce Closed Won Opportunity into a sales order in a local mock ERP without manual rekeying.
- **BO-02 (source BR-002)** Record the successful ERP order number and synchronization status on the originating Salesforce Opportunity.
- **BO-03 (source BR-003)** Ensure failed processing never marks the Opportunity as successfully synchronized.
- **BO-04 (source BR-004)** Demonstrate traceability from approved requirements to implementation, tests, and evidence.
- **BO-05 (source BR-005)** Use synthetic data and existing approved entitlements; do not claim no incremental license cost until verified.
- **BO-06 (source BR-006)** Demonstrate responsible human oversight of agent-generated implementation.
- **Consumers / stakeholders:** A local demo operator invokes the API. The POC lead, developer/reviewer, project sponsor, and leadership/customer audience review the result.
- **Success criteria:** Acceptance criteria pass; the approved build and MUnit suite pass; requirement traceability and sanitized evidence are complete; a developer reviews the implementation. A measured productivity claim is out of scope unless a baseline is separately agreed and measured.
- **Human oversight:** A developer approves the context and implementation plan, controls credentials, reviews generated changes, and accepts test/demo evidence. This POC does not demonstrate unattended production readiness.

## 2. Systems and Integration

| Item | Value |
| --- | --- |
| Source | Salesforce Developer org: Opportunity, Account, OpportunityLineItem, PricebookEntry, and Product2. |
| Target | A second, locally run Mule application acting as the mock ERP. |
| Trigger / pattern | On-demand synchronous request/reply; one Opportunity per API request. |
| Operations | Read Salesforce records; create one ERP order; update the ERP result fields on the source Opportunity. |

The demo uses one synthetic Closed Won Opportunity with an Account and three Opportunity Products. Demo requests run sequentially. This is not a production capacity commitment.

## 3. Interface Contract

| Method / endpoint | Request | Success response | Business outcomes |
| --- | --- | --- | --- |
| `POST /api/v1/sales-orders/from-opportunity` | JSON body containing `opportunityId`; optional `X-Correlation-ID` header. | HTTP 201 with timestamp, correlation ID, Opportunity ID, ERP order number, and `Created` status. Return the correlation ID in both header and body. | Invalid request 400; oversized request 413; unknown/inaccessible Opportunity 404; business validation or ERP validation 422; already synchronized or ERP duplicate 409; downstream failure 502; ERP timeout/connection failure 504; invalid client credentials 401. |
| `POST /api/v1/orders` on the local mock ERP | `SalesOrderRequest` from the POC OpenAPI contract; correlation and idempotency headers. | HTTP 201 with deterministic order number, client reference, status, and creation time. | Mock supports controlled success, validation error, duplicate, server error, and timeout scenarios. |

- The Mule API binds to `127.0.0.1` and uses HTTPS with local self-signed development certificates. API Manager policies are not used; the Mule application validates `client_id` and `client_secret`.
- The mock ERP uses HTTPS on loopback at the configured base URL, with local port `8091` as the current default. Its OpenAPI server URL must be aligned with HTTPS after this context is approved.
- The inbound API contract is proposed to use RAML 1.0/APIKit as a repository default. Contract validation checks the request shape; business validation of Salesforce data occurs after retrieval and before the ERP call.
- Request bodies are limited to 64 KiB. An oversized request returns HTTP 413 before any Salesforce or ERP call.
- Missing or invalid Client_ID/Client_Secret in the `client_id` and `client_secret` headers returns HTTP 401 with error code `INVALID_CLIENT_CREDENTIALS` and a safe response without credential details before any downstream call.

### Functional Requirements

Original FR and AC identifiers are retained where practical. The following additions capture decisions made during discovery.

- **FR-001:** Expose `POST /api/v1/sales-orders/from-opportunity`.
- **FR-002:** Accept a JSON request containing `opportunityId`.
- **FR-003:** Accept an optional inbound `X-Correlation-ID`; generate one when absent.
- **FR-004:** Return the correlation ID in the response header and body, and propagate it to ERP.
- **FR-005:** Return HTTP 400 for missing, blank, or structurally invalid input.
- **FR-006:** Retrieve the requested Opportunity, its Account, OpportunityLineItems, PricebookEntries, and Product data.
- **FR-007:** Return HTTP 404 for an unknown or inaccessible Opportunity; do not call ERP.
- **FR-008:** Process only Opportunities with `StageName` equal to `Closed Won`.
- **FR-009:** Require an Account.
- **FR-010:** Require at least one OpportunityLineItem.
- **FR-011:** Require nonblank ProductCode, Quantity greater than zero, and UnitPrice at least zero for every line.
- **FR-012:** Return HTTP 422 with actionable details for business validation failures; do not call ERP.
- **FR-013:** If `ERP_Order_Number__c` is already populated, return HTTP 409 and do not call ERP.
- **FR-014:** Do not set status to `Processing` unless an approved implementation can reliably set it to `Failed` on every applicable error path. The default is to leave status unchanged until the ERP outcome is known.
- **FR-015:** Send an ERP request conforming to the `SalesOrderRequest` schema.
- **FR-016:** Set ERP `clientReference` to the Opportunity ID.
- **FR-017:** Set ERP `orderDate` to the Salesforce Opportunity `CloseDate`.
- **FR-018:** Source ERP customer name and billing address from the related Account.
- **FR-019:** Map ProductCode to SKU, product name to description, and include line number, quantity, unit price, and calculated line amount. Assign `lineNumber` as the 1-based position after sorting by SortOrder ascending and OpportunityLineItem.Id ascending.
- **FR-020:** Compare the calculated ERP line total with Opportunity Amount; a difference greater than USD 0.01 returns HTTP 422 without an ERP call.
- **FR-021:** Call `POST /api/v1/orders` at the ERP base URL supplied by externalized configuration. The local default is HTTPS on loopback; the project-local OpenAPI contract must reflect this transport.
- **FR-022:** Send `X-Correlation-ID` and `Idempotency-Key`; the latter equals the Opportunity ID.
- **FR-023:** Do not automatically retry ERP order creation.
- **FR-024:** On ERP HTTP 201, require `orderNumber`, `clientReference`, `status`, and `createdAt` in the response; verify `clientReference` matches the Opportunity ID. If the response is malformed, missing required fields, or otherwise invalid, return HTTP 502 `ERP_INVALID_RESPONSE` and do not write success fields to Salesforce.
- **FR-025:** After a valid ERP response, update `ERP_Order_Number__c`, `ERP_Order_Status__c` to `Created`, and `ERP_Last_Sync_At__c` to the current UTC time. Do not report `Created` if this writeback fails.
- **FR-026:** Return HTTP 201 using the agreed success response shape.
- **FR-027:** Never expose credentials, access tokens, raw connector exceptions, or stack traces to API callers.
- **FR-028:** Map ERP HTTP 400 to API HTTP 422 with `ERP_VALIDATION_ERROR`.
- **FR-029:** Map ERP HTTP 409 to API HTTP 409 with `ERP_DUPLICATE_ORDER`.
- **FR-030:** Map ERP HTTP 500–599 to API HTTP 502 with `ERP_UNAVAILABLE`.
- **FR-031:** Map ERP timeout or connection failure to API HTTP 504 with `ERP_TIMEOUT`.
- **FR-032:** Map Salesforce connectivity, authentication, query, and update failures to HTTP 502 `SALESFORCE_UNAVAILABLE`. When ERP has created an order but the Salesforce success writeback fails, return HTTP 502 `RECONCILIATION_REQUIRED` as specified by ERR-12.
- **FR-033:** After a post-validation failure, never leave the Opportunity marked `Created`. If an approved implementation sets `Processing`, attempt to set `Failed` without masking the original error.
- **FR-034:** Use the agreed error response model, including the ERP `ErrorResponse` shape where applicable.
- **FR-035:** Implement the mock ERP API defined by the POC OpenAPI contract.
- **FR-036:** Return a deterministic order number for a valid first request.
- **FR-037:** Apply the confirmed idempotency behavior: same key and same request returns the original result; same key with changed request returns 409; simultaneous duplicates are atomic; mock state resets on restart.
- **FR-038:** Support controlled mock success, validation-error, duplicate, server-error, and timeout scenarios without code edits between scenarios.
- **FR-039:** Reject request bodies larger than 64 KiB with HTTP 413 before calling Salesforce or ERP.
- **FR-040:** Validate Client_ID and Client_Secret from the `client_id` and `client_secret` request headers in the local Mule application; return HTTP 401 with error code `INVALID_CLIENT_CREDENTIALS` and a safe response without credential details before downstream calls.
- **FR-041:** Bind the Mule API and mock ERP to local HTTPS using self-signed development certificates, with certificate validation enabled; do not expose listeners publicly. Align the proposal questionnaire with this confirmed decision under OQ-011.
- **FR-042:** Sort ERP line items by Salesforce SortOrder ascending, then OpportunityLineItem.Id ascending.
- **FR-043:** Require a complete billing address and USD currency; use decimal arithmetic and apply HALF_UP rounding to two decimal places to monetary values before ERP payload generation and total-validation comparisons.
- **FR-044:** Correct the OpenAPI 3.0.3 quantity schema to use `minimum: 0` and `exclusiveMinimum: true`.

## 4. Data and Mapping

| ID | Source field | Target field | Required | Rule |
| --- | --- | --- | --- | --- |
| DR-01 | Request `opportunityId` | Salesforce Opportunity lookup | Yes | Identify the Opportunity to process. |
| DR-02 | Opportunity `Id` | ERP `clientReference` and `Idempotency-Key` | Yes | Both equal the Salesforce Opportunity ID. |
| DR-03 | Opportunity `CloseDate` | ERP `orderDate` | Yes | Use the Salesforce CloseDate. |
| DR-04 | Account `Id`, `Name`, `BillingStreet`, `BillingCity`, `BillingState`, `BillingPostalCode`, and `BillingCountry` | ERP `customer.sourceCustomerId`, `name`, and `billingAddress.street`, `city`, `state`, `postalCode`, `country` | Yes | Account must exist; name and every listed billing field must be complete. Missing data returns HTTP 422 before ERP invocation. |
| DR-05 | Product2 `ProductCode`, `Name`; OpportunityLineItem `Quantity`, `UnitPrice`, `SortOrder`, `Id` | ERP item `lineNumber`, `sku`, `description`, `quantity`, `unitPrice`, `lineAmount` | Yes | ProductCode must be nonblank; quantity must be greater than zero; unit price must be nonnegative. Calculate `lineAmount` as quantity × unit price using decimal arithmetic. Apply HALF_UP rounding to two decimal places before ERP payload generation and total-validation comparisons. Assign lineNumber as the 1-based position after sorting by SortOrder ascending and OpportunityLineItem.Id ascending. |
| DR-06 | OpportunityLineItem `SortOrder`, then `Id` | ERP item array order | Yes | Sort ascending by SortOrder, then ascending by OpportunityLineItem.Id. |
| DR-07 | Opportunity `Amount` and `CurrencyIsoCode` when Salesforce multicurrency is enabled | ERP order currency and total / validation | Yes | USD only. If `CurrencyIsoCode` is available, reject non-USD; otherwise verify the POC org currency is USD. Reject a total difference greater than USD 0.01 with HTTP 422 before ERP invocation. |
| DR-08 | ERP response `orderNumber`, `clientReference`, `status`, `createdAt` | Opportunity `ERP_Order_Number__c`, `ERP_Order_Status__c`, `ERP_Last_Sync_At__c` | Yes on success | Validate all required response fields and matching `clientReference`. `ERP_Order_Number__c` is Text(50), unique recommended; `ERP_Order_Status__c` is a Picklist with `Processing`, `Created`, `Failed`; `ERP_Last_Sync_At__c` is Date/Time. On successful Salesforce update, set order number, `Created`, and current UTC time. |

For the demo, use three line items. The existing two-item ERP request remains a valid generic sample and need not be changed solely to match the demo.

**Data classification and handling**

- Use synthetic records only; no real customer data.
- Use an approved Salesforce Developer org region; verify the org and API access before a live run.
- Manually delete POC Salesforce records after the POC under the Salesforce administrator's retention policy.
- Do not log request payloads, Salesforce payloads, secrets, private keys, Client_IDs, or Client_Secrets.
- Retain sanitized build/demo evidence under organizational repository and retention policies.

## 5. Error Handling and Reliability

- **ERR-01** Missing, blank, or structurally invalid `opportunityId` → HTTP 400; do not call Salesforce or ERP when rejected at request validation.
- **ERR-02** Request larger than 64 KiB → HTTP 413; do not call Salesforce or ERP.
- **ERR-03** Missing or invalid `client_id`/`client_secret` request headers → HTTP 401 with error code `INVALID_CLIENT_CREDENTIALS` and a safe response without credential details; do not call Salesforce or ERP.
- **ERR-04** Opportunity not found or inaccessible → HTTP 404; do not call ERP.
- **ERR-05** Opportunity is not Closed Won; Account/address is missing; no line items exist; a line is invalid; currency is not USD; or total differs by more than USD 0.01 → HTTP 422 with actionable details; do not call ERP.
- **ERR-06** `ERP_Order_Number__c` is already populated → HTTP 409; do not call ERP.
- **ERR-07** ERP HTTP 400 → HTTP 422 with error code `ERP_VALIDATION_ERROR`.
- **ERR-08** ERP HTTP 409 → HTTP 409 with error code `ERP_DUPLICATE_ORDER`.
- **ERR-09** ERP HTTP 500–599 → HTTP 502 with error code `ERP_UNAVAILABLE`.
- **ERR-10** ERP timeout or connection failure → HTTP 504 with error code `ERP_TIMEOUT`.
- **ERR-11** Salesforce connectivity, authentication, query, or update failure before ERP creates an order → HTTP 502 with error code `SALESFORCE_UNAVAILABLE` and the standard safe error response.
- **ERR-12** ERP succeeds but Salesforce writeback fails → HTTP 502 with error code `RECONCILIATION_REQUIRED` and timestamp, correlationId, errorCode, safe message, details, and opportunityId. Do not mark the Opportunity `Created`. Log the error in the local structured Mule application logs, including the correlation ID and known ERP order number safely. The POC lead, Kamal Kishore, or an operator designated by him checks ERP before any rerun. Do not automatically retry the ERP POST.
- **ERR-13** Do not expose credentials, access tokens, raw connector exceptions, or stack traces to API callers. Preserve the original failure if a best-effort status update also fails.
- **ERR-14** Set `ERP_Order_Status__c` to `Created` only after the ERP response is validated and the Salesforce writeback succeeds. Do not set `Processing` unless an approved implementation can reliably reset it to `Failed`.
- **ERR-15** ERP HTTP 201 with malformed content, missing required fields, or an invalid/mismatched `clientReference` → HTTP 502 with error code `ERP_INVALID_RESPONSE`; do not write any Salesforce success fields.

**Mock ERP idempotency**

- For the same `Idempotency-Key` and same request, return the original order result without creating another order.
- For the same key with a different request, return HTTP 409.
- Make duplicate handling atomic so simultaneous identical requests cannot create two orders.
- Mock state resets when the mock application restarts; document this limitation. Check ERP manually before rerunning an uncertain request.
- Automatic retries of ERP order creation are disabled.

## 6. Non-Functional Requirements

- **NFR-01 Volume (source NFR-PERF-001):** One Opportunity per request; the demo uses three line items and runs requests sequentially. No larger volume or concurrent-request capacity is promised.
- **NFR-02 Latency (source NFR-PERF-003 and NFR-REL-004):** ERP timeout is 10 seconds. Healthy-path demo response target is five seconds or less, excluding deliberately simulated delays.
- **NFR-03 Availability and recovery (source NFR-PERF-002):** Production availability targets, RTO/RPO, production monitoring, load testing, and production-scale claims are out of scope.
- **NFR-04 Observability (source NFR-OBS-001–004):** Use structured local Mule application logs. Include event name, application, environment, flow, source, correlationId, Opportunity ID, stage, outcome, duration, and stable error code where applicable. Log start, Salesforce retrieval, validation, ERP call, Salesforce update, and terminal outcome events.
- **NFR-05 Log retention:** Keep local logs through validation and demo sign-off, then remove them according to policy. The POC lead is responsible for cleanup.
- **NFR-06 Error responses (source NFR-OBS-004):** Use safe, stable error codes and messages; do not expose stack traces or internal details.
- **NFR-07 Traceability (source NFR-MNT-004):** Map requirements to flows/configuration, MUnit tests, documentation, and evidence. Do not mark an artifact requirement complete without evidence.
- **NFR-08 Demo:** Standard demo duration is 25–30 minutes. Requirements-change and defect-remediation rounds are excluded unless the senior requests one and time permits.
- **NFR-09 Human oversight (source NFR-AI-001–005):** Identify blocking ambiguities before implementation; do not fabricate credentials, endpoints, versions, or entitlements; require developer approval before credential use/live tests; report files, commands, results, assumptions, and deviations; stop for unresolved consequential behavior.
- **NFR-10 Productivity claims:** Do not claim quantified acceleration unless a baseline comparison is separately approved and measured.
- **NFR-11 Configuration (source NFR-MNT-001):** Externalize the listener port, Salesforce authentication properties, ERP base URL, and ERP timeout. Use checked-in placeholder templates only; keep local secure values outside Git.
- **NFR-12 Reuse (source NFR-MNT-002):** Avoid unnecessary duplication of transformations and error-response construction.
- **NFR-13 Documentation (source NFR-MNT-003):** Provide a README covering configuration, build, test, run, known limitations, and demo execution.

## 7. Security

- **SEC-01 Consumer access:** Bind the Mule API only to `127.0.0.1`, use HTTPS, and validate `client_id` and `client_secret` in the Mule application. Do not use API Manager policy for this POC.
- **SEC-02 Salesforce access:** Use JWT Bearer authentication with a dedicated, least-privilege Salesforce integration user. Grant the required access through Permission Sets. Verify JWT app setup, API access, required custom Opportunity fields, and synthetic records before a live run.
- **SEC-03 Secret storage:** Use an external local secure properties file outside Git, with the decryption key supplied outside Git. Keep the Salesforce private key outside Git and protect its password. Never record secret values in this context.
- **SEC-04 Candidate Salesforce property names:** `salesforce.jwt.consumer-key`, `salesforce.jwt.principal`, `salesforce.jwt.keystore-path`, and `salesforce.secure.jwt-keystore-password`; verify names against the selected connector configuration.
- **SEC-05 Client credential storage:** Store Client_ID/Client_Secret using secure configuration outside Git. Accept caller credentials in `client_id` and `client_secret` headers; never log them.
- **SEC-06 TLS:** Use local self-signed development certificates for the Mule API and mock ERP; use TLS 1.2 or higher and validate certificates. Keep certificates/private keys and password material outside Git; configure the local trust relationship without disabling validation.
- **SEC-07 Input protection:** Enforce the 64 KiB request limit and validate content type and request structure.
- **SEC-08 Logging:** Redact credentials, tokens, keys, Client_IDs/Client_Secrets, raw payloads, and sensitive values.
- **SEC-09 Evidence:** Use sanitized evidence only. No secret scan or build/test result may be claimed without execution evidence.

## 8. Deployment

- **DEP-01 Target:** Run both Mule applications locally; connect to the approved Salesforce Developer org as the external source.
- **DEP-02 Environments:** Local POC only. CloudHub, Runtime Fabric, production deployment, and environment promotion are out of scope.
- **DEP-03 Endpoint exposure:** The Mule API listens on loopback only over HTTPS. The local mock ERP is also accessed over HTTPS.
- **DEP-04 Toolchain gate:** Mule 4.9.4 and Java 17 are the selected POC targets. Verify compatible Salesforce Connector, MUnit, Maven, Mule Maven Plugin, and other module versions and existing entitlements with the platform owner before build/test claims. Mule Maven Plugin 4.6.2 is a repository-template candidate, not an approval.
- **DEP-05 Anypoint Exchange:** Exchange can store/version assets but does not run the applications. Optional private publication of approved API contracts may be considered; publishing application packages is not selected for this POC.

## 9. Constraints, Dependencies, and Out of Scope

- **CON-01** Keep the POC in a separate repository-root folder named `salesforce-opportunity-erp-poc`; do not modify existing Salesforce applications.
- **CON-02** The repository is approved for POC materials. The new project is intended to be tracked in this repository.
- **CON-03 (source CON-003)** Use synthetic data only; never commit secrets, private keys, tokens, or passwords.
- **CON-04 (source CON-001)** Verify existing MuleSoft and Salesforce entitlements before build, test, or live execution. Source generation may proceed; do not claim zero incremental cost until verified.
- **CON-05 (source CON-004)** Do not automatically retry ERP order creation.
- **CON-06** Keep API Manager policies out of scope; implement local Client_ID/Client_Secret validation in the Mule application.
- **CON-07 (source CON-002)** The mock ERP runs locally and must not require a paid external service.
- **CON-08 (source CON-005)** Keep requirements and generated artifacts suitable for leadership/customer demonstration; state POC boundaries and human oversight.
- **CON-09** This POC uses one Mule integration API application plus one local Mule mock ERP application as an explicit exception to API-led Experience/Process/System API decomposition. Do not split API layers unless the context is updated and approved.
- **Out of scope:** Production deployment/support, CloudHub, Runtime Fabric, production promotion, production availability or scale certification, load testing, production monitoring, Salesforce event/polling triggers, paid ERP or external mock services, and quantitative productivity claims without a measured baseline.

## 10. Accelerator Defaults Applied

- Use repository API conventions: RAML 1.0 and APIKit for the Mule inbound API.
- Use the repository's modular Mule layout: `main/`, `implementation/`, and `config/`; one entry/routing main flow, business flows in dedicated XML files, reusable common subflows, and `flow-ref` delegation.
- Use repository naming, structured logging, correlation IDs, externalized configuration, and MUnit conventions.
- Use Mule 4.9.4, Java 17, and Mule Maven Plugin 4.6.2 from the repository Mule project template. Salesforce Connector/MUnit and related module versions must be selected for compatibility and verified by the platform owner before build/test.
- Use deterministic synthetic fixtures and mock external systems in MUnit; tests must not call a live Salesforce org or ERP.
- Keep each runtime artifact requirement-traceable. Include no unapproved production deployment configuration.

## 11. Assumptions and Open Items

| ID | Open decision / verification | Owner | Blocking? | Current disposition |
| --- | --- | --- | --- | --- |
| OQ-001 | Verify Salesforce Connector, MUnit, Maven, and other compatible module versions and existing entitlements. | Platform owner | Yes, before build/test/live execution; not source generation | Use Mule 4.9.4, Java 17, and Mule Maven Plugin 4.6.2 from the repository template. Verify remaining dependency versions and entitlement before build/test/live execution; do not claim no incremental license cost before verification. |
| OQ-002 | Verify Salesforce Developer org readiness, JWT app/certificate setup, API access, approved region, required fields, and Permission Set assignments. | Salesforce administrator / POC lead | Yes, for live Salesforce run | Use synthetic records and verify before any live run. |
| OQ-003 | Confirm the no-new-paid-license constraint is met by current entitlements. | Platform owner / project sponsor | Yes, before build/test/live execution | Source generation may proceed, but do not build, test against licensed runtimes, or claim zero incremental cost until entitlement is verified. |
| OQ-004 | Verify Salesforce connector property names against the selected connector version. | Mule developer / security owner | Yes, before build/test | Secure local properties and an external decryption key are confirmed; candidate Salesforce property names are in SEC-04 and require compatibility verification. |
| OQ-005 | None; caller credential transport and unauthorized response are confirmed. | Resolved | No | Use `client_id` and `client_secret` headers; return HTTP 401 `INVALID_CLIENT_CREDENTIALS` without credential details. |
| OQ-006 | None; local HTTPS certificate handling is confirmed. | Resolved | No | Generate local self-signed development certificates and trust configuration outside Git; retain TLS certificate validation. |
| OQ-007 | None; Salesforce connectivity/authentication/query/update error code is confirmed. | Resolved | No | HTTP 502 `SALESFORCE_UNAVAILABLE` before ERP success; after ERP success, use `RECONCILIATION_REQUIRED` under ERR-12. |
| OQ-008 | None; line-number rule is confirmed. | Resolved | No | Assign 1-based positions after sorting by SortOrder ascending and OpportunityLineItem.Id ascending. |
| OQ-009 | None; rounding rule is confirmed. | Resolved | No | Apply HALF_UP rounding to two decimal places before ERP payload generation and validation comparisons. |
| OQ-010 | None; invalid ERP HTTP 201 behavior is confirmed. | Resolved | No | Return HTTP 502 `ERP_INVALID_RESPONSE`; do not update Salesforce success fields. |
| OQ-011 | Align the pasted questionnaire v1.2 with the confirmed local client authentication, HTTPS, and mock state reset-on-restart decisions. | Project lead | No, documentation cleanup | This approved context follows direct confirmations. The pasted v1.2 answers were labeled proposals, not approvals; update that questionnaire to match the confirmed decisions. |
| OQ-012 | Decide whether to publish versioned API contracts to Anypoint Exchange. | Project lead | No, for local execution | Optional; Exchange is not the runtime host. Application package publication is not selected. |
| OQ-013 | None; the POC architecture exception is confirmed. | Resolved | No | Use one Mule integration API app plus one local Mule mock ERP app; do not split into Experience/Process/System APIs for this POC. |
| OQ-014 | Confirm any line-item limit or concurrency requirement beyond the three-line-item sequential demo. | Project lead | No, if explicitly out of scope | No larger limit or concurrent-request capacity is promised. |
| OQ-015 | None; the complete context has been explicitly approved. | Resolved | No | Approved by Kamal Kishore on 2026-12-02. |
| OQ-016 | Synchronize the leadership/customer DOCX with the authoritative Markdown requirements baseline. | POC lead | No, before external demo | The Markdown requirements file is authoritative; verify the DOCX includes the confirmed Opportunity field assignments and decisions before presentation. |
| OQ-017 | None; Salesforce writeback failure after ERP success uses the earlier confirmed reconciliation behavior. | Resolved | No | Return HTTP 502 `RECONCILIATION_REQUIRED`; this is the specific exception to the general `SALESFORCE_UNAVAILABLE` mapping. |

## 12. Acceptance Criteria

| ID | Requirement | Given / When | Then |
| --- | --- | --- | --- |
| AC-001 | FR-006–FR-026 | A valid Closed Won Opportunity has a complete Account, three valid USD line items, and matching total. | Exactly one ERP order is created; a valid ERP response with matching `clientReference` is accepted; Salesforce is updated; API returns HTTP 201 with order number and correlation ID. |
| AC-002 | FR-005 | `opportunityId` is missing, blank, or structurally invalid. | HTTP 400; no ERP call; Salesforce is not queried when rejected by request validation. |
| AC-003 | FR-007 | Opportunity is unknown or inaccessible. | HTTP 404; ERP is not called. |
| AC-004 | FR-008, FR-012 | Opportunity is not Closed Won. | HTTP 422 with actionable details; ERP is not called. |
| AC-005 | FR-009, DR-04 | Account or required billing address data is missing. | HTTP 422; ERP is not called. |
| AC-006 | FR-010 | Opportunity has no line items. | HTTP 422; ERP is not called. |
| AC-007 | FR-011, DR-05 | ProductCode is blank, quantity is not greater than zero, or UnitPrice is negative. | HTTP 422; ERP is not called. |
| AC-008 | DR-07, FR-020 | Currency is not USD or total differs from Opportunity Amount by more than USD 0.01. | HTTP 422; ERP is not called; `ERP_Order_Status__c` remains unchanged. A variance of exactly USD 0.01 is accepted. |
| AC-009 | FR-013 | `ERP_Order_Number__c` is populated. | HTTP 409; ERP is not called; `ERP_Order_Status__c` remains unchanged. |
| AC-010 | FR-028 | ERP returns HTTP 400. | Mule returns HTTP 422 with `ERP_VALIDATION_ERROR`; Opportunity is not marked Created. |
| AC-011 | FR-029 | ERP returns HTTP 409. | Mule returns HTTP 409 with `ERP_DUPLICATE_ORDER`; Opportunity is not marked Created. |
| AC-012 | FR-030 | ERP returns HTTP 500–599. | Mule returns HTTP 502 with `ERP_UNAVAILABLE`; Opportunity is not marked Created. |
| AC-013 | FR-031 | ERP times out or cannot be reached. | Mule returns HTTP 504 with `ERP_TIMEOUT`; no automatic ERP retry occurs. |
| AC-014 | ERR-12 | ERP creates an order but Salesforce writeback fails. | HTTP 502 with `RECONCILIATION_REQUIRED` and required safe fields; local structured log includes correlation ID and known ERP order number; Opportunity is not marked Created; manual check is required before rerun. |
| AC-015 | FR-003, FR-004 | Correlation ID is supplied or omitted. | Supplied ID is propagated, or a new ID is generated; response header/body and outbound ERP call use the same ID. |
| AC-016 | SEC-03, SEC-08 | Repository secret scan is run. | No plaintext secrets, tokens, passwords, private keys, or credentials are committed. |
| AC-017 | DEP-04 | Platform owner verifies toolchain and entitlements; approved Maven build is run. | Build result is reported with exact command and evidence; no unverified version or entitlement is claimed. |
| AC-018 | NFR-07 | MUnit suite runs with external systems mocked. | Critical success, validation, auth, size, timeout, ERP error, idempotency, and reconciliation branches are covered and results reported. |
| AC-019 | NFR-07 | Generated artifacts are reviewed against this context. | Each implemented requirement maps to a design element, file/flow, test, and evidence; unimplemented items have rationale. |
| AC-020 | BO-06, SEC-02 | Before final demo/live run. | Developer plan approval, credential control, code review, and acceptance evidence are recorded. |
| AC-021 | FR-039 | Request body exceeds 64 KiB. | HTTP 413; no Salesforce or ERP call. |
| AC-022 | SEC-01 | Client_ID or Client_Secret is missing/invalid. | HTTP 401 with safe stable response; no Salesforce or ERP call. |
| AC-023 | FR-037 | Same idempotency key and same request are submitted again. | Mock returns the original order result and creates no duplicate. |
| AC-024 | FR-037 | Same idempotency key is reused with a different request. | Mock returns HTTP 409 and creates no second order. |
| AC-025 | FR-037 | Simultaneous duplicate requests use the same key and request. | Atomic mock handling creates at most one order; all duplicate callers receive the original result. |
| AC-026 | DR-06 | Multiple OpportunityLineItems have SortOrder values, including ties. | ERP lines are ordered by SortOrder ascending, then OpportunityLineItem.Id ascending. |
| AC-027 | DEP-03 | API and mock ERP are run locally. | Both use HTTPS with local development certificates, certificate validation enabled, and no public listener exposure. |
| AC-028 | FR-044 | The mock ERP OpenAPI schema is validated. | Quantity has `minimum: 0` and `exclusiveMinimum: true`; zero is invalid and positive quantities are valid. |
| AC-029 | NFR-11, FR-021 | The application is started with a configured listener port, ERP base URL, ERP timeout, and secure Salesforce properties. | Runtime values are read from external configuration; no local secret value is committed to Git. |
| AC-030 | NFR-12–NFR-13 | The implementation and project README are reviewed. | Shared transformations/error construction are not needlessly duplicated; README documents configuration, build, test, run, known limitations, and demo execution. |
| AC-031 | FR-024, ERR-15 | ERP returns HTTP 201 with malformed content, missing required fields, or an invalid/mismatched `clientReference`. | API returns HTTP 502 `ERP_INVALID_RESPONSE`; no Salesforce success fields are written. |
| AC-032 | FR-032, ERR-11 | Salesforce connectivity, authentication, or query fails before the ERP creates an order. | API returns HTTP 502 `SALESFORCE_UNAVAILABLE` with the standard safe error structure; no internal details are exposed. Salesforce writeback failure after ERP success is covered by AC-014 and returns `RECONCILIATION_REQUIRED`. |

## 13. Traceability Matrix

This context is Approved. Artifact references are recorded below; build, MUnit execution, entitlement, and live-run evidence remain pending their stated gates.

| Requirement | Flow / config | MUnit test | Documentation / evidence |
| --- | --- | --- | --- |
| BO-01–BO-03; FR-001–FR-026; DR-01–DR-08 | API entry/APIKit route in `salesforce-opportunity-erp-api/src/main/mule/main/main-flow.xml`; query, validation, mapping, ERP call, and Salesforce writeback modules under `salesforce-opportunity-erp-api/src/main/mule/implementation/`; connector settings under `salesforce-opportunity-erp-api/src/main/mule/config/` | `salesforce-opportunity-erp-api/src/test/munit/main-flow-test-suite.xml`: HTTPS success, mapping/rounding/order, request guard, Opportunity/address/line/currency validation, not-found/already-synchronized, and amount-tolerance tests | [README](./README.md); RAML source in `salesforce-opportunity-erp-api-contract/`; test execution pending OQ-001/OQ-003 |
| ERR-01–ERR-15; FR-027–FR-034; SEC-01, SEC-05, SEC-07–SEC-08 | Request guards in `main/main-flow.xml`; normalization and logging in `common-error-response-subflows.xml`, `common-error-handlers.xml`, and `common-observability-subflows.xml`; reconciliation in `salesforce-opportunity-update-flow.xml` | `main-flow-test-suite.xml`: invalid client, ERP timeout/connectivity and HTTP 400/409/500 mappings, invalid ERP response, Salesforce query/writeback connectivity, reconciliation, and request/business validation | Safe responses and manual reconciliation are described in this context and [README](./README.md); authored connector-failure tests, remaining edge coverage, and execution evidence require validation |
| FR-035–FR-038; FR-041; ERR-07–ERR-10 | Mock listener and idempotent order flow under `local-mock-erp/src/main/mule/`; transient Object Store under `local-mock-erp/src/main/mule/config/object-store-config.xml` | `local-mock-erp/src/test/munit/mock-erp-test-suite.xml`: HTTPS success, replay, changed-request conflict, simultaneous duplicates, timeout, and invalid input | OpenAPI source in `local-mock-erp-api-contract/`; state reset and controlled scenarios are described in [README](./README.md); execution pending OQ-001/OQ-003 |
| SEC-02–SEC-04, SEC-06; NFR-01–NFR-13; DEP-01–DEP-05; CON-01–CON-09 | Externalized properties and TLS/connector configuration in both applications; `mule-artifact.json` enumerates runtime modules | HTTPS listener tests are present; secret handling, TLS material, version compatibility, and entitlements require environment/platform verification | [README](./README.md); no build, security scan, entitlement, or live Salesforce evidence is claimed until the gates are cleared |

**Source references**

- [POC requirements baseline](../examples/MuleSoft%20Agentic%20POC/requirements/requirements.md)
- [Mock ERP OpenAPI contract](../examples/MuleSoft%20Agentic%20POC/requirements/erp-api.yaml)

## 14. Change Log

| Version | Date | Change | Impacted artifacts | Approved by |
| --- | --- | --- | --- | --- |
| 1.0 | 2026-12-01 | Initial Draft assembled from the POC baseline and confirmed discovery answers. | `project-context.md`; implementation and contract changes pending approval | Pending |
| 1.1 | 2026-12-01 | Added confirmed Mule 4.9 LTS/Java 17 targets, maintenance requirements, configurable ERP URL, response validation, Salesforce field types, currency/rounding and line-number details, status and variance acceptance boundaries, and tracked open items. Retained Draft status. | `project-context.md` only; no implementation or API contract changed | Pending |
| 1.2 | 2026-12-02 | Recorded confirmed Mule 4.9.4, local client headers/error, external secure config and TLS material, line numbering, HALF_UP rounding, invalid ERP 201 handling, Salesforce error code, and two-app architecture exception. Flagged the Salesforce writeback error-code conflict for resolution. | `project-context.md` only; no implementation or API contract changed | Pending |
| 1.3 | 2026-12-02 | Resolved the post-ERP Salesforce writeback response as `RECONCILIATION_REQUIRED`, recorded accepted toolchain/entitlement gates as blocking build/test/live execution (not source generation), and recorded explicit approval. | `project-context.md` only; no implementation or API contract changed | Kamal Kishore |
| 1.3 | 2026-12-02 | Corrected the approved-status wording, clarified AC-032 so pre-ERP Salesforce failures do not conflict with AC-014, and refreshed implementation/MUnit traceability after artifact generation without changing approved behavior. | `project-context.md`; implementation and test references are listed in Section 13 | Kamal Kishore |
