# Broad data-plane service coverage

This roadmap should be updated as work is done.

Overall status: 🟡 In progress: Blob, Queue, Table, and App Configuration are
implemented; further service selection is post-release and uncommitted.
The [implementation roadmap](implementation-roadmap.md) owns service phases;
[emulator research](azure-emulatable-services.md) owns local capability evidence.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Preserve the current client baseline](#1-preserve-the-current-client-baseline) | - | ✅ Done |
| 2 | [Select and prove one additional service](#2-select-and-prove-one-additional-service) | Maintainer scope decision; service-specific transport/auth | ⬜ Planned |

## Purpose

Expand from the core and first service packages into a broader set of Azure data-plane clients.

## How the comparison SDKs approach it

| SDK | Coverage shape |
| --- | --- |
| Rust | Narrower but modern |
| Python | Broad and mature |
| .NET | Broad and mature |

## Common core objects across languages

1. Shared client construction patterns
2. Shared auth and retry behavior
3. Generated service-specific models and operations
4. Examples and docs per package

## Design differences

### Rust

- Good model for shipping a smaller, high-quality set first.

### Python

- Best example of how a dynamic language can cover many services without pretending to be statically typed.

### .NET

- Best example of long-term breadth and productization.

## Recommended Perl design

Ship in service waves:

1. Retain the completed Storage and App Configuration first-release scope.
2. Select a bounded next milestone after release feedback; Cosmos DB NoSQL is a candidate.
3. Keep Service Bus behind maintained AMQP transport, Event Hubs behind that shared messaging foundation, and Key Vault behind Entra support.

Do not try to match Python/.NET service breadth immediately.

## Minimal-dependency guidance for Perl

New dependencies should be evaluated per service, not adopted globally.

### Likely acceptable service-scoped additions

- XML helpers only for services that truly require XML-heavy payloads
- service-specific crypto helpers only when protocol requirements demand them

## Expected deliverables

1. A release wave plan by service family
2. Shared service-client generation rules
3. Cross-service test strategy
4. Stable versioning boundaries

## Perl-specific recommendation

Choose services that validate the platform: auth, paging, retries, large payloads, and diagnostics. Storage and Key Vault are higher-value early targets than breadth for its own sake.

## 1. Preserve The Current Client Baseline

Outcome: existing clients remain usable and their release scope stays frozen.

- [x] Deliver Storage Blob/Queue/Table and App Configuration with examples and tests.
- [x] Keep service protocol/signing separate from shared Core behavior.

Evidence: [public milestones](perl-azure-sdk-roadmap.md) and the
[initial-release checklist](../initial-release-roadmap.md).

[Back to roadmap overview](#roadmap-overview)

## 2. Select And Prove One Additional Service

Outcome: one complete workflow, not broad method-count parity.

- [ ] Record demand, protocol/API versions, auth, dependencies, and release scope.
- [ ] Verify Aspire topology first when an emulator exists; do not create speculative cloud resources.
- [ ] Add focused offline behavior, a service-scoped AppHost/xUnit gate where applicable, bounded diagnostics, examples, and checked cleanup.
- [ ] Require live evidence before advertising the new service/auth pair.

Gate: selected service gates pass and existing clients retain their behavior.
Generation, generic polling, and Entra are prerequisites only where the chosen
service requires them; no blanket chain blocks independent services.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Breadth | One evidence-backed increment | Commit every emulator-backed service | Emulator availability is not a consumer requirement or a delivery promise. |

## Changelog

| Timestamp | Summary |
| --- | --- |
