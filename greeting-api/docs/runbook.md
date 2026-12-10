# Local runbook

**Trace:** NFR-01, NFR-02, SEC-01–SEC-03, DEP-01, CON-02, CON-03.

1. Confirm Java 17, Mule 4.9.4, Maven, and required MuleSoft dependencies are available.
2. Provide the local server keystore and a separate certificate truststore. Set the four `GREETING_TLS_*` environment variables in the local Mule or Studio configuration; do not put passwords in the repository or command history.
3. Confirm the configured port is unused and that `http.listener.host` remains `127.0.0.1`.
4. Run `mvn clean test` to execute MUnit. The suite starts the real HTTPS listener and calls it only through the loopback HTTP Request connector.
5. Start with `mvn mule:run`; send a local HTTPS request to `/greeting?name=Ada`. Use the trusted local certificate for manual requests.
6. Stop the Mule runtime when finished. Do not expose the listener through a public interface or tunnel.
7. On TLS setup or startup errors, correct the local store path, alias, certificate SAN, password environment configuration, or port and rerun. Do not disable certificate validation.

No persistent data or downstream recovery exists. Names are not retained, and application logs exclude names and payloads. No CloudHub/Runtime Fabric deployment or CI/CD procedure is defined for this local-only scope.
