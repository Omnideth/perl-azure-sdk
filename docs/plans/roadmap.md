# Azure::SDK Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress. Core and the four first-release clients are
implemented; publication and selected post-release capabilities remain open.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 00 | [AppHost Azure hosting integration wiring](#phase-00-apphost-azure-hosting-integration-wiring) | - | ✅ Done |
| 01 | [Shared core pipeline](#phase-01-shared-core-pipeline) | - | ✅ Done |
| 02 | [Custom per-request and per-try policies or middleware](#phase-02-custom-per-request-and-per-try-policies-or-middleware) | 01 | ✅ Done |
| 03 | [Azure Identity and Entra token credentials](#phase-03-azure-identity-and-entra-token-credentials) | 01 | ⬜ Planned |
| 04 | [Default credential chain for local and hosted auth](#phase-04-default-credential-chain-for-local-and-hosted-auth) | 03 | ⛔ Blocked |
| 05 | [Interactive user credentials](#phase-05-interactive-user-credentials) | 03; accepted delegated-user scenario | ⛔ Blocked |
| 06 | [Async APIs](#phase-06-async-apis) | - | ✅ Done |
| 07 | [Paging abstractions](#phase-07-paging-abstractions) | 01 | ✅ Done |
| 08 | [Long-running operation polling](#phase-08-long-running-operation-polling) | A second consumer justifying generic extraction | ⬜ Planned |
| 09 | [Structured diagnostics, logging, and telemetry](#phase-09-structured-diagnostics-logging-and-telemetry) | 01 | 🟡 In progress |
| 10 | [Distributed tracing hooks](#phase-10-distributed-tracing-hooks) | 09 event contract | ⛔ Blocked |
| 11 | [Strongly-typed generated models and clients](#phase-11-strongly-typed-generated-models-and-clients) | - | ⬜ Planned |
| 12 | [First-party examples and package-per-service layout](#phase-12-first-party-examples-and-package-per-service-layout) | Actual need for a distribution split | 🟡 In progress |
| 13 | [Broad data-plane service coverage](#phase-13-broad-data-plane-service-coverage) | Scope and service-specific protocol/auth | 🟡 In progress |
| 14 | [Aspire-friendly local test harness participation](#phase-14-aspire-friendly-local-test-harness-participation) | 00 | ✅ Done |
| 15 | [Broad management-plane coverage](#phase-15-broad-management-plane-coverage) | Accepted ARM scope; 03 and 08 as required | ⛔ Blocked |
| 16 | [Native Aspire application model integration](#phase-16-native-aspire-application-model-integration) | - | ✅ Done |
| 17 | [Blob Storage deferred work](#phase-17-blob-storage-deferred-work) | Independent decisions in plan 17 | ⬜ Planned |

## Navigation And Ownership

Plan IDs here describe capabilities, not the phase numbers in the delivery
roadmap. Multiple documents remain only where their ownership differs:

| Document | Owns | Audit disposition |
| --- | --- | --- |
| [Public milestones](perl-azure-sdk-roadmap.md) | Release/milestone navigation | Retain; moved from docs root |
| [Initial-release checklist](../initial-release-roadmap.md) | Near-complete first-release gates and remaining CPAN publication | Keep in docs root by maintainer choice |
| [Implementation roadmap](implementation-roadmap.md) | Detailed service phases, transport blockers, and historical rollout evidence | Retain; current next steps corrected |
| [Authentication roadmap](auth-roadmap/auth-roadmap.md) | Auth portfolio and client retrofit (with [visual canvas](auth-roadmap/auth-roadmap.html)) | Retain; precomputed-SAS gate closed, HTTP Shared Key hardening open |
| [Interoperability roadmap](interoperability-roadmap.md) | Cross-SDK/protocol concern register | Retain; scoped release evidence separated from future parity |
| [Deferred-feature register](delayed-implementation-features.md) | Cross-service back-application and future v1 decisions | Retain; DF-008 closed |
| [Emulator inventory](azure-emulatable-services.md) | Dated integration research and local-service constraints | Retain; not a current package-version catalog |
| [Architecture guide](../guides/architecture.md) | Implemented boundaries and package layout | Replaces obsolete bootstrap plan; not an active roadmap |
| [Completed-plan archive](completed/plan-archive.md) | Completed contracts/decisions and targeted Aspire migration | Retain compact summary; removed dead file links |
| One-off test inventory | Completed duplication audit | Retired; durable ownership rules remain in the [testing guide](../guides/testing.md#test-ownership-and-duplication) |

The maintainer confirmed [initial-release Step 5](../initial-release-roadmap.md#5-validate-against-live-azure)
complete on 2026-11-06. This audit reconciles that confirmation; it does not
claim fresh Azure runs. Future Entra, SAS issuance, generic polling, generation,
or broad v1 parity are not retroactive first-release requirements.

## Perl Implementation Baseline

- Support **64-bit Perl 5.42.x and newer**; new source/tests use `use v5.36;`.
- Prefer core `class` objects and stable signatures when they clarify contracts;
  keep experimental class usage deliberate and avoid `@_` in signatured code.
- Ship one `Azure-SDK` distribution with `Azure::SDK::*` client namespaces.
- Perl owns behavioral TAP assertions. xUnit owns Aspire lifecycle, explicit
  resource execution, terminal status, bounded diagnostics, and disposal.
- Verify hosting APIs/topology before implementing a new emulator-backed client;
  recheck versions in the [central package manifest](../../Directory.Packages.props).

## Detailed Steps

### Phase 00: AppHost Azure Hosting Integration Wiring

- [x] Establish service-scoped Storage/App Configuration AppHosts and injected configuration.
- [x] Establish targeted integration execution and opt-in live configuration.

The [testing guide](../guides/testing.md) owns execution. For every future
service, verify current hosting APIs, emulator readiness, and environment schema
first; remote-only resources are wired only when their client enters scope.

[Back to roadmap overview](#roadmap-overview)

### Phase 01: Shared Core Pipeline

- [x] Provide request/response, transport, retries, options, errors, and secret handling.

Evidence and completed scope: [shared Core archive](completed/plan-archive.md#shared-core-pipeline).

[Back to roadmap overview](#roadmap-overview)

### Phase 02: Custom Per-Request And Per-Try Policies Or Middleware

- [x] Provide ordering, built-in policies, and extension seams.

Evidence: [policy archive](completed/plan-archive.md#custom-policies-and-middleware).

[Back to roadmap overview](#roadmap-overview)

### Phase 03: Azure Identity And Entra Token Credentials

- [ ] Deliver the token contract and selected providers in [plan 03](03-identity-credentials.md).

No identity acquisition/refresh exists. A fixed bearer token is not that foundation.
Gate: expiry/cache/refresh/redaction and scoped live provider validation pass.

[Back to roadmap overview](#roadmap-overview)

### Phase 04: Default Credential Chain For Local And Hosted Auth

- [ ] Deliver [plan 04](04-default-credential-chain.md); blocked on 03.

Gate: deterministic ordering, exclusions, hosted fail-fast, safe CLI execution,
and live hosted/federated flow.

[Back to roadmap overview](#roadmap-overview)

### Phase 05: Interactive User Credentials

- [ ] Select and prove a delegated-user flow in [plan 05](05-interactive-user-credentials.md).

Blocked on 03 and a concrete caller scenario. Optional/post-v1 unless accepted;
neither initial publication nor default hosted discovery waits for browser auth.

[Back to roadmap overview](#roadmap-overview)

### Phase 06: Async APIs

- [x] Choose sync-first with injectable transport and runtime-neutral seams.

This completed [decision](completed/plan-archive.md#async-apis) is not an async
implementation claim. Reopen only for a concrete concurrency requirement.

[Back to roadmap overview](#roadmap-overview)

### Phase 07: Paging Abstractions

- [x] Implement lazy Page/Pager traversal, continuation/resume, and cycle protection.

Evidence: [paging archive](completed/plan-archive.md#paging-abstractions).

[Back to roadmap overview](#roadmap-overview)

### Phase 08: Long-Running Operation Polling

- [ ] Justify and implement generic strategies/resume under [plan 08](08-long-running-operations.md).

Snapshot polling already exists; a generic Core poller does not. Gate:
protocol/deadline/resume tests and service evidence for each advertised strategy.

[Back to roadmap overview](#roadmap-overview)

### Phase 09: Structured Diagnostics, Logging, And Telemetry

- [x] Provide request IDs, user-agent selection, logger callback, and query redaction.
- [ ] Specify richer events/controls in [plan 09](09-structured-diagnostics-logging-telemetry.md).

Gate: additive options and bounded secret-safe events preserve existing callbacks.

[Back to roadmap overview](#roadmap-overview)

### Phase 10: Distributed Tracing Hooks

- [ ] Deliver optional hooks/adapter in [plan 10](10-distributed-tracing-hooks.md).

Blocked on 09's richer event contract. Gate: no-op/fake-adapter tests and one
collector demonstration without adding exporter dependencies to base installs.

[Back to roadmap overview](#roadmap-overview)

### Phase 11: Strongly-Typed Generated Models And Clients

- [ ] Justify reproducible selective generation in [plan 11](11-generated-models-and-clients.md).

Hand-written models are not generation progress. Gate: a compatible prototype
must beat continued hand-writing; generation is not mandatory for each new service.

[Back to roadmap overview](#roadmap-overview)

### Phase 12: First-Party Examples And Package-Per-Service Layout

- [x] Establish examples, POD, namespaces, and one installable distribution.
- [ ] Decide a future split only from demonstrated need in [plan 12](12-package-layout-and-examples.md).

Gate: preserve public module names and prove a clean dependency graph if splitting.
No speculative identity/generator dependency blocks current packaging.

[Back to roadmap overview](#roadmap-overview)

### Phase 13: Broad Data-Plane Service Coverage

- [x] Deliver Blob, Queue, Table, and App Configuration.
- [ ] Select one bounded next service in [plan 13](13-data-plane-service-coverage.md).

Gate: protocol/auth/transport feasibility, focused offline/emulator/live evidence,
documentation, and cleanup. Messaging remains behind maintained transport.

[Back to roadmap overview](#roadmap-overview)

### Phase 14: Aspire-Friendly Local Test Harness Participation

- [x] Establish .NET orchestration around independent Perl workloads.

Evidence: [harness archive](completed/plan-archive.md#aspire-friendly-test-harness-participation)
and [targeted-test migration](completed/plan-archive.md#targeted-aspire-integration-tests).
Dashboard visibility does not imply SDK tracing is implemented.

[Back to roadmap overview](#roadmap-overview)

### Phase 15: Broad Management-Plane Coverage

- [ ] Select a narrow ARM workflow in [plan 15](15-management-plane-coverage.md).

Implementation is blocked on accepted scope, identity, and required polling
strategies. Gate: scoped live success/failure/disposal; generation only if justified.

[Back to roadmap overview](#roadmap-overview)

### Phase 16: Native Aspire Application Model Integration

- [x] Decide that .NET owns AppHost orchestration; Perl remains a workload.

The completed [non-goal decision](completed/plan-archive.md#native-aspire-application-model-integration)
is not a Perl-native AppHost implementation.

[Back to roadmap overview](#roadmap-overview)

### Phase 17: Blob Storage Deferred Work

- [ ] Resolve independent replay, models, parity, and shorthand decisions only when triggered.

[Plan 17](17-blob-storage-deferred-work.md) retains all retired Phase 3 follow-ups.
Gate: each track's accepted decision and focused validation; no automatic release blocker.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Plan ownership | Public milestones, detailed phases, and bounded technical owners | One giant roadmap | Keep distinct management/implementation views without duplicated task ownership. |
| Completed work | Compact archive with evidence links | Restore deleted completed plans | Preserve resolved decisions without an active-looking backlog. |
| Dependencies | Actual protocol/consumer prerequisites | Require identity, generation, and every service first | Independent current clients already work without those future capabilities. |
| Packaging | Existing single distribution | Immediate per-service split | Avoid unnecessary namespace and release churn before demand. |

## Changelog

| Timestamp | Summary |
| --- | --- |
