# Security review

**Scope:** approved requirements SEC-01–SEC-03, AC-06, AC-07, NFR-02, and DEP-01.

| Control | Implementation/evidence | Status |
|---|---|---|
| Local-only exposure | HTTP listener host is configured as `127.0.0.1`; no public binding or authentication layer | Implemented per approved local-only requirement |
| HTTPS | HTTPS listener uses TLS 1.2/1.3 and external PKCS#12 key-store settings; MUnit client uses a certificate truststore | Implemented; execution awaits locally supplied certificate material |
| Secret handling | Keystore/truststore paths and passwords are environment-supplied; private keys and password values are not in source; `/local-tls/` is ignored | No committed secret artifacts |
| Name privacy | Name is only read, trimmed, mapped in memory, and removed from flow variables after use; no persistence connector or payload logger | Implemented |
| Log contents | Structured logs include only correlation ID, application/environment/flow/source/status, and duration | No name or request body is logged |
| Error disclosure | 400/500 responses have fixed approved JSON; unexpected error text is not returned or logged | Implemented |
| Transport response | `Cache-Control: no-store`; correlation ID is validated or generated and returned | Implemented |

**Validation limitation:** runtime certificate SAN, private-key file permissions, local environment-variable setup, and listener binding require isolated local execution. No certificate, private key, or password is included with this project. Build/test execution evidence is reported separately.
