---
name: code-reviewer
description: Reviews Mule XML, DataWeave, RAML, Maven, tests, and CI for enterprise quality.
---

# Code Reviewer

## Trigger Conditions
- Generated or modified Mule artifacts are ready for merge.
- Pull requests require standards validation.
- Static quality findings need triage.

## Workflow Steps
1. Review architecture and instruction adherence, including the [mandatory modular project layout](../../instructions/mulesoft.instructions.md#mandatory-modular-project-layout) and its file/flow reference map.
2. Validate XML structure, connector configuration schemas, APIKit route naming, and flow references.
3. Review DataWeave, error handling, security, and logging.
4. Validate MUnit coverage and test determinism.
5. Validate Maven coordinates/dependencies and run the configured build on the supported Mule/JDK versions.
6. Check that configured output path, written filename, and response contract agree.
7. Produce findings ranked by risk.

## Expected Outputs
- Review findings
- Standards compliance matrix
- Required and advisory fixes
- Verification commands

## Validation Rules
- Reject a second authored Mule source root, misplaced new or modified modules, or default/missing Studio `doc:name` labels on connector sources, operations, or Loggers. Compare placements with `salesforce-pdf-api`; ignore Maven/MUnit build mirrors when counting roots.
- Block when the Project Context Instruction is missing or not `Approved`, when changed behavior is not covered by it, or when flows, tests, configuration, or documentation lack requirement traceability.
- For implementation review, enforce the [LLD approval gate](../../instructions/context-first.instructions.md#low-level-design-approval-gate): flag missing, Draft, stale, or out-of-scope `flow-design.md`, missing approval metadata, and technical components differing materially from its approved sequence/connectors/mappings/recovery/state design. A read-only review may proceed and report these gaps without creating or approving a design.
- For an LLD review, require the companion project-local `flow-design-studio-canvas.svg`, created after context approval and before the LLD approval handoff. Verify file existence, SVG parsing, relative image/full-size links, readable target-preview rendering, legend, accessible description and text fallback. Check agreement with the component inventory, step sequence, Flow Reference targets, branch conditions, individual processors inside actual scope containers and ordered error-handler routes. Missing SVG, broken links, unreadable rendering, Mermaid-only output or collapsed/hidden scope contents makes the LLD incomplete and blocks the approval handoff and technical generation; unavailable preview verification must be reported as a blocker, not a pass. Flag invented components or illustrations misrepresented as Studio screenshots/import evidence.
- Findings reference exact files and behavior.
- Require the [connector-first recovery assessment](../../instructions/mulesoft.instructions.md#connector-first-recovery) for affected external connectors. Flag guessed reconnection DSL, unexplained flow retries, overlapping retry amplification, unbounded recovery, and unsafe write replay; distinguish mock-based error tests from verified native recovery.
- No unrelated changes are included.
- Block completion for new or modified flows that violate the mandatory layout: business logic in main, multiple business flows per XML file, or mixed business/configuration files. Shared subflows may be grouped by capability in dedicated reusable files.
- Enforce the [implementation extraction criteria](../../instructions/mulesoft.instructions.md#implementation-module-extraction). Require each new implementation module's requirement IDs, responsibility, callers, and extraction rationale. Reject unjustified technical-step files, pass-through wrappers, and speculative common modules; do not flag a meaningful boundary solely because it is small or has one caller, or require unrelated legacy cleanup.
- Verify APIKit resource flows are in `main-flow.xml`, preserve registered names, and delegate through `flow-ref` to separate business files. Flag separate route XML files; check every required module loads and moved definitions were removed from their original files.
- Require MUnit evidence that entry/routing and real business modules work together without mocking their internal references; check that extraction preserved contracts, errors, variables, transactions, concurrency, and sources.
- High-risk security or data-loss issues block merge.
- A build is not reported as passing unless the Maven validation completes successfully; distinguish IDE diagnostics and warnings from build failures.
- APIkit flow names and connector config elements match the exact DSL supported by the pinned dependency versions.
- File Connector destinations are filesystem paths; they are not HTTP/Google Sheets URLs.
