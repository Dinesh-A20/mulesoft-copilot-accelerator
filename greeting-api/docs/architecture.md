# Architecture and API contract

**Trace:** BO-01, FR-01–FR-04, FR-10, DR-01, ERR-01, ERR-02, SEC-01–SEC-03.

## Boundaries and interaction

One developer invokes one synchronous HTTPS API on the same machine. The API has no backing system, data store, or external side effect. APIKit enforces the single RAML route and delegates to a dedicated business flow. The listener binds to loopback only. Names exist only in the request event and response construction.

| Contract operation | Entry/routing module | Business module | Expected result |
|---|---|---|---|
| `GET /greeting` | `main/main-flow.xml` — `http-greeting-api-main` and `get:\greeting:greeting-api-config` | `implementation/greeting-process-flow.xml` — `greeting-process` | Trim and validate one name; return greeting JSON |

Configuration is separated into `config/global-config.xml`, `config/http-config.xml`, and `config/api-kit-config.xml`. Shared error handling is in `implementation/common-error-handlers.xml`; error-response subflows are in `implementation/common-error-response-subflows.xml`; structured safe logging is in `implementation/common-observability-subflows.xml`.

## Decisions

- **One local API, no API-led decomposition:** the approved scope has one local developer consumer, one operation, and no system integration or shared capability. Additional Experience, Process, or System APIs would add unapproved endpoints and are intentionally absent.
- **RAML 1.0 and APIKit:** preserve the approved path/method while routing to one separate business flow.
- **Optional RAML query parameter:** the implementation, rather than APIKit's required-parameter check, returns the approved exact ERR-01 body for a missing `name`.
- **Expected failures:** missing, blank, repeated, and post-trim overlength values return the same 400 contract. A generic unexpected-failure handler returns only the approved 500 body.
- **Local TLS material is external:** developers supply a PKCS#12 server key store and a separate truststore through local environment configuration. Neither private keys nor passwords are project artifacts.
- **No retries, idempotency state, replay, or downstream timeout policies:** this single in-memory request has no downstream operation or side effect. The MUnit HTTP client timeout is bounded.

## Failure and recovery

| Condition | Handling | Recovery |
|---|---|---|
| Invalid name or APIKit bad request | HTTP 400; stable ERR-01 JSON | Correct the local request |
| Unexpected processing error | HTTP 500; stable ERR-02 JSON, no stack or error details in body | Use correlation ID to correlate the sanitized log; fix and retry manually |
| Missing/unreadable local TLS store | Startup/test configuration failure; not converted to a business response | Supply valid local TLS material and rerun |

## Traceability

The complete requirement-to-flow, test, and documentation mapping is maintained in `project-context.md`.
