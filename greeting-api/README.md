# Greeting API

Approved scope: `project-context.md` version 1.1. This is a local-only Mule 4.9.4 HTTPS API. It has one `GET /greeting` route, no external integrations, and no persistence.

## Local HTTPS setup

The listener is bound only to `127.0.0.1` and uses the port in `src/main/resources/properties/greeting-api.yaml` (default `18081`). Before starting Mule or MUnit:

1. Provide a locally generated PKCS#12 server keystore with alias `greeting-api-local`. Its certificate must include `IP:127.0.0.1` in its subject alternative names and be suitable for TLS 1.2 or higher.
2. Provide a separate PKCS#12 truststore containing that certificate.
3. Keep both stores and their passwords outside source control. The project ignores `/local-tls/`; do not commit certificates, private keys, passwords, or other secret values.
4. Set these environment variables in the local Mule/Studio run configuration and test process:
   - `GREETING_TLS_KEYSTORE`
   - `GREETING_TLS_KEYSTORE_PASSWORD`
   - `GREETING_TLS_TRUSTSTORE`
   - `GREETING_TLS_TRUSTSTORE_PASSWORD`

The API and test client validate the certificate; no trust-all or disabled-validation mode is configured. Select an unused loopback port by changing `http.listener.port` before local execution.

## Run and exercise

With compatible Java 17, Mule 4.9.4, Maven, the local stores above, and the required MuleSoft dependencies available:

- Run the MUnit suite and build: `mvn clean test`
- Start locally: `mvn mule:run`
- Example request: `GET https://127.0.0.1:18081/greeting?name=Ada`

The local certificate must be trusted by the client used for manual requests. The MUnit suite uses Mule's HTTP Request connector over loopback HTTPS and checks real listener responses; no external service is contacted. The HTTP client in MUnit is configured with a bounded 10-second response timeout.

### Current validation status (2026-12-10)

FR-05 logging and AC-09/AC-10 assertions are implemented but not runtime-verified.
XML well-formedness checks passed. The pinned Mule Maven Plugin 4.6.2 returns
HTTP 404. A diagnostic run with a command-line override to 4.6.1 and Maven
3.9.9 reached MUnit, but Mule 4.9.4 embedded-runtime resolution returned
HTTP 401 from the configured Enterprise repository before tests could execute.
Resolve the build prerequisite and repository access before claiming test
success or proceeding to the PR publication gate. No dependency versions were
changed in the project for these diagnostic runs.

## Contract and privacy

- Success: `200 application/json`, for example `{"message":"Hello, Ada!"}`.
- Invalid/missing/blank/repeated name or a trimmed name outside 1–100 characters: `400 {"error":"A single name of 1 to 100 characters is required."}`.
- Unexpected failure: `500 {"error":"Internal server error."}` without implementation details.
- The name is trimmed and handled in memory only. It is not logged or persisted. Logs contain only a generated correlation ID, static application/flow/source/status fields, and duration.
- A response includes `X-Correlation-ID` and `Cache-Control: no-store`.
- A successful greeting emits one INFO `GREETING_RESPONSE_COMPLETED` business event after the name variables are discarded. Invalid names and transformation failures do not emit it. The existing request-completion log remains unchanged (FR-05, AC-09, AC-10).
- No authentication is configured because the approved consumer is a local developer and the listener is loopback-only.

See [architecture and flow map](docs/architecture.md), [runbook](docs/runbook.md), [security review](docs/security-review.md), and [performance review](docs/performance-review.md). Cloud deployment and CI/CD are out of scope.
