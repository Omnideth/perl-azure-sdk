# Perl Azure SDK Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

This is the public milestone view. The [plan index](roadmap.md) owns
navigation and the [initial-release checklist](../initial-release-roadmap.md)
remains in the documentation root until that near-complete release closes.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Deliver the initial SDK scope](#1-deliver-the-initial-sdk-scope) | - | ✅ Done |
| 2 | [Prepare the first public release](#2-prepare-the-first-public-release) | 1 | ✅ Done |
| 3 | [Validate a CPAN trial release](#3-validate-a-cpan-trial-release) | 2 | ✅ Done |
| 4 | [Publish and observe the stable release](#4-publish-and-observe-the-stable-release) | 3 | 🟡 In progress |
| 5 | [Choose the next scoped milestone](#5-choose-the-next-scoped-milestone) | 4 | ⬜ Planned |

## Direction And Scope

Build a small, Perl-first SDK for selected Azure data-plane services. The
supported runtime is 64-bit Perl 5.42 or newer. CPAN consumers need Perl and
the package prerequisites, not .NET, Aspire, or a container runtime.

The project is community-maintained, not an official Microsoft Azure SDK.
Release dates and new-service delivery dates are not committed.

### Completed Scope

| Area | Available behavior |
| --- | --- |
| Core | Shared transport, policies, retry, typed errors, paging, redacted diagnostics, and TLS verification |
| Blob Storage | Container lifecycle, Block Blob upload/download, properties, conditions, and listing |
| Queue Storage | Queue lifecycle, metadata, listing, and message send/peek/receive/update/delete/clear |
| Table Storage | Table lifecycle, typed entities, filtered queries, ETags, and same-partition transactions |
| App Configuration | Key-values, labels, conditional updates, paging, synchronization tokens, and snapshots |
| Authentication | Storage Shared Key and precomputed account/service SAS; App Configuration access-key HMAC |
| Development | Offline Perl tests, service-scoped Aspire emulators, integration tests, examples, and distribution tooling |

See the [authentication guide](../guides/current-auth-options.md) for accepted
credential inputs and limitations. The maintainer confirmed the first-release
live-Azure validation step complete on 2026-11-06. That is a scoped release gate,
not a guarantee of complete Azure API or Microsoft SDK parity.

## 1. Deliver The Initial SDK Scope

Outcome: Core, Blob, Queue, Table, and App Configuration are implemented.

- [x] Deliver the clients, public POD, runnable examples, and offline coverage.
- [x] Provide Aspire-managed emulator tests without adding Aspire as a runtime
  dependency of the Perl distribution.
- [x] Freeze the first-release service and authentication scope.

Validation: the [testing guide](../guides/testing.md#test-ownership-and-duplication)
owns test boundaries; the [release checklist](../initial-release-roadmap.md)
records acceptance and historical evidence.

Gate: first-release scope is fixed; new services do not block publication.

[Back to roadmap overview](#roadmap-overview)

## 2. Prepare The First Public Release

Outcome: the source tree is ready for a CPAN trial.

- [x] Resolve the test audit, rewrite installation guidance, and prove clean
  distribution builds.
- [x] Complete live-Azure validation for first-release clients, as confirmed
  by the maintainer on 2026-11-06.
- [x] Finish [contributor and project guidance](../initial-release-roadmap.md#6-publish-contributor-and-project-guidance)
  and verify public links, reporting routes, and CPAN metadata.

Validation: follow the executable gates in
[initial-release Steps 1-6](../initial-release-roadmap.md#roadmap-overview).
Do not treat historical emulator counts as new live-Azure evidence.

Gate: those release-preparation steps are complete. Packaging, security, and
support guidance must agree before the trial is uploaded.

[Back to roadmap overview](#roadmap-overview)

## 3. Validate A CPAN Trial Release

Outcome: PAUSE, package installation, and rendered documentation are verified
using a real developer release.

- [x] Publish the recommended `0.001_001` trial through PAUSE.
- [x] Verify permissions, trial indexing behavior, metadata, POD, dependencies,
  and clean installation from the exact artifact.
- [x] Tag the accepted source and resolve release-blocking feedback.

Validation and gate: [initial-release Step 7](../initial-release-roadmap.md#7-cut-a-cpan-trial-release)
and the [publication guide](../guides/publish-to-cpan.md). Never overwrite an
uploaded artifact or move an accepted release tag.

[Back to roadmap overview](#roadmap-overview)

## 4. Publish And Observe The Stable Release

Outcome: a normal CPAN release is installable and its actual scope is clear.

- [ ] Publish the recommended `0.002` stable version after trial acceptance.
- [ ] Verify normal CPAN installation, matching source tag, and release notes.
- [ ] Announce the release narrowly and collect actionable feedback.

Validation and gate: [initial-release Steps 8-9](../initial-release-roadmap.md#8-publish-the-first-stable-release).
Claims must match the shipped artifact, and support must stay within available
maintainer capacity.

[Back to roadmap overview](#roadmap-overview)

## 5. Choose The Next Scoped Milestone

Outcome: one evidence-backed post-release priority, not an expanding first
release or an implied promise to implement every service below.

- [ ] Review installation and correctness feedback before adding breadth.
- [ ] Select one candidate and record its dependencies and acceptance tests.

| Candidate | Decision needed before implementation |
| --- | --- |
| Hardening and interoperability | Prioritize reproducible defects and compatibility gaps in existing clients |
| Entra identity and default credentials | Choose acquisition, refresh, caching, and retrofit contracts for every eligible existing client |
| Cosmos DB for NoSQL | Confirm demand and budget for a new protocol, partitioning model, and test surface |
| Service Bus | Choose a maintained Perl AMQP 1.0 transport before committing to a client |

Validation: consult the [authentication plan](auth-roadmap/auth-roadmap.md),
[interoperability register](interoperability-roadmap.md), and
[detailed implementation roadmap](implementation-roadmap.md). Any new client
needs focused offline tests, an Aspire-managed integration path when an emulator
exists, and live-Azure evidence before its release.

Gate: the maintainer selects a bounded milestone after observing the first
stable release. Other candidates remain deferred.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Runtime and installation | Standalone Perl package with minimal dependencies | Require Aspire for all users | Aspire helps integration development but is not a consumer dependency |
| Release path | Scoped trial, then stable | Add more services before publishing | A trial validates PAUSE and installation without expanding the protocol surface |
| Authentication | Preserve current Shared Key/HMAC and consume precomputed SAS | Add identity or SAS issuance before release | New credential lifecycles need separate cross-client implementation and live evidence |
| Evidence | Offline, emulator, then scoped live validation | Treat emulator success as full compatibility | Emulators differ in authentication and supported routes |
| Roadmap layout | Public milestones here; detailed plans linked | Make every historical implementation task front-page scope | Technical history remains available without implying delivery commitments |
| Community intake | Email contact and focused PRs; defer issue templates | Open public issue intake now | Public triage waits for maintainer capacity |

## Non-Goals And Deferred Work

- Full Microsoft Azure SDK parity, Microsoft support, or a support SLA.
- New services before the first public release.
- Entra/default credentials, SAS issuance, stored access policy management,
  and user-delegation SAS in the initial release.
- Exactly-once Queue delivery; applications must tolerate repeated delivery.
- A 1.0 API-stability promise or committed dates for the broader service list.
- Public GitHub issue intake and defect/service-request templates for now.

## Contributor And Technical Links

Start with [Contributing](../../CONTRIBUTING.md), the
[security policy](../../SECURITY.md), [Code of Conduct](../../CODE_OF_CONDUCT.md),
and [MIT License](../../LICENSE). Detailed implementation work stays secondary:

- [Phase-level implementation roadmap and historical decisions](implementation-roadmap.md).
- [Architecture and package layout](../guides/architecture.md).
- [Detailed feature plan index](roadmap.md) and [feature-parity analysis](../features/feature-parity-guide.md).
- [Deferred features and retrofit ownership](delayed-implementation-features.md).
- [Testing guide](../guides/testing.md), including the [live testing runbook](../guides/testing.md#live-azure-tests).

## Changelog

| Timestamp | Summary |
| --- | --- |
