# Architecture And Package Layout

Current architecture reference, audited 2026-11-06. This replaces the retired
bootstrap plan: AppHosts and service clients exist, the Perl hosting integration
is published, and no dedicated local NuGet feed is required.
Future deliverables belong in the [plan index](../plans/roadmap.md).

## Distribution And Runtime

- One `Azure-SDK` CPAN distribution owns `Azure::SDK::*` modules under
  [`src/lib`](../../src/lib).
- Supported runtime: 64-bit Perl 5.42.x and newer. Source uses `use v5.36;`,
  stable signatures, and selectively Perl's core `class` feature.
- [`Makefile.PL`](../../Makefile.PL) owns runtime/test prerequisites.
  Packaging includes modules, POD, and offline unit tests, not repository-only
  AppHosts, scripts, or tooling/smoke/integration tests.
- Ordinary Perl consumers do not need .NET, Aspire, Docker, or a code generator.
- Examples under [`examples`](../../examples) exercise public client APIs.
  See [development/testing](testing.md) and [publication](publish-to-cpan.md).

A future distribution split is conditional work in
[plan 12](../plans/12-package-layout-and-examples.md), not the current install model.

## Core Contracts

[`Azure::SDK::Core`](../../src/lib/Azure/SDK/Core) owns request/response/context
objects, client options, injectable transport, ordered per-call/per-try policies,
retries, normalized errors, protected secrets, and generic Page/Pager behavior.
Service clients own REST paths, request/response formats, signing requirements,
and service-specific errors/models.

The public API is synchronous. Transport injection supports deterministic offline
tests without selecting an async runtime. Models/serializers are hand-written;
generic generation and ARM polling/resume remain future work.
App Configuration's snapshot operation already has service-specific bounded polling.

Diagnostics currently provide correlation IDs, user-agent configuration, a text
logger callback, and query redaction without logging headers/bodies.
Rich structured events, tracing spans, and exporters are not implemented.

## Service And Authentication Boundaries

| Service | Current remote authentication | Local behavior |
| --- | --- | --- |
| Blob, Queue, Table | Shared Key connection string; precomputed SAS via endpoint/credential, SAS URL, or SAS connection string | Aspire-managed Azurite, including explicit path-style endpoints |
| App Configuration | Connection-string HMAC | Anonymous loopback emulator traffic; snapshots unsupported by emulator 1.0.2 |

No `Azure::SDK::Identity` acquisition/cache/refresh, default credential discovery,
public SAS issuance, stored-access-policy management, or user-delegation SAS is
advertised. Core's static bearer credential is not integrated Entra support.

Storage Shared Key connection strings still accept remote HTTP. The
[authentication plan](../plans/auth-roadmap/auth-roadmap.md#5-harden-shared-key-remote-http-enforcement)
owns HTTPS hardening and an explicit emulator-hostname exception; successful
HTTPS live tests do not close this gap. SAS and App Configuration endpoint rules
already reject insecure remote use.

## Aspire Boundary

.NET owns orchestration; Perl is an independent executable workload.
[`apphosts`](../../apphosts) contains service-scoped AppHosts and a testing AppHost.
Hosting and AppHost package versions live in
[`Directory.Packages.props`](../../Directory.Packages.props);
[`Directory.Build.props`](../../Directory.Build.props) targets `net11.0` on
.NET 11+ SDKs with `net10.0` as fallback.

AppHosts own emulator lifecycle, reference-based configuration, readiness,
structured resource commands, and opt-in `AzureSdk:Target=live` execution.
Normal xUnit fixtures explicitly choose emulator mode. Live visual probes retain
their documented sample; normal integration tests clean up their own resources.

Perl `.t` files own behavioral assertions. [`tests/aspire`](../../tests/aspire)
owns startup, named resource execution, exit status, timeout, bounded/redacted
failure output, and disposal. A dashboard/log stream does not imply SDK tracing.

## Evidence And Future Owners

- [Testing guide](testing.md): executable offline, emulator, manual, and live workflows.
- [Initial-release checklist](../initial-release-roadmap.md): maintainer-confirmed live gate and remaining publication.
- [Feature parity](../features/feature-parity-guide.md): current gaps versus dated external research.
- [Plan index](../plans/roadmap.md): identity, generic polling, telemetry, generation, distribution, service breadth, and deferred Blob owners.

This audit changed documentation only; no new Azure runs, test totals, or
published release are implied.
