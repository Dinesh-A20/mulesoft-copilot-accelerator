# MuleSoft Enterprise Accelerator

An enterprise GitHub Copilot customization repository for producing Mule 4 applications and API-led solutions across delivery teams and clients.

## Repository layout

- `.github/agents/` - orchestration agents.
- `.github/instructions/` - repository-wide standards applied by Copilot.
- `.github/skills/` - reusable implementation, review, and deployment capabilities.
- `.github/workflows/` - build, test, security, and environment deployment pipelines.
- `knowledge/` - platform and integration pattern guidance.
- `examples/` - reference application scenarios.
- `templates/` - reusable API and application scaffolds.
- `reference-architectures/` - target-state platform designs.
- `docs/` - governance and operating guidance.

## Architect agents

Use [mule-solution-architect](.github/agents/mule-solution-architect.agent.md) for new applications and [mule-maintenance-architect](.github/agents/mule-maintenance-architect.agent.md) for existing-project changes, troubleshooting, and review. They use the existing architecture, RAML, Mule, DataWeave, MUnit, security, performance, deployment, CI/CD, and documentation skills as applicable.

When a decision is missing, agents explain relevant options and trade-offs in plain language. A recommendation is not an approval; you can choose another option or ask for clarification.

Newly generated Loggers follow the [readable logging standard](.github/instructions/logging.instructions.md#generated-logger-presentation). Multi-line output requires compatibility with the target collector; existing application Loggers are not automatically reformatted.

For implementation requests, the agents derive automated checks from approved requirements, build and test in isolation, and present runtime readiness and next actions. Missing secure properties are configured by the user through an approved secure process, never supplied in chat. After scoped authorization, a separate non-production runtime phase can use bounded `curl` requests for HTTP endpoints or the integration's actual trigger. Fixes are followed by affected MUnit and authorized runtime retests.

Automated validation uses MuleSoft-native artifacts: MUnit enables the listener and uses the Mule HTTP Request connector, with DataWeave assertions and isolated downstream dependencies. Maven or available MuleSoft tools run builds and tests. Direct `curl` commands are a narrow exception for controlled runtime checks, not permission to generate standalone test scripts.

Isolated checks never use real credentials, production systems, or shared output files. Controlled tests require specific non-production scope, secure credential injection, side-effect approval, request limits, and cleanup. Agents continue finite fix-and-retest batches while progress supports them, pausing for missing input, unsafe conditions, exhausted authorization, or stalled progress. Read-only review does not start applications or trigger live tests.

The [development and validation workflow](docs/agent-development-validation-workflow-plan.md) defines these gates and the final evidence-based chat report. These are instructions, not a guarantee that the host provides every runtime or tool. Unrun checks remain explicit; deployment and remote writes retain their existing restrictions.

## Context-first workflow (mandatory)

Every project creation and modification starts from a plain business request. Under the
[context-first instructions](.github/instructions/context-first.instructions.md), the agent:

1. Accepts the requirement in natural language and analyzes it for missing information.
2. Asks grouped follow-up questions until no critical gap remains; it never assumes critical answers.
3. Generates `<project-root>/project-context.md` from the
   [template](.github/skills/requirements-discovery/project-context-template.md) and asks you to approve it.
4. Generates design, flows, MUnit tests, configuration, and documentation only from the approved
   context, with every artifact traced to its requirement IDs.

Changes not covered by the approved context trigger delta discovery and re-approval before any code changes.

## Supported platforms

- Mule 4.x, API-led connectivity, and RAML 1.0
- CloudHub 2.0 and Runtime Fabric
- Salesforce, SAP, Oracle, SQL Server, Azure SQL
- Kafka, FTP/SFTP, Workday, ServiceNow
- REST and SOAP services, Snowflake

## Enterprise defaults

- No hardcoded credentials or endpoints
- Secure properties and encrypted secret stores
- TLS 1.2+, mutual TLS where required
- Client ID enforcement and OAuth2/OIDC
- Correlation IDs and business/technical log separation
- Streaming, pagination, batching, pooling, retries, caching, and MUnit coverage
- Environment promotion through GitHub Actions and Maven

## Mandatory Mule project structure

Every new project and every new or modified flow must follow the
[modular project standard](.github/instructions/mulesoft.instructions.md#mandatory-modular-project-layout):

- Match the [reference application](salesforce-pdf-api/src/main/mule/): one authored `src/main/mule`, with `main/` for entry flows and APIKit routing, `implementation/` for business flows, shared subflows and error handlers, and `config/` for global definitions.
- Label every connector source, operation and Logger with a specific action-oriented Studio display name (`doc:name`).
- One dedicated XML file per business flow; APIKit routing flows stay in `main-flow.xml` rather than separate route files.
- Shared subflows grouped by reusable capability; named common error handlers kept separately.
- Configuration-only XML files, with RAML, DataWeave, properties, and test assets in their own resource folders.
- Explicit `flow-ref` delegation, preserved APIKit names, and all required modules loaded.

The agent, generation skills, review skills, and instruction files treat violations as blocking
for new or modified flows. Existing touched business flows must be extracted safely rather than
extending a monolithic file. Mule builds and MUnit integration checks verify the resulting cross-file
orchestration without changing the public contract or runtime behavior.

## Quick start

1. Adopt the instruction files for the target repository.
2. Describe the business requirement to the appropriate architect agent in plain language.
3. Answer its discovery questions and approve the generated Project Context Instruction.
4. Generate RAML and the Mule project from the approved context.
5. Run isolated MUnit and applicable static/security checks; configure missing secure properties through an approved process and authorize controlled runtime testing when needed.
6. Review evidence and blockers before human-managed publication, CI, and environment promotion under the applicable pilot restrictions.
