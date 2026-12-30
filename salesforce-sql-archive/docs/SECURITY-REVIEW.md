# Security review

## Passed at authored-artifact level

- No credential values or production hostnames are in the authored source.
- Salesforce uses OAuth JWT with externally resolved keystore/client/principal properties.
- SQL Server requires encryption and certificate validation.
- Retrieval calls a configured OAuth introspection endpoint before any SQL operation.
- A caller-supplied user Id or permission header is not accepted as authority.
- The public RAML exposes read-only Account/Opportunity and paged Task retrieval.
- Response and error mappings omit JSON overflow, tokens, SQL, hosts, and stack traces.
- Task deletion requires SQL/relationship reconciliation and verified active-record absence.
- The stored procedure for Task origin marking is transactional and identity constrained.

## Residual prerequisites

- Validate the OAuth introspection provider contract, token audience, and Apex `archive-reader`
  permission-set evidence in a controlled Salesforce environment.
- Configure HTTPS listener trust/certificate settings before any non-loopback runtime test.
- Configure SQL TDE/key management and production retention/residency before production promotion.
- Supply and rotate secure values through the approved external secret facility.
- Confirm log collector encoding and multiline event assembly.

No live policy, token, certificate, secret, or downstream security validation has been performed.
