# Testing Guide

Run commands from the repository root. The test layers have different owners:
Perl tests own SDK behavior and TAP assertions, while xUnit owns Aspire AppHost
lifecycle, explicit resource execution, structured commands, and cleanup.
Examples use PowerShell and Windows paths; use `/` path separators in
Unix-like shells.

## Contents

- [Choose a path](#choose-a-path)
- [Test ownership and duplication](#test-ownership-and-duplication)
- [Perl-only setup](#perl-only-setup)
- [Perl tests](#perl-tests)
- [Aspire integration setup and tests](#aspire-integration-setup-and-tests)
- [Authentication evidence](#authentication-evidence)
- [Manual Aspire inspection](#manual-aspire-inspection)
  - [Blob emulator workflow](#blob-emulator-workflow)
- [Live Azure tests](#live-azure-tests)
  - [Credentials](#live-azure-credentials)
  - [Per-AppHost runbook](#apphost-runbook)
  - [Cleanup](#live-azure-cleanup)
- [Troubleshooting](#troubleshooting)

## Choose A Path

- **CPAN consumers:** After the first release, install `Azure::SDK` with a
  CPAN client on Perl 5.42+. The installer reads prerequisites from
  `Makefile.PL`; neither Carton nor Microsoft tooling is required. Start with
  the [README example](../../README.md#install-and-use).
- **Perl-only contributors:** Install Perl 5.42+ and a CPAN client, then run
  unit and smoke tests from this checkout. No .NET SDK, Aspire, Docker, VS Code,
  or C# Dev Kit is needed. This path cannot prove emulator or live-Azure behavior.
- **Aspire integration contributors:** Also install the [.NET 11 SDK](https://dotnet.microsoft.com/download/dotnet/11.0)
  ([.NET 10](https://dotnet.microsoft.com/download/dotnet/10.0) is supported as a fallback),
  the [Aspire CLI](https://aspire.dev/get-started/install-cli/) for manual
  inspection, and a running [supported container runtime](https://aspire.dev/get-started/prerequisites/)
  such as Docker Desktop. Automated xUnit suites start AppHosts with
  `dotnet test`; they do not invoke the Aspire CLI or require C# Dev Kit.
  Install Perl dependencies as for the Perl-only path.

VS Code's C# Dev Kit is optional editor tooling, not a prerequisite for
`dotnet test` or the Aspire CLI. Its [license terms](https://aka.ms/vs/csdevkit/license)
and the [Visual Studio Community license terms](https://visualstudio.microsoft.com/license-terms/vs2026-ga-community/)
are separate. Individual, open-source, classroom, non-enterprise organization,
and enterprise use have different terms. Check Microsoft's current terms for
your own situation; this guide does not grant a tooling license.

## Test Ownership And Duplication

The one-off coverage audit is complete. Keep ownership rules here rather than
maintaining a second catalog of test names and counts:

- **Perl unit tests** (`tests/unit/**/*.t`, run via `prove`) own deterministic
  parsing, signing, pipeline, paging, failure, and safety cases. Put regressions
  beside their existing owner, not in separate review-specific files.
- **Perl integration scripts** (`tests/integration/**/*.pl`, run via Aspire and
  xUnit) own one focused SDK behavior per script against the actual emulator or
  selected live service. Keep pure `.pl` integration scripts strictly separate
  from `prove` `.t` unit tests so neither layer weakens its contract to be
  dual-compatible. Positive scripts run the single behavior and exit zero;
  negative scripts invoke the disallowed SDK path directly so the SDK `die`s
  raw without `eval` or `Test::More` wrappers. Legacy multi-behavior `.t`
  integration files are being split incrementally into per-behavior `.pl`
  scripts.
- **xUnit** owns AppHost startup, configuration guards, named resource
  execution, terminal status, timeout, bounded diagnostics, structured commands,
  disposal, and per-case assertions. For positive `.pl` scripts, xUnit calls
  `RunResourceAsync` and asserts expected markers and secret redaction. For
  negative `.pl` scripts, xUnit `[Theory]` cases call
  `RunResourceExpectingFailureAsync`, assert non-zero exit and exact SDK error
  substrings, and call `AssertNoSecretLeakAsync`.
- **Tooling unit and workflow tests** cover different boundaries: script
  branches versus real subprocesses, checkpoints, and emulator interaction.
- **Redaction checks** remain at Core, script, AppHost, and fixture boundaries
  because each can disclose secrets independently. Likewise, offline signing
  and real-service authorization are not duplicate proof.

Consolidate cases that repeat the same behavior in the same layer. Reuse
captured fixtures where appropriate, while keeping synthetic responses for
controlled malformed/error states. Obtain current counts from test discovery
and completed runs; historical release evidence is not a live inventory.

## Perl-Only Setup

From the repository root, check your Perl version and install dependencies
declared by `Makefile.PL` with a CPAN client such as `cpanm`:

```powershell
perl -v
cpanm --installdeps .
```

Alternatively, `cpanfile` supports a local Carton install; `carton install`
creates an untracked `cpanfile.snapshot` on first use. The commands below use
dependencies installed via `cpanm --installdeps .` so direct `prove` can load
them. CPAN distribution installs use `Makefile.PL` metadata too.

## Perl Tests

Run all offline tests:

```powershell
prove -r -I src\lib tests\unit\ tests\tooling\ tests\smoke\
```

Run one layer:

```powershell
prove -r -I src\lib tests\unit\
prove -r -I src\lib tests\tooling\
prove -r -I src\lib tests\smoke\
```

Run one test file with verbose TAP output:

```powershell
prove -v -I src\lib tests\unit\storage-blobs-protocol.t
```

Unit tests use recording transports and local fixtures and ship in the CPAN
distribution, so they must not load files outside `src/lib/` and
`tests/fixtures/`. Tooling tests cover repository-only helpers under
`apphosts/scripts/` and `tests/manual/`, plus offline contracts for temporary live
visual probes under `tests/integration/`. They are excluded from the distribution.
Smoke tests check repository fixtures and harness behavior without starting
containers. None of these layers proves behavior against an emulator or live
Azure.

Helpers under `apphosts/scripts/` are owned by Aspire integration and live-test
workflows. Launch them through AppHost resources or resource commands using the
[AppHost runbook](#apphost-runbook), not as standalone test entry points.
`src/scripts/build-cpan-release.pl` is separate release tooling and does not
require Aspire.

## Aspire Integration Setup And Tests

Check the .NET SDK, Aspire CLI, and container runtime before running the
emulator suite. The CLI check is for manual AppHost operations; the tests
themselves use `dotnet test`.

All AppHosts under `apphosts/` use `Microsoft.NET.Sdk` with
`Aspire.Hosting.AppHost` `17.0.0`, matching the stable Aspire `17.0.0` hosting,
testing, and Perl integration packages pinned in `Directory.Packages.props`.
`Directory.Build.props` selects `net11.0` when building with a .NET 11+ SDK and
falls back to `net10.0` on a .NET 10 SDK (or when explicitly overridden with
`-p:AzureSdkTargetFramework=net10.0`). Feature suites with many explicit
per-behavior Perl scripts use dedicated feature AppHosts (such as
`Storage.Blobs.HttpOptIn.AppHost`, `Storage.Queues.HttpOptIn.AppHost`, and
`Storage.Tables.HttpOptIn.AppHost`) so primary service AppHosts stay focused and
fast.

```powershell
dotnet --version
aspire --version
docker info --format '{{.ServerVersion}}'
```

Use your container runtime's equivalent of `docker info` if not using Docker.
See the [Aspire CLI install guide](https://aspire.dev/get-started/install-cli/)
for platform-specific installation and PATH setup. The AppHosts under
`apphosts/` manage their own emulators; never start a separate container with
hard-coded ports or credentials for these tests.

Run the complete integration suite:

```powershell
dotnet test tests\aspire\PerlAzureSdk.IntegrationTests.slnx
```

Run only the shared harness tests or one service suite:

```powershell
dotnet test tests\aspire\PerlAzureSdk.AspireTesting.Tests\PerlAzureSdk.AspireTesting.Tests.csproj
dotnet test tests\aspire\Storage.Blobs.Tests\Storage.Blobs.Tests.csproj
dotnet test tests\aspire\Storage.Queues.Tests\Storage.Queues.Tests.csproj
dotnet test tests\aspire\Storage.Tables.Tests\Storage.Tables.Tests.csproj
dotnet test tests\aspire\AppConfiguration.Tests\AppConfiguration.Tests.csproj
```

The integration flow is:

1. xUnit creates one `DistributedApplication` from the service's AppHost for
   each test class.
2. The AppHost starts its emulator and registers related Perl scripts as
   explicit-start resources. Explicit resources do not run merely because the
   AppHost started.
3. `WithReference(...)` injects the emulator endpoint and credentials into the
   Perl process. `WaitFor(...)` prevents that process from starting before its
   dependency is ready.
4. The xUnit method starts one named Perl resource through Aspire's resource
   command API. The AppHost sets `ASPIRE_INTEGRATION_TESTS=1` for integration
   scripts.
5. For per-behavior `.pl` integration scripts, each script tests one behavior
   only: positive scripts exit zero (`RunResourceAsync`) and emit a concise
   status line, while negative scripts let the SDK `die` raw so xUnit
   `[Theory]` tests verify non-zero exit, exact error diagnostics
   (`RunResourceExpectingFailureAsync`), and absence of raw connection secrets
   (`AssertNoSecretLeakAsync`). Remaining legacy `.t` integration files emit
   TAP and require exit code zero until migrated.
6. Structured command tests call commands attached to an emulator resource and
   assert the returned data, validation failures, and credential redaction.
7. xUnit disposes the AppHost after the class, which stops its resources and
   containers.

This split keeps dynamic ports and credentials in the Aspire resource graph.
Tests must not start an emulator separately or hard-code its connection string.

The shared xUnit fixture explicitly selects `AzureSdk:Target=emulator`, so
ambient live-mode settings and saved Azure secrets cannot switch normal
`dotnet test` runs to Azure. All four service AppHosts can reuse their core Perl
resources with an opt-in runtime flag; see [live Azure tests](#live-azure-tests).

Passing emulator integrations does not prove live-Azure compatibility. The App
Configuration emulator uses anonymous local requests, so its HMAC path is
covered offline only. Emulator 1.0.2 also lacks snapshot routes, so snapshot
coverage in the emulator suite remains an offline request, response, polling,
and model contract. Live snapshot validation is a separate release requirement.

## Authentication Evidence

Authentication claims require evidence at three boundaries:

| Boundary | Responsibility |
| --- | --- |
| Unit | Constructor selection, connection parsing, query preservation, retry application, rejection rules, and redaction |
| Aspire-managed emulator | Public client sends accepted authenticated requests without hidden credential fallback |
| Live Azure | Azure accepts the release-candidate client and independently issued credential |

The Storage AppHosts expose Shared Key integration resources and separate
explicit-start SAS integration resources for Blob, Queue, and Table. Their SAS
test flow:

1. Start and wait for the existing Aspire-managed Azurite resource.
2. Use the Aspire-injected account key only in a setup/cleanup helper.
3. Generate a short-lived, least-privilege account or service SAS with a
   reference implementation.
4. Inject only the endpoint and SAS into the Perl child process.
5. Construct the public Perl client through each advertised input form:
   endpoint plus `Credential::Sas`, SAS-bearing URL, and
   `SharedAccessSignature` connection string.
6. Run the service's representative operation set and assert that no Shared Key
   `Authorization` header is added.
7. Prove expired, tampered, wrong-service, and insufficient-permission SAS
   values fail without leaking the token in TAP, Aspire logs, exceptions, or
   test artifacts.

The SAS consumer test must not generate the token with the Perl implementation
under test. Use Azure CLI, PowerShell, a reference Azure SDK, or a small
test-only helper so a matching bug in issuance and consumption cannot pass by
self-consistency.

### Live-Azure Release Matrix

Live testing remains opt-in and Aspire-managed. All four service AppHosts
support `AzureSdk:Target=live`; follow the [runbook below](#apphost-runbook)
for routine reruns. The full release matrix also requires independent
credential interoperability and service-specific checks beyond those runbook
resources. A portal-generated SAS or visual inspection alone is not an
assertion-based release gate.

The maintainer confirmed the first-release live-Azure gate complete on
2026-11-06. The [release checklist](../initial-release-roadmap.md#5-validate-against-live-azure)
owns that status and its historical evidence; this guide describes how to
rerun checks, not a new Azure verification.

| Service | Shared Key | Precomputed account SAS | Precomputed service SAS |
| --- | --- | --- | --- |
| Blob | Required | Required | Required |
| Queue | Required | Required | Required |
| Table | Required | Required | Required |
| App Configuration | HMAC access key required | Not applicable | Not applicable |

For each Storage service:

1. Create uniquely named disposable resources with an owner credential kept in
   the AppHost secret store.
2. Generate short-lived HTTPS-only account and service SAS values independently
   of the Perl SDK. Backdate the start time to tolerate clock skew.
3. Inject credentials only into their intended child resources. The SAS-only
   child must not receive the account key.
4. Run lifecycle, paging, condition, and expected-error checks with Shared Key,
   account SAS, and service SAS, limited to operations each SAS permits.
5. Run at least one independently generated SAS through both Perl and a
   reference SDK.
6. Scan bounded output and test artifacts for account keys, authorization
   headers, `SharedAccessSignature`, and SAS query parameters.
7. Delete the complete resource group, remove local secrets, and record only
   sanitized results.

Passing this matrix supports claims for precomputed account/service SAS
consumption. It does not prove SAS generation, stored access policies,
user-delegation SAS, Entra authentication, or Private Link.

## Manual Aspire Inspection

Use the Aspire CLI when diagnosing one resource or viewing its logs. This Blob
example starts the AppHost in isolated mode, waits for Azurite, runs one
explicit integration resource, and reads its output:

```powershell
$appHost = 'apphosts\Storage.Blobs.AppHost\Storage.Blobs.AppHost.csproj'
aspire start --apphost $appHost --isolated --non-interactive
aspire wait blobs --apphost $appHost --non-interactive
aspire resource test-02-blob-crud-and-paging start --apphost $appHost --non-interactive
aspire logs test-02-blob-crud-and-paging --apphost $appHost --non-interactive
aspire stop --apphost $appHost --non-interactive
```

See [test ownership](#test-ownership-and-duplication) for assertion boundaries
and the [README](../../README.md) for service resource names and manual workflows.

### Blob Emulator Workflow

The watcher, `upload-file` dashboard command, and manual reader are local
emulator workflows, not live-Azure tests. They remain useful for checking
upload commands, overwrite detection, and persisted checkpoints. The Blob
xUnit suite automates these workflow boundaries.

Start the Blob AppHost and watcher, then upload the checked-in
[`alpha-blob.txt`](../../data/seed/blob/alpha-blob.txt) fixture:

```powershell
$appHost = 'apphosts\Storage.Blobs.AppHost\Storage.Blobs.AppHost.csproj'
aspire start --apphost $appHost --isolated --non-interactive
aspire wait blobs --apphost $appHost --non-interactive
aspire resource tool-blob-watcher start --apphost $appHost --non-interactive
aspire resource blobs upload-file --file 'seed/blob/alpha-blob.txt' --apphost $appHost --non-interactive
aspire logs tool-blob-watcher --apphost $appHost --non-interactive
```

The upload command accepts only files below `data/`, rejects absolute paths,
traversal, symlinks, and reparse points, and resolves credentials at execution
time. Its output reports the `phase3-files` container, `alpha-blob.txt` Blob,
byte count, and ETag without credentials.

Watcher output should contain the fixture's exact content between
`blob-content-begin name=alpha-blob.txt` and
`blob-content-end name=alpha-blob.txt`, followed by
`blob-processed container=phase3-files name=alpha-blob.txt etag=...`.
Uploading again overwrites the Blob, changes its ETag, and triggers another
event. A saved name/ETag suppresses unchanged Blobs across restarts; the
checkpoint uses `aspire-resource:blobs`, not a dynamic emulator port.
Checkpoint writes are atomic and follow output flush, so a crash can repeat
output: delivery is at least once, not exactly once.

For direct SDK inspection, obtain the running watcher's current
`BLOBS_CONNECTIONSTRING` from the Aspire dashboard and supply it through a
protected environment variable in your shell. Do not paste it into command
history, logs, or source. Then run the bounded reader and clear the variable:

```powershell
perl tests\manual\blob-test.pl --container phase3-files --blob alpha-blob.txt
Remove-Item Env:\BLOBS_CONNECTIONSTRING
```

The reader refuses missing configuration and prints at most 1 MiB by default.
Set `AZURE_SDK_BLOB_MAX_PRINT_BYTES` to change the bound. Obtain a fresh
connection string after restarting Aspire because emulator ports can change.

Storage Explorer is optional: choose **Connect -> Storage account or service
-> Connection string**, paste the current Aspire-provided connection string,
and inspect `phase3-files`. Its default Azurite shortcut may use the wrong
port.

Stop the AppHost when finished:

```powershell
aspire stop --apphost $appHost --non-interactive
```

To replay unchanged Blobs or recover from a checkpoint mismatch, stop the
AppHost first, remove only its checkpoint, then restart and repeat the watcher
and upload steps:

```powershell
if (Test-Path local\blob-watcher\processed.json) {
    Remove-Item local\blob-watcher\processed.json
}
aspire start --apphost $appHost --isolated --non-interactive
```

Do not edit checkpoint identity by hand.

## Live Azure Tests

The same Perl integration `.t` resources can run against emulators or
disposable Azure resources. Each service AppHost accepts
`AzureSdk:Target=live`; normal `dotnet test` and CI explicitly select emulators
and never ask for live secrets.

Before submitting a new or changed integration, run its AppHost's live
checklist below and confirm every listed resource finishes with exit code
`0`. Passing the routine checklist does not replace the additional
[release-matrix checks](#live-azure-release-matrix), including independent SAS
cross-consumption, real multi-page results, and App Configuration snapshots.

### Live Azure Rules

- **Disposable targets only.** Storage account and App Configuration store
  names must start with `perlsdklive` and use public HTTPS Azure endpoints;
  the AppHost rejects other targets. Provision them in a dedicated resource
  group and agree on a cost ceiling.
- **Credentials through the dashboard.** Paste them into the
  **Unresolved parameters -> Enter values** prompt. **Save to user secrets**
  is optional. Never put credentials in source, CLI arguments, logs, or chat.
- **One AppHost at a time**, launched from the repository root without
  `--isolated` (isolated mode uses a separate user-secret store).
- **Resources are explicit-start.** Start them in the listed order from the
  dashboard, or with
  `aspire resource <name> start --apphost $appHost --non-interactive`. Each
  must reach **Finished / exit code 0** before the next.
- **Normal tests clean up** their uniquely named containers, queues, tables,
  or keys. Visual checks deliberately retain one sample for portal
  inspection; delete only the exact item they log.

### Live Azure Credentials

Install the Perl dependencies, .NET SDK, and Aspire CLI described above.
Live mode uses existing Azure resources rather than starting emulators; it
does not require a container runtime.

| AppHost | Credential | Azure portal location |
| --- | --- | --- |
| Blob, Queue, Table | Full Storage account Shared Key connection string with `AccountName` and `AccountKey` | Storage account -> **Access keys** -> **key1** or **key2** -> **Connection string** |
| App Configuration | Full read-write `Endpoint;Id;Secret` connection string from its own store | App Configuration store -> **Settings** -> **Access settings** -> **Read-write keys** tab -> **Connection string** |

Use one disposable Storage account for the three Storage AppHosts and enter
its connection string into each AppHost's own user-secret store or dashboard
session. Never enter a key alone, an endpoint, a SAS token, or a read-only key.
The SAS integration resources use the owner credential only for setup,
independent token issuance, and cleanup; their consumer children receive no
account key.

### AppHost Runbook

Integration resources use numbered `test-01-...` prefixes so they sort in
execution order below the target resource in the Aspire dashboard.

#### Blob Storage

```powershell
$appHost = 'apphosts\Storage.Blobs.AppHost\Storage.Blobs.AppHost.csproj'
aspire start --apphost $appHost -- --AzureSdk:Target=live
```

1. `test-01-connection-wiring` - wiring only; no Azure requests.
2. `test-02-blob-crud-and-paging` - Shared Key lifecycle, paging, conditions.
3. `test-03-blob-sas-auth` - account/service SAS in a keyless child.
4. `test-04-blob-raw-protocol` - raw protocol and error-envelope checks.
5. `test-05-portal-visual-check` - retains `alpha-blob.txt` in the logged
   `perl-sdk-visual-<guid>` container. In the portal, open **Storage browser ->
   Blob containers** and inspect the file.

```powershell
aspire stop --apphost $appHost
```

#### Queue Storage

```powershell
$appHost = 'apphosts\Storage.Queues.AppHost\Storage.Queues.AppHost.csproj'
aspire start --apphost $appHost -- --AzureSdk:Target=live
```

1. `test-01-connection-wiring` - wiring only; no Azure requests.
2. `test-02-queue-crud-and-messages` - Shared Key lifecycle and messaging.
3. `test-03-queue-sas-auth` - account/service SAS in a keyless child.
4. `test-04-portal-visual-check` - retains one message in the logged
   `Retained queue:`. In the portal, open **Storage browser -> Queues** and
   peek the message.

```powershell
aspire stop --apphost $appHost
```

#### Table Storage

```powershell
$appHost = 'apphosts\Storage.Tables.AppHost\Storage.Tables.AppHost.csproj'
aspire start --apphost $appHost -- --AzureSdk:Target=live
```

1. `test-01-connection-wiring` - wiring only; no Azure requests.
2. `test-02-table-crud-and-txns` - entities, paging, ETags, transactions.
3. `test-03-table-sas-auth` - account/service SAS in a keyless child.
4. `test-04-portal-visual-check` - retains entity PartitionKey `visual`,
   RowKey `001` in the logged `Retained table:`. In the portal, open
   **Storage browser -> Tables** and inspect the entity.

```powershell
aspire stop --apphost $appHost
```

#### App Configuration

```powershell
$appHost = 'apphosts\AppConfiguration.AppHost\AppConfiguration.AppHost.csproj'
aspire start --apphost $appHost -- --AzureSdk:Target=live
```

1. `test-01-connection-wiring` - wiring only; no Azure requests.
2. `test-02-config-crud-and-paging` - HMAC CRUD, labels, ETags, filtered
   listing.
3. `test-03-portal-visual-check` - retains the logged **Retained key** with
   label `visual`. In the portal, open **Configuration explorer**, filter label
   `visual`, and inspect the key.

```powershell
aspire stop --apphost $appHost
```

### Adding Live Mode To A New Integration

- Branch on `AzureSdk:Target` in the AppHost. In live mode, add a connection
  string parameter through a shared helper such as
  [`StorageLiveTestConfiguration`](../../apphosts/PerlAzureSdk.AppHost.Commands/StorageLiveTestConfiguration.cs)
  or
  [`AppConfigurationLiveTestConfiguration`](../../apphosts/PerlAzureSdk.AppHost.Commands/AppConfigurationLiveTestConfiguration.cs)
  with its own user-secret store.
- Give the prompt an exact label, the portal location, the required shape,
  and the rejected alternatives. Leave missing values unresolved so the
  dashboard can ask for them.
- Register the shared `connection-wiring.t` wiring resource (`test-01-connection-wiring`)
  and the service's integration resources as explicit-start using numbered
  `test-0N-...` names, passing `AZURE_SDK_TEST_MODE`. Keep captures, examples,
  and AppHost commands emulator-only.
- Apply the live consumer configuration so credentials are validated before
  any Perl process starts and Perl keeps its normal CA trust with TLS
  verification on.
- Use unique resource names and checked cleanup in tests. Add the AppHost to
  this runbook.

### Live Azure Cleanup

Stopping Aspire does not delete Azure resources. After portal inspection,
delete the exact retained sample identified in each visual-check log. After
the campaign, delete each dedicated disposable resource group in the Azure
portal or with `az group delete --name <group> --yes`, verify deletion
completed, then remove any saved credentials:

```powershell
dotnet user-secrets remove 'ConnectionStrings:blobs' --project apphosts\Storage.Blobs.AppHost\Storage.Blobs.AppHost.csproj
dotnet user-secrets remove 'ConnectionStrings:queues' --project apphosts\Storage.Queues.AppHost\Storage.Queues.AppHost.csproj
dotnet user-secrets remove 'ConnectionStrings:tables' --project apphosts\Storage.Tables.AppHost\Storage.Tables.AppHost.csproj
dotnet user-secrets remove 'ConnectionStrings:configuration' --project apphosts\AppConfiguration.AppHost\AppConfiguration.AppHost.csproj
```

Clear any live credential environment variables you supplied, and retain only
sanitized results. Do not save raw connection strings or SAS values as
evidence.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Perl rejects `class` or `use 5.042000` | Run `perl -v` and confirm the shell uses Perl 5.42+; check which Perl is first on `PATH` before installing dependencies. |
| Missing CPAN module or SSL/XML build failure | Rerun `cpanm --installdeps .` from the repository root. Check the CPAN client's build log for the failing prerequisite (notably `XML::LibXML`, `IO::Socket::SSL`, and `Net::SSLeay`) and install its platform build requirements. A Carton install alone does not put modules on direct `prove`'s library path. |
| `dotnet test` cannot target the AppHost | Verify `dotnet --version` reports a .NET 11 or .NET 10 SDK and that package restore can reach NuGet.org via [`nuget.config`](../../nuget.config). C# Dev Kit does not fix CLI restore failures. |
| `aspire` command not found | Install the CLI from the [official guide](https://aspire.dev/get-started/install-cli/), reopen the shell to update `PATH`, then check `aspire --version`. `dotnet test` can still run without the CLI. |
| Container engine unavailable | Start Docker Desktop or your supported runtime and check `docker info --format '{{.ServerVersion}}'` (or its equivalent). The integration tests need a running engine; offline Perl tests do not. |
| Emulator does not become ready | Run the focused service suite, then start its AppHost with the [manual inspection steps](#manual-aspire-inspection) and inspect the resource logs. Keep connection injection in `WithReference(...)`; do not launch an unrelated emulator with a hard-coded connection string. |
| Port already in use | Stop a previous AppHost with `aspire stop --apphost $appHost` (using the same project path as the manual example), then restart in isolated mode. If another process owns the reported port, identify it from the runtime or OS listener list before changing its configuration. |
| Upload command disabled or path rejected | Wait for `blobs` readiness and pass a relative file below `data/`; absolute paths, traversal, symlinks, and reparse points are rejected. |
| Reader or Storage Explorer cannot connect after restart | Use the current Aspire-provided `BLOBS_CONNECTIONSTRING`, not a stale dynamic port or the default Azurite shortcut. |
| Watcher skips an unchanged Blob or reports checkpoint mismatch | Unchanged name/ETag suppression is expected. To replay or recover, stop Aspire and [reset the checkpoint](#blob-emulator-workflow); do not edit its identity. |
| Live resource fails immediately after dashboard entry | Enter the full connection string for a disposable `perlsdklive` target, not a key alone, endpoint, or SAS. |
| Live HTTP `599` certificate verification failure | Restart in live mode so Perl uses its normal CA trust; never disable verification. |
| Live `403 AuthorizationFailure` | Check the Storage firewall and allow the runner's public IP if required. |
| Live `403 KeyBasedAuthenticationNotPermitted` | Enable **Allow storage account key access** on the disposable account. |
| Live `409 TableBeingDeleted` | Azure deletion is still in progress; use a new table name. |
| Live App Configuration 401/403 | Use a read-write key and keep access-key authentication enabled. |
| Saved live secrets not found | Use the matching AppHost project path and omit `--isolated`; emulator isolation is not the live-mode launch recipe. |
