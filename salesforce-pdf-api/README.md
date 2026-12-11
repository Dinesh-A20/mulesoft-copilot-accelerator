# Salesforce Opportunity Closed Won PDF

## Requirements

This local prototype addresses part of Ticket #6. It uses an illustrative Salesforce Opportunity
Change Event contract, retrieves Opportunity fields using `FIELDS(ALL)`, renders a PDF, and uploads
and links it to the Opportunity. One controlled end-to-end live test succeeded; production readiness
remains unverified.

The approved behavior is recorded in [project-context.md](project-context.md).

**Local prototype only:** Duplicate prevention is deferred. Repeated events or manual replays
may create duplicate files. Salesforce file creation and linking are not automatically retried;
investigate the outcome before replaying a failed event. Do not deploy to production.

## Authentication

The application uses Salesforce OAuth 2.0 JWT through `salesforce-config`. Configure the following properties:

- `salesforce.secure.consumer-key`
- `salesforce.secure.private-key-store-password`
- `salesforce.auth.private-key-path`
- `salesforce.auth.certificate-alias`
- `salesforce.auth.username`
- `salesforce.auth.token-endpoint`
- `salesforce.api.version` (present in properties but not currently wired to the connector)
- `salesforce.http.response-timeout-ms` (configured as `30000`)

Do not place secret values or the JWT keystore in the project or application artifact. Supply
`salesforce.auth.private-key-path` as a local runtime property pointing to an external protected
keystore. CloudHub keystore delivery is not yet defined.

## Runtime properties

- `mule.env=local`
- The secure Salesforce JWT property names above
- `salesforce.cdc.channel` is configured as `/data/OpportunityChangeEvent`, the standard
  Opportunity CDC channel. A controlled test subscribed successfully. After adding support for
  Salesforce's `data.payload` envelope, a subsequent event reached file creation. The user found a
  PDF in Salesforce Files, but the flow failed before linking it to the Opportunity. The bulk-result
  ID handling was corrected and tested with mocked connector results. A later controlled event
  logged a successful file link for the selected Opportunity; the user confirmed the PDF contents
  and association. Investigate the earlier file before replay or cleanup.

## Validation

- `AC-09/AC-10`: One controlled Developer Edition event produced a PDF; the user confirmed its
  contents and Opportunity link. The local listener was stopped after the test.
- `ERR-03`: The offline MUnit suite passed 13 tests, including Salesforce bulk-result handling
  using Mule result objects and rejection of missing IDs. Salesforce operations were mocked.

## Traceability

- `FR-03/AC-01`: [opportunity-pdf-main-flow.xml](src/main/mule/main/opportunity-pdf-main-flow.xml)
- `FR-10/FR-11/AC-02/AC-03`: [opportunity-pdf-process-flow.xml](src/main/mule/implementation/opportunity-pdf-process-flow.xml)
- `DR-02/DR-04`: [opportunity-pdf-render-flow.xml](src/main/mule/implementation/opportunity-pdf-render-flow.xml)
- `DR-05/AC-04`: [salesforce-opportunity-upload-flow.xml](src/main/mule/implementation/salesforce-opportunity-upload-flow.xml)
