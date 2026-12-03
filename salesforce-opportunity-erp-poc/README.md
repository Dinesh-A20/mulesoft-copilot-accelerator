# Salesforce Opportunity to ERP POC

This local POC creates one ERP sales order from a synthetic Salesforce Closed Won Opportunity, then writes the ERP result back to Salesforce. The approved requirements are in [project-context.md](./project-context.md) (v1.3).

## Applications

| Application | Purpose | Local endpoint |
| --- | --- | --- |
| `salesforce-opportunity-erp-api` | HTTPS APIKit endpoint, Salesforce query/validation, ERP invocation, and Salesforce writeback | `https://127.0.0.1:8082/api/v1/sales-orders/from-opportunity` |
| `local-mock-erp` | HTTPS mock ERP with transient, atomic idempotency state and controlled response scenarios | `https://127.0.0.1:8091/api/v1/orders` |

Both apps bind to loopback only. The mock's state is in memory and resets when its application restarts. Requests are not automatically retried. After an ERP success followed by Salesforce writeback failure, check the ERP order before rerunning.

## Toolchain and execution gate

The approved context selects Mule 4.9.4 and Java 17. Connector, MUnit, Maven/Mule Maven Plugin compatibility and existing entitlements require verification before building, testing, or running the application. Versions in the POM files are candidates pending recorded compatibility verification. No passing approved-target build or live Salesforce result is claimed here.

After the platform owner clears the gate and the local test configuration below is ready, run MUnit from this project directory:

```powershell
mvn -f salesforce-opportunity-erp-api\pom.xml clean test
mvn -f local-mock-erp\pom.xml clean test
```

On 2026-12-03, the user confirmed the verification gate and local runs were attempted with Studio's Java 17 and Maven 3.9.15, temporary synthetic TLS/credential configuration, and a command-line override to cached Mule Maven Plugin 4.6.1. Both builds reached MUnit but failed before any tests ran because the Mule 4.9.4 runtime BOM was not cached. Online dependency resolution also received HTTP 401 from the MuleSoft EE repository. The configured plugin version 4.6.2 was not found in the public Mule repository; the override did not change either POM. Restore authorized repository access and confirm approved plugin/runtime versions before rerunning.

An additional diagnostic used locally installed Mule 4.13.0, MUnit 3.7.5, Maven 3.9.15 and Mule Maven Plugin 4.10.3 via command-line overrides. Deployment failed before tests ran; it exposed invalid XML schema references, environment property placeholders, Salesforce configuration, UTC expressions, APIKit configuration and external TLS store lookup. A subsequent test-runner script was blocked by the local PowerShell execution policy.

Anypoint Studio was then used with separate workspace copies and synthetic TLS configuration. On 2026-12-03, the mock ERP diagnostic ran eight tests with zero failures and zero errors, including the POC package's two-item sample and controlled 400, 409, 500, and 504 responses over HTTPS. Studio displayed 84.29% application coverage; its earlier generated report displayed the required threshold as N/A, so this is not evidence that the POM's application, resource, and flow coverage gates were enforced. Earlier runs exposed request/response JSON and validation defects, and the concurrent test was strengthened after a false positive was identified.

On the same date, the integration API workspace copy passed all 20 MUnit tests, including the HTTPS listener, APIKit routing, success and failure scenarios, with 94.03% application coverage and `BUILD SUCCESS`. The offline Maven diagnostic used Java 17, Maven 3.9.15, Mule 4.13.0, Mule Maven Plugin 4.10.3 and MUnit 3.7.5; its reported resource and flow coverage values were all above 80%. The synthetic Salesforce token endpoint was deliberately unreachable, and the final suite mocked Salesforce and ERP operations. An earlier failing diagnostic unexpectedly reached the Salesforce update connector using that synthetic configuration; it failed without reaching a live Salesforce org, and the affected test now mocks and verifies that no update occurs. The API's ERP request was mocked, so its corrected outbound JSON has not been verified over the wire against the mock ERP. These diagnostics do not establish compatibility or passing coverage on the approved Mule 4.9.4 target.

The API suite was also run in Anypoint Studio on 2026-12-03 using the synthetic `diagnostic-salesforce-opportunity-api` configuration: 20 tests passed, with 94.03% application coverage. Studio's report showed the required application coverage as N/A, so the Studio run does not demonstrate enforcement of the Maven coverage gates. The diagnostic configuration relies on temporary local test credentials and TLS stores; the test certificate expires on 2026-12-05.

The MUnit suites mock Salesforce and the API's ERP request. The mock ERP suite also exercises its HTTPS listener and idempotency flow. The listener tests require the local TLS material described below; they do not call a live Salesforce org. The integration API's MUnit Maven configuration sets `salesforce.multiCurrencyEnabled=true` only for its synthetic fixtures; it does not verify the actual org configuration.

## Local configuration

Keep all keys, certificates, encrypted secure properties, and passwords outside Git. Set the following environment variables in the process that runs Mule or MUnit:

- `LOCAL_TLS_KEYSTORE`, `LOCAL_TLS_KEY_ALIAS`, `LOCAL_TLS_KEYSTORE_PASSWORD`: loopback HTTPS server key store settings.
- `ERP_TLS_TRUSTSTORE`, `ERP_TLS_TRUSTSTORE_PASSWORD`: trust store containing the local server certificate, used by the API and test HTTP clients.
- `SECURE_PROPERTIES_FILE`, `SECURE_PROPERTIES_KEY`: external encrypted secure-properties file and decryption key for the integration API.
- `SALESFORCE_TOKEN_ENDPOINT`: approved Salesforce OAuth token endpoint.

