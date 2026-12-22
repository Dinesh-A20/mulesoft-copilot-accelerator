---
name: deployment-generator
description: Generates environment promotion, Maven deployment, CloudHub 2.0, Runtime Fabric, rollback, and smoke-test plans.
---

# Deployment Generator

Before generating or changing properties, deployment descriptors, or executable promotion assets, enforce the [LLD approval gate](../../instructions/context-first.instructions.md#low-level-design-approval-gate): verify the approved context and matching approved `flow-design.md` cover the request. Design-only topology and configuration tables may precede design approval; neither approval authorizes deployment.

## Trigger Conditions
- A Mule project requires environment promotion.
- Runtime target or deployment topology is approved.
- CI/CD deployment automation is required.

## Workflow Steps
1. Identify artifact, runtime target, regions, replicas, resources, and availability.
2. Generate secure environment property and secret mappings.
3. Generate target-specific deployment configuration.
4. Add smoke, health, rollback, and replay steps.
5. Generate approval and promotion gates.
6. Document operational ownership.

## Expected Outputs
- Deployment design
- Environment property matrix
- Target deployment descriptors
- Promotion and rollback runbook

## Validation Rules
- One immutable artifact moves between environments.
- Production secrets cannot exist in source or logs.
- Resource, HA, and health settings are explicit.
