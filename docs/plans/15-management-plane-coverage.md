# Broad management-plane coverage

This roadmap should be updated as work is done.

Overall status: ⛔ Blocked for implementation on an accepted ARM scenario,
Entra credentials, and required polling strategies. No management-plane client exists.
Scope selection can proceed without committing a broad generated surface.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Choose an ARM use case](#1-choose-an-arm-use-case) | - | ⬜ Planned |
| 2 | [Prove a narrow management client](#2-prove-a-narrow-management-client) | 1; plans 03 and 08 as required | ⛔ Blocked |

## Purpose

Plan how and when the Perl SDK should add Azure Resource Manager clients and provisioning-oriented libraries.

## How the comparison SDKs approach it

| SDK | Management-plane status |
| --- | --- |
| Rust | Limited compared with Python/.NET |
| Python | Broad `azure-mgmt-*` ecosystem |
| .NET | Broad ARM coverage with mature management libraries |

## Common core objects across languages

1. Credential and subscription scoping
2. Long-running operations
3. Pagination
4. Large generated surface area

## Design differences

### Python

- Huge breadth, but a lot of generated surface and version churn.

### .NET

- Strong ARM experience and deep integration with Azure.Core patterns.

### Rust

- Serves as a reminder that breadth can lag even when the core SDK quality is good.

## Recommended Perl design

Treat management-plane coverage as a later expansion after at least one data-plane family is solid. Start with a narrow set of high-value scenarios if needed rather than broad ARM parity.

## Minimal-dependency guidance for Perl

Avoid adding management-only dependencies to the base core package.

### Possible future dependencies

- code generation tooling dependencies kept out of runtime packages

## Expected deliverables

1. ARM package naming strategy
2. LRO and paging reuse from the core layer
3. Versioning strategy for API churn
4. Criteria for which management services to support first

## Perl-specific recommendation

This should stay behind data-plane and harness work. Management-plane breadth is expensive and can overwhelm a young SDK architecture.

## 1. Choose An ARM Use Case

Outcome: a bounded subscription/resource workflow with explicit permission and cost scope.

- [ ] Define tenant/subscription scoping, API versions, pagination, polling, and cleanup.
- [ ] Select hand-written or generated models from actual size/drift; do not make all ARM work wait on generation.
- [ ] Keep management-only dependencies and API-version churn outside base Core.

Gate: one scenario has accepted auth, protocol, disposal, and validation requirements.

[Back to roadmap overview](#roadmap-overview)

## 2. Prove A Narrow Management Client

Outcome: one authenticated, bounded, and recoverable ARM workflow.
Status: ⛔ Blocked on Step 1, [identity](03-identity-credentials.md), and
the [polling strategies](08-long-running-operations.md) its chosen operations need.

- [ ] Reuse Core paging, retries, and error normalization; confine operation/continuation links.
- [ ] Test denied permissions, transient failures, resume, timeouts, redaction, and partial provisioning cleanup offline.
- [ ] Run a disposable, opt-in live workflow with explicit cost/owner controls before claiming support.

Gate: the selected workflow and cleanup pass; no broad ARM parity claim follows.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Scope | Narrow caller-driven ARM workflow | Broad management generation first | Avoid unbounded resource/API-version obligations before demand exists. |

## Changelog

| Timestamp | Summary |
| --- | --- |
