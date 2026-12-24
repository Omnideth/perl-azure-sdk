# Azure Emulatable Services

> This roadmap should be updated as work is done.

Status: 🟡 In progress

Catalog research snapshot: 2026-08-27, using Aspire 13.5.3. This is dated
research, not a claim about the latest available integrations. Repository
placement/status audit: 2026-11-06; no new catalog or emulator run.

Current installed versions are defined by
[`Directory.Packages.props`](../../Directory.Packages.props) and the project
AppHosts. Storage/App Configuration now use aligned Aspire 17.0.0 stable hosting
packages (`Microsoft.NET.Sdk` with `Aspire.Hosting.AppHost`); see the
[testing prerequisites](../guides/testing.md#aspire-integration-setup-and-tests).
Recheck docs/APIs and package stability before adopting any unimplemented service.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 3 | [Azure Blob Storage](#phase-3-azure-blob-storage) | - | ✅ Done |
| 4 | [Azure Storage: Queue then Table](#phase-4-azure-storage-queue-then-table) | Blob Storage reference implementation | ✅ Done |
| 5 | [Azure App Configuration](#phase-5-azure-app-configuration) | 4 | ✅ Done |
| 6 | [Azure Cosmos DB for NoSQL](#phase-6-azure-cosmos-db-for-nosql) | 5 | ⬜ Planned |
| 7 | [Azure Service Bus](#phase-7-azure-service-bus) | Perl AMQP 1.0 transport decision | ⛔ Blocked |
| 8 | [Azure Event Hubs](#phase-8-azure-event-hubs) | 7 | ⛔ Blocked |
| 9 | [Azure SignalR Service](#phase-9-azure-signalr-service) | WebSocket and negotiation foundation | ⛔ Blocked |
| 10 | [Azure Data Explorer](#phase-10-azure-data-explorer) | Stable Aspire Kusto integration | ⛔ Blocked |
| 11 | [Azure Durable Task Scheduler](#phase-11-azure-durable-task-scheduler) | Durable orchestration scope and stable APIs | ⛔ Blocked |

These numbers match the [detailed implementation phases](implementation-roadmap.md),
not the public milestone numbering. This inventory owns emulator-specific
research and gates; service delivery scheduling stays in the implementation
plan and [plan 13](13-data-plane-service-coverage.md).

## Scope And Evidence

Aspire distinguishes a service emulator from a generic local substitute:

- `RunAsEmulator()` models a named Azure emulator during run mode while publish mode still represents the real Azure resource.
- `RunAsContainer()` substitutes a compatible local container but is not an Azure service emulator.
- `RunAsFoundryLocal()` is a separate Microsoft Foundry local-runtime API.

The inventory was checked with:

```text
aspire integration search Azure --format Json
aspire docs get azure-integrations-overview
aspire docs api search "RunAsEmulator" --language csharp
```

The recorded overview listed App Configuration, Cosmos DB, Event Hubs, Service
Bus, SignalR Service, and Storage. That snapshot's API index additionally
exposed Data Explorer and Durable Task Scheduler emulators; revalidate their
stability and deployment caveats before changing a blocker.

## Recorded Aspire Inventory

| Azure service | Recorded AppHost API | Package at research snapshot | Local implementation | SDK status and constraints |
| --- | --- | --- | --- | --- |
| Blob Storage | `AddAzureStorage(...).RunAsEmulator()` plus `AddBlobs(...)` | `Aspire.Hosting.Azure.Storage` 13.5.3 | Azurite | ✅ Implemented and integration-tested in this repository. |
| Queue Storage | `AddAzureStorage(...).RunAsEmulator()` plus `AddQueues(...)` | `Aspire.Hosting.Azure.Storage` 13.5.3 | Azurite | ✅ Implemented and integration-tested in this repository. |
| Table Storage | `AddAzureStorage(...).RunAsEmulator()` plus `AddTables(...)` | `Aspire.Hosting.Azure.Storage` 13.5.3 | Azurite | ✅ Implemented and integration-tested in this repository. |
| Azure App Configuration | `AddAzureAppConfiguration(...).RunAsEmulator()` | `Aspire.Hosting.Azure.AppConfiguration` 13.5.3 | Azure App Configuration Emulator | ✅ Current client and emulator slice implemented. Emulator 1.0.2 lacks snapshots; offline contracts and separately confirmed first-release live validation cover that boundary. |
| Azure Cosmos DB for NoSQL | `AddAzureCosmosDB(...).RunAsEmulator()` | `Aspire.Hosting.Azure.CosmosDB` 13.5.2 | Cosmos DB emulator, NoSQL API | Emulator scope is NoSQL; partitioning, query paging, and consistency need explicit contracts. |
| Azure Service Bus | `AddAzureServiceBus(...).RunAsEmulator()` | `Aspire.Hosting.Azure.ServiceBus` 13.5.2 | Azure Service Bus emulator | Queue/topic model available; Perl AMQP 1.0 support is the main client risk. |
| Azure Event Hubs | `AddAzureEventHubs(...).RunAsEmulator()` | `Aspire.Hosting.Azure.EventHubs` 13.5.2 | Azure Event Hubs emulator | Build after shared messaging transport; adds partitions, consumer groups, and checkpoints. |
| Azure SignalR Service | `AddAzureSignalR(...).RunAsEmulator()` | `Aspire.Hosting.Azure.SignalR` 13.5.2 | Azure SignalR emulator | Requires negotiation, persistent connections, and WebSocket behavior beyond current Core. |
| Azure Data Explorer | `AddAzureKustoCluster(...).RunAsEmulator()` | `Aspire.Hosting.Azure.Kusto` 13.5.2-preview.1.26421.6 | Kustainer | API and service guide confirmed, but integration package is preview. Supports databases and KQL creation scripts. |
| Azure Durable Task Scheduler | `AddDurableTaskScheduler(...).RunAsEmulator()` | `Aspire.Hosting.Azure.Functions` 13.5.2 | Durable Task Scheduler emulator | APIs carry `ASPIREDURABLETASK001`; deployment support is not included. Local emulator or existing scheduler only. |

Microsoft Foundry also has local emulation, but uses `RunAsFoundryLocal()` rather than `RunAsEmulator()`. Its catalog package is currently preview, so it is outside this strict list and should receive a separate AI-client plan.

## Not `RunAsEmulator`

| Azure integration | Local option | Classification |
| --- | --- | --- |
| Azure Cache for Redis | `RunAsContainer()` with Redis | Compatible local container, not Azure Redis emulator. |
| Azure PostgreSQL Flexible Server | `RunAsContainer()` with PostgreSQL | Compatible database engine, not Azure control/data-plane emulator. |
| Azure SQL Server | `RunAsContainer()` with SQL Server | Local SQL Server container, not Azure SQL emulator. |
| Azure AI Search | None listed | Provision or reference Azure resource. |
| Azure Key Vault | None listed | Provision or reference Azure resource. |
| Azure Web PubSub | None listed | Provision or reference Azure resource; no service-specific `RunAsEmulator()` API found. |
| Microsoft Entra ID | None (no Aspire emulator) | Use a loopback mock OAuth 2.0 / IMDS / CAE `401 WWW-Authenticate` HTTP stub for `AzureSdk:Target=emulator` (`dotnet test`, $0) and real Entra ID Free ($0) + RBAC in `AzureSdk:Target=live`; see [AppHost Entra blueprint and cost estimates](auth-roadmap/auth-roadmap.md#aspire-apphost-entra-implementation-blueprint). |

## Recommended Order

The sequence optimizes reuse first, then broadens protocol coverage. Emulator availability proves local workflow, not full Azure parity; each client still needs a later disposable-Azure release gate.

### Phase 3: Azure Blob Storage

Implemented. It establishes Core transport, Storage Shared Key signing, URI encoding, XML errors and listings, paging, Aspire command execution, and live-test isolation.

Gate status: complete. Unit, smoke, manual, and Aspire-managed Azurite gates pass.

[Back to roadmap overview](#roadmap-overview)

### Phase 4: Azure Storage Queue Then Table

Queue Storage comes first. Reuse the existing `storage` resource and add `AddQueues("queues")`. Reuse connection-string parsing, Shared Key policy, XML serialization patterns, retry behavior, and Azurite lifecycle before introducing Table's distinct data model.

Queue gate: create queue, send, peek, receive, update visibility, delete message, and delete queue through an isolated Aspire live test.

Table Storage starts only after the Queue gate passes. Add `AddTables("tables")` to the same `storage` resource. Table shares account authentication but introduces OData filters, EDM entity typing, ETags, batch constraints, and partition/row keys.

Table gate: table/entity CRUD, conditional update, filtered paging, batch boundary behavior, and cleanup pass against Aspire-managed Azurite.

Decision: keep both services in one phase and one Azurite account, but do not implement them in parallel. Queue must prove reusable Storage foundations before Table adds a separate serializer and query model.

[Back to roadmap overview](#roadmap-overview)

### Phase 5: Azure App Configuration

Move beyond Storage with a bounded HTTP/JSON service. This exercises key/label addressing, ETags, snapshots, and configuration-specific authentication without first requiring a persistent messaging transport.

Status: ✅ Done. The emulator runs as `configuration`; package versions above
are historical, not the current installation requirement.
The explicit Perl probe validates the injected `Endpoint`/`Id`/`Secret`
connection contract without exposing values. Consumers use Aspire's resource
wait boundary before execution. The resource's
`set-value` command provides post-start data scaffolding because the hosting API
has no declaration-time seed surface. The command permits anonymous requests
only for the emulator's loopback HTTP endpoint, signs Azure HTTPS requests with
the runtime connection credential, rejects non-loopback HTTP, and keeps values
and credentials out of results. The public Perl client now covers typed
key-value CRUD, label and key filtering, conditional 304/412 behavior, and
confined lazy continuation paging. Its isolated Aspire emulator gate passes 22
assertions with cleanup. Typed snapshot lifecycle, operation polling, and paging
use API `2023-10-01` and pass focused offline contracts. Emulator 1.0.2 returns
a bodyless HTTP 500 because it exposes no snapshot route; a sanitized capability
fixture records that boundary. The first-release live snapshot gate is
maintainer-confirmed complete; future service/version changes need new evidence.

Gate: emulator-supported key-value CRUD, labels, conditional requests, paging,
secret-safe diagnostics, and cleanup pass. Snapshot contracts pass offline and
their emulator limitation is captured without weakening the live-Azure gate.

[Back to roadmap overview](#roadmap-overview)

### Phase 6: Azure Cosmos DB For NoSQL

Build after generic JSON paging and conditional behavior are proven. Partition keys, query continuation, consistency, and Cosmos-specific signing make this a larger protocol surface than App Configuration.

Gate: database/container/item CRUD, partition-key routing, parameterized query paging, optimistic concurrency, and emulator cleanup pass.

[Back to roadmap overview](#roadmap-overview)

### Phase 7: Azure Service Bus

Treat AMQP 1.0 support as a decision gate before SDK implementation. Prefer a maintained Perl transport library if one satisfies TLS, SAS/Entra authentication, cancellation, settlement, and reconnect requirements; do not hand-roll AMQP framing inside the service client.

Gate: queue and topic/subscription send, receive, settlement, lock expiry, retry, and cleanup pass against the Aspire emulator.

[Back to roadmap overview](#roadmap-overview)

### Phase 8: Azure Event Hubs

Reuse the messaging transport and connection lifecycle established by Service Bus. Add partition routing, consumer groups, offsets, and checkpoint contracts as Event Hubs-specific layers.

Gate: produce, partitioned consume, offset resume, multi-page management listing, and cleanup pass against the Aspire emulator.

[Back to roadmap overview](#roadmap-overview)

### Phase 9: Azure SignalR Service

Schedule after HTTP authentication and long-lived transport patterns exist. SignalR requires negotiation, reconnect, framing, WebSocket handling, and service-mode compatibility that current request/response Core does not provide.

Gate: negotiate, connect, send, receive, reconnect, and credential-redaction checks pass against the emulator.

[Back to roadmap overview](#roadmap-overview)

### Phase 10: Azure Data Explorer

Defer until `Aspire.Hosting.Azure.Kusto` is stable unless analytics becomes a priority. Kustainer is useful and can initialize databases with KQL scripts, but adopting a preview integration creates avoidable AppHost churn.

Gate: revisit package stability, then prove database creation, ingestion, parameterized KQL query, paging, and cleanup.

[Back to roadmap overview](#roadmap-overview)

### Phase 11: Azure Durable Task Scheduler

Defer pending scope decision. Durable Task Scheduler is orchestration infrastructure tied to Durable Functions rather than a general-purpose Azure data-plane client, its APIs are experimental, and current Aspire docs say deployment support is absent.

Gate: decide whether this belongs in the Perl SDK or only the Aspire test harness; proceed only with a concrete Perl worker/orchestration scenario.

[Back to roadmap overview](#roadmap-overview)

## Ordering Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Storage sequence | Queue, then Table | Jump directly to Cosmos DB | Maximizes reuse of proven signing, connection-string, XML, and Azurite infrastructure. |
| First non-Storage service | App Configuration | Cosmos DB | Smaller HTTP/JSON surface gives faster feedback on cross-service Core abstractions. |
| Messaging sequence | Service Bus, then Event Hubs | Implement both together | Shared transport can be proven once; separate service semantics keep failures diagnosable. |
| Preview integrations | Defer Kusto until stable | Adopt preview now | Avoid package/API churn unless product priority outweighs maintenance cost. |
| Specialized orchestration | Hold Durable Task Scheduler behind a scope gate | Treat every emulator as an SDK commitment | Emulator availability alone does not make a service fit this SDK's client roadmap. |

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-24 09:45:00 -06:00` | Documented Microsoft Entra ID under `Not RunAsEmulator` with the `Target=emulator` loopback mock vs `Target=live` Entra ID Free ($0) strategy linked to `auth-roadmap/auth-roadmap.md`. |

[Back to roadmap overview](#roadmap-overview)