MUnit sets `mule.tlsStores.filesystemLookup.enable=true` for its external local TLS stores. For a local application run, enable the same Mule runtime system property when using filesystem paths for the stores.

The integration app's secure-properties file must define `api.client-id`, `api.client-secret`, `salesforce.jwt.consumer-key`, `salesforce.jwt.principal`, `salesforce.jwt.keystore-path`, and `salesforce.secure.jwt-keystore-password`. Store only test credentials in local test configuration; MUnit mocks prevent requests to Salesforce. Never commit credential values or the Salesforce private key.

Before any Salesforce run, verify the Developer org and its Permission Sets. In `salesforce-opportunity-erp-api\src\main\resources\properties\application.yaml`, set `salesforce.multiCurrencyEnabled` to the verified `true` or `false`. If false, set `salesforce.org.defaultCurrency` to the verified USD org currency. The application intentionally fails configuration validation if this decision is missing or not USD.

The default listener ports, ERP timeout, and ERP host are in the checked-in application YAML files. Change local non-secret settings there only when remaining within the approved context. The API's RAML is maintained in `salesforce-opportunity-erp-api-contract`; Maven packages that single source into the integration app for APIKit.

### Start after the gate is cleared

Start the mock ERP and integration API in separate PowerShell terminals from this project directory:

```powershell
mvn -f local-mock-erp\pom.xml mule:run
mvn -f salesforce-opportunity-erp-api\pom.xml mule:run
```

Use only a synthetic `opportunityId` in the API request. Supply the `client_id` and `client_secret` headers using values managed outside this repository, and optionally pass `X-Correlation-ID`.

The mock ERP supports the `X-Mock-Scenario` values `success`, `validation-error`, `duplicate`, `server-error`, and `timeout`. These scenarios can be invoked directly on the mock endpoint; the integration API does not expose or forward this POC-only header. The timeout scenario returns a deterministic HTTP 504 response immediately; it does not sleep for ten seconds.

## Traceability and limitations

The API MUnit diagnostic covers HTTPS listener-to-APIKit success, request validation and size limits, not-found/already-synchronized outcomes, Opportunity and line-item validation, mapping/rounding/order, amount tolerance, ERP 400/409/500/504 and connectivity mappings, Salesforce query and writeback connectivity failures, malformed ERP success responses, reconciliation, and invalid-client cases. The mock ERP diagnostic passed listener tests for the POC sample and controlled responses, and direct-flow tests for replay, changed-request conflict, simultaneous same-key requests, controlled timeout, and invalid quantity. The immediate 504 scenario does not test a real client-side timeout.

Static review identified additional contract boundaries that have not been tested over HTTP: the project-local OpenAPI disallows additional request properties, but the mock validation does not check for them; its date check validates the `YYYY-MM-DD` shape, not whether the date exists. The original POC contract specifies HTTP and uses an invalid OpenAPI 3.0 numeric `exclusiveMinimum`; the project-local contract uses HTTPS and corrects that constraint.

This remains a local POC: one Opportunity per request, three synthetic line items for the demo, sequential demo requests, local logs, no production availability or scale claim, and manual reconciliation. Build and MUnit evidence must be recorded only after the toolchain/entitlement gate is cleared and those commands have actually run.

## Agent workflow checklist

- [x] Record approved project context and generate two local applications, contracts, and MUnit source.
- [x] Perform XML/JSON syntax and static Mule reference checks; these are not runtime or schema validation.
- [x] Run both applications' MUnit diagnostics on the available Mule 4.13 workspace copies with synthetic configuration.
- [ ] Record the specific Mule, Java, connector, Maven, Mule Maven Plugin and MUnit versions and entitlement verification behind the user's confirmation (OQ-001, OQ-003), including an available plugin version.
- [ ] Record the Salesforce connector configuration and property verification behind the user's confirmation (OQ-004). Provision external test secure properties and local TLS key/trust stores without committing secrets.
- [ ] Restore authorized MuleSoft EE repository access or obtain the verified Mule 4.9.4 runtime dependencies; both local MUnit attempts failed before executing tests.
- [ ] Resolve the local PowerShell script execution restriction through the organization's approved process, or use an approved test runner; validate the corrected startup configuration on the approved target.
- [ ] Run both Maven/MUnit commands on the approved Mule 4.9.4 target; resolve schema, packaging, APIKit routing, test failures and coverage thresholds. Record commands and sanitized reports.
- [ ] Complete acceptance-criterion-level traceability and close remaining coverage gaps, including exact 64 KiB boundary behavior, Salesforce auth/query error variants, correlation propagation, writeback side effects and applicable error/log assertions. Do not mark coverage complete based on authored test names.
- [ ] Perform and record a secret scan and developer code/security review; reconcile implementation and tests with the approved context.
- [ ] Salesforce administrator/POC lead: verify Developer org, JWT setup, access, Permission Sets, custom fields, region and synthetic data before a live run (OQ-002). Verify org currency separately from the MUnit fixture.
- [ ] Run the local end-to-end demo after approval and configuration, including the API's actual outbound HTTPS request to the mock ERP; record sanitized results, response time and manual reconciliation evidence. Obtain developer/lead acceptance.
- [ ] Project lead: align the questionnaire (OQ-011), decide whether to publish contracts to Exchange (OQ-012, optional), and synchronize the leadership/customer DOCX before an external demo (OQ-016).
- [ ] POC lead: remove local logs and synthetic Salesforce records after sign-off according to the agreed retention policy.
