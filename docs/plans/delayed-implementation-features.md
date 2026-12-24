# Delayed Implementation Features

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

This register prevents shared capabilities and optional parity work from being
forgotten after a service phase closes. Compatibility motivation stays in
[`interoperability-roadmap.md`](interoperability-roadmap.md); this document owns
implementation timing, dependencies, and back-application. Authentication
architecture and ordering are defined in [`auth-roadmap.md`](auth-roadmap/auth-roadmap.md).

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Maintain deferred feature ownership](#1-maintain-deferred-feature-ownership) | - | ✅ Done |
| 2 | [Implement shared Entra credentials](#2-implement-shared-entra-credentials) | Phase 13 | ⬜ Planned |
| 3 | [Build the default credential chain](#3-build-the-default-credential-chain) | 2 | ⛔ Blocked |
| 4 | [Back-apply shared capabilities](#4-back-apply-shared-capabilities) | Feature-specific foundation | ⛔ Blocked |
| 5 | [Deliver selected Storage parity features](#5-deliver-selected-storage-parity-features) | v1 scope decisions for remaining work | 🟡 In progress |
| 6 | [Resolve cross-cutting post-v1 features](#6-resolve-cross-cutting-post-v1-features) | Runtime and tooling decisions | ⛔ Blocked |
| 7 | [Resolve App Configuration parity scope](#7-resolve-app-configuration-parity-scope) | v1 scope decision; Phase 14 live access | ⬜ Planned |
| 8 | [Enforce release disposition](#8-enforce-release-disposition) | 7; Phases 13-14 | ⬜ Planned |

## Feature Register

Initial-release labels refer to the first public CPAN release, not the later v1
parity target. `Out of scope` means no claim or implementation in that release.

| ID | Feature | Target owner | Existing consumers to revisit | Release disposition | Initial release | Status |
| --- | --- | --- | --- | --- | --- | --- |
| DF-001 | Entra `TokenCredential` and `AccessToken` foundation | Phase 13 | All eligible data-plane clients | Required before any Entra claim | Post-release | ⬜ Planned |
| DF-002 | Environment, client secret, managed identity, and workload identity credentials | Phase 13 | Blob, Queue, Table, and every eligible Phase 5-12 client | Decide v1 subset in Phase 13 | Post-release | ⬜ Planned |
| DF-003 | `DefaultCredential` chain | Phase 13 | Same clients as DF-002 | Decide v1 provider list in Phase 13 | Post-release | ⬜ Planned |
| DF-004 | Interactive user credentials | Post-v1 unless a concrete delegated-user scenario enters scope | Every token-capable client | Explicitly optional for v1 | Post-release | ⬜ Planned |
| DF-005 | Back-apply Entra authentication | Phase 13, after DF-001/DF-002 | Blob, Queue, Table; then App Configuration, Cosmos, Service Bus, Event Hubs, SignalR, Data Explorer when implemented and supported | Must be resolved before advertising Entra support | Post-release | ⛔ Blocked |
| DF-006 | Direct Table merge/replace upsert | Future Storage parity increment | Table | Recommended for v1; explicit decision required | Post-release | ⬜ Planned |
| DF-007 | Optional Queue Base64 policy | Future Storage parity increment | Queue | Optional for v1; document raw default if deferred | Post-release | ⬜ Planned |
| DF-008 | Precomputed Storage SAS credentials, SAS URLs, and SAS connection strings | Authentication roadmap Step 3 and initial-release roadmap Step 5 | Blob, Queue, Table | Implemented; live gate confirmed by maintainer on 2026-11-06 | First release | ✅ Done |
| DF-009 | Queue service properties, statistics, and secondary endpoint APIs | Post-v1 unless a concrete scenario requires them | Queue | Optional for v1 | Post-release | ⬜ Planned |
| DF-010 | Async transport and client APIs | Post-v1 or earlier runtime decision | Core and every service client | Sync-only v1 is acceptable if documented | Post-release | ⛔ Blocked |
| DF-011 | Structured tracing and richer telemetry | Phase 12 or post-v1 dependency decision | Core and every service client | Basic redacted diagnostics remain required | Post-release | ⬜ Planned |
| DF-012 | Generated models and clients | Post-v1 tooling phase | Hand-written Blob, Queue, Table models and later services | Optional for v1 | Post-release | ⬜ Planned |
| DF-013 | Cosmos DB Table API compatibility | Separate product-scope decision | Table | Not claimed for v1 unless validated | Out of scope | ⛔ Blocked |
| DF-014 | Storage service/account SAS builders and stored access policies | Authentication roadmap Step 4 | Blob, Queue, Table | Post-initial release; reconsider for v1 where the verified service contract supports it | Post-release | ⬜ Planned |
| DF-015 | Storage user-delegation SAS | Authentication roadmap Steps 4-6 and Phase 13 Entra credentials | Blob, Queue, Table | Post-initial release; requires Entra-backed issuance and live validation | Post-release | ⛔ Blocked |
| DF-016 | Messaging SAS token policy | Service Bus/Event Hubs transport and service phase | Future Service Bus and Event Hubs clients | Required when either client enters release scope | Out of scope | ⛔ Blocked |
| DF-017 | App Configuration lock/unlock operations | Future App Configuration parity increment | App Configuration | Recommended for v1; explicit decision required | Post-release | ⬜ Planned |
| DF-018 | App Configuration revisions and point-in-time reads | Future App Configuration parity increment | App Configuration | Optional for v1; document omission if deferred | Post-release | ⬜ Planned |
| DF-019 | App Configuration tag/field selectors and conditional list checks | Future App Configuration v1 scope decision | App Configuration | Optional for v1; select monitoring workflows before implementation | Post-release | ⬜ Planned |
| DF-020 | App Configuration service-version review and migration | Future App Configuration parity increment | App Configuration | Pinned first-release behavior validated; newer-version parity remains optional work | Post-release | ⬜ Planned |

## Back-Application Matrix

Every new shared feature must update this matrix before its owning phase can be
marked done. `Evaluate` means confirm service support and either implement it or
record why it does not apply.

| Shared feature | Blob | Queue | Table | App Configuration | Future services |
| --- | --- | --- | --- | --- | --- |
| Entra token credentials | Back-apply | Back-apply | Back-apply | Back-apply | Register at service inception |
| Default credential chain | Back-apply | Back-apply | Back-apply | Back-apply | Register at service inception |
| Precomputed SAS credential, URL, or connection string | Account/service SAS emulator coverage; live gate maintainer-confirmed | Account/service SAS emulator coverage; live gate maintainer-confirmed | Account/service SAS emulator coverage; live gate maintainer-confirmed | Not applicable; evaluate HMAC and Entra only | Register when service supports SAS |
| SAS generation | Service/account and user-delegation result | Service/account and user-delegation result | Service/account and user-delegation result | Not applicable | Use a service-specific model; do not assume Storage query SAS |
| Async transport/API | Back-apply or explicitly retain sync-only API | Back-apply or explicitly retain sync-only API | Back-apply or explicitly retain sync-only API | Back-apply or explicitly retain sync-only API | Register at service inception |
| Tracing and telemetry | Back-apply | Back-apply | Back-apply | Back-apply | Register at service inception |
| Generated protocol layer | Migration decision | Migration decision | Migration decision | Migration decision | Prefer generation after tooling stabilizes |

## 1. Maintain Deferred Feature Ownership

Outcome: deferral records a decision point instead of silently dropping work.

- [x] Create stable feature IDs, owners, dependencies, and release dispositions.
- [x] Create a back-application matrix for shared capabilities.

Standing rules: add newly deferred features before closing their originating
phase; update this register and the source owner together; link evidence when
an item closes. These recurring duties do not reopen the completed register setup.

The [initial-release checklist](../initial-release-roadmap.md) owns the confirmed
first-release gates. Newer-version, optional parity, and future credential work
below does not reopen them. Blob-specific decisions remain in
[plan 17](17-blob-storage-deferred-work.md).

Gate: every deferred feature has one owner and every shared feature names all
existing consumers that must be revisited.

[Back to roadmap overview](#roadmap-overview)

## 2. Implement Shared Entra Credentials

Outcome: one service-neutral identity package acquires, caches, refreshes, and
protects Entra access tokens.

- [ ] Implement `Azure::SDK::Core::TokenCredential`,
  `TokenRequestContext`, and `AccessToken`; providers use
  `Azure::SDK::Identity::*`.
- [ ] Implement the accepted Phase 13 credential subset from environment, client secret, managed identity, and workload identity sources.
- [ ] Keep tenant, authority host, client ID, and cloud configuration independent of service clients.
- [ ] Store client secrets, certificate passwords, and acquired tokens in `SecretString`.
- [ ] Classify refresh and authentication failures so retry behavior is explicit.

Decision: keep token acquisition independent from service scopes. Service
clients own their audience or scope and apply tokens through a Core per-try
policy.

Gate: credential unit tests cover refresh, expiry skew, authority selection,
redaction, and transient versus terminal failures without requiring a service
client.

[Back to roadmap overview](#roadmap-overview)

## 3. Build The Default Credential Chain

Outcome: local and hosted applications can choose a documented credential chain
without each service client implementing provider discovery.

Status: ⛔ Blocked on Step 2's shared token acquisition and refresh contract.

- [ ] Implement ordered Environment, Workload Identity, Managed Identity, Azure CLI, and Azure Developer CLI providers.
- [ ] Define continue-versus-stop rules and provider exclusion options.
- [ ] Produce a redacted aggregate error when every provider fails.
- [ ] Keep IDE-specific and interactive providers out until a concrete scenario requires them.

Decision: follow the conservative Rust shape for understandable ordering while
retaining Python/.NET-style continuation for developer-tool credentials.

Gate: deterministic tests prove ordering, exclusions, hosted fail-fast behavior,
developer continuation, and secret-safe failure summaries.

[Back to roadmap overview](#roadmap-overview)

## 4. Back-Apply Shared Capabilities

Outcome: implementing a shared feature upgrades prior clients instead of only
benefiting whichever service happened to trigger the work.

- [ ] For Entra credentials, add a Bearer token policy with service-owned scopes or audiences.
- [ ] Retrofit Blob, Queue, and Table constructors without breaking Shared Key connection-string paths.
- [ ] Review every completed Phase 5-12 client for support and update the matrix.
- [ ] Add service-specific unit tests for policy ordering, refresh on retry, and redaction.
- [ ] Add live-Azure coverage for every newly advertised service/credential pair in Phase 14.
- [ ] Apply the same audit pattern when async, tracing, or generated protocol support lands.

Security constraint: credentials never flow through resource names, command
arguments, logs, fixtures, or checked-in settings. Aspire secret parameters and
child-only environment injection remain the live-test path.

Gate: the feature register, back-application matrix, public docs, and executable
tests agree for every existing client.

[Back to roadmap overview](#roadmap-overview)

## 5. Deliver Selected Storage Parity Features

Outcome: high-value Storage gaps receive explicit v1 decisions without reopening
the completed emulator-backed Phase 4 baseline.

- [ ] Implement or explicitly defer direct Table insert-or-merge and insert-or-replace.
- [ ] Implement or explicitly defer an opt-in Queue Base64 encoding policy.
- [x] Before the initial public release, implement precomputed account/service
  SAS credentials, SAS URLs, and SAS connection strings for Blob, Queue, and
  Table under authentication roadmap Step 3.
- [ ] After the initial release, implement or explicitly defer typed
  service/account SAS builders and supported stored access policies under
  authentication roadmap Step 4.
- [ ] After the Phase 13 Entra foundation, implement or explicitly defer
  user-delegation SAS for every Storage service whose exact contract is verified.
- [ ] Keep Queue service administration APIs post-v1 unless a concrete workflow requires them.
- [ ] Update the interoperability concern IDs when each decision is made.

Gate: DF-008 has implementation, Azurite, and live-Azure evidence before the
initial public release. DF-006, DF-007, and DF-009 have implementation evidence
or a documented disposition before their owning release; DF-014 and DF-015 do
not block the initial release.

[Back to roadmap overview](#roadmap-overview)

## 6. Resolve Cross-Cutting Post-v1 Features

Outcome: async, tracing, generation, and alternative-service compatibility wait
for the foundation that can support them consistently.

- [ ] Select an async runtime only after a real concurrency or streaming need demonstrates it.
- [ ] Add tracing only through a maintained OpenTelemetry path with bounded, redacted attributes.
- [ ] Introduce generation only after model/version drift exceeds the cost of the toolchain.
- [ ] Treat Cosmos DB Table API as a separate compatibility target with separate tests.

Gate: each feature has an accepted design, migration plan for existing clients,
and focused validation before implementation begins.

[Back to roadmap overview](#roadmap-overview)

## 7. Resolve App Configuration Parity Scope

Outcome: App Configuration breadth omitted from Phase 5 cannot disappear between
the emulator milestone and v1 publication.

- [ ] Implement or explicitly defer lock and unlock operations (DF-017 / INT-011).
- [ ] Implement or explicitly defer revision listing and point-in-time reads (DF-018 / INT-012).
- [ ] Select the v1 subset of tag filters, field selectors, page ETags, and conditional list checks (DF-019 / INT-013).
- [ ] Compare pinned API versions with the selected current stable contract and document any retained version gap (DF-020 / INT-014).
- [ ] Update public capability tables, POD, tests, and Phase 14 live gates for every accepted item.

Decision: preserve Phase 5 as the completed core App Configuration slice. Add
accepted parity features as a focused increment; defer optional breadth only
with an explicit release disposition and accurate public documentation.

Gate: DF-017 through DF-020 each state v1, post-v1, or out of scope before
Phase 15, and every v1 item has focused plus live-Azure evidence.

[Back to roadmap overview](#roadmap-overview)

## 8. Enforce Release Disposition

Outcome: release work cannot lose deferred features or accidentally claim them.

- [ ] During Phase 14, verify every item marked required or recommended for v1.
- [ ] Before Phase 15 publication, confirm every open item states `v1`, `post-v1`, or `out of scope`.
- [ ] Ensure README, POD, package metadata, and examples make no claim broader than the register.
- [ ] Carry post-v1 entries forward with unchanged IDs and owners.

Gate: no register row lacks a release disposition, and every advertised feature
has executable validation.

[Back to roadmap overview](#roadmap-overview)

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-13 00:16:45 -06:00` | Applied the Step 2.1 namespace decision: shared token contracts belong to `Azure::SDK::Core`, and identity providers belong to `Azure::SDK::Identity`. |
