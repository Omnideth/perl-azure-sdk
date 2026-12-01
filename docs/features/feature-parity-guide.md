# Feature parity guide for Perl Azure::SDK

This guide compares the repository baseline audited on 2026-11-06 with dated
cross-SDK research. External comparisons below were not revalidated in this audit:

- [Azure SDK for Rust](https://github.com/Azure/azure-sdk-for-rust)
- [Azure SDK for Python](https://github.com/Azure/azure-sdk-for-python)
- [Azure SDK for .NET](https://github.com/Azure/azure-sdk-for-net)

## Current Perl baseline

The repo exposes Core, Blob, Queue, Table, and App Configuration clients,
hand-written models/serializers, examples, and packaging. Offline `prove`
tests, Aspire-managed emulator tests, manual workflows, and opt-in Azure
validation have distinct roles; Azurite tests are not live-Azure evidence.
The maintainer confirmed the
[initial-release live gate](../initial-release-roadmap.md#5-validate-against-live-azure)
complete on 2026-11-06. See the [architecture guide](../guides/architecture.md)
and [plan index](../plans/roadmap.md) for implemented boundaries and remaining owners.

The tables below distinguish between:

- **Perl today**: what is present in this repo right now
- **Perl feasible?**: whether Perl can realistically support the feature
- **Blocker type**: whether the gap is a pure implementation gap or a language/framework-level limitation

Rows still marked "No" under **Perl today** reflect work that has not started, not work believed impossible.

The planned runtime baseline is 64-bit Perl 5.42.x and newer. New implementation docs assume `use v5.36;`, stable signatures, and selective use of Perl's core `class` feature for SDK request, response, credential, policy, and generated model objects.

## Capability matrix

| Capability | Rust | Python | .NET | Perl today | Perl feasible? | Blocker type | Notes for Perl |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Shared core pipeline (HTTP, retries, request options, errors) | Yes | Yes | Yes | Yes | Yes | Implemented baseline | Core owns injectable transport, retries, options, auth hooks, and normalized errors. |
| Custom per-request/per-try policies or middleware | Yes | Yes | Yes | Yes | Yes | Implemented baseline | Ordered per-call/per-try policies and built-ins exist. |
| Azure Identity / Entra token credentials | Partial | Yes | Yes | No | Yes | Implementation gap | Perl can support client secret, client certificate, managed identity, and workload identity. |
| Default credential chain for local + hosted auth | Partial | Yes | Yes | No | Yes | Implementation gap | Rust currently emphasizes `DeveloperToolsCredential`; Python and .NET expose broader `DefaultAzureCredential` flows. Perl can do the same with env, managed identity, CLI, and developer-tool providers. |
| Interactive user credentials (browser, device code, on-behalf-of) | Limited | Yes | Yes | No | Partial | Ecosystem gap | Perl can implement device code and browser flows, but the developer UX will be less polished than Python/.NET unless extra tooling is built. |
| Async APIs | Yes | Yes | Yes | No | Yes | Ecosystem/design gap | Perl has async options, but no single dominant runtime. Pick one model early or keep a sync-first surface with async later. |
| Paging abstractions | Yes | Yes | Yes | Yes | Yes | Implemented baseline | Generic Page/Pager handles lazy traversal, continuation/resume, and cycles across current clients. |
| Long-running operation polling | Yes | Yes | Yes | Partial | Yes | Implementation gap | Snapshot operation polling exists; generic Core/ARM strategies and resume remain in plan 08. |
| Structured diagnostics, logging, telemetry | Yes | Yes | Yes | Partial | Yes | Implementation/ecosystem gap | IDs, user-agent, logger callback, and query redaction exist; richer events/options remain in plan 09. |
| Distributed tracing hooks | Partial | Yes | Yes | No | Partial | Ecosystem gap | Feasible through OpenTelemetry-style spans, but Perl will need careful dependency selection and manual plumbing. |
| Strongly-typed generated models | Yes | Partial | Yes | No | Yes | Design/tooling gap | Perl can generate core `class` models from OpenAPI, but dynamic typing means fewer compiler-enforced guarantees than Rust/.NET. |
| Broad data-plane service coverage | Limited | Broad | Broad | Partial | Yes | Scope gap | Blob, Queue, Table, and App Configuration exist; select further services from demand and protocol feasibility. |
| Broad management-plane coverage | Limited | Broad | Broad | No | Yes | Scope gap | Feasible, but likely not a first milestone for Perl. Management-plane clients multiply codegen, versioning, and auth complexity. |
| First-party examples and package-per-service layout | Yes | Yes | Yes | Partial | Yes | Conditional packaging decision | Examples/POD and one Azure-SDK distribution exist under Azure::SDK::*; future splitting is optional, not a first-release gap. |
| Native Aspire application model integration | No | No | Yes | Non-goal | Partial | Resolved architecture decision | .NET owns AppHosts; Perl remains a workload. This does not claim native Perl orchestration. |
| Aspire-friendly local test harness participation | Indirect | Indirect | Yes | Yes | Yes | Implemented baseline | Service-scoped AppHosts/xUnit execute Perl behavioral tests; SDK tracing is separate future work. |

## What each SDK suggests for Perl

### Rust

Rust is the smallest and most selective of the three comparison targets, but it has a strong shape for a modern SDK:

- `azure_core` explicitly documents shared client options, paging (`Pager<T>`), long-running operations (`Poller<T>`), custom HTTP policies, and replaceable HTTP/runtime components.
- `azure_identity` is already capable enough for developer tools, managed identity, workload identity, and service principal scenarios.
- Service coverage is still narrower than Python and .NET, which makes Rust a good comparison point for a pragmatic, staged Perl rollout rather than a "boil the ocean" port.

**Takeaway for Perl:** use a strong Core and bounded service milestones. Identity
is a future owner, not a retroactive blocker for the Shared Key/SAS first release.

### Python

Python demonstrates what a high-coverage, dynamic-language Azure SDK looks like:

- `azure-core` centralizes retries, logging, request hooks, transport selection, and async support.
- `azure-identity` provides broad credential coverage, async variants, managed identity, workload identity, token caching, and a polished `DefaultAzureCredential`.
- The repo's `/sdk` tree is very broad, including both data-plane and management-plane libraries.

**Takeaway for Perl:** Python is the best model for package layout and dynamic-language ergonomics. If Perl stays dynamic rather than trying to emulate Rust/.NET type systems, Python is the closest design neighbor.

### .NET

.NET is the most complete reference implementation for both SDK maturity and the Aspire-centered harness story:

- The repo documents broad client and management package sets built on `Azure.Core` and `Azure.Identity`.
- `.NET` has the strongest developer-tool integration and the most complete identity surface.
- The repo also contains Azure provisioning material that references the Aspire dashboard, making .NET the natural place to host the test harness AppHost.

**Takeaway for Perl:** use .NET for orchestration and observability, not as a direct API design template everywhere. Let the Aspire AppHost be .NET-native while Perl focuses on Azure client correctness.

## Blob storage deep dive

This section preserves July 2026 research on the Phase 3 Blob protocol slice,
not the complete current client/test inventory. External `main` findings and
small test-count examples are historical and cited for rechecking. Current
ownership and run instructions are in the
[testing guide](../guides/testing.md#test-ownership-and-duplication).

### How each SDK decomposes the problem

| Concern | .NET | Python | Rust | Perl today |
| --- | --- | --- | --- | --- |
| Connection string | `StorageConnectionString`, an **internal** class with `Parse`, `TryParse`, and `ToString(bool exportSecrets)` (`sdk/storage/Azure.Storage.Common/src/Shared/StorageConnectionString.cs`) | `parse_connection_str()`, a **function** returning `(primary, secondary, credential)` (`azure/storage/blob/_shared/base_client.py`) | Not present in the blob crate; clients take an `endpoint: Url` plus a credential | `ConnectionString` class with `parse` and redacting `to_string` |
| URI construction | `BlobUriBuilder`, a **public mutable builder** that both parses and rebuilds (`Azure.Storage.Blobs/src/BlobUriBuilder.cs`) | No dedicated type; `StorageAccountHostsMixin` plus per-client `_format_url` and `quote()` | No dedicated type; generated clients format paths onto a `Url` | `Uri` class, builds and parses |
| Blob item model | Code-generated from the Storage spec | Code-generated into `_generated/models` | Code-generated into `src/generated/models/models.rs` | Hand-written `BlobItem` |
| Page model | `Page<T>` / `Pageable<T>` / `AsyncPageable<T>` in **Azure.Core** | `ItemPaged` / `AsyncItemPaged` in **azure-core** | `Pager<T>` in **azure_core** | `Azure::SDK::Core::Page`, subclassed by `BlobPage` |
| XML parsing | Generated serializers over `System.Xml.Linq` | Generated deserializers | `quick-xml` via `azure_core` | Hand-written `Serializer` over `XML::LibXML` |

Two structural observations follow from this table.

First, **none of the three hand-writes model, page, or XML serialization code for Blobs.** Those come from code generation against the Storage TypeSpec/Swagger definition. Our `BlobItem`, `BlobPage`, and `Serializer` occupy the space they fill with generated code. The two pieces every SDK *does* hand-write are the connection string parser and the URI handling, which is exactly where `ConnectionString` and `Uri` sit. So the decomposition is sound, but three of our five modules are standing in for a code generator, and that is the part most likely to drift as service coverage grows.

Second, **paging is a core-level abstraction in all three SDKs, not a service-level one.** `BlobPage` originally lived in the Blob namespace. It now subclasses `Azure::SDK::Core::Page`, which owns the items and the continuation token, so the next service to add a list operation inherits that behavior. The Blob-facing `next_marker` name survives as a reader alias, since the REST API calls the element `NextMarker`.

**Takeaway for Perl:** the two things worth hand-writing are the connection string parser and the URI handling. Everything else in this list is a stand-in for code generation, and should be kept as small as the consuming code allows.

### Emulator and path-style URLs

All three SDKs contain explicit handling for the case this repo hit in Phase 3 Step 1, where the account name is a path segment rather than a subdomain:

- .NET sets `_isPathStyleUri` when `uri.IsHostIPEndPointStyle()` and then parses the account out of the leading path segment; when rebuilding it re-appends the account only for path-style URIs.
- Python sets `_is_localhost` when the netloc starts with `localhost` or `127.0.0.1`, then takes `account_name` from `parsed_url.path.strip("/")`.
- .NET's test suite covers this directly, including `http://127.0.0.1:10000/devstoreaccount1`, `http://docker_container:10000/devstoreaccount1`, and `http://azure-storage-emulator-azurite:10000/devstoreaccount1`.

Our `endpoint_path` field solves the same problem without the heuristic, and this is one of the few places where the Perl design is arguably cleaner than the reference SDKs.

The reason .NET and Python need a heuristic is that both expose `AccountName` as a property, so they must decide *where the account name lives* — subdomain or leading path segment. That decision cannot be made reliably from a URL alone, which is why .NET's rule is "IP address, or a domain with a port that the local emulator uses," and why Python's is a literal `localhost`/`127.0.0.1` prefix check. Both misclassify a custom emulator hostname.

We never extract the account name from the URL; it comes from the connection string, where it is unambiguous. `Uri` only has to *preserve* whatever path prefix the endpoint carries, so it needs no notion of path style at all. `ADJUST` derives `endpoint_path` from any endpoint, with or without a connection string:

| Endpoint | Derived `endpoint_path` | Canonical path for `cont/b.txt` |
| --- | --- | --- |
| `http://127.0.0.1:58354/devstoreaccount1` | `/devstoreaccount1` | `/devstoreaccount1/cont/b.txt` |
| `https://myacct.blob.core.windows.net` | empty | `/cont/b.txt` |
| `http://azurite:10000/devstoreaccount1` | `/devstoreaccount1` | `/devstoreaccount1/cont/b.txt` |
| `http://docker_container:10000/devstoreaccount1/` | `/devstoreaccount1` | `/devstoreaccount1/cont/b.txt` |

The last two rows are the container hostnames .NET needs `IsHostIPEndPointStyle()` to special-case. They work here because no classification happens.

`endpoint_path` is a derived reader, not a constructor parameter. There is no way to supply one, so the path that shared-key signing canonicalizes and the path that goes on the request line cannot be made to disagree.

**Takeaway for Perl:** separating "where does the account name come from" from "what path prefix must be preserved" removes a heuristic that both reference SDKs still carry. Keep them separate.

### How each SDK tests this

| Aspect | .NET | Python | Rust | Perl today |
| --- | --- | --- | --- | --- |
| Framework | NUnit + `Azure.Core.TestFramework` | pytest + `devtools_testutils` | `azure_core_test` | `Test::More` + `prove` |
| Record and replay | Test proxy, `[RecordedTest]`, `RecordedTestMode` | Test proxy, `@BlobPreparer` | Test proxy, `#[recorded::test]` | None |
| Opt-in integration marker | `[LiveOnly]` | live-test-only marks | `#[recorded::test(live)]` | `ASPIRE_INTEGRATION_TESTS=1` for local Aspire gates; cloud gates remain separate |
| Service-version matrix | Every fixture is parameterized by `BlobClientOptions.ServiceVersion` | `api_version` kwarg | — | Single pinned version |
| Dedicated URI test file | `BlobUriBuilderTests.cs`, roughly 30 cases | Spread through `test_blob_client.py` | — | 4 subtests, including a 10-name round-trip table |
| Dedicated connection-string test file | `StorageConnectionStringTests.cs`, roughly 20 cases | Table-driven malformed-input cases | — | 3 subtests |

The dominant .NET pattern is a **round trip**: parse a URI into `BlobUriBuilder`, rebuild it, and assert the result equals the original. That single assertion shape covers ports, SAS, snapshots, version IDs, IPv6 and dual-stack account suffixes, CNAMEs, malformed subdomains, and non-ASCII names in both encoded (`%E6%96%91%E9%BB%9E`) and literal (`斑點`) form. `Uri` now supports the same shape through its `parse` method, and the unit suite round-trips ten names covering multi-byte UTF-8, reserved characters, and every slash arrangement.

Rust organizes tests one file per client surface: `blob_client.rs`, `block_blob_client.rs`, `blob_container_client.rs`, `blob_service_client.rs`, `append_blob_client.rs`, `page_blob_client.rs`, plus cross-cutting files for `blob_sas.rs`, `blob_cpk.rs`, `blob_conditional_headers.rs`, `blob_client_versioning.rs`, `blob_client_snapshot.rs`, `pipeline.rs`, and `streaming.rs`.

### Where our coverage is stronger

- **Hostile XML.** Our `serializer refuses hostile XML` subtest covers external entity expansion, billion-laughs, oversized bodies, and unexpected root elements. No equivalent test was found in the three reference SDKs, because they delegate to platform serializers and inherit those hardening decisions. Since we hand-roll parsing, this coverage is load-bearing rather than redundant.
- **Secret redaction as an assertion.** We assert the account key never appears in `to_string` output or in any error message. .NET approaches this through `ToString(exportSecrets: false)` round trips and Rust through a `SafeDebug` derive, but our explicit "never leaks" assertion is a closer match to the actual risk.
- **Live protocol verification.** `test-04-blob-raw-protocol` exercises the real emulator on every run rather than replaying a recording. All three reference SDKs default to replay and gate live runs behind a marker.

### Where our coverage is thinner

- **No service-version matrix.** All three parameterize tests across service versions. We pin `2025-11-05` and assert nothing about behavior under any other version.
- **No shared offline replay.** Request construction and signing already have offline recording-transport assertions, but captured-session replay remains a separate follow-up in the [Blob deferred-work plan](../plans/17-blob-storage-deferred-work.md#1-evaluate-offline-record-and-replay).
- **No automatic secondary or feature-suffix handling.** Explicit service endpoints and `EndpointSuffix` are supported. Automatic `-secondary`, `-ipv6`, and `-dualstack` handling remains a [deferred parity decision](../plans/17-blob-storage-deferred-work.md#3-resolve-smaller-parity-gaps-when-needed).

### A behavioral divergence, found and corrected

`Uri::_validate_blob_name` originally rejected leading slashes, trailing slashes, and consecutive slashes. **Azure permits all three in blob names.** The evidence was direct: .NET exposes a `TrimBlobNameSlashes` client option precisely because these names are legal, its `BlobUriBuilder_OuterSlashes_*` and `BlobUriBuilder_MiddleRepeatedSlashes_*` tests assert both trimming and preserving behavior, and its `ClientTargetsWithAppropriateSlash` test uploads a blob literally named `///blob///client///` to a live container.

As written, our validator would have refused to address a legitimately named blob. The rules were removed, and rather than trusting another SDK's test suite by proxy, `blob-raw-protocol.pl` now uploads, lists, and downloads each of these names against the Aspire-managed emulator on every run. All of them store and retrieve correctly, which confirms the restriction was wrong rather than merely stricter.

Two restrictions were kept deliberately and are now documented rather than silent:

- **`.` and `..` segments** are still rejected. Azure accepts them, but segments are joined with a literal `/`, so an intermediary could resolve them and reach a different blob. Encoding the dots as `%2E` would preserve the names safely, but it changes the signed canonical path, and that needs live verification before it ships.
- **Reserved containers** `$root`, `$logs`, and `$web` are rejected by the ordinary container naming rule. They are legal and addressable in real Azure.

Both are recorded in the [Blob deferred-work plan](../plans/17-blob-storage-deferred-work.md#3-resolve-smaller-parity-gaps-when-needed) with revisit triggers and validation gates.

[Back to top](#feature-parity-guide-for-perl-azuresdk)

## Aspire hosting integration availability

The table below is a recorded integration map, not a revalidated latest catalog.
Check the [emulator inventory](../plans/azure-emulatable-services.md) before
adopting a service; installed versions are centrally managed. Future candidates
are not committed milestones.

| Azure Service | Aspire Hosting Package | Local Strategy | AppHost API | Relevance to Perl SDK |
| --- | --- | --- | --- | --- |
| Azure Storage (Blobs, Queues, Tables) | `Aspire.Hosting.Azure.Storage` | Azurite emulator | `AddAzureStorage().RunAsEmulator()` | Implemented first-release clients |
| Azure Cosmos DB | `Aspire.Hosting.Azure.CosmosDB` | Cosmos DB emulator | `AddAzureCosmosDB().RunAsEmulator()` | P1 — second wave |
| Azure Service Bus | `Aspire.Hosting.Azure.ServiceBus` | Service Bus emulator | `AddAzureServiceBus().RunAsEmulator()` | P1 — second wave |
| Azure Event Hubs | `Aspire.Hosting.Azure.EventHubs` | Event Hubs emulator | `AddAzureEventHubs().RunAsEmulator()` | P2 — deferred |
| Azure App Configuration | `Aspire.Hosting.Azure.AppConfiguration` | App Configuration emulator | `AddAzureAppConfiguration().RunAsEmulator()` | Implemented without Entra; snapshots require separate live evidence |
| Azure SignalR Service | `Aspire.Hosting.Azure.SignalR` | SignalR emulator | `AddAzureSignalR().RunAsEmulator()` | Out of scope for v0.x |
| Microsoft Foundry (Azure AI) | `Aspire.Hosting.Azure.AIFoundry` | Foundry Local | `AddAzureAIFoundry().RunAsFoundryLocal()` | Out of scope for v0.x |
| Azure Cache for Redis | `Aspire.Hosting.Azure.Redis` | Redis container | `AddAzureRedis().RunAsContainer()` | Out of scope for v0.x |
| Azure PostgreSQL Flexible Server | `Aspire.Hosting.Azure.PostgreSQL` | PostgreSQL container | `AddAzurePostgresFlexibleServer().RunAsContainer()` | Out of scope for v0.x |
| Azure SQL Server | `Aspire.Hosting.Azure.SQL` | SQL Server container | `AddAzureSqlServer().RunAsContainer()` | Out of scope for v0.x |
| Azure Key Vault | `Aspire.Hosting.Azure.KeyVault` | Remote only — no emulator | `AddAzureKeyVault()` | P2 — remote-only path |
| Azure OpenAI | `Aspire.Hosting.Azure.OpenAI` | Remote only — no emulator | `AddAzureOpenAI()` | Out of scope for v0.x |
| Azure AI Search | `Aspire.Hosting.Azure.Search` | Remote only — no emulator | `AddAzureSearch()` | Out of scope for v0.x |
| Azure Web PubSub | `Aspire.Hosting.Azure.WebPubSub` | Remote only — no emulator | `AddAzureWebPubSub()` | Out of scope for v0.x |
| Event Grid | No Aspire hosting integration yet | Remote only | N/A | Out of scope for v0.x |

**Rule for this project:** the Aspire hosting integration for a service must be added to its service-scoped project AppHost and the local emulator or container confirmed to start before any Perl SDK plumbing work begins for that service. Confirm the exact API shape with `aspire docs search <service>` or `aspire docs api search <method> --language csharp` before editing its `Program.cs`.

## Perl feasibility by feature class

| Feature class | Feasible in Perl? | Why |
| --- | --- | --- |
| HTTP clients, retries, policies, serialization | Yes | Perl has mature HTTP, JSON, XML, and middleware-capable libraries. |
| Credential acquisition and token refresh | Yes | OAuth2 flows, managed identity HTTP exchanges, and signed assertions are implementable in Perl. |
| Pagination and pollers | Yes | These are library design problems, not language blockers. |
| Async I/O and streaming | Yes, with care | Perl supports async patterns, but lacks one obvious default runtime for an SDK-wide contract. |
| OpenTelemetry/tracing | Yes, but weaker ecosystem | Possible, but it will require more curation and probably more manual integration work than Python/.NET. |
| Generated models and clients | Yes | Code generation is feasible; the challenge is tooling quality, maintainability, and naming conventions. |
| Native Aspire hosting | No | Aspire AppHost is a .NET concept. Perl should be a participant workload, not the host framework. |

## Language-level blockers vs non-blockers

### Real blockers

1. **Native Aspire AppHost parity is not realistic in Perl.** Aspire itself is a .NET application model, so Perl should integrate with it rather than try to replace it.
2. **A single obvious async standard does not exist in Perl.** This is not a hard blocker, but it is a genuine design constraint that Python and .NET do not feel as sharply.

### Not blockers

1. **HTTP pipeline design**
2. **Token credentials and managed identity**
3. **Paging**
4. **LRO pollers**
5. **Service client generation**
6. **Logging and basic telemetry**

Those are all feasible in Perl. The main cost is implementation time and ecosystem assembly, not language impossibility.

## Delivery Baseline And Future Priorities

| Priority | Target | Aspire Hosting Integration | Why this should come first |
| --- | --- | --- | --- |
| Done | `Azure::SDK::Core` | N/A | Transport, retries, errors, paging, policies, and basic diagnostics exist. |
| Done | Four first-release clients and examples | Storage and App Configuration | Shared Key/precomputed-SAS/HMAC scope has confirmed release evidence. |
| Done | .NET Aspire AppHost harness | Published Perl hosting integration | Service-scoped tests preserve Perl assertion ownership. |
| Post-release | Identity acquisition and refresh | Credential providers, not one service emulator | Plan 03 precedes discovery and client Entra retrofit; not required for the frozen first release. |
| Conditional | Additional data-plane service | Verify selected hosting/protocol first | Choose one caller-driven slice; messaging needs maintained transport. |
| Later | Rich diagnostics and optional tracing | Optional collector/exporter adapter | Basic logs exist; plan 09 events precede plan 10 tracing. |
| Later | Management-plane libraries | No blanket emulator substitute for ARM | Scope, identity, and required polling strategies must be accepted first. |

## Suggested architecture for this repo

1. Build the **Perl SDK** like Python/Rust: a small shared core plus service-specific packages.
2. Build the **test harness** like .NET: a separate Aspire AppHost that runs Perl services or sample executables.
3. Use the Aspire harness to validate accepted behavior, without implying future APIs exist:
   - injected Shared Key/SAS/HMAC configuration today; credential discovery later
   - HTTP behavior and retries
   - local emulators or Azure-hosted dev resources
   - resource logs and lifecycle today; SDK tracing only after its adapter is implemented

## Bottom line

Perl is **not blocked** from building a credible Azure SDK. The biggest gaps are implementation scope, ecosystem polish, and choosing consistent async/telemetry conventions.

The one feature area that is genuinely **not worth chasing as native Perl parity** is the Aspire AppHost itself. For that, the best move is to **use .NET Aspire as the harness around Perl**, not to recreate Aspire inside Perl.

## Sources

- Repo baseline: [`README.md`](../../README.md)
- Rust:
  - [azure-sdk-for-rust README](https://github.com/Azure/azure-sdk-for-rust/blob/main/README.md)
  - [azure_core README](https://github.com/Azure/azure-sdk-for-rust/blob/main/sdk/core/azure_core/README.md)
  - [azure_identity README](https://github.com/Azure/azure-sdk-for-rust/blob/main/sdk/identity/azure_identity/README.md)
- Python:
  - [azure-sdk-for-python README](https://github.com/Azure/azure-sdk-for-python/blob/main/README.md)
  - [azure-core README](https://github.com/Azure/azure-sdk-for-python/blob/main/sdk/core/azure-core/README.md)
  - [azure-identity README](https://github.com/Azure/azure-sdk-for-python/blob/main/sdk/identity/azure-identity/README.md)
- .NET:
  - [azure-sdk-for-net README](https://github.com/Azure/azure-sdk-for-net/blob/main/README.md)
  - [Azure.Identity README](https://github.com/Azure/azure-sdk-for-net/blob/main/sdk/identity/Azure.Identity/README.md)
  - [Azure.Provisioning README](https://github.com/Azure/azure-sdk-for-net/blob/main/sdk/provisioning/Azure.Provisioning/README.md)
