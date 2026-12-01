# Initial Public Release Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Resolve the test audit](#1-resolve-the-test-audit) | - | ✅ Done |
| 2 | [Freeze first-release scope](#2-freeze-first-release-scope) | 1 | ✅ Done |
| 3 | [Rewrite installation and Aspire guidance](#3-rewrite-installation-and-aspire-guidance) | 2 | ✅ Done |
| 4 | [Prove a clean distribution build](#4-prove-a-clean-distribution-build) | 1, 3 | ✅ Done |
| 5 | [Validate against live Azure](#5-validate-against-live-azure) | 2, 4 | ✅ Done |
| 6 | [Publish contributor and project guidance](#6-publish-contributor-and-project-guidance) | 2, 3 | ✅ Done |
| 7 | [Cut a CPAN trial release](#7-cut-a-cpan-trial-release) | 4, 5, 6 | ✅ Done |
| 8 | [Publish the first stable release](#8-publish-the-first-stable-release) | 7 | 🟡 In progress |
| 9 | [Announce and observe the release](#9-announce-and-observe-the-release) | 8 | ⬜ Planned |

This roadmap defines the shortest responsible path from the current repository
to its first public CPAN release. It narrows release scope to the clients that
already have offline and Aspire-managed emulator evidence: `Azure::SDK::Core`,
Blob Storage, Queue Storage, Table Storage, and Azure App Configuration.
Storage will expose two initial authentication options: Shared Key and
consumption of precomputed account/service SAS values.

Recommendation: do not add Cosmos DB or Service Bus before the first release.
Cosmos DB would add a new distributed-database protocol and test surface.
Service Bus first requires a maintained Perl AMQP 1.0 transport decision. Ship
the implemented scope, collect user feedback, then use that evidence to choose
the next service.

## Release Scope And Version Recommendation

### Included In The First Release

- `Azure::SDK::Core` transport, policy, retry, error, paging, and credential
  foundations.
- Azure Blob Storage, Queue Storage, and Table Storage clients.
- Storage Shared Key plus precomputed account/service SAS consumption through
  endpoint-plus-token, SAS-bearing URL, and `SharedAccessSignature` connection
  string inputs. SAS values may be issued by Azure portal, Azure CLI,
  PowerShell, a reference SDK, or another trusted service.
- Azure App Configuration key-value support.
- App Configuration snapshot APIs marked as live-Azure validated only after the
  Step 5 gate passes; otherwise document them as experimental or omit the claim.
- Perl unit tests and user-facing examples in the CPAN distribution.
- Aspire AppHosts and emulator integration tests in the source repository, not
  as runtime dependencies of the CPAN package.

### Deferred From The First Release

- Cosmos DB, Service Bus, Event Hubs, SignalR, Data Explorer, Durable Task, and
  remote-only services.
- A full Azure Identity/default-credential implementation unless separately
  completed and live-tested before scope freeze.
- SAS generation, stored access policy management, and user-delegation SAS.
- Any promise of complete parity with Microsoft Azure SDKs.

### Version Options

| Option | Meaning | Advantages | Costs | Recommendation |
| --- | --- | --- | --- | --- |
| `0.001_001` trial, then `0.002` stable | CPAN developer release followed by the first normal indexed release | Gives PAUSE, packaging, and early adopters a real release candidate without making it the default CPAN install | Stable version must advance beyond the numerically newer trial version; never overwrite a release | **Preferred** |
| `0.001` stable immediately | First normal CPAN release using the version already in source | Simple and idiomatic for an early Perl distribution | No CPAN trial-install signal; current `Changes` entry must use the actual release date | Acceptable when the maintainer is comfortable with the artifact |
| `0.100` stable | Clearly communicates a substantial pre-1.0 API | Easier for readers who expect larger pre-1.0 numbers | Skips the repository's existing `0.001` convention without technical benefit | Not preferred |
| `1.000` stable | Public API compatibility commitment | Strong maturity signal | Premature while identity, live-service breadth, and compatibility decisions remain open | Reserve for the later v1 gate |

Use Perl distribution versions in source and CPAN artifact names. Tag the exact
accepted artifacts consistently, for example `v0.001_001` for the trial and
`v0.002` for stable. Treat all `0.x` public APIs as subject to documented
change, but still record every breaking change in `Changes`.

## 1. Resolve The Test Audit

Outcome: the test suite has clear ownership, less review-era duplication, and
recorded execution evidence. The one-off inventory was retired after completion;
durable rules live in the [testing guide](guides/testing.md#test-ownership-and-duplication).

- [x] Use a one-off inventory to reconcile test ownership, discovery, and
  recorded counts during the audit.
- [x] Fold unique Blob hardening cases into the Blob protocol test and remove
  the review-era duplicate file.
- [x] Keep the raw Blob protocol oracle, but remove its public-client CRUD work
  already owned by the Blob integration test.
- [x] Keep credential auto-application ownership in the ClientOptions test and
  leave only one facade-level composition assertion in the Core client test.
- [x] Reuse captured App Configuration fixtures where client tests currently
  duplicate equivalent response payloads.
- [x] Run unit, smoke, and all targeted Aspire integration suites; record exact
  file, assertion, and discovered-case counts.
- [x] Distinguish emulator/offline evidence from the separate live HMAC,
  snapshot, and authorization proof owned by Step 5.

Alternative: retain every test because overlap can provide defense in depth.
Rejected for cases where the same layer, fixture, and behavior are duplicated;
retain overlap only where different boundaries can fail independently.

Validation:

```powershell
prove -r -I src/lib tests/unit/ tests/tooling/ tests/smoke/
dotnet test tests/aspire/PerlAzureSdk.IntegrationTests.slnx
```

Gate at completion: both commands pass, the one-off inventory matches discovery,
and every deliberate overlap has an ownership explanation. Future tests follow
the guide's ownership rules; they do not reopen this completed audit.

Gate status: met on 2026-09-22. Unit tests passed 30 files and 238 top-level TAP
tests; smoke tests passed 2 files and 19 top-level TAP tests; 7 Aspire-run Perl
integration files passed 139 TAP assertions; the raw Blob protocol oracle
passed 35 checks; and xUnit passed all 19 discovered cases from 18 methods.

[Back to roadmap overview](#roadmap-overview)

## 2. Freeze First-Release Scope

Outcome: release claims match implemented, tested behavior.

- [x] Record Core, Blob, Queue, Table, and App Configuration as the only service
  scope for the first release.
- [x] Mark Cosmos DB and Service Bus as post-release candidates in the public
  roadmap rather than release blockers.
- [x] Document the current authentication boundary, private-endpoint behavior,
  and initial precomputed-SAS target in
  [`current-auth-options.md`](guides/current-auth-options.md).
- [x] Require Shared Key and precomputed account/service SAS as the two Storage
  authentication options for the initial release; defer SAS issuance and Entra.
- [x] Complete the implementation, offline, and Aspire-managed Azurite gates of
  authentication roadmap Step 3 for Blob, Queue, and Table without breaking
  their existing account-key connection-string constructors. Its live-Azure
  gates are executed by Step 5; keeping them here would make Step 2 and Step 5
  block each other.
- [x] Review delayed-feature and interoperability entries. Label each relevant
  item `first release`, `post-release`, or `out of scope`.
- [x] Remove or qualify README/POD language that implies full Azure SDK parity.
- [x] Open no new service implementation after scope freeze unless it fixes a
  release-blocking defect in an included client. Verified at close: every
  post-freeze `src/lib` change is Storage SAS or Core SAS work; the rule stays
  in force through Step 8.

SAS status (2026-09-25): Blob, Queue, and Table accept endpoint
plus `Credential::Sas`, SAS-bearing service endpoints, and
`SharedAccessSignature` connection strings. Shared Key regressions and the
32-file Perl unit/smoke run passed (265 top-level TAP tests). Read-only account
SAS downloads/peeks/reads and denied writes passed against Aspire-managed
Azurite through all three inputs in separate keyless child processes. Expired,
tampered, and wrong-service account SAS reads were denied for each service.
Future-start and HTTPS-only tokens were also rejected by all three services.
All 22 xUnit integration cases passed with these checks. Service SAS and
live-Azure gates remain open;
emulator evidence alone does not establish production compatibility. Azurite
accepted a valid SAS scoped to the wrong IP during a focused Table probe; IP
authorization needs live-Azure validation.

Operation matrix (2026-09-25): a keyless child per service now runs every
public Blob, Queue, and Table operation through each of the three SAS inputs
with a full-permission (`rwdlacup`, `sco`) account SAS against Aspire-managed
Azurite, including conditional requests, continuation paging, message
leases, and a Table transaction. All 22 xUnit cases passed.

Service SAS (2026-09-25): container-, queue-, and table-scoped service SAS
values complete object operations through all three inputs against Azurite and
deny read-only writes, wrong-resource, tampered, expired, and service-level
requests. Azurite cannot accept Table transactions under a table service SAS
(interoperability INT-016). All 22 xUnit cases passed. Remaining Step 2 work:
live-Azure account/service SAS, signed-IP, clock-skew, and the INT-016 claim.

Disclosure audit (2026-09-25): a new cross-service unit test proves that SAS
construction failures, retried diagnostics, and denial errors omit the
signature for all three inputs. The Azurite SAS children assert the same for
real denial errors and captured diagnostics. The 33-file Perl unit/smoke run
(271 top-level TAP tests) and the three SAS Aspire cases passed.

Scope review (2026-09-25): the deferred-feature and interoperability registers
now label every tracked concern for the initial release. README scope is
limited to selected clients, its stale Azurite statement and the Changes entry
are corrected, and the public client POD has no full-SDK parity claim. Step 2
remains in progress until authentication Step 3 and its release gates close.

### Authentication Decision

| Service | Initial-release option | Input | Release requirement |
| --- | --- | --- | --- |
| Blob, Queue, and Table | Shared Key | Account-key connection string | Preserve existing behavior and pass live regression |
| Blob, Queue, and Table | Precomputed account/service SAS | Endpoint plus SAS credential, SAS-bearing URL, or `SharedAccessSignature` connection string | Implement all three inputs; pass Azurite and live-Azure gates |
| App Configuration | HMAC access key | Access-key connection string | Pass live HMAC validation |
| Included services | Entra credentials | Token credential | Deferred until the shared identity implementation |

Precomputed SAS means that Azure portal, Azure CLI, PowerShell, a reference
Azure SDK, or a trusted issuer creates the token before Perl receives it. The
initial release consumes the token as an opaque secret; it does not generate
SAS values. User-delegation SAS remains unclaimed until its Entra-backed
issuance and service matrix are implemented and live-tested.

### Cosmos DB Versus Service Bus

| Choice | First-release effect | Decision |
| --- | --- | --- |
| Cosmos DB | Adds partition routing, consistency, query paging, emulator certificate behavior, and a new targeted AppHost | Defer; viable first post-release service |
| Service Bus | Adds asynchronous messaging, settlement, lock renewal, reconnect, flow control, and a Perl AMQP 1.0 dependency | Defer until the transport gate passes |
| Both | Multiplies protocol, reliability, and live-Azure validation risk before any user feedback | Reject for the first release |
| Neither | Publishes the four implemented service clients sooner and makes feedback useful for prioritization | **Preferred** |

### What AMQP Means For Service Bus

AMQP is the Advanced Message Queuing Protocol, a standardized binary messaging
wire protocol. Azure Service Bus uses AMQP 1.0, normally over TLS on port 5671,
with AMQP-over-WebSockets on port 443 as another transport path. AMQP 1.0 is not
the same protocol as RabbitMQ's common AMQP 0-9-1 mode.

A suitable Perl dependency must prove AMQP 1.0 framing, TLS and SASL, link
credit/flow control, message disposition and settlement, cancellation, lock
renewal, reconnect, and bounded diagnostics. Do not implement AMQP framing in
this SDK. If no maintained dependency satisfies that gate, keep Service Bus
blocked or isolate a non-Perl transport behind a separately supported boundary.

Gate: release scope and compatibility claims are frozen in the roadmap,
README, POD, and `Changes`.

Gate status: ✅ Done. The scope-freeze gate passed on 2026-09-25 with the
then-recorded 33-file Perl run and 22 Aspire cases. At that time, SAS live
evidence was pending. Step 5 subsequently closed the live gate by maintainer
confirmation on 2026-11-06; current docs distinguish those separate evidence
sources rather than retaining the old pending status.

[Back to roadmap overview](#roadmap-overview)

## 3. Rewrite Installation And Aspire Guidance

Outcome: consumers can install the Perl SDK without Microsoft tooling, while
contributors can understand the optional Aspire test path.

- [x] Lead with CPAN installation and one minimal client example.
- [x] Separate three audiences: CPAN consumers, Perl-only contributors, and
  Aspire integration-test contributors.
- [x] State that CPAN consumers need Perl 5.42+ and package prerequisites, not
  .NET, Aspire, Docker, Visual Studio Code, or C# Dev Kit.
- [x] Document the Perl-only path: install dependencies and run unit/smoke
  tests. Explain that this path cannot prove emulator integration.
- [x] Document the integration path: .NET SDK, Aspire CLI, a supported container
  runtime, and the repository AppHosts. Keep service configuration in Aspire
  references.
- [x] Describe C# Dev Kit as optional VS Code editor tooling. It is not required
  by `dotnet test` or the Aspire CLI.
- [x] Link to Microsoft's current C# Dev Kit and Visual Studio Community license
  terms rather than paraphrasing them as “free until six people or $1 million.”
  Individual, open-source, classroom, non-enterprise organization, and
  enterprise use have different terms; contributors must evaluate the current
  license for their situation.
- [x] Add troubleshooting for Perl version, CPAN dependencies, Docker, Aspire
  CLI, emulator startup, and port conflicts.

Alternative: require C# Dev Kit for all contributors. Rejected because it adds
an editor and license dependency to work that the Perl and .NET CLIs can perform
without it.

Gate: a new reader can identify the correct path and prerequisites without
reading phase history.

Gate status: met on 2026-09-25. The README leads with a future-CPAN install
path and minimal Blob example, then links to Perl-only and Aspire contributor
paths. The testing guide separates their prerequisites, tooling licenses, and
failure recovery. `cpanm --installdeps .` succeeded; the focused Blob test
passed 41 TAP tests and the full offline suite passed 33 files/271 tests.
Markdown diagnostics and local links passed; Aspire's `stop --apphost` option
was checked. Emulator suites were not rerun for this documentation-only step.

[Back to roadmap overview](#roadmap-overview)

## 4. Prove A Clean Distribution Build

Outcome: the CPAN artifact installs and tests from clean state rather than from
the maintainer's existing dependency cache or generated Makefile.

- [x] Test the generated Makefile path on a clean Windows environment with the
  supported Perl version and no repository `blib`, `Makefile`, `MYMETA*`, or
  prior release tree.
- [x] Run the CPAN release builder and inspect `MANIFEST`, metadata, and archive
  contents.
- [x] Install the generated tarball into an empty local library and load every
  public module.
- [x] Repeat on one clean Linux environment or CI job to catch path, shell, and
  case-sensitivity failures.
- [x] Confirm runtime prerequisites come only from `Makefile.PL` metadata and
  that Aspire/.NET assets are not runtime requirements.
- [x] Confirm repository-only files, secrets, captures, build outputs, and
  AppHost artifacts are absent from the archive.

Progress (2026-09-29): the first clean Windows build failed `disttest`. Three
unit tests loaded `src/scripts/` or `tests/manual/` scripts that the
distribution excludes, and `.devcontainer/` leaked into the archive. The
script tests moved to repository-only `tests/tooling/`, which CI now runs.
`MANIFEST.SKIP` excludes `.devcontainer/`, `artifacts/`, and the tooling and
live test directories. The builder now enforces an archive allowlist, installs
the extracted tarball into an empty `INSTALL_BASE`, and loads all 71 packaged
modules from it.

Windows evidence: from a temporary export of tracked and non-ignored files
(no `blib`, `Makefile`, `MYMETA*`, `MANIFEST`, or release tree) on Strawberry
Perl 5.42.0, `make test` and `disttest` passed 28 files/232 tests; the
138-entry archive matched the allowlist. `META.json` declares `perl`
5.042000 plus only the twelve `Makefile.PL` runtime prerequisites; a scan found
no undeclared non-core imports. `cpanm -L` installed the tarball and 20
prerequisite distributions into an empty self-contained library. The packaged
tests then passed, and all 71 modules loaded with every non-core dependency
resolved from that library. Credential-like archive values are the public
Azurite development key, a base64 `fake-emulator-secret`, and a
disclosure-test canary. The builder also passed in the maintainer tree with
stale local artifacts present.

Linux: WSL Ubuntu on this machine has Perl 5.38, below the 5.42 minimum. The
new `CPAN distribution build` CI job runs the builder and the self-contained
`cpanm -L` install on `ubuntu-latest` with Perl 5.42. Its first run failed at
`make dist`: the hand-quoted `-e` archive commands in `Makefile.PL` worked
under cmd.exe, but `/bin/sh` expanded their `$` variables. `Makefile.PL` now
builds those commands with MakeMaker's platform-aware `oneliner()`. The
Windows clean build passes, and a WSL check ran the generated Unix commands
through `/bin/sh`. The CI rerun then passed the complete job: build, `disttest`,
allowlist inspection, isolated install and load, and the self-contained
`cpanm -L` install with packaged tests.

Validation:

```powershell
perl src/scripts/build-cpan-release.pl
```

Alternative: test the checked-in/generated root `Makefile` only. Rejected
because CPAN users start from `Makefile.PL`; a stale generated file can hide
missing metadata or clean-build defects.

### Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Script tests that fail `disttest` | Move them to repository-only `tests/tooling/` | Ship `src/scripts/` and `tests/manual/` | Shipping scripts would install repository workflows and Aspire-oriented tooling as CPAN content |
| Script tests that fail `disttest` | Move them to repository-only `tests/tooling/` | Skip each test when its script is absent | A skip could also hide a missing script in the repository |
| Archive inspection | Allowlist of release paths | Extend the existing denylist | A denylist misses new directories such as `.devcontainer/`; an allowlist fails closed |
| Linux proof | GitHub Actions `ubuntu-latest` job | Hand-run a Perl container locally | CI is repeatable and matches existing workflow setup; local WSL lacks Perl 5.42 |

Gate: clean Windows and Linux builds pass, `disttest` passes, and archive
inspection matches [`guides/publish-to-cpan.md`](guides/publish-to-cpan.md).

Gate status: met on 2026-09-29. The clean Windows build and the
`ubuntu-latest` Perl 5.42 CI job both pass `disttest`, the archive allowlist,
and isolated installs. Archive contents match the publication guide.

[Back to roadmap overview](#roadmap-overview)

## 5. Validate Against Live Azure

Outcome: every included client has at least one release-candidate proof against
the real Azure service, with emulator differences recorded.

Gate status: ✅ Done, confirmed by the maintainer on 2026-11-06. Completion is
recorded from that confirmation, not from a new Azure run during Step 6.
The historical rollout notes below preserve intermediate observations and
then-open checklists; they do not represent current release blockers or new
assertion-count evidence.

- [x] Use disposable, uniquely named Azure resources in a dedicated resource
  group and define a cost ceiling before provisioning.
- [x] Inject secrets through user secrets and Aspire secret parameters; never
  place credentials in source, commands, logs, fixtures, or captures.
- [x] Preserve one owner credential for setup and teardown. Use it to create
  isolated Blob, Queue, and Table resources without exposing it to SAS-only
  child processes.
- [x] Run Blob lifecycle, paging, conditions, and error tests with a Shared Key
  connection string against a disposable Azure account.
- [x] Run Queue lifecycle, metadata, listing, messaging, and error tests with
  the same account's Shared Key connection string.
- [x] Run Table lifecycle, paging, conditions, and error tests with the same
  account's Shared Key connection string.
- [x] Generate short-lived HTTPS-only account and service SAS values with Azure
  portal for a manual spot check and with Azure CLI, PowerShell, or a reference
  SDK for repeatable evidence. Backdate start times for clock skew and grant
  only the permissions required by each test.
- [x] Inject each endpoint and SAS through Aspire secret parameters or
  child-only environment variables. Never place a SAS in a resource name,
  command argument, checked-in fixture, or captured URL.
- [x] Run each Blob, Queue, and Table operation set with a SAS-only client.
  Exercise endpoint-plus-token, SAS-bearing URL, and
  `SharedAccessSignature` connection-string construction.
- [x] Prove SAS enforcement with expired, tampered, wrong-service, and
  insufficient-permission tokens. Confirm the client never falls back to
  Shared Key and every failure artifact redacts the complete query string.
- [x] Cross-consume at least one independently generated SAS per Storage
  service with Perl and one reference SDK to avoid a self-consistency-only test.
- [x] Prove signed-IP SAS enforcement (interoperability INT-015), clock-skew
  start/expiry boundaries, and Table transactions under a table-scoped service
  SAS (INT-016); remove any claim that fails.
- [x] Validate App Configuration key-values, labels, conditions, paging, HMAC,
  and snapshots against a disposable App Configuration resource.
- [x] Record sanitized Azure/Azurite divergences in the interoperability
  roadmap and adjust public claims.
- [x] Delete the complete resource group, remove local secrets, and verify no
  billable resource or raw capture remains.

Alternative: publish from emulator evidence alone. Acceptable only if the
release is explicitly labeled experimental and every unproved live behavior is
clearly listed; not preferred for the first stable release.

### Opt-In Live Mode For The Aspire Integration Suite

Historical implementation and rollout record (through 2026-11-06, before the
maintainer's completion confirmation). For current execution instructions, use
the [live testing runbook](guides/testing.md#live-azure-tests).

The Blob spike now lets the existing AppHost run core Perl integration resources
against live Azure with a runtime flag. Normal xUnit runs explicitly select
emulators, need no secrets, and ignore an ambient live-mode environment variable.
Secrets stay outside the repository. For manual live runs, prefer the dashboard's
unresolved-parameter prompt; saving credentials beforehand is optional. Other
services remain emulator-only except Queue, whose live wiring is now implemented
and ready for its first Azure run.

The original research used Aspire 13.5.3 documentation. Implementation and local
verification now use stable Aspire 13.6.1. Initial verification passed the full
32-case xUnit solution, including ten Blob configuration cases, plus a synthetic
saved-secret harness probe. Dashboard entry now also passes a manual probe with
session-only synthetic credentials and all seven wiring assertions, without
Azure requests. The updated 13-case Blob configuration suite and the emulator
wiring test pass. The live-only certificate-trust regression brought focused
validation to 15 passing cases. On **2026-10-30**, the Blob spike also passed
against the real `perlsdklivetest` Azure account: 17 Blob assertions, 8 top-level
SAS assertions with keyless child checks, all protocol checks, and 7 wiring
assertions. Every resource exited 0 and container cleanup succeeded. The user
confirmed transaction metrics in Azure portal. Complete resource-group deletion
and the remaining first-release clients and authentication gates are not yet
verified. The user visually approved the retained Blob sample on 2026-10-30;
the temporary visual resource and its test changes were then removed.

#### Current Storage Campaign Order

Keep **`perlsdklivetest`** in **`perl-azure-sdk-live`** until all Storage tests
are complete. Blob, Queue, and Table use the same complete account Shared Key
connection string, but independent AppHost secret stores. Run services
sequentially with unique service-level names; do not provision or delete the
Storage account between them. Complete teardown remains mandatory at the end.

| Order | Service | Status | Next gate |
| --- | --- | --- | --- |
| 1 | Blob | ✅ Done for the spike; user visually approved | Independent SAS and other release-wide Storage gates remain open |
| 2 | Queue | ✅ Done for the spike; user visually approved | Independent SAS, retained-sample deletion, and release-wide gates remain open |
| 3 | Table | ✅ Done for the user-confirmed live/visual spike; probe removed | Independent SAS/interoperability evidence, sample deletion, and final teardown remain open |

The key rule: declare live secret parameters only when live mode is on. Aspire
never resolves or prompts for a parameter that was never declared, so a
default `dotnet test` or CI run cannot fail on a missing secret.

#### Aspire Mechanisms

| Mechanism | Behavior | Use here |
| --- | --- | --- |
| `AddParameter(name, secret: true)` | Resolves `Parameters__*` environment variables, then configuration including user secrets, then prompts | Live endpoints and SAS values |
| `AddConnectionString("blobs", "BLOBS_CONNECTIONSTRING")` | Reads `ConnectionStrings:blobs` or requests unresolved input; `WithReference` injects the explicitly selected Perl variable | Drop-in replacement for the emulator `blobs` resource |
| Dashboard prompt | **Unresolved parameters** -> **Enter values**, with optional **Save to user secrets** | Preferred manual Storage workflow; no test needs to start to enter the value |
| `WithDescription` and `WithCustomInput` | Supplies an exact label, portal location, required credential shape, exclusions, masked input, and synthetic placeholder | Ask for **Azure Storage account connection string (Shared Key)**, not a generic Blob secret; keep the configuration key unchanged |
| Dashboard persistence or `dotnet user-secrets` via standard input | Stores values in `%APPDATA%\Microsoft\UserSecrets\<id>`, outside the repository | Values reused across repeated live runs; do not put credentials in CLI arguments |
| AppHost arguments or environment variables | `--AzureSdk:Target=live` or `AzureSdk__Target=live` | Manual live-mode flag; the shared xUnit fixture overrides the target to `emulator` |
| `WithCertificateTrustScope(CertificateTrustScope.None)` | Prevents Aspire custom CA injection while preserving runtime TLS verification | Live Perl only; Aspire's generated `SSL_CERT_DIR` hid Strawberry Perl's normal public CA bundle |

The Storage and App Configuration AppHosts explicitly load their own user-secret
stores in live mode, including CLI launches without a Development profile. Environment variables override
saved secrets and command-line configuration has highest priority. Credentials
must never be passed as command-line values. Blank values remain unresolved
instead of bypassing the prompt. Supplied configuration is validated at startup;
dashboard-resolved credentials are validated during environment preparation,
before any Perl process receives them. A rejected session-only value requires a
restart and fresh entry; a saved or injected value must be corrected first.
Live xUnit execution is deferred; normal tests cannot accidentally consume the
live target.

#### Required Work

- [x] Add an `AzureSdk:Target` switch (`emulator` by default, or `live`) to each
  first-release AppHost. In live mode, replace the emulator resource with
  `AddConnectionString` under the same name (`blobs`, `queues`, `tables`,
  `configuration`). Keep emulator-only pieces in the emulator branch:
  `WithUploadFileCommand`, Azurite SAS issuers, and seed data.
  All four AppHost implementations are complete. App Configuration's initial
  CRUD Azure run exposed a now-fixed HTTP::Tiny Host incompatibility and awaits
  a live rerun. Captures/examples, the old Table probe, and
  App Configuration's mutation command stay emulator-only.
- [ ] In live mode, add a non-secret endpoint parameter and secret account and
  service SAS parameters. Inject them only into SAS test resources; never give
  those resources the Shared Key reference.
- [x] Add a `UserSecretsId` to each AppHost project. Decide between one shared
  ID (one place to manage secrets) and one ID per AppHost (each holds only its
  own secrets).
  Blob uses `perl-azure-sdk-storage-blobs`; Queue uses
  `perl-azure-sdk-storage-queues`; Table uses `perl-azure-sdk-storage-tables`.
  App Configuration uses `perl-azure-sdk-appconfiguration`.
- [ ] Set `AZURE_SDK_TEST_MODE=live` in live mode and branch Perl assertions on
  known Azure/Azurite differences: `TableNotFound` versus `ResourceNotFound`,
  signed-IP denial (INT-015), table-SAS transactions (INT-016), HTTPS-only SAS
  success, and host-style endpoints without `/devstoreaccount1`. Use unique
  resource names and cleanup in every live test.
- [x] Pin the shared xUnit fixture to `AzureSdk:Target=emulator`, preserving
  ordinary `dotnet test` behavior even when the shell requests live mode.
  Manual AppHost execution selects live resources; live xUnit cases and
  separate fact attributes are deferred.
- [ ] In manual live mode, let missing parameters reach the dashboard prompt,
  with optional persistence to user secrets. Validate resolved values before
  starting consumers; report names and restrictions, never secret values.
  Prompts must identify the exact credential type, acquisition location,
  required fields/scope, and unacceptable alternatives, with a masked required
  input and a non-secret placeholder. Blob implements and has live-verified
  this flow. Queue reuses the same helper and has user-confirmed Azure results.
  Table's live/visual check is user-confirmed. App Configuration shares secret
  loading, late validation, and trust mechanics, but asks for its own read-write
  `Endpoint;Id;Secret` string; actual wiring passed, but CRUD failed before its
  first assertion. The diagnosed transport Host bug is fixed; a live rerun
  remains required.
- [ ] Verify normal public HTTPS trust for each new live runtime without
  disabling TLS verification. Blob gates `CertificateTrustScope.None` behind
  the existing live target, shared with Queue, Table, and App Configuration; emulator certificate behavior
  remains unchanged.
- [ ] Confirm `ResourceLogSanitizer` output, AppHost logs, and TRX files contain
  no key, SAS, or HMAC secret from a live run.
- [ ] Require a disposable-account guard, such as an account-name prefix
  check, before live tests create or delete resources.
- [ ] Optionally add a manual `workflow_dispatch` live job using a protected
  GitHub Environment with required reviewers. It maps secrets to
  `ConnectionStrings__*` and `Parameters__*` and sets `AzureSdk__Target=live`.
  Existing jobs stay emulator-only.

#### Spike Verification

The Blob spike's local checks and disposable-account Azure run pass. Broader
rollout and complete teardown remain open:

- [x] An emulator run declares no live parameter and needs no secret.
- [x] Live mode with missing or blank credentials starts the dashboard and
  leaves `blobs` unresolved. **Enter values** accepts a session-only account-key
  connection string; all four Perl consumers remain explicit-start.
- [x] Validate late-resolved credentials for every Blob consumer before
  preparing its process environment. Regression tests prove valid injection and
  reject unsafe values without disclosing credentials.
- [x] Manual `aspire start` reads the Blob AppHost's saved user secrets even
  without a Development launch profile; a synthetic secret proves this path.
- [x] `AddConnectionString` uses the explicit `BLOBS_CONNECTIONSTRING` alias.
  The live harness receives it, confirms the `live` marker, and does not echo it.
- [x] Use `IResourceBuilder<IResourceWithConnectionString>` for the shared
  emulator-or-connection-string resource.
- [x] Reject invalid targets, non-disposable accounts, HTTP, and foreign
  endpoints without disclosing connection values. Omit emulator-only commands,
  workflows, and the example in live mode.
- [x] Use unique protocol-verifier containers, explicit cleanup checks, and
  mode-aware HTTPS-only SAS expectations.
- [x] Use the existing live target to opt every Blob Perl consumer out of
  Aspire's injected development CA directory. Verify normal public-root trust
  without disabling TLS verification; emulator behavior is unchanged.
- [x] Run Shared Key, SAS, and protocol resources against real Azure and review
  sanitized output. On 2026-10-30, all three passed on `perlsdklivetest` and
  cleaned up their containers; the wiring check also passed. Azure portal
  transaction metrics corroborated server-side traffic for the run.
- [ ] Delete the disposable resource group, remove local secrets, and verify
  complete teardown. Test-container cleanup alone does not close this gate.
- [x] Obtain user visual approval of the retained one-file Blob sample, then
  remove the temporary probe registration and configuration-test changes.

#### Queue Rollout Verification

- [x] Reuse the proven Blob prompting, user-secret loading, target validation,
  and live-only normal Perl CA trust through a shared AppHost helper.
- [x] Register Queue live credentials only in live mode under `queues`, with
  the explicit `QUEUES_CONNECTIONSTRING` alias and exact Shared Key prompt.
  Missing values can reach the dashboard; unsafe supplied or late values cannot
  start any consumer.
- [x] Keep all three Queue live consumers explicit-start. Add a no-Azure
  service-aware wiring check and leave capture/example resources emulator-only.
- [x] Apply live HTTPS-only SAS success expectations, preserve HTTP emulator
  denial, and check/report queue cleanup instead of silently leaving failures.
- [x] Pass 18 Queue configuration cases and all 14 unchanged Blob configuration
  cases after sharing the helper. Queue script syntax and 27 offline harness/
  SAS-redaction assertions/subtests pass. A synthetic live AppHost run passed
  all six no-Azure Queue wiring assertions, with no injected CA override and
  both Azure smoke resources still unstarted; the verification AppHost was stopped.
- [x] Capture the first failed Azure Queue run and stop its AppHost. Wiring
  passed; Shared Key exited after nine assertions at listing, and the SAS
  child reported a non-HTTP failure at queue deletion.
- [x] Fix empty service-root Shared Key canonicalization. An invalid
  synthetic-signature GET confirmed Azure expects `/perlsdklivetest/`;
  exact-string regressions cover omitted and explicit root paths.
- [x] Correct the conditional-delete oracle: require HTTP 204 for the real
  queue, then check `QueueNotFound` suppression on a unique never-created queue
  instead of assuming an immediate repeated delete returns `undef`.
- [x] Pass all 21 Queue xUnit cases with emulator mode and no live credentials,
  before and after triage fixes, plus 34 top-level tests/subtests across the
  four focused Perl signing/protocol/client/SAS-disclosure files.
- [x] Record the user's **2026-10-31** confirmation that the Queue Azure tests
  passed, including the normal automatic cleanup checks and the separate
  retained-message visual probe. This closes the manual Queue spike gate,
  not independent SAS issuance or complete teardown.
- [x] Remove temporary visual-probe wiring, script, and configuration-test
  changes before committing; retain the reusable opt-in live mode and fixes.
  Rerun all three Queue Azurite integrations plus seven affected configuration
  cases without live credentials; all ten passed.
The repeatable workflow is in
[the live Azure testing runbook](guides/testing.md#queue-storage).
Portal metrics do not prove individual payload contents, and the self-issued
SAS checks do not replace independently generated/reference-SDK SAS evidence.
The temporary Blob and Queue visual probes were approved and their code removed.
Retained-sample deletion is not confirmed and remains part of final teardown.
Such probes stay separate from automated cleanup assertions; they are not
permanent spike resources or additional release gates.

#### Table Rollout Verification

Queue's user-confirmed Azure spike satisfies the campaign prerequisite. Reuse
`perlsdklivetest`; the user confirmed the live/visual check on 2026-10-31.

- [x] Port Table through the shared Storage helper, with the exact full account
  Shared Key prompt, early/late target validation, live-only normal Perl CA
  trust, and the independent `perl-azure-sdk-storage-tables` user-secret store.
  Use `ConnectionStrings:tables` and `TABLES_CONNECTIONSTRING`.
- [x] Keep wiring, lifecycle, and SAS resources explicit-start. Preserve
  emulator defaults and keep the old resource probe/capture/example emulator-only.
- [x] Add the required JSON DELETE header and its exact regression. Require
  HTTP 204 for real table deletion, then test absence on a unique never-created
  table. Report accepted/absent/pending cleanup explicitly; only live typed
  HTTP 409 `TableBeingDeleted` is treated as known deletion in progress.
- [x] Preserve emulator HTTPS-only SAS denial and expect success on Azure.
  Add live-only service-SAS batch result/committed-entity checks for INT-016;
  separately captured batch request/response evidence remains an interoperability gate.
- [x] Pass 21 Table xUnit cases, including three Azurite integrations, and 60
  top-level tests/subtests in eight focused Perl files. Pass 17 offline visual
  fixture/script checks and eight mocked SAS-parent cleanup checks. A synthetic
  isolated live AppHost passed six wiring assertions with exit 0; all three
  Azure-writing resources stayed unstarted and the helper AppHost was stopped.
- [x] Add a separate temporary, explicit-start `perl-table-live-visual-check`
  retaining one unique table and one entity: PartitionKey `visual`, RowKey
  `001`, Message `Perl Azure SDK Table visual verification`. Disable retries
  and automatic cleanup; guard the exact account and public HTTPS endpoint.
- [x] Record the user's confirmation of the Table live/visual check and that
  the retained table existed in Azure. Do not attribute offline assertion counts
  or unreviewed wire captures to that confirmation.
- [x] Remove the temporary visual script/registration and adjust configuration
  tests before committing; rerun Table Azurite integrations and affected
  configuration cases without live parameters. All 21 Table cases passed, then
  passed again under Aspire 17; the combined Perl check passed 86 tests/subtests.
- [ ] Confirm manual deletion of the retained sample and final Storage teardown.

See [the Table run and portal steps](guides/testing.md#table-storage).
No real Azure Table requests were made during preparation. Table success will
not close independent SAS/reference-SDK, App Configuration, or final
sample/account/group/credential teardown gates.

#### Storage Acceptance Rerun

Prior Blob/Queue/Table approvals remain historical evidence. The user requested
restoring their retained probes to repeat acceptance after the shared transport
fix; this does not remove normal self-cleaning live tests or switch CI to Azure.

- [x] Restore live-only explicit-start Blob uploader, Queue message, and Table
  entity probes. Reuse `perlsdklivetest`; apply existing credential/trust/late
  validation to all consumers, with Blob five and Queue/Table four consumers.
- [x] Run the complete automated suite: 91 .NET cases passed on emulators;
  every Perl layer passed 316 tests/subtests across 48 files. Manual network
  scripts skipped without the marker; new actual-probe fixtures passed 24 checks.
- [ ] User reruns normal live wiring/CRUD/SAS (and Blob protocol), then all three
  retained probes, and visually approves their new evidence.
- [ ] Delete only logged retained resources and remove temporary registrations,
  Queue/Table scripts, tooling fixture, and extra configuration expectations
  before commit; keep live mode and fixes. Restore counts to Blob four,
  Queue/Table three. Final account/group/credential teardown remains separate.

See [restored acceptance and portal steps](guides/testing.md#apphost-runbook).

#### App Configuration Rollout Verification

The three Storage visual spikes are user-confirmed. App Configuration uses a
different disposable store and read-write access-key connection string.

- [x] Add `AzureSdk:Target=live` with an exact masked prompt identifying
  Settings/Access settings/Read-write keys tab and the full `Endpoint`, `Id`, `Secret`
  string. Preserve unresolved missing input and the independent secret store.
- [x] Share secret-source precedence and live-only normal Perl CA trust with
  Storage; retain service-specific credential and public HTTPS/disposable-name
  validation. Reject malformed/duplicate fields and unsafe early/late input
  without disclosing credentials.
- [x] Register explicit-start no-Azure wiring and CRUD consumers; keep probes,
  captures, examples, and the mutation command emulator-only. Override inherited
  child aliases with the selected resource and reject mode/endpoint mismatches.
- [x] Keep forced emulator continuation checks, but honor actual Azure page
  boundaries for the two-key live check. Verify conditional CRUD, labels/tags,
  filtered iteration, and deletion/absence with reported cleanup failures.
- [x] After the Aspire 17 upgrade, pass 74 selected .NET cases: App Configuration
  21, Table 21, Blob configuration 14, Queue configuration 18. Pass 86 focused
  Perl tests/subtests, 21 offline live-script assertions with single-page cleanup,
  and six synthetic live wiring assertions; leave Azure CRUD unstarted.
- [x] Capture the initial actual run: wiring passed, CRUD exited 255 before its
  first assertion with an opaque Core error and cleanup warning; stop AppHost.
  Diagnostic rerun identified HTTP 599 from HTTP::Tiny rejecting an explicit
  `Host` header before request transmission.
- [x] Add bounded credential-redacted Core error output, including transport
  detail for HTTP 599, without changing expected typed errors or normal cleanup.
- [x] Add a temporary explicit-start visual key-value probe with label `visual`.
  Pass 21 App Configuration .NET cases and 60 Perl tests/subtests, including
  actual visual-script execution, no-cleanup checks, and unsafe-target guards.
  Correct stable Testing package source routing without changing chosen versions.
- [x] Fix the verified Host incompatibility: sign canonical wire authority,
  preserve logical signing headers, and let HTTP::Tiny generate its matching
  `Host`; reject mismatches explicitly without weakening TLS. Pass 64 focused
  Perl tests/subtests, including real backend header preparation and wire
  signature checks for six host/port variants, plus all five emulator integrations.
- [ ] Rerun the CRUD/HMAC resource against a disposable Azure App
  Configuration store with a read-write connection string and review redacted
  output/cleanup. The Host fix is verified offline, but the AppHost was stopped
  when automatic Azure verification was attempted; restart manually. Offline
  verification is not evidence of a successful Azure CRUD run.
- [ ] After CRUD passes, inspect the retained visual key in Configuration
  explorer; record approval, delete its exact key/label entry, and remove the
  temporary script/registration/three-consumer expectations before commit.
- [ ] Prove actual multi-page Azure results and snapshot lifecycle; the small
  CRUD smoke and emulator snapshot-control-flow tests do not close these gates.
- [ ] Delete the App Configuration store/group and remove its local credentials
  after remaining checks; keep Storage sample/group deletion separate.

See [App Configuration setup and commands](guides/testing.md#app-configuration).

#### Live Mode Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Test structure | Same resource names with a swapped implementation for Shared Key tests; live-only resources for SAS tests | Separate live-only verifier resources, as Phase 14 currently plans | Separate resources are harder to wire incorrectly but duplicate tests; the hybrid reuses coverage while keeping the owner key away from SAS-only processes |
| Resource provisioning | Manually created disposable resources, consumed by connection string | Aspire provisioning or `RunAsExisting` | Both authenticate through Entra with endpoint-only connection data, and Aspire-provisioned Storage likely disables Shared Key access; the Perl SDK has no Entra support yet. Revisit after the identity work |
| Secret collection | Dashboard prompt for manual live runs, with optional saving to user secrets; preloaded user secrets or environment variables for unattended runs | Require saved credentials before AppHost startup | Mandatory pre-saving prevents interactive entry; direct arguments and checked-in settings leak credentials |
| Validation timing | Reject unsafe supplied configuration at startup and validate resolved credentials before any Perl process starts | Reject missing credentials at startup, or remove validation to allow prompting | Startup rejection prevents the UI flow; removing validation would let prompted values bypass disposable-account and endpoint guards |
| Parameter descriptions | Name the exact credential/authentication method, portal location, required shape and scope, and rejected alternatives | Generic "Blob secret" or "Storage key" prompt | Generic labels led to confusion between the full account connection string, key alone, endpoint, and SAS; descriptive masked input was verified live |
| Certificate trust | Live-only `CertificateTrustScope.None` keeps Perl's normal public roots and TLS verification | Inject Aspire's development-only CA directory, import Azure leaf certificates, or disable verification | The injected `SSL_CERT_DIR` caused HTTP 599 certificate verification failures; normal Perl trust fixed the actual Azure run without weakening TLS |
| App Configuration credential | Full read-write access-key `Endpoint;Id;Secret` string for its own disposable store | Read-only keys, Storage connection strings, or endpoint-only Entra resources | Conditional CRUD requires HMAC write/delete authority; the implemented client does not support Entra authentication |
| App Configuration paging | Preserve forced emulator coverage and honor service-provided live page boundaries | Require a continuation token for two live keys | Azure need not paginate a small result; real multi-page proof remains a separate gate rather than a fabricated token |
| Visual evidence and cleanup | Keep normal smoke tests self-cleaning; use a separate temporary single-object/message/entity probe for portal inspection | Leave normal test resources behind permanently | A one-off retained sample provides visual evidence without removing lifecycle assertions or creating an enduring billable fixture |
| Table deletion timing | Check actual DELETE acceptance, separate missing-target semantics, and exact live `TableBeingDeleted` cleanup state | Repeat DELETE immediately, sleep arbitrarily, or suppress every 409 | Azure deletion takes at least about 40 seconds; explicit states avoid timing assumptions without hiding unrelated errors or claiming completed teardown |
| Live trigger | Opt-in flag and manual CI dispatch | Live tests on every commit | Every-commit runs need long-lived cloud credentials and create ongoing cost |

#### Blob Spike Decisions

The user workflow is in
[the live Azure testing runbook](guides/testing.md#live-azure-tests). The spike follows the selections below; deferred release gates remain open:

| # | Decision | Options | Selection for the Blob spike |
| --- | --- | --- | --- |
| D1 | Live-mode key and values | `AzureSdk:Target=live` or `AzureSdk:Live=true`, passed as `aspire start ... -- --AzureSdk:Target=live` or `AzureSdk__Target` | `AzureSdk:Target` with `emulator` (default) or `live`, so a future target such as a staging account fits |
| D2 | Resources that run in live mode | Core only (`blob-storage.t`, `blob-sas.t`, `protocol-verify.pl`) or also the watcher, manual reader, and example | Core only for the spike; add workflows later if they prove SDK behavior not already covered |
| D3 | SAS source | Tests issue SAS from the account key (current `SasTestSupport`) or receive externally generated SAS as secret parameters | Self-issued SAS for the spike, keeping the keyless child; add Azure CLI-issued SAS before closing Step 5's independence item |
| D4 | HTTPS-only SAS case | Drop it, invert it (expect success over HTTPS), or test denial against an `http://` endpoint | Invert it in live mode; secure-transfer accounts reject plain HTTP before SAS evaluation |
| D5 | `protocol-verify.pl` container name | Keep fixed `phase3-verify` or add a unique suffix | Unique suffix; Azure returns `409 ContainerBeingDeleted` when a deleted name is reused within seconds |
| D6 | `upload-file` command test | Emulator-only or add container cleanup | Emulator-only, with no permanent live counterpart. A separate temporary seed upload was visually approved and its registration removed; normal Blob tests still clean up their data |
| D7 | `harness-contract.t` | Assert `AZURE_SDK_TEST_MODE` per mode or exclude it from live mode | Assert per mode; it proves the AppHost wiring for live mode too |
| D8 | `UserSecretsId` scope | One per AppHost or one shared ID | One per AppHost; each store holds only its own service's secrets |
| D9 | Disposable-account guard | Account-name prefix such as `perlsdklive`, an explicit allowlist parameter, or none | Name-prefix check before any create or delete; cheap and hard to bypass by accident |
| D10 | Live run entry point | Manual `aspire start` only, or also `[LiveFact]` xUnit cases | Manual live mode only, per user clarification; xUnit always runs emulator integrations with no extra steps |
| D11 | Timeouts | Reuse the 60-second startup and 2-minute resource limits or raise them in live mode | Raise the resource limit in live mode only after a measured run shows it is needed |
| D12 | Evidence | Keep only redacted TAP output, or also save redacted captures under `local/` | Redacted TAP output for the spike; captures only for divergences worth recording |
| D13 | Manual credential entry | Require pre-saved credentials or use the dashboard's unresolved-parameter prompt | Prefer dashboard entry with optional **Save to user secrets**; use the exact Shared Key connection-string label, source, shape, and exclusions. Keep preloaded credentials supported and validate every resolved value before starting a Perl consumer. Live-verified on 2026-10-30 |
| D14 | Live Perl certificate trust | Keep Aspire's injected development roots, retain normal Perl trust, or disable TLS verification | Live-only `CertificateTrustScope.None` retains normal public roots. TLS verification stays enabled; actual Azure Shared Key, SAS, and protocol runs passed |
| D15 | Storage account lifetime and rollout order | New account per service or one isolated account across the Storage campaign | Keep `perlsdklivetest` for Blob -> Queue -> Table and remaining Storage tests; use independent secret stores and unique service-level resources; delete the group only after all Storage gates finish |

Gate: Phase 14 of the main roadmap is complete for every first-release client;
the Storage matrix passes Shared Key plus precomputed account/service SAS for
Blob, Queue, and Table; every advertised SAS input form has executable evidence;
and App Configuration HMAC and snapshots pass. Any unsupported claim is removed
from the stable artifact.

[Back to roadmap overview](#roadmap-overview)

## 6. Publish Contributor And Project Guidance

Outcome: the public repository explains project direction, contribution rules,
security reporting, and support boundaries.

- [x] Add [`CONTRIBUTING.md`](../CONTRIBUTING.md) with environment paths, focused test commands,
  formatting/style expectations, issue/PR expectations, and the rule that
  service dependencies and connection data remain Aspire-managed.
- [x] Add [`SECURITY.md`](../SECURITY.md) with a private vulnerability-reporting route and a clear
  statement of supported release versions.
- [x] Adopt standard Contributor Covenant 2.1 in
  [`CODE_OF_CONDUCT.md`](../CODE_OF_CONDUCT.md), retain upstream attribution,
  and link it from the contribution guide. Conduct and security reports go
  privately to the maintainer's approved email contact.
- [x] Convert the [main roadmap](plans/perl-azure-sdk-roadmap.md) into a public-facing view: completed scope,
  current release work, next candidates, and explicit non-goals. Keep detailed
  implementation plans linked but secondary.
- [x] Defer GitHub issue templates and public issue intake until the repository
  is ready to triage reports, per the maintainer's decision. Document the
  boundary in README, contributor guidance, and CPAN support metadata.
- [x] Verify license, repository URLs, author/contact metadata, and support
  expectations in README and CPAN metadata.

### Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Conduct | Standard Contributor Covenant 2.1 with a private reporting contact | Custom policy | Standard wording provides established scope and enforcement guidance |
| Security reporting | Maintainer-approved email in the repository and CPAN docs | Depend on GitHub private vulnerability reporting | Email is available now; GitHub's private-reporting setting was not verifiable |
| Public intake | Defer issue templates; document email contact and focused PR expectations | Publish templates immediately | The maintainer is not ready to triage GitHub issues |
| Project direction | Public milestone view with secondary technical plans | Keep every implementation phase on the front page | Preserve technical history without implying all services are committed |
| Packaging | Ship the three community policies and align metadata/POD | Keep policies repository-only | CPAN consumers retain support and private-reporting guidance in the artifact |

Validation: check Markdown diagnostics and local links, run `podchecker` on
the landing POD, and run the existing release builder in an isolated source
copy. Inspect generated CPAN metadata and require the community policies in
the resulting archive. No new Azure tests are required for these documentation
and packaging changes.

Gate: repository front-page links reach current roadmap, contribution,
security, license, and release guidance; no private operational detail or
credential appears in published docs.

Gate status: met on 2026-11-06. Markdown diagnostics, POD syntax, whitespace,
and 276 local links/anchors across nine Markdown files passed. The isolated
release builder passed all 28 packaged unit files and 237 tests both before
and during `disttest`, accepted the 142-entry archive allowlist, and loaded all
71 modules from an empty installation prefix. Generated CPAN metadata validates
the MIT license, repository, author/contact, and support-policy URL/email;
the archive contains all three community policies. No issue templates were
added, repository issue settings were not changed, and no Azure tests or
publication were performed. Step 7 is unblocked.

[Back to roadmap overview](#roadmap-overview)

## 7. Cut A CPAN Trial Release

Outcome: PAUSE and early adopters validate the real artifact without making it
the default stable installation.

- [x] Change the source version to `0.001_001` and add a matching dated
  `Changes` entry that identifies the release as a trial.
- [x] Run all Step 1, Step 4, and Step 5 gates from the exact release commit.
- [x] Upload through PAUSE using the process in the publication guide.
- [x] Confirm PAUSE permissions, indexing behavior, MetaCPAN rendering,
  dependencies, README/POD, and install commands.
- [x] Tag the exact accepted commit `v0.001_001`; never replace the uploaded
  archive or move the tag.
- [x] Collect packaging and API feedback for a short, defined trial window.

Gate status: met on 2026-11-30. Trial `0.001_001` surfaced two MetaCPAN
packaging defects: 22 `class ... :isa(...)` modules were omitted from
`release.provides`, and root GitHub Markdown files appeared above `Modules`
with Aspire notes and broken relative `docs/` links. Both were fixed and
validated in `0.001_002` (explicit `META_MERGE` `provides` for all 71 modules,
`CPAN::Meta::Validator` + `provides` coverage verification in
`build-cpan-release.pl`, root `.md` exclusion in `MANIFEST.SKIP`, and
dist-generated plain-text `README` from `src/lib/Azure/SDK.pod`).

Alternative: skip the CPAN trial and use a GitHub prerelease. This tests source
distribution but not PAUSE indexing, CPAN metadata, or normal CPAN installation.

Gate: trial artifact indexes as intended, installs cleanly, and has no
release-blocking reports.

[Back to roadmap overview](#roadmap-overview)

## 8. Publish The First Stable Release

Outcome: a normal CPAN release is available with evidence-backed claims.

- [x] Fix trial findings and rerun affected focused gates, then all release
  gates.
- [x] Change the version to `0.002`; summarize user-visible scope, limitations,
  and trial fixes in `Changes`.
- [x] Build from a clean tree and compare the archive with the release commit.
- [ ] Upload once through PAUSE and wait for successful indexing.
- [ ] Verify installation from a normal CPAN client in a clean environment.
- [ ] Tag the accepted source `v0.002` and publish matching repository release
  notes.

Gate: `Azure-SDK-0.002` is indexed on CPAN/MetaCPAN, clean installation passes,
and the repository tag identifies the exact accepted source.

[Back to roadmap overview](#roadmap-overview)

## 9. Announce And Observe The Release

Outcome: likely Perl and Azure users can find the project, and early feedback
feeds the next scoped milestone.

- [ ] Prepare one concise announcement: supported services, Perl 5.42+
  requirement, Aspire's maintainer role, current limitations, and contribution
  links.
- [ ] Publish only after CPAN installation and links are verified.
- [ ] Announce through relevant Perl community channels, the repository release,
  and personal/project channels that can be actively monitored.
- [ ] Avoid describing the package as Microsoft-supported or as full Azure SDK
  parity.
- [ ] Triage installation and correctness defects before new-service requests.
- [ ] After a defined feedback window, choose Cosmos DB, Service Bus transport
  research, identity, or hardening as the next milestone based on evidence.

Alternative: broad launch across many channels at once. Rejected unless the
maintainer has capacity to monitor and respond; a focused announcement produces
better support and feedback.

Gate: announcement links resolve, incoming reports have an owner, and the next
milestone decision is recorded in the main roadmap.

[Back to roadmap overview](#roadmap-overview)

## Risks And Mitigations

| Risk | Mitigation |
| --- | --- |
| Pre-1.0 is mistaken for permission to break users silently | Document compatibility intent and record every breaking change |
| Emulator behavior is presented as Azure parity | Require live gates or qualify/remove the claim |
| Trial version ordering causes a stable-version downgrade | Follow `0.001_001` with `0.002`, not `0.001` |
| Microsoft tooling discourages Perl-only contributors | Keep Perl-only tests first class and describe Aspire as an optional maintainer integration path |
| Live tests leak credentials or retain billable resources | Use Aspire secret parameters, redacted evidence, a dedicated resource group, and deletion as part of the gate |
| SAS support is inferred from Core or emulator tests | Require public-client Azurite tests plus account/service SAS live tests for Blob, Queue, and Table |
| A SAS leaks through a URL, exception, or test artifact | Redact complete query strings, use child-only secret injection, and test every failure path for disclosure |
| Publicity creates more support load than available capacity | Announce narrowly, state support boundaries, and prioritize correctness defects |

## Changelog

| Timestamp | Summary |
| --- | --- |