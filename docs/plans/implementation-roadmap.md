# Perl Azure SDK Implementation Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 0 | [Lock down the baseline](#phase-0-lock-down-the-baseline) | - | ✅ Done |
| 1 | [Prove the harness with one service](#phase-1-prove-the-harness-with-one-service) | 0 | ✅ Done |
| 2 | [Build `Azure::SDK::Core`](#phase-2-build-azuresdkcore) | 0, 1 | ✅ Done |
| 3 | [Deliver the first real client](#phase-3-deliver-the-first-real-client) | 1, 2 | ✅ Done |
| 4 | [Complete Azure Storage with Queues and Tables](#phase-4-complete-azure-storage-with-queues-and-tables) | 3 | ✅ Done |
| 5 | [Add Azure App Configuration](#phase-5-add-azure-app-configuration) | 4 | ✅ Done |
| 5A | [Convert the root AppHost into targeted integration tests](#phase-5a-convert-the-root-apphost-into-targeted-integration-tests) | 5 | ✅ Done |
| 6 | [Add Azure Cosmos DB for NoSQL](#phase-6-add-azure-cosmos-db-for-nosql) | 5A | ⬜ Planned |
| 7 | [Add Azure Service Bus](#phase-7-add-azure-service-bus) | Perl AMQP 1.0 transport decision | ⛔ Blocked |
| 8 | [Add Azure Event Hubs](#phase-8-add-azure-event-hubs) | 7 | ⛔ Blocked |
| 9 | [Add Azure SignalR Service](#phase-9-add-azure-signalr-service) | WebSocket and negotiation foundation | ⛔ Blocked |
| 10 | [Add Azure Data Explorer](#phase-10-add-azure-data-explorer) | Stable Aspire Kusto integration | ⛔ Blocked |
| 11 | [Decide Azure Durable Task Scheduler scope](#phase-11-decide-azure-durable-task-scheduler-scope) | Durable orchestration scope and stable APIs | ⛔ Blocked |
| 12 | [Harden the developer workflow](#phase-12-harden-the-developer-workflow) | 5A; accepted parity scope | 🟡 In progress |
| 13 | [Add identity and tackle remote-only services](#phase-13-add-identity-and-tackle-remote-only-services) | 2; authentication foundation decisions | ⬜ Planned |
| 14 | [Validate implemented clients against live Azure resources](#phase-14-validate-implemented-clients-against-live-azure-resources) | Newly accepted clients or auth modes | 🟡 In progress |
| 15 | [Publish Azure SDK v1.0 to CPAN](#phase-15-publish-azure-sdk-v10-to-cpan) | 14 | ⬜ Planned |
| X | [Things found during development](#things-found-during-development) | - | ⬜ Planned |

## How To Use This Detailed Plan

The [public roadmap](perl-azure-sdk-roadmap.md) is the project entry point.
This document preserves the detailed phase plans, technical policies, and
historical rollout notes previously held there. Its Phase 14 snapshots predate
the maintainer's 2026-11-06 confirmation that first-release live validation is
complete; the [initial-release roadmap](../initial-release-roadmap.md) owns the
current release gates. Phase 14 still applies to future implemented clients.
Phase numbering here is distinct from the capability-plan IDs in
[`plans/roadmap.md`](roadmap.md); neither numbering scheme mandates
implementing every candidate before the first release.

The first release includes Core, Blob, Queue, Table, and App Configuration.
Later phases are candidates, not a committed delivery order or first-release
blockers. Storage SAS consumption is included; SAS issuance and Entra remain
post-release work in the [authentication roadmap](auth-roadmap/auth-roadmap.md).
Detailed parity and retrofit decisions remain in the
[feature guide](../features/feature-parity-guide.md),
[interoperability register](interoperability-roadmap.md), and
[delayed-feature register](delayed-implementation-features.md).

## Recommended Order

The order below is intentionally emulator-first. It proves the harness, the Perl resource integration, and the shared SDK core before the project spreads into more Azure services.

The Perl implementation baseline is 64-bit Perl 5.42.x and newer. New source and test files should use `use v5.36;`, stable signatures, and small core `class` objects where classes make SDK data and behavior clearer than hashes.

## Live Service Release Policy

Local development remains emulator-first and Aspire-managed. Every newly
advertised service/auth pair needs disposable live-Azure validation before its
release. Run campaign gates sequentially, use unique service-level resources,
and delete the dedicated group after its dependent tests finish. The initial
campaign is complete by maintainer confirmation; historical account-retention
instructions below are not current provisioning instructions. Follow the
[testing runbook](../guides/testing.md#live-azure-tests) for new campaigns.

An emulator-backed phase may complete when its local gates pass. The SDK cannot publish v1.0 until every implemented client has passed its matching live-Azure gate. Services not implemented do not create speculative release gates.

## Cross-Cutting Retrofit Policy

Shared capabilities such as Entra authentication, default credentials, async transport, tracing, and generated protocol layers must be evaluated against every previously implemented eligible client. The owning phase cannot close until the [`delayed-implementation-features.md`](delayed-implementation-features.md) back-application matrix records each client as implemented, not applicable with a reason, or explicitly deferred to a named release.

Precomputed Storage SAS consumption is the bounded exception to the Phase 13
schedule. Its Blob, Queue, and Table retrofit is owned by the initial-release
roadmap and authentication roadmap Step 3; completing it does not pull SAS
issuance or the Entra credential stack into the initial release.

Compatibility differences discovered through reference-SDK review, Azurite, or live Azure belong in [`interoperability-roadmap.md`](interoperability-roadmap.md). A completed service phase is not reopened for optional breadth, but every release-targeted concern must acquire an implementation owner, executable evidence, or an explicit post-release disposition.

## Targeted Integration Test Policy

Project-based Aspire AppHosts are split by Azure service and protocol
subcategory. Azure Storage uses independent Blob, Queue, and Table AppHosts;
other services receive their own targeted AppHost. `Aspire.Hosting.Testing` and
`dotnet test` own AppHost startup, resource observation, result aggregation, and
disposal. Perl `Test::More` files continue to own SDK behavior assertions and
receive service configuration only through `WithReference(...)`.

Every emulator-supported feature must add or update focused offline coverage,
the service's Perl integration behavior, its targeted AppHost resource when
needed, and the corresponding .NET test case. A service phase cannot close
until its targeted `dotnet test` project passes. If an emulator lacks the
required route or behavior, record reference-grounded offline coverage and a
named live-Azure gate instead of claiming local integration coverage.

Each emulator-backed feature checklist must name the focused Perl test file and
test case, Perl integration file and Aspire resource, targeted xUnit test case,
and owning test project. A new service must add that project to both
`tests/aspire/PerlAzureSdk.IntegrationTests.slnx` and the project matrix in
`.github/workflows/targeted-integration-tests.yml` in the same change. Run the
owning project with `--filter "Category=Integration"`; CI publishes its TRX,
including bounded redacted fixture output. Raw DCP or container logs are not CI
artifacts. Opt-in live reruns reuse service integration resources with
`AzureSdk:Target=live`; ordinary xUnit fixtures explicitly select emulators.
Future dedicated cloud-only tests must stay outside the normal emulator matrix.

The completed migration from the former file-based root AppHost is recorded in
[Completed targeted-test migration](completed/plan-archive.md#targeted-aspire-integration-tests).

## Detailed Plan Links

| Roadmap area | Detailed plan |
| --- | --- |
| Initial public CPAN release | [`initial-release-roadmap.md`](../initial-release-roadmap.md) |
| Authentication portfolio and delivery | [`auth-roadmap.md`](auth-roadmap/auth-roadmap.md) |
| Interoperability concern register | [`interoperability-roadmap.md`](interoperability-roadmap.md) |
| Delayed features and retrofit matrix | [`delayed-implementation-features.md`](delayed-implementation-features.md) |
| AppHost resource graph and phase ordering | [`plans/roadmap.md`](roadmap.md) |
| Targeted Aspire integration-test migration | [Completed targeted-test migration](completed/plan-archive.md#targeted-aspire-integration-tests) |
| Shared core pipeline | [Completed Core contract](completed/plan-archive.md#shared-core-pipeline) |
| Custom policies and middleware | [Completed policy contract](completed/plan-archive.md#custom-policies-and-middleware) |
| Identity credentials | [`plans/03-identity-credentials.md`](03-identity-credentials.md) |
| Default credential chain | [`plans/04-default-credential-chain.md`](04-default-credential-chain.md) |
| Interactive credentials | [`plans/05-interactive-user-credentials.md`](05-interactive-user-credentials.md) |
| Async API decision | [Completed sync-first decision](completed/plan-archive.md#async-apis) |
| Paging abstractions | [Completed paging contract](completed/plan-archive.md#paging-abstractions) |
| Long-running operations | [`plans/08-long-running-operations.md`](08-long-running-operations.md) |
| Diagnostics and telemetry | [`plans/09-structured-diagnostics-logging-telemetry.md`](09-structured-diagnostics-logging-telemetry.md) |
| Distributed tracing | [`plans/10-distributed-tracing-hooks.md`](10-distributed-tracing-hooks.md) |
| Generated models and clients | [`plans/11-generated-models-and-clients.md`](11-generated-models-and-clients.md) |
| Package layout and examples | [`plans/12-package-layout-and-examples.md`](12-package-layout-and-examples.md) |
| Data-plane coverage | [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md) |
| Aspire harness participation | [Completed harness contract](completed/plan-archive.md#aspire-friendly-test-harness-participation) |
| Management-plane coverage | [`plans/15-management-plane-coverage.md`](15-management-plane-coverage.md) |
| Native AppHost non-goal | [Completed orchestration boundary](completed/plan-archive.md#native-aspire-application-model-integration) |

## Targeted AppHost Emulator Gate

Before a service moves into Perl SDK implementation, create or update its
project-based, service-scoped AppHost. Run the local emulator when one exists,
inject Aspire-provided connection properties into the Perl test resource, and
confirm the resource completes through the matching .NET test project. The root
file-based AppHost was removed during Phase 5A; new integrations belong only in
their service-scoped project AppHosts.

Use this checklist for every emulator-backed service:

1. Confirm the hosting package and builder methods with `aspire integration search <service>`, `aspire integration list --format Json`, or Aspire docs/API search.
2. Create or update the service's project AppHost and pin its Aspire hosting packages consistently.
3. Add the `builder.AddAzure*("<resource-name>")` resource only in that targeted AppHost.
4. Chain `RunAsEmulator()` for emulator-backed Azure services, or `RunAsContainer()` only for services whose Aspire integration uses a local container instead of an Azure emulator.
5. Add child resources such as blob, queue, table, Service Bus queue/topic, or Event Hub names before referencing them from a Perl test resource.
6. Use `WithReference(...)` for endpoint and connection settings; do not resolve credentials in xUnit or pass literal connection strings.
7. Add or update the Perl integration `.t` file and expose it as an explicit-start resource marked with `ASPIRE_INTEGRATION_TESTS=1`.
8. Add or update the xUnit case that starts the named resource, waits for a terminal state, requires exit code `0`, and captures redacted logs.
9. Run the targeted `dotnet test` project before opening the next dependent feature task.

## Targeted AppHost Timing By Phase

| Phase | Service slice | Aspire hosting package | Targeted AppHost action | Unlocks |
| --- | --- | --- | --- | --- |
| Phase 5A migration | Azure Storage for Blobs | `Aspire.Hosting.Azure.Storage` | Move Blob endpoint and Blob-specific test/example/probe resources into `Storage.Blobs.AppHost` | Reference integration-test slice |
| Phase 5A migration | Azure Queue Storage | `Aspire.Hosting.Azure.Storage` | Move Queue endpoint and Queue-specific resources into `Storage.Queues.AppHost` | `Azure::SDK::Storage::Queues` targeted gate |
| Phase 5A migration | Azure Table Storage | `Aspire.Hosting.Azure.Storage` | Move Table endpoint and Table-specific resources into `Storage.Tables.AppHost` | `Azure::SDK::Storage::Tables` targeted gate |
| Phase 5A migration | Azure App Configuration | `Aspire.Hosting.Azure.AppConfiguration` | Move the emulator and App Configuration-specific resources into `AppConfiguration.AppHost` | `Azure::SDK::AppConfiguration` targeted gate |
| Phase 6 | Azure Cosmos DB for NoSQL | `Aspire.Hosting.Azure.CosmosDB` | Create a Cosmos DB AppHost, call `RunAsEmulator()`, and define database/container test resources | `Azure::SDK::Cosmos` |
| Phase 7 | Azure Service Bus | `Aspire.Hosting.Azure.ServiceBus` | Resolve the AMQP gate, then create a Service Bus AppHost with queue and topic/subscription resources | `Azure::SDK::ServiceBus` |
| Phase 8 | Azure Event Hubs | `Aspire.Hosting.Azure.EventHubs` | Reuse the messaging transport in a separate Event Hubs AppHost with hubs and consumer groups | `Azure::SDK::EventHubs` |
| Phase 9 | Azure SignalR Service | `Aspire.Hosting.Azure.SignalR` | Establish WebSocket and negotiation support, then create a SignalR AppHost with `RunAsEmulator()` | `Azure::SDK::SignalR` |
| Phase 10 | Azure Data Explorer | `Aspire.Hosting.Azure.Kusto` | Wait for a stable package, then create a Data Explorer AppHost with Kustainer and a seeded read-write database | `Azure::SDK::DataExplorer` |
| Phase 11 | Azure Durable Task Scheduler | `Aspire.Hosting.Azure.Functions` | Decide SDK versus harness ownership before adopting experimental scheduler/task-hub APIs | Durable orchestration support, if accepted |
| Phase 13 | Azure Key Vault | `Aspire.Hosting.Azure.KeyVault` | Add only when cloud-backed tests are planned; no local emulator exists | Key Vault remote-live validation |

## Phase 0: Lock Down The Baseline

1. ✅ Confirm the exact package id and version of the local Perl Aspire integration — `CommunityToolkit.Aspire.Hosting.Perl@13.4.0`.
2. ✅ No dedicated local feed required; `CommunityToolkit.Aspire.Hosting.Perl` and `Aspire.Hosting.Azure.Storage` both resolve from nuget.org. `nuget.config` updated with `Aspire*` package source mapping for nuget.org to resolve NU1103.
3. ✅ Initial workspace layout locked: Perl code in `src/`, test entry points in `tests/`, and Aspire infrastructure subsequently migrated to project AppHosts under `apphosts/`.
4. ✅ Restore instructions recorded in `README.md`.
5. ✅ API shape confirmed via `aspire integration list` and docs search before writing AppHost code.
6. ✅ `Aspire.Hosting.Azure.Storage` added with `RunAsEmulator()` (Azurite), blob resource wired, `BLOBS_CONNECTIONSTRING` and `BLOBS_URI` injected into the Perl harness via `WithEnvironment`.

Exit criteria met: AppHost restores without manual fixes, Azurite starts cleanly under Aspire.

[Back to roadmap overview](#roadmap-overview)

## Phase 1: Prove The Harness With One Service

Plan links: [Completed harness contract](completed/plan-archive.md#aspire-friendly-test-harness-participation), [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md)

1. ✅ `Aspire.Hosting.Azure.Storage` added to the Blob project AppHost with `RunAsEmulator()` (Azurite).
2. ✅ Azurite starts healthy; blob endpoint exposed as `BLOBS_URI` and `BLOBS_CONNECTIONSTRING` in the Perl harness.
3. ✅ `src/scripts/live-harness.pl` runs as the Perl script resource and reports env var status without leaking values.
4. ✅ Storage endpoint and connection settings injected from Aspire; harness redacts all secrets (prints `<set>`/`<unset>`).
5. ✅ Test contract defined: env vars (`BLOBS_CONNECTIONSTRING`, `BLOBS_URI`, `AZURE_SDK_BLOB_SEED_FILE`), exit code 0, redacted log output.
6. ✅ Repeatable seed fixture created at `data/seed/blob/alpha-blob.txt`; `AZURE_SDK_BLOB_SEED_FILE` injected; `seed-file-exists=<set>` reported.
7. ✅ `tests/smoke/alpha-blob-seed-smoke.t` asserts file presence and exact content.
8. ✅ `tests/smoke/live-harness-smoke.t` asserts all env vars are redacted and seed content is not echoed.
9. ✅ `tests/integration/apphost/harness-contract.t` verifies AppHost injection and redaction when `ASPIRE_INTEGRATION_TESTS=1`.
10. ✅ Developer manual validation via Storage Explorer and `tests/manual/blob-test.pl` is documented in the [Blob emulator workflow](../guides/testing.md#blob-emulator-workflow).
11. ✅ `tests/manual/blob-test.pl` scaffolded as the stable Perl entry point for manual Blob inspection (activated in Phase 3 after Blob client lands).

Exit criteria met: Perl script resource runs successfully against Azurite under Aspire; harness and smoke tests pass.

[Back to roadmap overview](#roadmap-overview)

## Phase 2: Build `Azure::SDK::Core`

Plan links: [Completed Core contract](completed/plan-archive.md#shared-core-pipeline), [Completed policy contract](completed/plan-archive.md#custom-policies-and-middleware), [`plans/09-structured-diagnostics-logging-telemetry.md`](09-structured-diagnostics-logging-telemetry.md)

### Design baseline

This phase builds the shared core that every later client depends on. The original outline assumed low-level hashes might be enough; the project baseline has since moved to Perl's core `class` feature on 64-bit Perl 5.42+. Phase 2 is therefore implemented with small `class`-based objects (`use v5.36;`, `use feature 'class';`, stable signatures, `field`/`method`/`:param`/`:reader`) rather than blessed hashes. Keep class-feature usage localized and dependency-light: core modules only (`HTTP::Tiny`, `JSON::PP`, `MIME::Base64`, `Digest::SHA`, `Time::HiRes`, `Carp`, `Scalar::Util`).

The existing `Azure/SDK/Core.pm` scaffold (package + `bless` hash) is migrated to the class feature as part of this phase, preserving its current public accessors (`endpoint`, `api_version`, `diagnostics_enabled`, `as_hashref`) so existing tests keep passing, and gaining a `pipeline` accessor.

### Module layout (`src/lib/Azure/SDK/Core/`)

| Module | Responsibility |
| --- | --- |
| `Request` | HTTP request value object: `method`, `url`, `headers`, `body`; header helpers |
| `Response` | `status`, `headers`, `body`; `is_success`, `decoded_json` |
| `Error` | Normalized error preserving HTTP status, service code, message, raw (capped) body; `throw` helper plus log-safe `to_string`/`log_safe` views |
| `Context` | Per-request metadata bag: request id, retry count, per-call options |
| `ClientOptions` | Retry settings, diagnostics flags, transport, `api_version`, custom per-call/per-try policies |
| `Policy` | Documented policy contract: `method send ($context, $request, $next)` |
| `Pipeline` | Ordered policy chain ending at the transport; runs per-call then per-try policies |
| `Transport` | Narrow transport interface (base class) |
| `Transport::Default` | Built-in HTTP transport backed by `HTTP::Tiny`; injectable so tests use a mock transport |
| `Policy::Headers` | Default and per-call header shaping |
| `Policy::Telemetry` | User-agent shaping |
| `Policy::Diagnostics` | Request id emission and optional log-correlation hook |
| `Policy::Retry` | Per-try retry on transient failures with backoff |
| `Policy::Credential` | Applies a credential to the outgoing request |
| `Credential` | Credential contract |
| `Credential::StaticToken` | Bearer token credential |
| `Credential::Sas` | SAS query-token credential |
| `Credential::SharedKey` | Account name/key holder plus HMAC-SHA256 sign helper (service-specific canonicalization lands with the Blob client in Phase 3) |
| `SecretString` | Opaque wrapper for secret values (account keys, tokens, SAS); `reveal` is the only read path, redacts on stringify/dump |

### Policy contract and ordering

Policies are small classes implementing `method send ($context, $request, $next)`, where `$next` is a coderef invoking the next policy or the transport. The pipeline holds a plain ordered array of policy instances:

1. per-call policies (run once per logical operation): headers, telemetry, diagnostics
2. retry policy (the per-try boundary)
3. per-try policies (re-run on every attempt): credential
4. transport

Custom client-supplied policies inject at documented per-call and per-try positions. No dynamic plugin discovery — a plain ordered array is easier to reason about and to generate into service clients.

### Implementation steps

1. Add `Request`, `Response`, `Context`, and `Error` value classes with input validation at constructors (`croak` on missing required fields).
2. Add the `Transport` base and default HTTP transport behind a narrow `send($request)` interface; allow transport injection for tests.
3. Define the `Policy` contract and `Pipeline` execution model with explicit per-call vs per-try semantics.
4. Add built-in policies: `Headers`, `Telemetry`, `Diagnostics` (request id + log hook), and `Retry`.
5. Add the `Credential` contract plus `StaticToken`, `Sas`, and `SharedKey`, and the `Policy::Credential` that applies them.
6. Add `ClientOptions` with sane defaults wiring the default pipeline, and migrate `Azure::SDK::Core` onto it.
7. Add normalized error handling that maps non-success transport responses into `Azure::SDK::Core::Error`.
8. Add POD for each module and a sample core client setup path.
9. Add unit tests: request/response, pipeline ordering (mock transport, per-call vs per-try), error normalization, and credentials.

Exit criteria: service libraries can share one transport, one policy pipeline, and one class-based error model; all unit tests pass on Perl 5.42+.

Delivered: the `Azure::SDK::Core::*` class tree under `src/lib/` (request/response/context/error value objects, transport base plus the default HTTP transport, the policy contract and pipeline, built-in `Headers`/`Telemetry`/`Diagnostics`/`Retry`/`Credential` policies, the credential contract with `StaticToken`/`Sas`/`SharedKey`, and `ClientOptions` wiring the default pipeline). `Azure::SDK::Core` was migrated from the blessed-hash scaffold to the class feature. Unit coverage added under `tests/unit/`: `core-request-response.t`, `core-pipeline.t` (per-call vs per-try ordering), `core-error.t`, `core-credential.t`, and `core-client.t`.

### Phase 2 hardening pass ✅ Done

A review of the core against the Python/.NET/Rust `azure-core` libraries drove a hardening pass that is now complete:

- **Transport security.** `Transport::Default` sets `verify_SSL => 1` on its backend explicitly (independent of the bundled `HTTP::Tiny` default) and exposes an agent reader.
- **Retry correctness.** The retry policy now retries thrown transport exceptions (rethrowing the last error only after attempts are exhausted), parses the HTTP-date form of `Retry-After` (capped at 60s), and applies equal jitter to the exponential backoff fallback.
- **Credential contract.** The inverted `can_apply_to_request` flag was replaced with a positive `applies_to_request` marker (base false; `StaticToken`/`Sas` opt in; `SharedKey` stays signing-only). `Credential::Sas` now preserves a URL `#fragment` when appending SAS params.
- **Pipeline.** The composed policy/transport chain is memoized and reused across every `send`.
- **Diagnostics/telemetry.** `ClientOptions` loads `Azure::SDK` so the user-agent reflects the real distribution `$VERSION`.
- **Root namespace.** `Azure::SDK` itself was migrated from the blessed-hash scaffold to the core `class` feature, keeping the `new`/`name`/`version` API and `$VERSION`.
- **Expanded coverage.** Added `core-transport.t`, `core-policies.t`, and `core-clientoptions.t`, plus retry edge cases (non-transient statuses, `max_retries=0`, `Retry-After-Ms` cap, jitter, transport-exception retry, HTTP-date parsing), pipeline reuse, policy header/telemetry/diagnostics behavior, and the credential auto-apply contract. The full unit suite (9 files) and smoke suite pass with no warnings on Perl 5.42+.

[Back to roadmap overview](#roadmap-overview)

## Phase 3: Deliver The First Real Client

Plan links: [`plans/03-identity-credentials.md`](03-identity-credentials.md), [Completed paging contract](completed/plan-archive.md#paging-abstractions), [`plans/11-generated-models-and-clients.md`](11-generated-models-and-clients.md), [`plans/12-package-layout-and-examples.md`](12-package-layout-and-examples.md)

Status: ✅ Done. `Azure::SDK::Storage::Blobs` now provides the reference CRUD, Shared Key, paging, uploader, watcher, manual-reader, and example path. The complete offline suite passes 21 files and 180 tests. Aspire-managed Azurite validation passes 16 live workflow assertions with isolated state and cleanup. Real Azure validation remains the Phase 14 release gate.

1. Implement Blob Storage on top of `Azure::SDK::Core`.
2. Cover container and blob CRUD plus listing.
3. Add local service tests under `tests/integration/` that run through Aspire; reserve `tests/live/azure/` for provisioned Azure validation.
4. Add unit tests for signing, retries, and serialization edge cases.
5. Publish a minimal example script under `examples/`.
6. Add a manual test script for the Azure Blob feature under `tests/manual/blob-test.pl` so a developer can connect to Azurite through `Azure::SDK`, download `alpha-blob.txt`, and inspect the file contents while debugging.

Exit criteria: Blob Storage becomes the reference implementation for all later service packages and passes its unit, smoke, and Aspire-managed Azurite gates. Validation against a real Azure account is the release-level [Phase 14](#phase-14-validate-implemented-clients-against-live-azure-resources), not a Phase 3 completion blocker.

[Back to roadmap overview](#roadmap-overview)

## Phase 4: Complete Azure Storage With Queues And Tables

Status: ✅ Done. Queue and Table lifecycle, data operations, paging, concurrency, protocol fixtures, examples, and Aspire-managed Azurite gates pass.

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [Completed paging contract](completed/plan-archive.md#paging-abstractions)

Current Aspire emulator inventory and recommended implementation order: [`azure-emulatable-services.md`](azure-emulatable-services.md).

Complete the three Azurite-backed Storage data planes before introducing another emulator. Queue comes first because it reuses Blob's Shared Key, XML, and URI foundations with a smaller new surface. Table follows because OData/EDM and entity concurrency require a distinct protocol slice.

1. [x] Add `AddQueues("queues")` to the existing Aspire `storage` resource and verify the resource is healthy and injects Queue connection properties.
2. [x] Implement the first `Azure::SDK::Storage::Queues` slice: create/delete/list queues, lazy paging and resume, metadata on create/list, and message send, peek, receive, visibility/content update, deletion, and clear.
3. [x] Add focused Queue protocol, signing/retry, validation, paging, and client unit tests plus an isolated explicit-start Aspire live resource with deterministic cleanup.
4. [x] Complete the Queue gate with typed queue property retrieval, metadata replacement and clearing, seven protocol fixtures captured through an explicit Aspire resource, and a minimal Aspire-run example. The complete offline suite passes 26 files and 210 tests; the Queue live gate passes 30 assertions against Aspire-managed Azurite, and the example completes with deterministic cleanup.
5. [x] Add `AddTables("tables")` to `storage`, verify health and injected connection properties, and keep all Table emulator access inside the Aspire resource graph.
6. [x] Lock Table connection-string parsing, OData URI construction, Table-specific Shared Key signing, bounded JSON parsing, typed table pages, create/delete, filtered listing, lazy paging/resume, exact idempotency errors, and retry signing. The complete offline suite passes 30 files and 226 tests; the explicit Aspire Table lifecycle gate passes 11 assertions with deterministic cleanup.
7. [x] Implement entity CRUD with partition/row keys, all eight Table EDM types, opaque ETags, conditional replace/merge/delete, bound filters, projection-safe identity fields, and lazy paired-header entity paging.
8. [x] Implement atomic same-partition transactions with typed operations/results/errors, inner-error parsing, 100-operation and 4 MiB preflight bounds, sanitized success/error fixtures, and a minimal Aspire-run example. The complete offline suite passes 33 files and 238 tests; the Table live gate passes 46 assertions, including commit and rollback behavior, against Aspire-managed Azurite.

Decision: reuse one Aspire-managed Azurite account while isolating test resource names. Extract shared Storage behavior only after Queue proves it; do not create a broad base client that could encode Blob-specific assumptions.

Gate: Queue's focused and Aspire live suites pass first; then Table's CRUD, ETag, filtered paging, batch, redaction, and cleanup gates pass against the same Aspire-managed Azurite resource.

Gate status: met. Queue passes its 30-assertion Aspire gate. Table passes its 46-assertion Aspire gate and the shared offline suite passes 33 files and 238 tests.

[Back to roadmap overview](#roadmap-overview)

## Phase 5: Add Azure App Configuration

Status: ✅ Done. Aspire 13.5.3 starts the Microsoft App Configuration
emulator and injects its connection contract into the Perl client without
logging credential values. Key-value CRUD, label filtering, conditional ETags,
and continuation paging pass against the emulator. Snapshot lifecycle and
paging use API `2023-10-01` and pass reference-grounded offline contracts;
emulator 1.0.2 exposes no snapshot route, so live validation remains in Phase 14.
This completion covers the declared Phase 5 slice rather than full reference-SDK
breadth. Lock/unlock, revisions and point-in-time reads, advanced selectors and
conditional list checks, and newer service-version behavior are tracked as
INT-011 through INT-014 in the interoperability roadmap and DF-017 through
DF-020 in the delayed-feature roadmap.

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [`plans/03-identity-credentials.md`](03-identity-credentials.md)

1. [x] Add `Aspire.Hosting.Azure.AppConfiguration` 13.5.3 and `AddAzureAppConfiguration("configuration").RunAsEmulator()` to the App Configuration project AppHost. The explicit `perl-app-configuration-resource-probe` proves `WithReference(configuration)` supplies an `Endpoint`/`Id`/`Secret` connection string; the emulator uses a dynamic HTTP endpoint with an empty path. Aspire currently exposes no hosting-level health check, so the gate waits for resource status `up`.
2. [x] Add a `configuration set-value` resource command for post-start scaffolding because the hosting API has no declaration-time seed surface. The command resolves credentials only at execution, validates key rules and the combined 10 KiB limit, bounds the response, verifies the returned key/value/label/ETag without displaying the value, permits anonymous access only to the loopback HTTP emulator, uses HMAC on HTTPS, and rejects non-loopback HTTP. Its seven-assertion external AppHost test passes against the Aspire-managed emulator.
3. [x] Capture eight deterministic request/response fixtures for set/get, conditional 304/412 responses, missing-key 404 behavior, key-value paging, and label listing. The capture is loopback-confined, bounds responses, and normalizes opaque continuation tokens before persistence.
4. [x] Complete the reference-SDK comparison for the selected key-value, label, and snapshot slice. Microsoft REST documentation and the generated .NET client establish API `2023-10-01`, media types, filters, polling, ETags, and paging. A valid Aspire-managed emulator request deterministically returns a bodyless HTTP 500, proving emulator 1.0.2 has no snapshot route without misclassifying an invalid API request. Register omitted reference-SDK breadth in the interoperability and delayed-feature roadmaps rather than implying full API parity.
5. [x] Implement `Azure::SDK::AppConfiguration` key-value CRUD, typed settings and labels, conditional requests, label/key filters, and lazy/eager continuation paging through the shared Core pipeline. The connection parser rejects ambiguous or remote plaintext endpoints; HMAC runs per try after Retry; JSON responses and writes are bounded. Client-local `Sync-Token` capture/replay preserves read-after-write consistency, the NUL label sentinel selects unlabeled settings, and App Configuration problem-details responses retain their type, title, and detail.
6. [x] Implement typed snapshot create/get/list/archive/recover operations, a bounded one-to-three-filter request model, a deadline-aware pollable create operation, conditional archive/recover, snapshot-setting paging, origin-confined operation and continuation links, and normalized terminal operation errors.
7. [x] Add isolated emulator state, conditional cleanup, a minimal Aspire-run example, and a 22-assertion integration resource. The live gate proves create/get/update/delete, 304 cache behavior, stale-ETag 412 behavior, forced one-item paging including an empty terminal page, label filtering, and cleanup.
8. [x] Document the public client and models with POD, AppHost resource commands, security boundary, focused tests, snapshot live-validation deferral, and remaining reference-SDK parity gaps.

Decision: implement App Configuration before Cosmos DB because it broadens HTTP/JSON behavior without introducing partition routing and distributed-database semantics.

Gate: all emulator-supported key-value, label, conditional, paging, redaction,
and cleanup behavior passes against Aspire. Snapshot wire and operation behavior
passes focused reference-grounded tests, its emulator limitation has a sanitized
capability fixture, and real-service snapshot validation is assigned to Phase 14.

Gate status: met. The 22-assertion Aspire emulator gate passes, snapshot
lifecycle and paging contracts pass offline, and the unsupported emulator route
is captured with API `2023-10-01`. Optional parity breadth remains owned by the
linked interoperability and delayed-feature registers. Phase 5A is unblocked;
Phase 6 remains dependent on that test-infrastructure migration.

[Back to roadmap overview](#roadmap-overview)

## Phase 5A: Convert The Root AppHost Into Targeted Integration Tests

Status: ✅ Done, confirmed by the maintainer on 2026-11-06. This phase changes test orchestration and AppHost ownership;
it does not reopen completed Blob, Queue, Table, or App Configuration feature
scope.

Plan link: [Completed targeted-test migration](completed/plan-archive.md#targeted-aspire-integration-tests)

1. ✅ Create the shared `Aspire.Hosting.Testing` fixture and `.slnx` entry point.
2. ✅ Prove terminal-state, exit-code, TAP-log, timeout, and disposal behavior with an emulator-free fixture AppHost.
3. ✅ Split Azure Storage into independent Blob, Queue, and Table project AppHosts and xUnit test projects.
4. ✅ Create a separate App Configuration project AppHost and xUnit test project.
5. ✅ Keep SDK behavior assertions in Perl `.t` files and preserve `WithReference(...)` as their service-connection path.
6. ✅ Move custom AppHost command tests to Aspire's structured resource-command API while retaining redaction and bounds assertions.
7. ✅ Move examples, probes, captures, watcher, and test resources to their service owners, then delete the former aggregate AppHost.
8. ✅ Update tasks and documentation so `dotnet test` is the emulator integration entry point and `prove` remains the unit/smoke entry point.
9. ✅ Enforce service-project CI jobs with focused filters and redacted TRX artifacts, then prove the process with one post-migration feature change.

Decision: use one project-based AppHost and one .NET test project per service
subcategory. Do not retain an aggregate AppHost or inject resolved
connection strings from xUnit into `prove`; both approaches preserve the current
coupling or bypass the Aspire reference contract.

Gate: Blob, Queue, Table, and App Configuration targeted test projects pass;
all current root resources have one service-scoped owner; no automated test
shells into the Aspire CLI; and the former aggregate AppHost is removed without losing
documented workflows.

Gate status: met. The targeted-test feature gate now applies as standing policy
to every new emulator-backed service and feature; see
[Targeted Integration Test Policy](#targeted-integration-test-policy).

[Back to roadmap overview](#roadmap-overview)

## Phase 6: Add Azure Cosmos DB For NoSQL

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [Completed paging contract](completed/plan-archive.md#paging-abstractions), [Completed targeted-test migration](completed/plan-archive.md#targeted-aspire-integration-tests)

1. Create a project-based Cosmos DB test AppHost, add `Aspire.Hosting.Azure.CosmosDB`, and call `AddAzureCosmosDB("cosmos").RunAsEmulator()`.
2. Lock the NoSQL emulator contract for endpoint discovery, certificates, authentication, partition keys, consistency, and continuation tokens.
3. Implement database, container, and item CRUD plus parameterized query paging and optimistic concurrency.
4. Add unique database/container isolation, deterministic seed data, cleanup, emulator-divergence notes, a minimal example, and a Cosmos-specific xUnit project that runs the Perl integration resource.

Decision: scope this phase to the Cosmos DB for NoSQL API. Other Cosmos APIs require separate protocol and emulator evidence.

Gate: database/container/item CRUD, partition routing, parameterized query paging, ETags, redaction, and cleanup pass through the targeted Cosmos DB `dotnet test` project against the Aspire emulator.

[Back to roadmap overview](#roadmap-overview)

## Phase 7: Add Azure Service Bus

Status: ⛔ Blocked on a maintained Perl AMQP 1.0 transport that satisfies TLS, SAS/Entra authentication, cancellation, settlement, and reconnect requirements.

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [`plans/08-long-running-operations.md`](08-long-running-operations.md)

1. Compare maintained Perl AMQP 1.0 libraries and record the transport decision; do not implement AMQP framing inside the Service Bus client.
2. After the transport gate passes, add `Aspire.Hosting.Azure.ServiceBus` and `AddAzureServiceBus("messaging").RunAsEmulator()`.
3. Model queue and topic/subscription resources in AppHost and inject references into isolated Perl live tests.
4. Implement send, receive, peek-lock settlement, abandon, dead-letter, lock renewal, and the management operations required by tests.
5. Test retries, duplicate delivery expectations, cancellation, cleanup, and secret-safe diagnostics.

Decision: prefer a maintained AMQP dependency over an HTTP-only subset or a custom protocol implementation. Defer sessions if the selected transport or emulator cannot prove them reliably.

Gate: transport decision accepted; queue and topic/subscription send, receive, settlement, lock-expiry, retry, redaction, and cleanup pass against the Aspire Service Bus emulator.

[Back to roadmap overview](#roadmap-overview)

## Phase 8: Add Azure Event Hubs

Status: ⛔ Blocked on Phase 7's shared AMQP transport and connection lifecycle.

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [`plans/08-long-running-operations.md`](08-long-running-operations.md)

1. Add `Aspire.Hosting.Azure.EventHubs` and `AddAzureEventHubs("eventing").RunAsEmulator()` after Phase 7 passes.
2. Add hub and consumer-group resources with isolated live-test names and deterministic cleanup.
3. Reuse AMQP transport and authentication while keeping partition routing, offsets, sequence numbers, and checkpoints service-specific.
4. Implement bounded batch production, partitioned consumption, offset resume, cancellation, and emulator-supported ownership/checkpoint behavior.

Decision: build on the Service Bus AMQP transport instead of introducing a second messaging stack. Keep Event Hubs checkpoint storage explicit rather than hiding it in the consumer.

Gate: produce, partitioned consume, offset resume, reconnect, redaction, and cleanup pass against the Aspire Event Hubs emulator.

[Back to roadmap overview](#roadmap-overview)

## Phase 9: Add Azure SignalR Service

Status: ⛔ Blocked on a proven WebSocket transport and SignalR negotiation/framing contract.

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [Completed sync-first decision](completed/plan-archive.md#async-apis)

1. Select and prove maintained Perl HTTP negotiation and WebSocket dependencies with TLS, cancellation, backpressure, and reconnect support.
2. After the transport gate passes, add `Aspire.Hosting.Azure.SignalR` and `AddAzureSignalR("realtime").RunAsEmulator()`.
3. Define server/client scope, service mode, token handling, framing, reconnect, and bounded-message behavior.
4. Add isolated live tests for negotiate, connect, send, receive, reconnect, redaction, and shutdown.

Decision: use maintained WebSocket and JSON dependencies; do not hand-roll WebSocket framing. Start with one documented service mode and expand only from demonstrated use cases.

Gate: transport decision accepted and negotiate/connect/send/receive/reconnect behavior passes against the Aspire SignalR emulator without leaking access tokens.

[Back to roadmap overview](#roadmap-overview)

## Phase 10: Add Azure Data Explorer

Status: ⛔ Blocked until `Aspire.Hosting.Azure.Kusto` reaches a stable release, unless analytics becomes an explicit higher priority.

Plan links: [`plans/13-data-plane-service-coverage.md`](13-data-plane-service-coverage.md), [Completed paging contract](completed/plan-archive.md#paging-abstractions)

1. Recheck Aspire package stability and `RunAsEmulator()` APIs before editing AppHost.
2. Add Kustainer with a uniquely named read-write database and KQL creation script.
3. Define authentication, ingestion, parameterized query, result typing, continuation, and error contracts against reference clients.
4. Add focused unit and isolated live tests with deterministic database initialization and cleanup.

Decision: wait for a stable Aspire integration by default. Accept preview only through a recorded exception with pinned versions and an upgrade/removal plan.

Gate: a stable integration is available; database creation, ingestion, parameterized KQL query, paging, redaction, and cleanup pass against Kustainer.

[Back to roadmap overview](#roadmap-overview)

## Phase 11: Decide Azure Durable Task Scheduler Scope

Status: ⛔ Blocked because Aspire marks scheduler/task-hub APIs experimental (`ASPIREDURABLETASK001`) and does not currently include deployment support.

Plan links: [`plans/08-long-running-operations.md`](08-long-running-operations.md), [Completed harness contract](completed/plan-archive.md#aspire-friendly-test-harness-participation)

1. Decide whether Durable Task Scheduler belongs in the public Perl SDK, only in the Aspire harness, or outside project scope.
2. Require a concrete Perl worker/orchestration scenario before adopting the emulator.
3. Recheck API stability and deployment support; do not suppress the experimental warning without a recorded decision.
4. If accepted, add scheduler/task-hub resources and prove orchestration, replay, failure recovery, cancellation, dashboards, and cleanup.

Decision: default to deferred/out-of-scope until both a user scenario and stable Aspire surface exist. Harness-only adoption is preferable to publishing an unsupported SDK contract.

Gate: ownership is recorded and Aspire APIs are stable enough for the chosen scope; otherwise keep this phase blocked without delaying unrelated clients.

[Back to roadmap overview](#roadmap-overview)

## Phase 12: Harden The Developer Workflow

Status: 🟡 In progress. Targeted integration orchestration, CI results, setup,
and troubleshooting exist. Future telemetry and selected compatibility
increments remain open; they do not depend on unimplemented messaging clients.

Plan links: [`plans/10-distributed-tracing-hooks.md`](10-distributed-tracing-hooks.md), [Completed harness contract](completed/plan-archive.md#aspire-friendly-test-harness-participation), [Completed targeted-test migration](completed/plan-archive.md#targeted-aspire-integration-tests)

1. Maintain offline, Aspire emulator, and opt-in live test boundaries.
2. Maintain the Phase 5A `.slnx` as the single entry point for the local emulator-backed suite.
3. Publish standard .NET test results and redacted Aspire resource logs for CI; keep raw TAP available in each child resource's output.
4. Add seed and cleanup helpers for services with persistent state.
5. Document troubleshooting for emulator startup, port conflicts, and package restore.
6. Review the [`interoperability-roadmap.md`](interoperability-roadmap.md) and select the local, emulator-testable compatibility backlog required before cloud validation.
7. Implement or explicitly defer direct Table merge/replace upsert and the opt-in Queue Base64 policy; preserve raw Queue text as the default.
8. Add cross-language fixtures or harness hooks for every selected wire-format concern.

Exit criteria: another contributor can clone the repo, restore packages, start Aspire, and run the local live suite reliably; release-targeted local interoperability work has executable evidence or an explicit disposition.

[Back to roadmap overview](#roadmap-overview)

## Phase 13: Add Identity And Tackle Remote-Only Services

Plan links: [`auth-roadmap.md`](auth-roadmap/auth-roadmap.md), [`plans/03-identity-credentials.md`](03-identity-credentials.md), [`plans/04-default-credential-chain.md`](04-default-credential-chain.md), [`plans/05-interactive-user-credentials.md`](05-interactive-user-credentials.md), [`plans/15-management-plane-coverage.md`](15-management-plane-coverage.md), [Completed orchestration boundary](completed/plan-archive.md#native-aspire-application-model-integration)

Complete the three-part authentication portfolio in [`auth-roadmap.md`](auth-roadmap/auth-roadmap.md): preserve Shared Key request signing, add SAS delegation where the service supports it, and implement identity once through Core token contracts plus `Azure::SDK::Identity::*` providers. Back-apply the portfolio before using remote-only services as its first consumers. Keep cloud resources out of the default inner loop and add a hosting integration only when endpoint injection, credentials, cost control, and teardown are defined.

Precomputed account/service SAS consumption for Blob, Queue, and Table lands
earlier under the initial-release roadmap. Phase 13 builds on that input path;
it does not reopen the initial-release gate.

1. Preserve all existing Shared Key and App Configuration HMAC paths while adding live regression, key-rotation, policy-ordering, and redaction tests.
2. Extend the initial-release precomputed SAS input path with typed service and account SAS builders and stored access policy support selected in the auth roadmap.
3. Implement the service-neutral `TokenCredential`/`AccessToken` foundation and the accepted environment, client secret, managed identity, and workload identity credential subset.
4. Implement the documented default credential chain, provider exclusions, continuation rules, token caching, expiry skew, and redacted aggregate failures.
5. Add a Core Bearer token policy whose service client supplies the scope or audience and whose refresh runs inside the per-try boundary.
6. Add user-delegation SAS for each verified Storage service after both the Entra and SAS foundations exist.
7. Back-apply Entra and later SAS issuance capabilities to Blob, Queue, Table,
   App Configuration, and every eligible client completed in Phases 5-12;
   update the delayed-feature matrix even when a mode is not applicable.
8. Add `Aspire.Hosting.Azure.KeyVault` only when remote live tests are planned. There is no local Key Vault emulator.
9. Wire Entra testing across the service AppHosts with strict cost controls (see [Aspire AppHost Entra blueprint and cost estimates](auth-roadmap/auth-roadmap.md#aspire-apphost-entra-implementation-blueprint)):
   - In `AzureSdk:Target=emulator` (`dotnet test` / CI, $0), mock Entra OAuth 2.0, IMDS, and `401 WWW-Authenticate` CAE claims challenges via a local loopback HTTP stub resource; keep Azurite `--oauth basic` labeled header-wiring smoke only and validate `Target=live` Entra guards in `*AppHostConfigurationTests`.
   - In `AzureSdk:Target=live` (opt-in release gates), add an endpoint-only Entra auth mode (`perlsdklive*` URLs, masked Entra secret parameters or keyless CLI/OIDC/Managed Identity, `CertificateTrustScope.None`, no Shared Key injection) targeting Entra ID Free ($0), Storage GPv2 LRS (<$0.01/campaign), and App Configuration Free tier ($0). Never rely on Aspire default App Configuration provisioning (Standard ~$36/mo); expect **$0 to <$1/month** total with a $5/month budget alert and RG teardown after each campaign.
   - Define the same disposable-resource and cost-ceiling strategy for remote-only services (Key Vault pennies; Cosmos Free/Serverless $0–pennies; ephemeral Service Bus/Event Hubs deleted immediately) and add them to Phase 14 release gates.
10. Keep interactive credentials deferred unless a concrete delegated-user scenario enters scope, and keep every remote-only test out of the default inner loop.

Exit criteria: the Shared Key, SAS, and Entra offerings selected in the auth roadmap have explicit implementation results; all prior eligible clients have an explicit retrofit result; and cloud-only services have a validation path that does not slow local SDK development.

[Back to roadmap overview](#roadmap-overview)

## Phase 14: Validate Implemented Clients Against Live Azure Resources

Outcome: validate newly advertised service/auth pairs against Azure rather
than treating emulator compatibility as parity.

Status: 🟡 In progress as a recurring gate for future releases. The complete
first-release client/SAS/HMAC/snapshot/cleanup slice is maintainer-confirmed
done on 2026-11-06 in [initial-release Step 5](../initial-release-roadmap.md#5-validate-against-live-azure).
That confirmation is not a new test run. The rollout record below preserves
then-open intermediate observations, not current first-release blockers.

### Cross-Client Credential And Interoperability Gates

- [x] Add disposable live-Azure gates for the first-release clients, following secret injection, redaction, and teardown rules.
- [x] For the initial public release, run Shared Key regression gates for Blob,
   Queue, and Table.
- [x] For the initial public release, run independently generated account and
   service SAS gates for Blob, Queue, and Table through endpoint-plus-token,
   SAS-bearing URL, and `SharedAccessSignature` connection-string inputs. Include
   cross-consumption with at least one reference SDK.
- [ ] After the initial release, run generated SAS and stored access policy gates
   for each capability selected for v1.
- [ ] After the Entra foundation, run user-delegation SAS gates for each Storage
   service whose verified contract is selected for v1.
- [ ] Run one accepted Entra credential flow against Blob, Queue, Table, and every other eligible release client through `AzureSdk:Target=live` Entra AppHost wiring against real Entra ID Free ($0) and disposable `perlsdklive*` resources with Shared Key / local auth disabled (no mocked tokens or claims in `Target=live`; CAE `401 WWW-Authenticate` claims challenges remain verified in offline unit tests and `Target=emulator` loopback mocks unless a paid Entra ID P1 tenant is explicitly used).
- [ ] Validate each release-targeted concern in [`interoperability-roadmap.md`](interoperability-roadmap.md), including direct Table upsert and Queue encoding when implemented.
- [ ] Record Azure/Azurite, service-version, metadata casing, continuation, ETag, error-envelope, and authentication divergences by interoperability ID.
- [ ] Update the delayed-feature back-application matrix from live evidence rather than emulator inference.

### Historical First-Release Rollout Record

The following service notes predate the completion confirmation. For current
execution and cleanup instructions use the testing guide, not this history.

### Blob Storage Live Gate

Prove the release-candidate Blob client against Azure Storage and retain redacted evidence. Keep the shared disposable account for the subsequent Queue and Table tests; remove every billable resource and local credential after the Storage campaign completes. This validates the implemented Blob spike without closing unproved cross-SDK or release-wide authentication gates.

### Prepare The Disposable Resource

- [x] Create the dedicated `perl-azure-sdk-live` group and disposable
  `perlsdklivetest` General-purpose v2 account with Shared Key access and HTTPS.
  Reuse them for Queue and Table; do not provision another account per service.
- [x] Implement live-only `AddConnectionString("blobs", "BLOBS_CONNECTIONSTRING")`
  under `AzureSdk:Target=live`, without starting smoke resources automatically.
- [x] Keep a Blob-specific user-secret store and allow missing values to reach
  the dashboard's unresolved-parameter prompt. Pre-saving is optional.
- [x] Ask for the full **Azure Storage account connection string (Shared Key)**,
  identify **Access keys -> key1/key2 -> Connection string**, and reject a key
  alone, Blob URL, or SAS credentials. Validate configured and dashboard-resolved
  values before starting any consumer.
- [x] Keep normal Perl public CA trust in live mode without disabling TLS
  verification; leave emulator certificate behavior unchanged.

See [the live testing runbook](../guides/testing.md#live-azure-tests) for current commands,
secret-store keys, exact prompts, and the Queue/Table rollout. The superseded
`live-blob-connection-string` / `perl-live-blob-verify` names are not the
implemented workflow.

### Run And Record Validation

- [x] Explicitly run the Blob Shared Key, SAS, raw protocol, and wiring
  resources against the secret-provided live account. All exited 0 on 2026-10-30.
- [x] Confirm container creation, Block Blob upload/download, paging,
  conditional requests, deletion, Shared Key signing, and error-envelope parsing.
- [x] Review redacted output and corroborate server-side transactions in Azure
  portal. Obtain user visual approval of one retained seed Blob, then remove
  the temporary visual-probe registration and its tests.
- [ ] Confirm host-style endpoints with an empty `endpoint_path`, Azure acceptance of `x-ms-version` `2025-11-05`, ETag and Last-Modified formatting, `Encoded="true"` names, and 404/409/412 response shapes.
- [x] Record the verified Blob results in the live guide and initial-release
  tracker, without an account key, connection string, SAS, or Authorization header.
- [ ] Capture sanitized responses under `local/protocol-capture/captures/` when
  needed to document divergences; do not infer unmeasured formats from metrics.
- [ ] Document every Azure/Azurite divergence and replace synthetic fixtures only when the Azure capture is sanitized and stable.

### Tear Down

- [ ] Stop each AppHost after its own run; retain the account for the remaining
  Storage tests.
- [ ] After all Storage tests, delete the disposable resource group in the Azure
  portal and verify deletion. Storage accounts have no stopped state.
- [ ] Remove `ConnectionStrings:blobs`, `ConnectionStrings:queues`, and
  `ConnectionStrings:tables` from their respective AppHost user-secret stores,
  plus injected environment values.
- [ ] Confirm no live account, retained visual sample, validation resource, raw
  capture, or local secret remains.

### Queue Then Table Live Gates

- [x] Share the proven Storage prompt, secret loading, late safety validation,
  and Perl CA trust instead of duplicating the Blob implementation.
- [x] Add Queue live mode with a Queue-specific secret store, explicit-start
  Shared Key/SAS/no-Azure wiring resources, HTTPS-only SAS expectations, and
  reported cleanup; leave captures/examples emulator-only.
- [x] Capture the failed Queue Azure listing/deletion checks and stop the
  AppHost. Correct empty-root Shared Key signing and the SAS conditional-delete
  oracle; pass 34 focused Perl tests/subtests and all 21 normal Queue cases
  against Azurite without live credentials.
- [x] Record the user's **2026-10-31** confirmation of successful Queue Azure
  smoke tests, automatic test cleanup, and the retained-message visual check.
  Remove the temporary visual resource/script/configuration-test changes,
  keeping reusable live mode and fixes. All three Azurite integration cases
  and seven affected configuration cases passed after removal.
- [x] Port Table through the same exact Shared Key prompt, safety/trust helper,
  and explicit-start wiring/lifecycle/SAS consumers. Add the independent Table
  secret store; keep defaults and the old probe/capture/example emulator-only.
- [x] Add Table's required JSON DELETE header and exact regression, separate
  real DELETE acceptance from missing-target checks, and report exact live
  `TableBeingDeleted` cleanup as pending. Preserve HTTPS-only SAS emulator
  denial and add live service-SAS transaction coverage for INT-016.
- [x] Pass 21 Table xUnit cases (three Azurite integrations), 60 focused Perl
  tests/subtests, 17 offline visual checks, eight mocked cleanup checks, and
  six synthetic no-Azure wiring assertions. All Azure-writing consumers stayed
  unstarted; stop the synthetic helper AppHost.
- [x] Add a temporary live-only visual resource retaining one unique table
  and one entity for portal inspection, without changing normal test cleanup.
- [x] Record the user's Table live/visual confirmation and that the retained
  table existed. Keep independently captured protocol/interoperability evidence
  distinct from this user confirmation.
- [x] Remove temporary script/registration/configuration expectations and rerun
  all 21 Table emulator/configuration cases; they also passed after Aspire 17.
- [ ] Confirm manual sample deletion and final Storage teardown.

The checklist above separates user-confirmed Queue and Table Azure results
from emulator reruns; see the [Queue](../guides/testing.md#queue-storage)
and [Table](../guides/testing.md#table-storage) runbooks. Retained
sample deletion is not confirmed; final sample/account/group/secret teardown
and independent SAS evidence remain open.

### Storage Acceptance Rerun

The earlier Storage visual approvals remain historical evidence. Temporary
probes are restored at the user's request to repeat acceptance after the shared
transport change; existing live CRUD/SAS tests were not removed.

- [x] Restore live-only explicit-start Blob/Queue/Table retained-evidence probes
  on `perlsdklivetest`, with existing shared credential/trust/late validation and
  no changes to normal cleanup or emulator-only automated execution.
- [x] Pass all 91 .NET cases and every Perl layer: 316 tests/subtests across
  48 files, including 24 actual visual-script retention/safety checks.
- [ ] User reruns normal live resources, then approves new retained Blob file,
  Queue message, and Table entity in the portal.
- [ ] Delete only logged retained resources; remove temporary scripts,
  registrations, tooling fixture, and configuration expectations before commit.
  Restore consumer counts from five/four/four to four/three/three.
  Keep final account/group/secret teardown separate.

See [restored Storage acceptance instructions](../guides/testing.md#apphost-runbook).

### App Configuration Live Gate

- [x] Add the exact full read-write `Endpoint;Id;Secret` dashboard prompt,
  separate App Configuration secret store, early/late disposable public HTTPS
  guards, and live-only normal Perl CA trust through shared mechanics.
- [x] Keep wiring/CRUD explicit-start; preserve emulator tools/commands and
  inherited-alias isolation. Honor Azure page boundaries without requiring a
  synthetic token for two keys; keep normal cleanup checked and reported.
- [x] Pass 21 App Configuration cases, 21 Table cases, and 32 Blob/Queue
  configuration cases after the Aspire 17 upgrade (74 total), plus 86 focused
  Perl tests/subtests, 21 offline live-CRUD assertions, and six synthetic
  no-Azure wiring assertions. Keep Azure CRUD unstarted during preparation.
- [x] Capture successful actual wiring and CRUD exit 255 before its first
  assertion; stop the failed AppHost. The opaque Core error and cleanup warning
  initially revealed no cause; the diagnostic rerun identified HTTP 599 from
  HTTP::Tiny rejecting an explicit signing `Host` before request transmission.
- [x] Add bounded credential-redacted typed-error diagnostics, with HTTP 599
  transport detail, and a temporary explicit-start retained visual key-value
  probe. Preserve expected caught errors, normal cleanup, and emulator defaults.
  Pass 21 App Configuration .NET cases and 60 focused Perl tests/subtests,
  including the actual visual script and no-cleanup/unsafe-target checks.
  Resolve stable Testing source mapping while preserving preview runtime versions.
- [x] Fix Host signing/transport compatibility: sign canonical wire authority,
  retain logical signing headers, and remove only the matching backend override;
  reject mismatches without disabling TLS. Pass 64 focused Perl tests/subtests,
  including real HTTP::Tiny header preparation and wire signatures for six
  host/port variants, plus five default emulator integrations.
- [ ] Rerun CRUD/HMAC against a disposable Azure App Configuration store using
  its read-write access-key connection string; inspect redacted output/cleanup
  after the Host fix. The AppHost was stopped when automatic live verification
  was attempted; manual restart is required. Offline passes do not prove Azure success.
- [ ] After CRUD passes, approve the retained key/label in Configuration explorer,
  delete that exact entry, and remove temporary probe code/configuration
  expectations before commit.
- [ ] Prove real Azure multi-page listing and snapshot lifecycle separately.
- [ ] Delete the store/group and remove credentials after all App Configuration
  gates; do not infer teardown from deletion of individual key-values.

See [App Configuration run instructions](../guides/testing.md#app-configuration).

### Phase 14 Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Provisioning | Manually create one disposable resource group and Storage account in the Azure portal | Provision the account from the Blob project AppHost | Manual creation keeps a rare release gate explicit and prevents an ordinary local run from provisioning billable infrastructure. Revisit when repetition becomes error-prone. |
| Secret storage | Exact masked dashboard prompt with optional per-AppHost user-secret persistence | Preloaded process-level environment variable or mandatory pre-saving | The live-verified interactive path needs no pre-saving; all supported paths keep credentials outside source and command arguments. |
| Trigger | Manual, opt-in release gate | CI on every commit | CI would require durable cloud credentials and create ongoing cost for a gate intended to confirm emulator parity before release. |
| Cleanup | Retain `perlsdklivetest` across Blob -> Queue -> Table, then delete the group and remove all service secrets | New account and immediate deletion per service | Reuse is the selected campaign policy; unique service-level names and checked cleanup isolate runs. Retention still incurs idle cost and does not close final teardown. |
| Queue root signing | Canonicalize an omitted HTTP path as `/` in the signer | Require callers to add a trailing slash to public endpoints | Policy normalization preserves URI inputs and emulator paths while matching the actual HTTP request; exact-string tests cover both root forms. |
| Queue absence checks | Require HTTP 204 for deletion, then test `if_exists` on a unique never-created queue | Re-delete immediately or sleep before repeating | `if_exists` suppresses absence, not successful responses; asynchronous deletion makes the original timing assumption unreliable. |
| App Configuration live credential | Own disposable store and full read-write `Endpoint;Id;Secret` connection string | Storage keys, read-only access keys, or endpoint-only Entra provisioning | The current client signs HMAC requests and CRUD needs write/delete permission; shared prompt/trust mechanics must not conflate credential types |
| Entra AppHost mock vs live claims | Mock Entra OAuth 2.0, IMDS, and `401 WWW-Authenticate` CAE claims in `Target=emulator` (`dotnet test`, $0); use real Entra ID Free + real Azure RBAC in `Target=live` with zero mocking | Call real Entra during CI `dotnet test`, or rely on mocked claims / Azurite `--oauth basic` as live RBAC proof | Aspire has no Entra emulator; Azurite/App Config emulators do not enforce Entra signatures or RBAC. Keeping CAE claims mocked in `Target=emulator` also avoids Entra ID P1 (~$6/user/mo) licensing while `Target=live` proves real Entra RBAC on Entra ID Free ($0). |
| Entra live tier and cost ceiling | Manually created disposable `perlsdklive*` Free-tier App Configuration ($0) + GPv2 LRS Storage (<$0.01) + $0 GitHub Actions OIDC / Container Apps Consumption, with RG deletion and a $5/mo budget alert | Aspire default `AddAzureAppConfiguration()` provisioning (Standard ~$36/mo) or always-on IMDS VMs (~$8–$30/mo) | Expected total stays $0 to <$1/month for the four current services; full per-service estimates live in [`auth-roadmap.md`](auth-roadmap/auth-roadmap.md#expected-cost-estimates-and-guardrails). |
| App Configuration paging | Emulator forces continuation; live smoke respects actual service pages | Require continuation for a two-key Azure result | A small result may fit one page; actual multi-page Azure proof and snapshots remain independent gates |
| Table deletion | Require JSON DELETE content type, check a distinct missing table, and report exact live `TableBeingDeleted` cleanup state | Immediate repeated DELETE, arbitrary waits, or broad 409 suppression | Azure deletion is asynchronous; accepted or pending cleanup is not immediate physical absence, and unrelated errors must remain failures. |

Gate: the Blob protocol verifier and every other implemented client's service-specific verifier pass against Azure; redacted evidence and divergence notes are recorded; every disposable resource is deleted; every local secret is removed.

[Back to roadmap overview](#roadmap-overview)

## Phase 15: Publish Azure SDK v1.0 To CPAN

- [ ] Confirm Phase 14's live-Azure gates are complete for every implemented client.
- [ ] Require every entry in [`delayed-implementation-features.md`](delayed-implementation-features.md) to state `v1`, `post-v1`, or `out of scope`, with no unowned release-targeted item.
- [ ] Confirm every open [`interoperability-roadmap.md`](interoperability-roadmap.md) concern is accurately represented in README/POD compatibility claims and release notes.
- [ ] Confirm the back-application matrix has a result for every shared feature and previously implemented eligible client.
- [ ] Freeze the public API and update `Azure::SDK` to CPAN version `1.000`.
- [ ] Add the matching `1.000` release entry to `Changes` and verify release metadata.
- [ ] Run the complete unit, smoke, local-live, and distribution test gates.
- [ ] Run the `Perl: Build CPAN Release` task and inspect the generated archive for expected modules, tests, metadata, and exclusions.
- [ ] Follow [`guides/publish-to-cpan.md`](../guides/publish-to-cpan.md) to upload through PAUSE without storing credentials in the repository or shell history.
- [ ] Confirm PAUSE indexing and the MetaCPAN release, then tag the exact accepted distribution version consistently with the publication guide.

Gate: `Azure-SDK-1.000` is indexed successfully on CPAN/MetaCPAN and the repository tag identifies the exact accepted source.

[Back to roadmap overview](#roadmap-overview)

## Immediate Next Steps

Phases 0 through 5A are complete for their declared emulator-backed slices.
App Configuration's remaining reference-SDK breadth is explicitly tracked in
the interoperability and delayed-feature registers rather than hidden inside
the completed phase.

1. Preserve the completed test audit, scope freeze, clean builds, and confirmed live/documentation gates; do not treat historical counts as new runs.
2. Execute the remaining CPAN trial, stable publication, and observation steps in [`initial-release-roadmap.md`](../initial-release-roadmap.md).
3. Keep HTTP Shared Key hardening and future auth/parity work explicitly owned without inventing completion or expanding the frozen release.
4. Choose the next service after initial-release feedback; Cosmos DB is viable, while Service Bus remains blocked on a maintained Perl AMQP 1.0 transport.

## Priority Stack

1. ✅ Package restore and AppHost wiring
2. ✅ Perl script resource execution
3. ✅ Storage emulator smoke test
4. ✅ Seed fixture and secret redaction contract
5. ✅ Shared SDK core (`Azure::SDK::Core`)
6. ✅ Blob Storage client (`Azure::SDK::Storage::Blobs`)
7. ✅ Queue Storage client
8. ✅ Table Storage client
9. ✅ Azure App Configuration client
10. 🟡 Initial public CPAN release gates
11. ⬜ Cosmos DB for NoSQL client after release feedback
12. ⛔ AMQP 1.0 transport decision, then Service Bus
13. ⛔ Event Hubs
14. ⛔ WebSocket/negotiation decision, then SignalR
15. ⛔ Preview/experimental gates for Data Explorer and Durable Task Scheduler
16. ⬜ Remote-only service strategy

## Risks And Mitigations

| Risk | Mitigation |
| --- | --- |
| Hosting package/API changes | Keep AppHost SDK and central versions aligned; verify supported APIs before edits |
| `packageSourceMapping` routes a package to the wrong feed | Preserve explicit trusted sources and validate restore; no dedicated local feed is currently required |
| The harness tries to support too many services too early | Require a working Blob Storage slice before opening more service fronts |
| Emulator behavior diverges from the real service | Keep emulator-backed tests for the inner loop and add cloud validation later |
| Perl API design drifts away from Azure SDK consistency | Use Blob Storage as the reference service and apply the same client conventions everywhere |

## Decision Gates

Make these decisions explicitly before expanding scope:

1. ✅ Final Perl namespace structure — `Azure::SDK` root plus the `Azure::SDK::Core::*` class tree; all core modules use Perl's core `class` feature on 5.42+.
2. ✅ Core transport dependency choice — `HTTP::Tiny` behind the `Azure::SDK::Core::Transport` interface, with `verify_SSL => 1` and `IO::Socket::SSL` for live HTTPS; the transport is injectable for tests.
3. ✅ Exception model and diagnostics format — non-success responses normalize into `Azure::SDK::Core::Error` (status/code/message/raw body, JSON and Blob XML envelopes); diagnostics emit a redaction-safe request-id-correlated log line.
4. ✅ Published Perl hosting integration and trusted feeds are used; no dedicated local bootstrap feed is required.
5. ✅ Initial `0.x` scope — Core, Blob, Queue, Table, and App Configuration; Cosmos DB and Service Bus are post-release candidates, with Service Bus still blocked on AMQP 1.0 transport evidence.
6. Which delayed and interoperability entries target v1, post-v1, or remain out of scope, including an explicit retrofit result for every shared feature.

### Things Found During Development

Issues (mostly SAST findings) surfaced during Phase 2 that were triaged and remediated in-place, kept here rather than in the phase steps above because they are incidental findings rather than planned work.

1. **CWE-93 / CWE-20 (HTTP input validation) ✅ Done.** `Azure::SDK::Core::Request` rejects an HTTP `method` containing anything other than `A-Z` after upcasing and rejects a `url` (constructor and `set_url`) containing control characters (`\x00-\x20`, `\x7f`, including embedded CR/LF). `Azure::SDK::Core::Headers` rejects all C0 controls except HTAB plus DEL in field values, matching RFC 9110 instead of checking only CR/LF. Covered by cases in `tests/unit/core-request-response.t`.

   **Resolved SAS slice; optional Core follow-up.** `URI` is already a runtime
   dependency and `Credential::Sas` already parses/binds endpoints with it.
   Raw SAS/query bytes deliberately survive merging so existing signatures and
   encoded values are not rewritten. Do not replace that with `query_form`
   merely for stylistic consistency. Authentication Step 3 is complete.
   A broader `Core::Request` URL-validation refactor needs its own demonstrated
   case and compatibility tests; it is not an outstanding initial-release task.

2. **CWE-338 (use of cryptographically weak PRNG) ✅ Done.** `Azure::SDK::Core::Policy::Diagnostics::_default_request_id` builds a UUID-shaped value with Perl's non-cryptographic `rand`. Not a real vulnerability in context — the value only becomes `x-ms-client-request-id`, a correlation id, never a token, key, nonce, or anti-CSRF value, so predictability has no security impact. It is flagged only because "`rand` for a UUID" is a standard SAST trigger. Remediated by documenting intent (a comment on `_default_request_id` plus the `id_generator` POD) rather than adding a CSPRNG dependency for a non-security value; the existing `id_generator` constructor param is already an injection seam if a caller ever needs an unguessable id.

   **Follow-up (not yet done):** if the repo ever gains a genuine need to generate UUIDs elsewhere (for example a real token, nonce, or key) and pulls in a CSPRNG-backed dependency such as `Crypt::URandom` or `UUID::Tiny` for that need, revisit `_default_request_id` and swap the default `id_generator` over to it — the request id can safely piggyback on that dependency at that point instead of staying on `rand`.

3. **CWE-522 / CWE-312 / CWE-200 (insufficiently protected credentials) ✅ Done (Option C).** Secret credential fields were exposed through public `:reader` accessors and held as plaintext scalars, so any caller could read them (`$cred->account_key` / `$cred->token`) and a casual `Dumper`/`warn`/crash dump could print them. Introduced `Azure::SDK::Core::SecretString`, an opaque wrapper whose raw value is only reachable through an explicit `reveal` method; it stringifies to `[REDACTED]`, is always boolean-true, and (being a core `class` object) is opaque to `Data::Dumper`. `Credential::SharedKey`, `Credential::StaticToken`, and `Credential::Sas` now validate the raw secret, wrap it in a `SecretString`, drop the `:reader` on the secret field (keeping it on non-secret `account_name`), and call `reveal` internally when signing/authenticating. Covered by `tests/unit/core-secretstring.t` plus new redaction/no-reader regression subtests in `tests/unit/core-credential.t`.

   **Future identity constraint:** [plan 03](03-identity-credentials.md) owns
   protecting acquired tokens, client secrets, and certificate passwords with
   `SecretString` and explicit `reveal`. Any persistence needs an explicit
   serialization policy. Opaque wrappers and destruction do not guarantee
   reliable zeroization of Perl scalar copies.

   **Research later:** the `Dumper` opacity of core `class` objects means `Data::Dumper` emits a `cannot handle ref type 16` warning when it hits a `SecretString`/credential, so the new regression tests localize `$SIG{__WARN__}` to silence that expected noise around the `Dumper` assertions (`tests/unit/core-secretstring.t`, `tests/unit/core-credential.t`). Confirm whether silencing warnings this way is acceptable against idiomatic Perl testing standards, or whether a cleaner approach (for example asserting the warning via `Test::Warnings`/`warnings_like`, or avoiding `Data::Dumper` entirely in favor of a purpose-built "does not leak" probe) is preferred.

4. **CWE-532 / CWE-209 / CWE-117 (sensitive/untrusted data in error objects and logs) ✅ Done (Option B + D + A).** `Azure::SDK::Core::Error` carried the raw, server-supplied `body` and `message` and advertised `as_hashref` as "suitable for logging". The core never logs the body itself, but a caller that logged `as_hashref->{body}`/`{message}` verbatim could echo sensitive content (CWE-532/CWE-209) or forge/split log lines via embedded CR/LF (CWE-117). This is a distinct surface from the CWE-522 work above — `SecretString` protects credential secrets the SDK *holds*, whereas this is untrusted data the server *returns* — so it still needed fixing. Added `log_safe` (Option B), which returns the `as_hashref` shape with `message`/`code`/`body` sanitized (runs of control chars, including CR/LF, collapsed to a single space); made `to_string` sanitize inline so its documented single-line contract holds; capped the stored `body` at `max_body_bytes` (16 KiB default, `0` disables) at construction with a `...[truncated]` marker (Option D, also bounding the CWE-770-style huge-error-body blowup); and documented `message`/`code`/`body` as untrusted with `as_hashref` no longer described as log-safe (Option A). Covered by new subtests in `tests/unit/core-error.t`. Deliberately avoided Option C (sanitize/truncate `message`/`body` at construction) so programmatic consumers keep the exact raw bytes for re-parsing and debugging.

   **Follow-ups (not yet done):**

   - Existing diagnostics are implemented. Future structured events in
     [plan 09](09-structured-diagnostics-logging-telemetry.md) must preserve
     `log_safe`/single-line rendering rather than log untrusted `as_hashref`
     values. Reassess body bounds only from real payload evidence.
   - Keep `to_string` single-line for logging compatibility; raw programmatic
     data and log-safe rendering are intentionally different contracts.

[Back to roadmap overview](#roadmap-overview)

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-24 09:45:00 -06:00` | Added Entra AppHost integration guidance (`Target=emulator` loopback mock Entra/IMDS/CAE stub vs `Target=live` real Entra/RBAC endpoint-only mode) and cost estimates/guardrails to Phases 13 and 14, linked to `auth-roadmap/auth-roadmap.md`. |
| `2026-12-13 00:16:45 -06:00` | Aligned the Phase 13 identity boundary with Step 2.1: Core owns token contracts and `Azure::SDK::Identity::*` owns providers. |