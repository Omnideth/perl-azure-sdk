# Authentication Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

This document owns the authentication architecture, decision gates, prerequisite
bug fixes, and delivery sequence for the Perl Azure SDK. It covers Shared Key
request signing, shared access signatures (SAS), and Microsoft Entra OAuth 2.0
bearer authentication across current and future service clients.

Public milestones live in [`perl-azure-sdk-roadmap.md`](../perl-azure-sdk-roadmap.md),
deferred feature IDs and back-application status in
[`delayed-implementation-features.md`](../delayed-implementation-features.md),
protocol differences in [`interoperability-roadmap.md`](../interoperability-roadmap.md),
implemented client behavior in [`current-auth-options.md`](../../guides/current-auth-options.md),
and initial-release evidence in [`initial-release-roadmap.md`](../../initial-release-roadmap.md).

Visual roadmap and decision canvases:

- **Interactive HTML Canvas**: [`auth-roadmap.html`](auth-roadmap.html) — self-contained browser/preview view with dependency graph, progress status, and chosen vs. rejected architecture diagrams.
- **Copilot Extension Canvas**: `perl-azure-sdk-auth-roadmap` in [`.github/extensions/auth-roadmap-canvas/extension.mjs`](../../../.github/extensions/auth-roadmap-canvas/extension.mjs) — live VS Code / Copilot side-panel that parses this file and supports interactive proposal comparisons.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Lock authentication model and completed baseline](#1-lock-authentication-model-and-completed-baseline) | - | ✅ Done |
| 2 | [Resolve Entra architecture and packaging decisions](#2-resolve-entra-architecture-and-packaging-decisions) | 1 | ✅ Done |
| 3 | [Verify Azure protocol, claims, and host-environment contracts](#3-verify-azure-protocol-claims-and-host-environment-contracts) | 1 | ✅ Done |
| 4 | [Fix Core transport, TLS, header, and error prerequisites](#4-fix-core-transport-tls-header-and-error-prerequisites) | 2, 3 | ✅ Done |
| 5 | [Harden Shared Key remote-HTTP enforcement](#5-harden-shared-key-remote-http-enforcement) | 1 | ✅ Done |
| 6 | [Build Core bearer policy and token credential foundation](#6-build-core-bearer-policy-and-token-credential-foundation) | 2, 3, 4 | ✅ Done |
| 6.5 | [Refactor Step 5 HTTP opt-in integration tests into dedicated AppHosts and per-behavior xUnit `[Theory]` suites](#65-refactor-step-5-http-opt-in-integration-tests-into-dedicated-apphosts-and-per-behavior-xunit-theory-suites) | 5 | ✅ Done |
| 6.6 | [Audit and split Blob Storage integration suites into dedicated AppHosts and per-behavior scripts](#66-audit-and-split-blob-storage-integration-suites-into-dedicated-apphosts-and-per-behavior-scripts) | 6.5 | ⬜ Planned |
| 6.7 | [Audit and split Queue Storage integration suites into dedicated AppHosts and per-behavior scripts](#67-audit-and-split-queue-storage-integration-suites-into-dedicated-apphosts-and-per-behavior-scripts) | 6.5 | ⬜ Planned |
| 6.8 | [Audit and split Table Storage integration suites into dedicated AppHosts and per-behavior scripts](#68-audit-and-split-table-storage-integration-suites-into-dedicated-apphosts-and-per-behavior-scripts) | 6.5 | ⬜ Planned |
| 6.9 | [Audit and split App Configuration and connection-wiring integration suites and finalize testing guide](#69-audit-and-split-app-configuration-and-connection-wiring-integration-suites-and-finalize-testing-guide) | 6.5 | ⬜ Planned |
| 7 | [Implement hosted, federated, and CLI credential chain](#7-implement-hosted-federated-and-cli-credential-chain) | 3, 6 | ⬜ Planned |
| 8 | [Retrofit existing clients for Entra authentication](#8-retrofit-existing-clients-for-entra-authentication) | 4, 6; 7 for `DefaultCredential` | ⬜ Planned |
| 9 | [Build Storage SAS issuance and user-delegation SAS](#9-build-storage-sas-issuance-and-user-delegation-sas) | 1 for account/service SAS; 6 and 8 for user-delegation SAS | ⬜ Planned |
| 10 | [Validate every advertised auth mode against live Azure](#10-validate-every-advertised-auth-mode-against-live-azure) | Newly advertised modes from 4-9 | 🟡 In progress |

## Goal, Scope, And Baseline

### Authentication Categories

The SDK targets three public data-plane authentication offerings:

1. **Shared Key request signing** (HMAC-SHA256) for services that expose local
   account or access keys (Azure Storage, Azure App Configuration).
2. **SAS delegation** for bounded, temporary authority passed without exposing
   the signing key (Storage account, service, and user-delegation SAS; future
   messaging SAS modeled separately).
3. **Microsoft Entra OAuth 2.0 bearer tokens** acquired through a service-neutral
   `TokenCredential` contract and authorized by each Azure service (typically
   through Azure RBAC).

Anonymous access is not a fourth production offering; it remains restricted to
explicit public-data operations or loopback emulators. Service-specific API keys,
resource tokens, or proof-of-possession schemes must be evaluated when their
clients enter scope rather than forced into these categories.

### Authentication, Authorization, Delegation, And Claims

| Concept | Question answered | SDK responsibility |
| --- | --- | --- |
| Authentication | Who or what is calling, or what secret does it prove? | Acquire Entra access token or sign request with Shared Key |
| Authorization | What may the caller do on this resource? | Enforced by Azure service (Azure RBAC, account key authority, SAS permissions) |
| Delegation | How is narrower temporary access granted to another caller? | Consume or issue bounded SAS tokens |
| OAuth 2.0 access token | Bearer credential authorizing an API call | Sent as `Authorization: Bearer <token>`; treated as opaque by SDK |
| OIDC ID token / federated assertion | User sign-in claims or external workload proof | Used only during credential acquisition (federated exchange), never sent as data-plane bearer token |
| Claims challenge (CAE / Conditional Access) | Does Azure require a fresher token or extra claims? | Parse `401` `WWW-Authenticate` `claims` parameter, request new token with `claims`, retry once |
| Server-side JWT validation | Is an inbound HTTP caller's JWT valid? | Out of scope for data-plane service clients |

```mermaid
flowchart LR
    key[Long-lived service key]
    signed[HMAC-signed request]
    sas[SAS token]
    oidc[External OIDC issuer]
    entra[Microsoft Entra token endpoint]
    bearer[OAuth 2.0 access token]
    service[Azure data-plane service]

    key -->|per-try signing| signed
    signed --> service
    key -->|bounded delegation| sas
    sas -->|query params| service
    oidc -->|federated assertion| entra
    entra -->|opaque JWT| bearer
    bearer -->|Authorization: Bearer| service
    service -.->|401 WWW-Authenticate claims| entra
```

### Completed Initial-Release Baseline

The following scope is implemented and confirmed for the first public release
(maintainer confirmed [initial-release Step 5](../../initial-release-roadmap.md#5-validate-against-live-azure)
on 2026-11-06):

- **Shared Key / HMAC**: Blob, Queue, and Table Shared Key signing policies;
  App Configuration HMAC-SHA256 signing policy; `SecretString` wrapping; per-try
  placement after `Retry`.
- **Precomputed Storage SAS consumption**: Blob, Queue, and Table accept
  endpoint plus `Azure::SDK::Core::Credential::Sas`, SAS-bearing service URLs,
  and `SharedAccessSignature` connection strings. Endpoint-bound, HTTPS-enforced
  outside loopback, idempotent across retries, redacted in diagnostics/errors,
  emulator-verified and live-Azure-verified for account and service SAS.
- **Not yet implemented**: Entra token acquisition/refresh/caching, Bearer
  policy with CAE claims challenges, `DefaultCredential`, client Entra
  constructors, Storage SAS issuance, stored access policies, and
  user-delegation SAS.

### Security Baseline

Every authentication implementation must satisfy these invariants:

- Require HTTPS for every non-loopback authenticated endpoint (Shared Key, SAS,
  and Bearer tokens). Keep emulator HTTP exceptions explicit and bounded.
- Store keys, client secrets, certificate passwords, federated assertions,
  access tokens, delegation keys, and SAS values in `SecretString`.
- Never log `Authorization`, SAS query parameters, client assertions, or raw
  token endpoint bodies. Never copy raw token-endpoint error payloads into
  `Core::Error->body`.
- Acquire or sign credentials inside the per-try pipeline stage after `Retry`.
- Disable automatic HTTP redirects (or strip auth headers across origin/scheme
  changes) so bearer tokens cannot leak to redirect targets.
- Validate authority hosts, tenants, audiences, and token-file paths; support
  sovereign clouds without accepting arbitrary token destinations.
- Use a CSPRNG for security-sensitive nonces (`jti`, state, PKCE); never reuse
  `Diagnostics`'s non-cryptographic `rand()` request-ID generator.

## Target Public API Shape

The v1 namespace is locked as `Azure::SDK::Identity::*` inside the
`Azure-SDK` distribution; shared token contracts remain in
`Azure::SDK::Core`.

```perl
# Existing connection-string paths (preserved).
my $config = Azure::SDK::AppConfiguration->new(
    connection_string => $connection_string,
);

my $blobs = Azure::SDK::Storage::Blobs->new(
    endpoint   => $endpoint,
    credential => Azure::SDK::Core::Credential::Sas->new(token => $sas_token),
);

# Target Entra paths (Steps 6-8).
my $credential = Azure::SDK::Identity::DefaultCredential->new;

my $config_entra = Azure::SDK::AppConfiguration->new(
    endpoint   => $endpoint,
    credential => $credential,
);

my $blobs_entra = Azure::SDK::Storage::Blobs->new(
    endpoint   => $endpoint,
    credential => $credential,
);
```

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Delivery order | Decisions and protocol research first, then Core bug fixes, then Entra, decoupling Entra retrofit from SAS issuance | Block Entra client retrofit on SAS issuance and Shared Key HTTP hardening | Entra retrofit has no technical dependency on SAS builders; only user-delegation SAS requires both |
| Identity namespace | `Azure::SDK::Identity::*` inside the `Azure-SDK` distribution; shared token contracts remain in `Azure::SDK::Core` | Top-level `Azure::Identity::*` in a separate CPAN distribution | The selected layout matches the repository's one-distribution baseline and avoids PAUSE namespace claims plus split-release overhead; revisit only if independent Identity release demand materializes |
| Token contract | Separate Core `TokenCredential->get_token($context)` with `TokenRequestContext` + `AccessToken`; retain `token_type` while the v1 policy accepts Bearer only | Python-style direct keywords, or overload `Azure::SDK::Core::Credential->apply($request)` | A request object is extensible and normalizable like .NET; `apply` cannot accept service-owned scopes or drive CAE. Python's standard policy is Bearer-only, while .NET's richer token model supports PoP; v1 records the scheme without claiming unimplemented PoP support. |
| Claims & CAE | Support `401` `WWW-Authenticate` `claims` challenge with single cache-bypass retry | Ignore `WWW-Authenticate` and fail on every `401` | Enterprise Entra tenants with CAE/Conditional Access fail valid tokens when claims step-up is requested |
| Concurrency & caching | Per-credential in-memory cache with normalized context key, `refresh_on`/5-minute expiry skew, and `$$` PID invalidation | Policy-only cache; mutex/shared cache; persistent disk cache; mirrored Python/.NET multi-layer cache in v1 | Provider-owned caching is .NET-like and can sit behind stable `get_token`; Python's 5-minute policy skew is adopted. Extra policy/MSAL-style/persistent layers add little v1 functionality and may be added later without changing callers. Perl 5.42 sync `class` objects are not safely ithread-shareable; disk caches expand secret-at-rest risk. |
| Certificate crypto & v1 credential slice | Ship zero-new-XS v1 slice (`ClientSecret`, `WorkloadIdentity`, `Environment`, `ManagedIdentity`, CLI); fail fast in `EnvironmentCredential` when `AZURE_CLIENT_CERTIFICATE_PATH` is set (noting lack of Perl stdlib X.509/PKCS#12 and ongoing smallest-dependency review); defer `ClientCertificateCredential` and Gate 2.5 to Phase 2 / post-v1 | Include `ClientCertificateCredential` in v1 with `Net::SSLeay` or `CryptX` + PKCS#12 | Verified symbol inspection of `Net::SSLeay` (`1.94` local / `1.96` CPAN) confirms PEM, PKCS#12 (`P_PKCS12_load_file`), `X509_digest`, `x5c`, and `RAND_bytes`, **but no raw message/JWT signing API** (`EVP_DigestSign*`/`EVP_Sign*`/`RSA_sign` absent). Deferring avoids new XS signing dependencies (`CryptX` vs `Crypt::OpenSSL::RSA`) in v1; `EnvironmentCredential` owns service-principal env vars while `WorkloadIdentityCredential` owns `AZURE_FEDERATED_TOKEN_FILE`. |
| `ClientOptions->credential` rules | Strictly reject any non-undef `ClientOptions->credential` on service clients (`Blobs`, `Queues`, `Tables`, `AppConfiguration`); keep `ClientOptions->credential` strictly for low-level `Azure::SDK::Core` `apply` credentials (rejecting `TokenCredential`) | Silent constructor override, or fallback to `ClientOptions->credential` when unambiguous | Matches all 6 official Azure SDKs (.NET, Python, JS/TS, Java, Go, Rust), prevents silent credential drops or cross-service mis-scoping, and avoids passing `TokenCredential` into scope-less `Core` |
| Identity error taxonomy | Core-owned standalone `Azure::SDK::Core::AuthenticationError` base (no `body` field) with 2-tier public `CredentialUnavailableError` (chain continues) + `AuthenticationFailedError` (chain fails fast, redacted aggregate causes), internal identity-pipeline HTTP retries, and terminal `Core::Policy::Retry` guard | Subclass `Core::Error` directly (Python-style), or expose a 3-tier public `TransientAuthenticationError` | Matches 6-of-6 official SDKs on 2-tier public errors + internal HTTP pipeline retries and 5-of-6 (.NET, JS/TS, Java, Go, Rust) on keeping auth errors separate from HTTP response errors (Python is the one SDK that subclasses `HttpResponseError`); structurally eliminates raw token-body leakage and prevents `Policy::Retry` double-retry loops while preserving Gate 2.1's `Identity -> Core` boundary |
| Managed Identity scope | Ship IMDS + App Service / Azure Functions / Container Apps in v1; defer Azure Arc, Cloud Shell, and Service Fabric to Phase 2 / post-v1 | Include Azure Arc in v1 or claim universal Managed Identity from IMDS alone | Five+ Azure host protocols differ in headers, selector query names (`msi_res_id` on IMDS vs `mi_res_id` on App Service/ACA), retries, and local-file challenges; deferring Arc/Cloud Shell/Service Fabric ships primary Azure hosts cleanly without OS-specific `.key` file allowlist surface in v1 |
| App Configuration Entra audience | Match .NET/Python right-to-left `appconfig`/`azconfig` host-label derivation (`https://azconfig.io/.default`, `https://appconfig.azure.com/.default`, sovereign equivalents) with `https://appconfig.azure.com/.default` fallback plus optional explicit `audience` override | Hardcoded cloud-table lookup only or challenge-based discovery | Handles classic `*.azconfig.*`, newer regional `*.appconfig.azure.*`, and sovereign clouds without a brittle cloud map while letting custom DNS/Private Link/loopback callers pass an explicit `audience` override |
| Storage User-Delegation SAS scope | Include Blob (`2018-11-09`+), Queue (`2025-07-05`+), and Table (`2025-07-05`+) in Step 9 on our pinned `2025-11-05` REST version | Restrict Step 9 to Blob only or mark Table unsupported | Primary Microsoft Learn docs confirm REST `2025-07-05` added identical `POST /?restype=service&comp=userdelegationkey` XML for Queue (`q`) and Table (`t`), matching our pinned `2025-11-05` version across all three Storage clients |
| CLI subprocess on Windows | Explicit Win32 `.cmd`/arg-safety + bounded timeout contract, or opt-in/explicitly tested Win32 support | Naive `open '-|', 'az', ...` + `alarm` | On Windows `az` is `az.cmd`; `cmd.exe` metacharacter quoting and non-interruptible pipes break naive POSIX patterns |
| Emulator vs live validation | Offline mock Entra/IMDS servers + live Azure RBAC gates; optional Azurite HTTPS `--oauth basic` smoke check | Rely on Azurite or App Config emulator for Entra claims | Azurite does minimal JWT checks without Entra signatures/RBAC; App Config emulator performs no auth |
| Aspire Entra mocking (`Target=emulator`) | Run a local loopback mock Entra OAuth 2.0 / IMDS / CAE `401 WWW-Authenticate` HTTP stub inside Aspire `dotnet test` suites; label it wire/process integration, not RBAC proof | Call live Entra from CI `dotnet test` or skip Aspire-level Entra integration | Aspire has no Entra emulator; loopback mocking exercises real Perl child processes, Aspire env injection, and CAE claims challenges deterministically at $0 while keeping live RBAC in opt-in `Target=live` |
| Aspire live Entra provisioning (`Target=live`) | Keep `Target=live` wired to manually created disposable `perlsdklive*` endpoints with masked dashboard/user-secret inputs (or explicitly SKU-pinned IaC) | Let Aspire `AddAzureAppConfiguration()` auto-provision default resources during tests | Aspire's default App Configuration SKU is Standard (~$36/mo if left running), whereas disposable Free-tier App Configuration + Standard GPv2 LRS Storage costs $0 to pennies per campaign |

## 1. Lock Authentication Model And Completed Baseline

Outcome: contributors share one exact vocabulary across Shared Key, SAS, Entra
OAuth 2.0, OIDC assertions, and CAE claims challenges, and completed release
evidence is preserved without overclaiming unimplemented modes.

Affected files and components: `docs/plans/auth-roadmap/auth-roadmap.md`,
`docs/guides/current-auth-options.md`, `docs/plans/delayed-implementation-features.md`,
and `docs/initial-release-roadmap.md`.

- [x] Separate Shared Key/HMAC, SAS delegation, Entra OAuth 2.0 access tokens,
  and OIDC federated assertions.
- [x] Establish Entra managed/workload identity as the preferred production
  default where supported, while preserving local-key compatibility.
- [x] Keep service-specific canonicalization, scopes, and SAS resource models
  outside generic credentials.
- [x] Separate Storage query SAS from future Service Bus/Event Hubs messaging
  SAS.
- [x] Deliver and confirm the initial-release baseline: Shared Key/HMAC plus
  precomputed Storage account/service SAS consumption (maintainer-confirmed
  live gate on 2026-11-06).

Constraints: never treat emulator acceptance as live Azure auth proof; never
claim SAS issuance, user-delegation SAS, or Entra support until their own live
gates pass.

Alternatives: combining all auth schemes under one generic credential interface
was rejected because Shared Key canonicalization, SAS query binding, and OAuth
token/challenge lifecycles have incompatible invariants.

Focused validation: cross-document link check and agreement with shipped client
constructors in `src/lib/Azure/SDK/`.

Gate: met. Subsequent research and decision steps start from this baseline.

[Back to roadmap overview](#roadmap-overview)

## 2. Resolve Entra Architecture And Packaging Decisions

Outcome: every architectural fork that would cause rework across Core, Identity,
and service clients is settled in writing before implementation begins.

Status: ✅ Done. All six v1 gates (2.1-2.4, 2.6-2.7) are locked; Gate 2.5 is
deferred to [Phase 2 / Post-v1 Deferred Work](#phase-2--post-v1-deferred-work).

Affected files and components: `Makefile.PL`, `cpanfile`,
`docs/plans/03-identity-credentials.md`, `docs/plans/04-default-credential-chain.md`,
and `docs/plans/auth-roadmap/auth-roadmap.md`.

- [x] Decide Identity namespace and distribution layout:
  `Azure::SDK::Identity::*` inside `Azure-SDK` (matching the repo baseline in
  [`roadmap.md`](../roadmap.md)); reject top-level `Azure::Identity::*` as a v1
  separate CPAN distribution because it adds PAUSE namespace and split-release
  coordination before independent demand exists. Keep shared token contracts in
  `Azure::SDK::Core`, mirroring Python/.NET's `azure.core` / `Azure.Core`
  boundary without forcing their packaging split immediately.
- [x] Lock the `TokenCredential`, `AccessToken`, and `TokenRequestContext`
  contract (`scopes`, optional `claims`, optional `tenant_id`, expiry timestamp
  as UTC epoch, `SecretString`-wrapped token) as a distinct interface from
  `Azure::SDK::Core::Credential`. Use
  `Azure::SDK::Core::TokenCredential->get_token($context)`, an explicit
  `Azure::SDK::Core::TokenRequestContext`, and a Core
  `AccessToken` carrying `token`, `expires_on`, optional `refresh_on`, and
  `token_type` (default `Bearer`). Reject non-Bearer token types in the v1
  Bearer policy rather than pretending that arbitrary schemes are supported.
- [x] Lock Perl runtime caching semantics: per-instance in-memory cache keyed by
  normalized `(tenant, scopes, claims)` with documented refresh skew (for
  example 5 minutes), explicit `$$` PID check to invalidate inherited cache
  after `fork()`, and no fake thread locks; document how a future async runtime
  will extend it without breaking sync callers. Honor `refresh_on` before the
  fallback 5-minute `expires_on` window; do not use stale tokens after the
  selected threshold. Start with one provider-owned layer because no Perl
  MSAL/persistent-cache library is in scope. The Bearer policy, a shared-cache
  adapter, or explicit persistent cache may be added behind `get_token` later
  without changing callers; persistence must never become implicit.
- [x] Decide initial Entra v1 credential slice (Gate 2.4 — **Option A locked**):
  ship zero-new-XS-dependency providers (`ClientSecretCredential`,
  `WorkloadIdentityCredential`, `EnvironmentCredential`, selected
  `ManagedIdentityCredential` hosts, CLI credentials) and defer
  `ClientCertificateCredential` (and Gate 2.5 crypto backend selection) to
  [Phase 2 / Post-v1 Deferred Work](#phase-2--post-v1-deferred-work).
  `EnvironmentCredential` owns service-principal env vars (while
  `WorkloadIdentityCredential` owns `AZURE_FEDERATED_TOKEN_FILE`) and fails
  fast with a terminal `AuthenticationFailedError` when
  `AZURE_CLIENT_CERTIFICATE_PATH` is set (never silently falling through in
  `DefaultCredential`), noting that Perl lacks a stdlib X.509/PKCS#12 API and
  review is ongoing for the smallest dependency to add. Rejected including
  `ClientCertificateCredential` in v1 to avoid blocking Entra on OpenSSL 3.x /
  PKCS#12 Win32+Linux verification and extra XS build weight.
- [x] Define `ClientOptions->credential` versus service-constructor `credential`
  precedence/rejection rules (Gate 2.6 — **Option A locked**): strictly reject
  any non-undef `ClientOptions->credential` on service clients (`Blobs`,
  `Queues`, `Tables`, `AppConfiguration`) with a clear `croak` directing callers
  to the constructor parameter; keep `ClientOptions->credential` strictly for
  low-level `Azure::SDK::Core` request-applying credentials (and reject
  `TokenCredential` there because `Core` has no service scopes). Matches all 6
  official Azure SDKs and rejects silent override or ambiguous fallback.
- [x] Define identity error taxonomy and service `Core::Policy::Retry` boundary
  (Gate 2.7 — **Option A locked**): introduce Core-owned
  `Azure::SDK::Core::AuthenticationError` base (with no raw `body` field,
  structurally preventing token-endpoint body leakage and preserving Gate 2.1's
  one-way `Identity -> Core` boundary), 2-tier public identity exceptions
  `Azure::SDK::Identity::CredentialUnavailableError` (chain continues) and
  `Azure::SDK::Identity::AuthenticationFailedError` (chain fails fast; carries
  redacted aggregate causes when all providers fail), internal identity-pipeline
  HTTP retries (`429`/`5xx`/network/IMDS `404`/`410`), and a Step 4 guard in
  `Core::Policy::Retry` treating `Core::AuthenticationError` as terminal.
  Matches 6-of-6 official SDKs on 2-tier public errors + internal pipeline
  retries and 5-of-6 (.NET, JS/TS, Java, Go, Rust) on keeping auth errors
  separate from REST HTTP response errors; rejected direct `Core::Error`
  subclassing (Python-style `body` inheritance/REST catch mixing) and a public
  3-tier `TransientAuthenticationError`.

Constraints: preserve Perl 5.42+ compatibility, minimal CPAN installation
friction on Windows/Linux/macOS, and strict secret redaction across all error
and token objects.

Alternatives: implementing `ClientCertificateCredential` first with `CryptX`
was weighed against shipping zero-new-XS credentials first; deferring
`ClientCertificateCredential` (and its crypto backend decision, Gate 2.5) to
Phase 2 / post-v1 avoids blocking Entra v1 on Windows XS packaging, OpenSSL 3.x
legacy-PFX behavior, and missing PKCS#12 support in `CryptX`.

Focused validation: design review checklist confirming every v1 gate (2.1-2.4,
2.6-2.7) has one recorded decision in `03-identity-credentials.md`,
`04-default-credential-chain.md`, and this roadmap with no unresolved "TBD"
choices (Gate 2.5 tracked under Phase 2 / Post-v1 Deferred Work).

Gate: met. All six v1 decisions (Gates 2.1-2.4, 2.6-2.7) are locked and Gate 2.5
is deferred to Phase 2; Steps 4 and 6 unblock once Step 3 closes.

[Back to roadmap overview](#roadmap-overview)

## 3. Verify Azure Protocol, Claims, And Host-Environment Contracts

Outcome: exact wire contracts for Entra token acquisition, Azure service Bearer
requests, CAE claims challenges, Managed Identity hosts, CLI tools, and
user-delegation SAS are verified against official Microsoft docs and reference
SDKs before writing code.

Status: ✅ Done. All eight wire contracts are verified against Microsoft Learn
and official Azure SDKs (.NET, Python, JS/TS, Rust); synthetic fixtures are
recorded under `tests/fixtures/identity/`.

Affected files and components: `docs/plans/auth-roadmap/auth-roadmap.md`,
`docs/plans/03-identity-credentials.md`, `docs/plans/04-default-credential-chain.md`,
and `tests/fixtures/identity/*.json`.

- [x] Verify Storage Bearer REST requirements across Blob, Queue, and Table:
  `Authorization: Bearer <token>`, `x-ms-version >= 2017-11-09` across all
  three services (our clients pin `2025-11-05`), and `x-ms-date` (RFC 1123 UTC
  refreshed per try as safe Storage REST practice). Resource scope stays
  `https://storage.azure.com/.default` across public, US Government, and China
  clouds (only authority host changes). Built-in data-plane RBAC roles:
  `Storage Blob Data {Reader, Contributor, Owner}`,
  `Storage Queue Data {Reader, Contributor, Message Processor, Message Sender}`,
  and `Storage Table Data {Reader, Contributor}`.
- [x] Verify App Configuration Bearer REST requirements: match .NET
  (`ConfigurationClientOptions.cs`) and Python (`AzureAppConfigurationClient`)
  right-to-left host-label derivation anchored on exact `appconfig`/`azconfig`
  labels (`<store>.azconfig.io` → `https://azconfig.io/.default`,
  `<store>.<region>.appconfig.azure.com` → `https://appconfig.azure.com/.default`,
  plus `.us`/`.cn` sovereign equivalents and `https://appconfig.azure.com/.default`
  fallback), paired with an optional explicit `audience` constructor override
  for custom DNS, Private Link, sovereign, and loopback endpoints. Documented
  401 challenge format is `WWW-Authenticate: HMAC-SHA256, Bearer` /
  `HMAC-SHA256, Bearer error="invalid_token", error_description="..."`.
  Compatible with `api-version=1.0` (KV/labels) and `2023-10-01` (snapshots).
  Built-in roles: `App Configuration Data Reader` and `App Configuration Data Owner`.
- [x] Verify `401` `WWW-Authenticate` Bearer challenge parsing rules:
  parse case-insensitive scheme/parameter names with quoted and unquoted values
  across single or combined `WWW-Authenticate` headers; trigger CAE retry on
  `error="insufficient_claims"` (`invalid_token` alone does not enter CAE loop);
  decode `claims` using standard Base64 and URL-safe Base64 (padding-tolerant)
  into UTF-8 JSON passed via `TokenRequestContext->claims`; optionally extract
  tenant from first path segment of validated `authorization_uri`; enforce at
  most one challenge retry per policy invocation; support merging CAE
  capability `{"access_token":{"xms_cc":{"values":["cp1"]}}}` into form
  `claims` when CAE is enabled.
- [x] Verify Entra OAuth 2.0 `/oauth2/v2.0/token` request and response schemas:
  `POST https://<authority>/<tenant>/oauth2/v2.0/token` with
  `Content-Type: application/x-www-form-urlencoded`, supporting
  `grant_type=client_credentials` (`client_id`, `scope`, `client_secret` or
  `client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-bearer`
  + `client_assertion`, optional `claims` JSON). Response fields: `token_type`,
  `expires_in`, `access_token`, optional `ext_expires_in` and `refresh_in`
  (honor `refresh_in` when present, else 5-minute expiry skew per Gate 2.3).
  RFC 6749 error JSON (`error`, `error_description`, `error_codes`, `timestamp`,
  `trace_id`, `correlation_id`, optional `error_uri`). Transient retry statuses:
  `408, 429, 500, 502, 503, 504` honoring `Retry-After`; terminal: `400, 401, 403`.
  Allowlisted authority hosts: `login.microsoftonline.com` (public),
  `login.microsoftonline.us` (US Gov), `login.partner.microsoftonline.cn`
  (China canonical; accept legacy alias `login.chinacloudapi.cn`). Strict ASCII
  validation: tenant `^[A-Za-z0-9.-]+$`, scope `^[A-Za-z0-9_.:/-]+$`.
- [x] Verify Managed Identity wire protocols and lock v1 host subset (**IMDS +
  App Service / Functions / Container Apps**; defer Azure Arc, Cloud Shell, and
  Service Fabric to Phase 2 / post-v1):
  - **IMDS (v1):** `GET http://169.254.169.254/metadata/identity/oauth2/token`,
    header `Metadata: true`, `api-version=2018-02-01`, single-scope `resource`
    (strip exact trailing `/.default`; reject multi-scope), optional selector
    `client_id` / `object_id` / **`msi_res_id`** (not `mi_res_id`), bypass HTTP
    proxy (`proxy => undef`), retry `404, 410, 429, 5xx` (longer backoff for
    `410` up to ~70s), 1s connect probe in `DefaultCredential` (2s standalone).
    Response returns string `expires_on` epoch seconds and `access_token`.
  - **App Service / Functions / Container Apps (v1):** env vars
    `IDENTITY_ENDPOINT` + `IDENTITY_HEADER`, `GET` with header
    `X-IDENTITY-HEADER`, `api-version=2019-08-01`, `resource`, optional
    selector `client_id` / `mi_res_id` / `object_id` (or `principal_id`),
    response `expires_on` epoch-seconds string (tolerating ISO-8601 datetime
    like .NET).
  - **Deferred post-v1:** Azure Arc (`IMDS_ENDPOINT` + `IDENTITY_ENDPOINT`,
    2-step `401 WWW-Authenticate: Basic realm=<path>` local `.key` read from
    `/var/opt/azcmagent/tokens` or `%ProgramData%\AzureConnectedMachineAgent\Tokens`),
    Cloud Shell (`POST MSI_ENDPOINT`), and Service Fabric
    (`IDENTITY_SERVER_THUMBPRINT`, `Secret` header, `2019-07-01-preview`).
- [x] Verify Workload Identity (`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`,
  `AZURE_FEDERATED_TOKEN_FILE`, optional `AZURE_AUTHORITY_HOST`): read projected
  UTF-8 token file on demand with 5-minute file-content cache (matching .NET)
  and bounded read cap (64 KiB), sending token as URL-encoded `client_assertion`
  to `/oauth2/v2.0/token`. Do **not** reject symlinks on
  `AZURE_FEDERATED_TOKEN_FILE` because Kubernetes projected ServiceAccount
  token volumes rotate tokens atomically via `..data` symlinks.
- [x] Verify `az` (`AzureCliCredential`) and `azd` (`AzureDeveloperCliCredential`)
  invocations across POSIX and Windows (`MSWin32`):
  - `az`: `az account get-access-token --output json --resource <resource> [--tenant <tid>]`
    (single scope stripping trailing `/.default`, matching Python/.NET/JS for
    broadest CLI version compatibility). Prefer integer UTC `expires_on` (added
    in `az` 2.54.0); if absent, parse legacy `expiresOn` in **local time**
    (never UTC). Missing executable or login-required stderr without `AADSTS`
    raises `CredentialUnavailableError`.
  - `azd`: `azd auth token --output json --no-prompt --scope <scope> [--scope ...] [--tenant-id <tid>]`,
    returning `{"token":"...","expiresOn":"<RFC3339>"}` (parse `Z` or offset).
    Missing executable or `azd auth login` required without `AADSTS` raises
    `CredentialUnavailableError`.
  - Cross-platform security: validate scope/resource (`^[A-Za-z0-9_.:/-]+$`)
    and tenant (`^[A-Za-z0-9.-]+$`) before process execution; avoid shell
    interpolation on POSIX; on Windows (`MSWin32`), resolve `.exe`/`.cmd` via
    `PATH` (with standard Azure CLI Program Files fallback) and never pass
    unvalidated args through `cmd.exe`; enforce default 10s wall-clock timeout
    and 1 MiB output cap; never log raw stdout/stderr or tokens.
- [x] Verify Storage User-Delegation SAS contract per service: REST `2025-07-05`
  added `POST /?restype=service&comp=userdelegationkey` (`<KeyInfo>` →
  `<UserDelegationKey>`) for **both Queue (`SignedService=q`) and Table
  (`SignedService=t`)** in addition to Blob (`>= 2018-11-09`,
  `SignedService=b`). Because all three Perl Storage clients already pin
  `API_VERSION => '2025-11-05'`, Blob, Queue, and Table are all eligible for
  User-Delegation SAS in Step 9 (least-privilege roles: `Storage {Blob, Queue,
  Table} Delegator`).

### Verified Wire Protocol Matrix

| Surface | Endpoint / Command | Key Headers & Params | Status / Expiry / Retry |
| --- | --- | --- | --- |
| Entra v2 token | `POST https://<authority>/<tenant>/oauth2/v2.0/token` | `application/x-www-form-urlencoded`; `grant_type=client_credentials`, `scope`, `client_secret` or `client_assertion` + `jwt-bearer`, optional `claims` | `200` `expires_in` / optional `refresh_in`; retry `408, 429, 500, 502, 503, 504` (`Retry-After`); terminal `400, 401, 403` |
| Storage Bearer (Blob/Queue/Table) | `https://<acct>.{blob,queue,table}.core.windows.net/...` | `Authorization: Bearer <token>`, `x-ms-version: 2025-11-05` (`>= 2017-11-09`), per-try `x-ms-date` | Scope `https://storage.azure.com/.default` across public & sovereign clouds |
| App Config Bearer | `https://<store>.azconfig.io/...` (or regional/sovereign) | `Authorization: Bearer <token>`; `api-version=1.0` (KV/labels), `2023-10-01` (snapshots) | Right-to-left `appconfig`/`azconfig` host derivation + `https://appconfig.azure.com/.default` fallback + optional `audience` override |
| CAE `401` challenge | Any Azure data-plane `401` response | `WWW-Authenticate: Bearer ... error="insufficient_claims", claims="<base64-json>"` | Base64/Base64url decode UTF-8 JSON → bypass cache → single retry per call |
| IMDS (v1) | `GET http://169.254.169.254/metadata/identity/oauth2/token` | `Metadata: true`; `api-version=2018-02-01`, `resource`, optional `client_id`/`object_id`/`msi_res_id`; `proxy => undef` | `expires_on` epoch string; retry `404, 410` (up to ~70s), `429, 5xx`; 1s probe in chain |
| App Service / Functions / ACA (v1) | `GET $ENV{IDENTITY_ENDPOINT}` | `X-IDENTITY-HEADER: $ENV{IDENTITY_HEADER}`; `api-version=2019-08-01`, `resource`, optional `client_id`/`mi_res_id`/`object_id` | `expires_on` epoch string (tolerate ISO-8601 datetime) |
| Azure CLI (`az`) | `az account get-access-token --output json --resource <res> [--tenant <tid>]` | Strict regex allowlist on `<res>`/`<tid>`; 10s timeout; 1 MiB cap | Prefer UTC integer `expires_on` (`az >= 2.54.0`); local-time fallback for `expiresOn` |
| Azure Developer CLI (`azd`) | `azd auth token --output json --no-prompt --scope <scope>... [--tenant-id <tid>]` | Strict regex allowlist on `<scope>`/`<tid>`; 10s timeout; 1 MiB cap | `token` + RFC 3339 `expiresOn` (`Z` or offset) |
| Storage UD-Key (Blob/Queue/Table) | `POST /?restype=service&comp=userdelegationkey` | `Authorization: Bearer <token>`, `x-ms-version: 2025-11-05` (`>= 2018-11-09` Blob, `>= 2025-07-05` Queue/Table) | `200` XML `<UserDelegationKey>` (`SignedService` = `b`, `q`, or `t`) |

Constraints: verified against primary Microsoft Learn specifications and
official Azure SDKs (.NET, Python, JS/TS, Rust), never from emulator behavior.

Alternatives: discovering protocol quirks during implementation creates churn
across transport, retry, and client code; capturing wire fixtures up front keeps
Steps 4, 6, and 7 deterministic.

Focused validation: recorded protocol table above and synthetic wire fixtures
under `tests/fixtures/identity/` (`entra-token-success.json`,
`entra-error-invalid-client.json`, `entra-error-throttled.json`,
`cae-claims-challenge-401.json`, `imds-token-success.json`,
`imds-retry-404-410.json`, `appservice-aca-token-success.json`,
`cli-az-and-azd-output.json`).

Gate: met. Every wire contract above is documented with exact headers, status
codes, selected v1 host/service scope, and synthetic fixtures; Step 4 is now
unblocked.

[Back to roadmap overview](#roadmap-overview)

## 4. Fix Core Transport, TLS, Header, And Error Prerequisites

Outcome: existing Core and service-client defects that would cause insecure or
broken Entra authentication are fixed and regression-tested before any identity
provider is built.

Status: ✅ Done. All six prerequisite fixes are implemented and verified by the
offline unit suite (`prove -Isrc/lib tests/unit/*.t`: 28 files, 248 tests, PASS).

Affected files and components:
`src/lib/Azure/SDK/Core/Credential/StaticToken.pm`,
`src/lib/Azure/SDK/AppConfiguration/Uri.pm`,
`src/lib/Azure/SDK/Core/Transport/Default.pm`,
`src/lib/Azure/SDK/Core/ClientOptions.pm`,
`src/lib/Azure/SDK/Core/Policy/Retry.pm`,
`src/lib/Azure/SDK/Core/AuthenticationError.pm`,
`src/lib/Azure/SDK/Storage/DateHeader.pm`,
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}.pm`,
`src/lib/Azure/SDK/AppConfiguration.pm`,
`MANIFEST`,
and unit tests under `tests/unit/`.

- [x] **Fix `StaticToken` plaintext leak**: enforce HTTPS for all non-loopback
  request URLs in `Azure::SDK::Core::Credential::StaticToken->apply` (matching
  `Credential::Sas` and the Security Baseline).
- [x] **Fix `AppConfiguration::Uri` missing scheme validation**: reject
  non-`http`/`https` schemes and non-loopback `http://` endpoints in
  `Azure::SDK::AppConfiguration::Uri` itself, not only in `ConnectionString`, so
  future `endpoint => ..., credential => ...` construction cannot bypass TLS.
- [x] **Fix `Transport::Default` redirect and proxy hazards**:
  - Set `max_redirect => 0` in default `HTTP::Tiny` so automatic redirects
    cannot leak `Authorization` headers across origins or HTTPS→HTTP downgrades;
  - Support explicit `no_proxy => 1` option (clearing `proxy`, `http_proxy`,
    `https_proxy`, and `all_proxy`) required for link-local IMDS requests
    (`169.254.169.254`).
- [x] **Fix missing Storage `x-ms-date` outside Shared Key**: added per-try
  `Azure::SDK::Storage::DateHeader` policy wired into Blob, Queue, and Table
  whenever Shared Key signing is not active so SAS and future Entra Bearer
  requests always send a fresh RFC 1123 UTC `x-ms-date` on every retry.
- [x] **Fix silent `ClientOptions->credential` drop (Gate 2.6)**: strictly
  reject any non-undef `ClientOptions->credential` in service clients (`Blobs`,
  `Queues`, `Tables`, `AppConfiguration`) with a clear error, and reject
  `TokenCredential` (and non-`Core::Credential` values) in
  `ClientOptions->new`.
- [x] **Prepare Core error/retry boundaries for Identity (Gate 2.7)**: added
  standalone Core-owned `Azure::SDK::Core::AuthenticationError` (no raw `body`
  field; sanitized `to_string` and `log_safe`) and updated
  `Core::Policy::Retry` to treat `Core::AuthenticationError` as terminal
  alongside `Core::Error` so service retries never re-retry auth failures.

Constraints: preserve 100% backward compatibility for existing Shared Key,
precomputed SAS, and Aspire loopback emulator paths.

Alternatives: patching these defects inline while building `DefaultCredential`
mixes security fixes with new feature risk; landing them first gives clean,
isolated regression coverage.

Focused validation: unit tests proving `StaticToken` rejects remote `http://`,
`AppConfiguration::Uri` rejects remote `http://` and non-HTTP schemes,
`Transport::Default` disables automatic redirects (`max_redirect => 0`) and
honors `no_proxy => 1`, `Storage::DateHeader` refreshes `x-ms-date` per try
without Shared Key across Blob/Queue/Table, `ClientOptions` rejects
`TokenCredential` and service clients strictly reject `ClientOptions->credential`,
and `Core::AuthenticationError` omits `body` and is treated as terminal by
`Core::Policy::Retry`.

Gate: met. All prerequisite bug-fix unit tests and existing offline unit suites
pass (`28 files, 248 tests`); Step 6 is now unblocked.

[Back to roadmap overview](#roadmap-overview)

## 5. Harden Shared Key Remote-HTTP Enforcement

Outcome: Storage Shared Key connection strings reject remote plaintext HTTP
endpoints while preserving explicit opt-in support for Aspire-managed container
emulator hostnames.

Status: ✅ Done. All Step 5 enforcement, endpoint-bound `allow_http_endpoint`
opt-in, documentation, offline tests (`prove -r -Isrc/lib tests/unit/ tests/tooling/ tests/smoke/`:
36 files, 340 tests, PASS), and Aspire Azurite suites including dedicated
non-loopback `test-emulator-*-http-opt-in` resources (`Storage.Blobs.Tests`
25/25, `Storage.Queues.Tests` 22/22, `Storage.Tables.Tests` 22/22, PASS) are
complete.

Affected files and components:
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}.pm`,
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}/ConnectionString.pm`,
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}/Uri.pm`,
`apphosts/Storage.{Blobs,Queues,Tables}.AppHost/Program.cs`,
`tests/integration/storage/{blob,queue,table}-http-opt-in.t`,
`tests/aspire/Storage.{Blobs,Queues,Tables}.Tests/*StorageTests.cs`,
`docs/guides/current-auth-options.md`,
`tests/unit/storage-{blobs,queues,tables}-protocol.t`, and
`tests/tooling/storage-live-visual-check.t`.

- [x] Protect Storage account keys with `SecretString` and re-sign every retry.
- [x] Document two-key rotation workflow and keep Shared Key Lite out of v1.
- [x] Pass initial-release live Shared Key regression gates for Storage and App
  Configuration (confirmed 2026-11-06).
- [x] Design and add an explicit, endpoint-bound emulator HTTP opt-in so
  non-loopback container hostnames used by Aspire emulators continue working
  (`allow_http_endpoint` on `Uri`, `ConnectionString`, and `Blobs`/`Queues`/`Tables`
  constructors).
- [x] Reject remote plaintext `http://` and `DefaultEndpointsProtocol=http` in
  Blob, Queue, and Table Shared Key parsers when the explicit emulator opt-in is
  absent.
- [x] Update emulator tests and `current-auth-options.md` to reflect enforced
  HTTPS defaults.

Constraints: must not break Aspire container-networked Azurite runs; must never
relax HTTPS enforcement for remote production endpoints.

Alternatives: a strict loopback-only check breaks Docker/Aspire container
hostnames; leaving remote HTTP open forever violates the Security Baseline. An
explicit endpoint-bound opt-in resolves both.

Focused validation: unit tests rejecting remote `http://` and
`DefaultEndpointsProtocol=http` by default, accepting loopback HTTP and
explicitly opted-in emulator hosts, plus Aspire Azurite integration pass.

Gate: Blob, Queue, and Table Shared Key constructors reject unopted remote HTTP
and all unit + Aspire Azurite tests pass.

[Back to roadmap overview](#roadmap-overview)

## 6. Build Core Bearer Policy And Token Credential Foundation

Outcome: one service-neutral identity foundation acquires, protects, caches,
refreshes, and applies Entra OAuth 2.0 access tokens, including `401` CAE claims
challenges.

Status: ✅ Done. All Step 6 foundation modules and zero-new-XS v1 providers are
implemented and verified by deterministic offline unit tests
(`prove -Isrc/lib tests/unit/*.t`: 30 files, 260 tests, PASS).

Affected files and components:
`src/lib/Azure/SDK/Core/AccessToken.pm`,
`src/lib/Azure/SDK/Core/TokenRequestContext.pm`,
`src/lib/Azure/SDK/Core/TokenCredential.pm`,
`src/lib/Azure/SDK/Core/Policy/BearerToken.pm`,
`src/lib/Azure/SDK/Identity/AuthenticationFailedError.pm`,
`src/lib/Azure/SDK/Identity/CredentialUnavailableError.pm`,
`src/lib/Azure/SDK/Identity/TokenCache.pm`,
`src/lib/Azure/SDK/Identity/OAuthClient.pm`,
`src/lib/Azure/SDK/Identity/ClientSecretCredential.pm`,
`src/lib/Azure/SDK/Identity/WorkloadIdentityCredential.pm`,
`src/lib/Azure/SDK/Identity/EnvironmentCredential.pm`,
`MANIFEST`,
`tests/unit/core-bearer-policy.t`, and `tests/unit/identity-foundation.t`.

- [x] Implement `AccessToken` (`SecretString` token, UTC `expires_on`, optional
  `refresh_on`, `token_type`), `TokenRequestContext` (`scopes`, `claims`,
  `tenant_id`, `enable_cae`, normalized `cache_key`), base `TokenCredential`
  contract, and the Gate 2.7 error hierarchy (standalone
  `Azure::SDK::Core::AuthenticationError` with no `body` field plus 2-tier
  public `Azure::SDK::Identity::CredentialUnavailableError` and
  `Azure::SDK::Identity::AuthenticationFailedError`).
- [x] Implement Core `BearerToken` per-try policy:
  - Refuse non-HTTPS remote URLs before calling `get_token` or sending headers;
  - Acquire token for service-owned scopes on every try (relying on credential
    cache and expiry skew) and enforce Bearer-only `token_type` in v1;
  - Handle `401` `WWW-Authenticate: Bearer` challenges (`claims` CAE step-up and
    configured multi-tenant `authorization_uri` challenge), decode standard or
    URL-safe Base64 claims, bypass cache, and retry at most once per call.
- [x] Implement shared Entra OAuth 2.0 token-endpoint client (`OAuthClient`)
  with injected transport, clock, and sleeper, authority host allowlist (public
  + sovereign clouds + explicit loopback opt-in), strict tenant/scope ASCII
  validation, CAE `xms_cc` `cp1` claims merge, RFC 6749 error normalization,
  internal transient retry (`408`/`429`/`5xx`/network honoring `Retry-After`),
  and full secret redaction.
- [x] Implement fork-safe in-memory `TokenCache` with `refresh_on` / 5-minute
  expiry skew, claims-challenge cache bypass, and `$$` PID invalidation after
  `fork()`.
- [x] Implement zero-new-XS-dep v1 providers:
  - `ClientSecretCredential` (tenant, client ID, `SecretString` secret);
  - `WorkloadIdentityCredential` (reads projected `AZURE_FEDERATED_TOKEN_FILE`
    allowing K8s `..data` symlinks, enforces 64 KiB cap and 5-min TTL + fork
    invalidation, sends `jwt-bearer` client assertion);
  - `EnvironmentCredential` (selects configured service-principal env vars;
    fails fast with `AuthenticationFailedError` when
    `AZURE_CLIENT_CERTIFICATE_PATH` is set noting Perl lacks a stdlib
    X.509/PKCS#12 API and dependency review is ongoing; leaves
    `AZURE_FEDERATED_TOKEN_FILE` to `WorkloadIdentityCredential`).
- [x] Keep `ClientCertificateCredential` out of v1 (tracked in
  [Phase 2 / Post-v1 Deferred Work](#phase-2--post-v1-deferred-work), Gate 2.5).

Constraints: tokens, secrets, assertions, and certificate passwords must never
enter logs, diagnostics, exceptions, or `Data::Dumper` output; treat access
tokens as opaque (never reject valid tokens based on payload parsing).

Alternatives: deferring CAE `claims` handling simplifies the Bearer policy, but
enterprise tenants with Continuous Access Evaluation enabled will fail with
unrecovered `401 insufficient_claims` responses; implementing a bounded single
challenge retry avoids breaking real Entra tenants.

Focused validation: deterministic offline unit tests with mock HTTP transport
and injected clock covering token acquisition, cache hit, expiry skew, `fork()`
cache reset, sovereign authority selection, RFC 6749 transient vs terminal
errors, `401` CAE claims single-retry + loop prevention, Workload Identity
token-file rotation, HTTPS rejection, and redaction assertions on every failure
path.

Gate: met. All foundation unit tests pass offline with zero secret leakage
(`30 files, 260 tests, PASS`); Steps 7 and 8 are now unblocked.

[Back to roadmap overview](#roadmap-overview)

## 6.5. Refactor Step 5 HTTP Opt-In Integration Tests Into Dedicated AppHosts And Per-Behavior xUnit `[Theory]` Suites

Outcome: each Step 5 non-loopback HTTP opt-in behavior across Blobs, Queues,
and Tables lives in its own single-purpose `.pl` script (completely decoupled
from `prove` `.t` unit tests), registered as an explicit `AddPerlScript`
resource in a dedicated feature AppHost (`Storage.{Blobs,Queues,Tables}.HttpOptIn.AppHost`),
and driven by explicit xUnit `[Theory]`/`[Fact]` assertions that verify
non-zero failure exits, expected error messages, secret redaction, and matching
Azurite wire round-trips.

Status: ✅ Done (5/5; verified across `PerlAzureSdk.AspireTesting.Tests` 6/6,
`Storage.Blobs.Tests` 34/34, `Storage.Queues.Tests` 31/31,
`Storage.Tables.Tests` 31/31, and Perl offline suites 36/36 / 340 tests).

Affected files and components:
`tests/aspire/PerlAzureSdk.AspireTesting/`,
`tests/aspire/PerlAzureSdk.AspireTesting.Tests/`,
`apphosts/PerlAzureSdk.AppHost.Commands/`,
`apphosts/Storage.{Blobs,Queues,Tables}.HttpOptIn.AppHost/`,
`apphosts/Storage.{Blobs,Queues,Tables}.AppHost/Program.cs`,
`tests/integration/storage/http-opt-in/`,
`tests/aspire/Storage.{Blobs,Queues,Tables}.Tests/`, and
`docs/guides/testing.md`.

- [x] Extend `PerlResourceTestFixture` with explicit failure-assertion support
  (`RunResourceExpectingFailureAsync` returning `PerlResourceExecutionResult`)
  and `AssertNoSecretLeakAsync` (verifying Aspire connection-string secrets
  never appear in resource output), covered by `PerlAzureSdk.AspireTesting.Tests`.
- [x] Replace monolithic `tests/integration/storage/{blob,queue,table}-http-opt-in.t`
  with thin `HttpOptInTestSupport.pm` (reading Aspire-injected
  `TEST_STORAGE_CONNECTION_STRING` and `TEST_ALLOW_HTTP_ENDPOINT` with zero
  loopback IPs or socket relays in Perl) and 2 `.pl` scripts per service
  (6 scripts total: 1 parameterized raw-failure script
  `reject-invalid-configuration.pl` taking the unexpected-success message via
  Aspire `.WithArgs(...)` across all 9 `[InlineData]` rejection resources,
  plus 1 matching-endpoint Azurite round-trip script
  `allow-matching-endpoint-round-trip.pl`).
- [x] Create dedicated `Storage.{Blobs,Queues,Tables}.HttpOptIn.AppHost`
  projects backed by `StorageHttpOptInConfiguration` and `StorageHttpOptInRelay`
  in `PerlAzureSdk.AppHost.Commands` (owning per-case connection-string
  rewriting and the local-only `127.0.0.2` TCP relay / `azurite.localhost`
  fallback inside Aspire), registering each `.pl` script as an explicit
  `AddPerlScript` resource and removing the old monolithic resources from the
  primary service AppHosts so primary AppHosts stay unbloated.
- [x] Add `{Blob,Queue,Table}HttpOptInTests` using xUnit `[Theory]` /
  `[InlineData]` for all 9 rejection cases and `[Fact]` for the matching
  Azurite wire round-trip, and verify negative diagnostic attribution by
  breaking one row and confirming exact per-case failure reporting.
- [x] Document the dedicated feature AppHost, pure `.pl` (separate from
  `prove`) script boundary, and `[Theory]` failure-assertion convention in
  `docs/guides/testing.md`.

Constraints: must keep `prove` unit/tooling/smoke `.t` tests strictly separate
from Aspire/xUnit `.pl` scripts (no dual-mode compromises that weaken either
layer); must preserve `AccountKey`, SAS, and future bearer-token redaction in
bounded log collectors and xUnit assertions; must reuse the running Azurite
fixture across all `[Theory]` rows in a test class.

### Alternatives And Decisions (Steps 6.5–6.9)

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| AppHost topology | Dedicated feature AppHosts (e.g., `Storage.{Blobs,Queues,Tables}.HttpOptIn.AppHost`) with explicit `AddPerlScript` per behavior | Packing 30–100+ test scripts into one primary service AppHost, or bypassing `AddPerlScript` with custom process spawning in xUnit | Mirrors official Azure SDK per-feature test fixtures (.NET `*Tests` classes, Python `test_*.py`, JS `*.spec.ts`, Java `*Tests.java`, Go `*_test.go`, Rust `tests/*.rs`), keeps Aspire Dashboard scannable, and preserves native `WithReference`/`WaitFor`/log collection |
| Integration script format | Pure single-behavior `.pl` scripts (negative scripts let the SDK `die`; positive scripts exit 0) | Dual-use TAP `.t` files runnable under `prove` with `plan skip_all` and `eval { ... }; like($@, ...)` | Mixing `prove` and xUnit weakens both layers and hides failures behind exit-0 TAP wrappers; separate unit (`prove`) vs Aspire/xUnit (`.pl`) matches official SDK assertions (`Should.Throw`, `pytest.raises`, `assertThrows`) |
| Script granularity | One `.pl` file per distinct behavior case (zero internal branching) + thin shared setup `.pm` | Parameterized multi-branch `.pl` script selected by CLI/env flag | Eliminates in-script test routing logic so every Aspire resource and xUnit row maps 1:1 to an unmistakable script |

Focused validation: `prove -r -I src\lib tests\unit\ tests\tooling\ tests\smoke\`
and `dotnet test` across `PerlAzureSdk.AspireTesting.Tests`,
`Storage.Blobs.Tests`, `Storage.Queues.Tests`, and `Storage.Tables.Tests`
showing 9 passing `[Theory]` rejection rows and 1 passing round-trip `[Fact]`
per service, plus a verified negative check confirming exact per-case failure
attribution.

Gate: all three Storage HTTP opt-in suites run on dedicated feature AppHosts
with explicit per-case xUnit `[Theory]`/`[Fact]` results, pass cleanly against
Azurite, and establish the documented pattern for Steps 6.6–6.9 and 7–8.

[Back to roadmap overview](#roadmap-overview)

## 6.6. Audit And Split Blob Storage Integration Suites Into Dedicated AppHosts And Per-Behavior Scripts

Outcome: every Blob Storage integration behavior currently combined inside
`blob-crud-and-paging.t`, `blob-sas-auth.t`, `emulator-blob-watcher.t`,
`emulator-blob-manual-reader.t`, and `blob-raw-protocol.pl` is audited and
split into focused per-behavior `.pl` scripts hosted on dedicated Blob feature
AppHosts with explicit xUnit `[Theory]`/`[Fact]` reporting.

Status: ⬜ Planned (blocked on Step 6.5 pattern gate).

Affected files and components:
`apphosts/Storage.Blobs.*.AppHost/`, `apphosts/Storage.Blobs.AppHost/Program.cs`,
`tests/integration/storage/blobs/`, `tests/integration/workflows/`, and
`tests/aspire/Storage.Blobs.Tests/`.

- [ ] Audit `blob-crud-and-paging.t` and split container CRUD, idempotent
  create/delete, upload/download/ETag, UTF-8 nested continuation paging, and
  conditional `if_match` checks into individual `.pl` scripts on a dedicated
  AppHost.
- [ ] Audit `blob-sas-auth.t` and split read-only account SAS input forms,
  invalid account SAS denials (expired, tampered, wrong-service, not-started,
  https-only), full account SAS CRUD, service SAS operations/denials, and
  redaction checks into individual `.pl` scripts and xUnit `[Theory]` rows
  without collapsing denials into one opaque child exit code.
- [ ] Audit `emulator-blob-watcher.t`, `emulator-blob-manual-reader.t`, and
  `blob-raw-protocol.pl` and split multi-step workflow behaviors into explicit
  per-behavior `.pl` scripts and xUnit tests while keeping live-mode runbook
  compatibility intact.

Constraints: must preserve keyless child isolation for SAS consumer tests; must
preserve live-Azure `AzureSdk:Target=live` runbook support; must not leak
`AccountKey` or SAS tokens in any failure output.

Alternatives: leaving existing Blob `.t` suites monolithic avoids refactoring
cost, but preserves opaque single-`[Fact]` failures across CRUD, paging, and
12+ SAS token variants.

Focused validation: `dotnet test tests\aspire\Storage.Blobs.Tests\Storage.Blobs.Tests.csproj`
with every Blob CRUD, SAS, workflow, and protocol behavior surfaced as an
explicit passing xUnit case.

Gate: all Blob Storage integration suites use pure per-behavior `.pl` scripts
on dedicated feature AppHosts and pass cleanly against Azurite.

[Back to roadmap overview](#roadmap-overview)

## 6.7. Audit And Split Queue Storage Integration Suites Into Dedicated AppHosts And Per-Behavior Scripts

Outcome: every Queue Storage integration behavior currently combined inside
`queue-crud-and-messages.t` and `queue-sas-auth.t` is audited and split into
focused per-behavior `.pl` scripts hosted on dedicated Queue feature AppHosts
with explicit xUnit `[Theory]`/`[Fact]` reporting.

Status: ⬜ Planned (blocked on Step 6.5 pattern gate).

Affected files and components:
`apphosts/Storage.Queues.*.AppHost/`, `apphosts/Storage.Queues.AppHost/Program.cs`,
`tests/integration/storage/queues/`, and `tests/aspire/Storage.Queues.Tests/`.

- [ ] Audit `queue-crud-and-messages.t` and split queue lifecycle, metadata
  replace/clear, lazy listing with metadata, UTF-8/XML send & peek, receive
  leasing, message update/delete, and clear-messages into individual `.pl`
  scripts on a dedicated AppHost.
- [ ] Audit `queue-sas-auth.t` and split account SAS read-only/denial forms,
  invalid token denials, full account SAS operations, service SAS operations
  and list-queues denial, and redaction checks into individual `.pl` scripts
  and xUnit `[Theory]` rows.

Constraints: must preserve keyless child isolation for SAS consumer tests and
live-Azure `AzureSdk:Target=live` runbook support; must redact all secrets.

Alternatives: keeping Queue suites monolithic leaves message-lifecycle and
12+ SAS cases hidden behind two `[Fact]` methods.

Focused validation: `dotnet test tests\aspire\Storage.Queues.Tests\Storage.Queues.Tests.csproj`
with every Queue lifecycle and SAS behavior surfaced as an explicit xUnit case.

Gate: all Queue Storage integration suites use pure per-behavior `.pl` scripts
on dedicated feature AppHosts and pass cleanly against Azurite.

[Back to roadmap overview](#roadmap-overview)

## 6.8. Audit And Split Table Storage Integration Suites Into Dedicated AppHosts And Per-Behavior Scripts

Outcome: every Table Storage integration behavior currently combined inside
`table-crud-and-txns.t` and `table-sas-auth.t` is audited and split into
focused per-behavior `.pl` scripts hosted on dedicated Table feature AppHosts
with explicit xUnit `[Theory]`/`[Fact]` reporting.

Status: ⬜ Planned (blocked on Step 6.5 pattern gate).

Affected files and components:
`apphosts/Storage.Tables.*.AppHost/`, `apphosts/Storage.Tables.AppHost/Program.cs`,
`tests/integration/storage/tables/`, and `tests/aspire/Storage.Tables.Tests/`.

- [ ] Audit `table-crud-and-txns.t` and split table CRUD/idempotency, table
  paging, typed entity round-trip, replace/ETag & 412 stale-ETag rejection,
  merge, filtered entity paging, atomic transaction commit, failed transaction
  rollback (`TransactionError`), and conditional/unconditional/idempotent
  deletes into individual `.pl` scripts on a dedicated AppHost.
- [ ] Audit `table-sas-auth.t` and split account SAS read-only/denial forms,
  invalid token denials, full account SAS operations, service SAS operations
  and list-tables denial, and redaction checks into individual `.pl` scripts
  and xUnit `[Theory]` rows.

Constraints: must preserve keyless child isolation for SAS consumer tests,
Azurite vs live `$batch` differences, and secret redaction.

Alternatives: keeping Table suites monolithic hides Edm type, ETag conflict,
transaction rollback, and SAS failures behind two `[Fact]` methods.

Focused validation: `dotnet test tests\aspire\Storage.Tables.Tests\Storage.Tables.Tests.csproj`
with every Table CRUD, transaction, and SAS behavior surfaced as an explicit
xUnit case.

Gate: all Table Storage integration suites use pure per-behavior `.pl` scripts
on dedicated feature AppHosts and pass cleanly against Azurite.

[Back to roadmap overview](#roadmap-overview)

## 6.9. Audit And Split App Configuration And Connection-Wiring Integration Suites And Finalize Testing Guide

Outcome: App Configuration CRUD/paging/conditional checks and all four
services' AppHost connection-wiring contracts are audited and split into pure
per-behavior `.pl` scripts with explicit xUnit reporting, and no dual-use `.t`
files remain under `tests/integration/`.

Status: ⬜ Planned (blocked on Step 6.5 pattern gate).

Affected files and components:
`apphosts/AppConfiguration.*.AppHost/`, `apphosts/AppConfiguration.AppHost/Program.cs`,
`tests/integration/app-configuration/`, `tests/integration/apphost/`,
`tests/aspire/AppConfiguration.Tests/`, `tests/aspire/Storage.*.Tests/`, and
`docs/guides/testing.md`.

- [ ] Audit `config-crud-and-paging.t` and split create/tags/content-type,
  get + 304 cache validator (`if_none_match`), conditional update (`if_match`),
  stale ETag 412 rejection, filtered listing pagination, label filtering, and
  conditional delete into individual `.pl` scripts on a dedicated AppHost.
- [ ] Audit `connection-wiring.t` across Blob, Queue, Table, and App
  Configuration AppHosts and convert to pure per-behavior `.pl` scripts +
  explicit xUnit assertions (mode marker, connection string injection, seed
  file, no-echo redaction).
- [ ] Verify zero `.t` files remain in Aspire-only integration directories,
  confirm `prove` runs exclusively unit/tooling/smoke tests, and finalize
  `docs/guides/testing.md` so Steps 7–8 Entra suites follow the finished
  convention.

Constraints: must preserve `AzureSdk:Target=live` compatibility across all four
service AppHosts and maintain secret redaction across all outputs.

Alternatives: stopping after Storage leaves App Configuration and wiring on the
legacy `.t` wrapper convention, creating split standards before Steps 7–8.

Focused validation: full `prove -r -I src\lib tests\unit\ tests\tooling\ tests\smoke\`
and full `dotnet test tests\aspire\PerlAzureSdk.IntegrationTests.slnx` passing
with explicit per-behavior cases across every suite.

Gate: every Aspire integration suite across Blobs, Queues, Tables, App
Configuration, and wiring exposes explicit per-behavior xUnit tests backed by
pure `.pl` scripts on unbloated feature AppHosts.

[Back to roadmap overview](#roadmap-overview)

## 7. Implement Hosted, Federated, And CLI Credential Chain

Outcome: applications can authenticate seamlessly across local development,
Azure hosts, and federated CI/Kubernetes environments through one deterministic
credential chain.

Status: ⬜ Planned (Steps 3 and 6 are complete; ready to begin). Detailed chain rules live in
[`04-default-credential-chain.md`](../04-default-credential-chain.md).

Affected files and components: identity hosted/CLI/chain modules,
`docs/plans/04-default-credential-chain.md`, and `tests/unit/`.

- [ ] Implement `ManagedIdentityCredential` for the locked Step 3 v1 host
  subset (deferring Azure Arc, Cloud Shell, and Service Fabric to Phase 2 /
  post-v1):
  - IMDS with `Metadata: true`, `proxy => undef`, v1 `resource` derivation
    (rejecting multi-scope calls), `client_id` / `object_id` / `msi_res_id`,
    and IMDS retry policy (`404`, `410`, `429`, `5xx`);
  - App Service / Azure Functions / Container Apps (`IDENTITY_ENDPOINT` +
    `IDENTITY_HEADER`, `X-IDENTITY-HEADER`, `api-version=2019-08-01`,
    `client_id` / `mi_res_id` / `object_id`).
- [ ] Implement `AzureCliCredential` and `AzureDeveloperCliCredential`:
  - Invoke `az` / `azd` without shell interpolation, with explicit Win32 `.cmd`
    safe-argument handling and bounded wall-clock timeout and output byte caps;
  - Parse `expires_on` epoch (handling CLI version differences safely) and wrap
    returned token in `SecretString`;
  - Reject malformed JSON, non-zero exit codes, and empty tokens with redacted
    diagnostics.
- [ ] Implement `DefaultCredential` with explicit order:
  1. `EnvironmentCredential`
  2. `WorkloadIdentityCredential`
  3. `ManagedIdentityCredential`
  4. `AzureCliCredential`
  5. `AzureDeveloperCliCredential`
- [ ] Support provider exclusion options, fail-fast on broken configured hosted
  credentials (preventing silent identity confusion), continuation across
  unavailable developer-tool credentials, and one redacted aggregate failure
  when all providers fail.
- [ ] Keep interactive browser, device-code, authorization-code, OBO, and IDE
  credentials out of v1 unless a concrete delegated-user scenario enters scope.

Constraints: hosted environments must never silently fall back to an unexpected
identity when their configured credential errors; subprocess calls must never
pass secrets on command lines or allow argument injection.

Alternatives: omitting CLI credentials avoids Windows subprocess complexity,
but hurts local developer ergonomics; implementing explicit Win32/POSIX safe
execution tests makes CLI support safe and deterministic.

Focused validation: table-driven offline tests covering every chain order,
exclusion flag, hosted fail-fast vs dev continuation, IMDS `404`/`410`/no-proxy,
Arc path-traversal rejection (if included), Win32/POSIX CLI mocking, timeout
enforcement, and redacted aggregate errors.

Gate: all chain and provider tests pass offline on both Windows and Linux.

[Back to roadmap overview](#roadmap-overview)

## 8. Retrofit Existing Clients For Entra Authentication

Outcome: Blob, Queue, Table, and App Configuration clients accept
`TokenCredential` alongside existing Shared Key and precomputed SAS inputs,
without waiting on SAS issuance.

Status: ⬜ Planned (Steps 4 and 6 are complete; `DefaultCredential` examples/tests wait on Step 7).

Affected files and components:
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}.pm`,
`src/lib/Azure/SDK/AppConfiguration.pm`,
`src/lib/Azure/SDK/AppConfiguration/Uri.pm`,
`apphosts/Storage.{Blobs,Queues,Tables}.AppHost/`,
`apphosts/AppConfiguration.AppHost/`,
`apphosts/PerlAzureSdk.AppHost.Commands/`,
`tests/aspire/`,
POD, runnable examples, `docs/guides/current-auth-options.md`, and
`docs/plans/delayed-implementation-features.md`.

- [ ] Retrofit Blob, Queue, and Table constructors to accept `endpoint` plus a
  `TokenCredential`, wiring Core `BearerToken` policy (with
  `https://storage.azure.com/.default` and optional scope override) and the
  per-try `x-ms-date` header policy from Step 4.
- [ ] Retrofit App Configuration constructor to accept `endpoint` plus a
  `TokenCredential` (retaining HMAC `connection_string` and loopback emulator
  paths; never advertising Storage SAS), wiring Core `BearerToken` policy with
  Step 3-verified audience/challenge rules and sovereign cloud override.
- [ ] Enforce strict constructor mutual exclusion across all four clients:
  reject `connection_string` + `endpoint`/`credential`, Shared Key + SAS/Entra,
  SAS-bearing URL + `TokenCredential`, or `TokenCredential` without `endpoint`.
- [ ] Preserve `ClientOptions` forwarding without silently dropping credentials
  or duplicating policies.
- [ ] Wire Entra integration resources and configuration guards into the four
  service AppHosts and `PerlAzureSdk.AppHost.Commands` (endpoint-only
  `perlsdklive*` validation, masked Entra inputs with no Shared Key leakage,
  `CertificateTrustScope.None` in `Target=live`, and `*AppHostConfigurationTests`
  coverage).
- [ ] Update POD, runnable examples, `current-auth-options.md`, and the
  back-application matrix in `delayed-implementation-features.md` to recommend
  Entra managed/workload identity for production.
- [ ] Document onboarding rules for future clients: Key Vault (Entra-only),
  Service Bus / Event Hubs (Entra + separate renewable messaging SAS), and
  Cosmos DB (per-API evaluation).

Constraints: zero breaking changes to existing Shared Key or precomputed SAS
constructors; remote HTTP endpoints with `TokenCredential` must fail before
calling `get_token`.

Alternatives: waiting for Step 9 (SAS issuance) before retrofitting clients
delays Entra unnecessarily; decoupling Step 8 ships Entra to all existing
clients immediately after Step 6/7.

Focused validation: offline client unit tests per service verifying Bearer
header + `x-ms-date` + `x-ms-version` on retries, `401` CAE claims retry on a
service request, constructor conflict rejections, remote HTTP rejection, and
secret redaction across failures.

Gate: all four clients pass offline Entra contract tests and existing Shared Key
/ precomputed SAS suites without regression.

[Back to roadmap overview](#roadmap-overview)

## 9. Build Storage SAS Issuance And User-Delegation SAS

Outcome: callers can issue least-privilege Storage SAS tokens through typed
service-owned builders, including Entra-backed user-delegation SAS where the
service contract supports it.

Status: ⬜ Planned for account/service SAS (independent of Entra); user-delegation
SAS joins after Steps 6 and 8.

Affected files and components: new Storage SAS builder and user-delegation
modules under `src/lib/Azure/SDK/Storage/`, stored access policy methods where
applicable, and `tests/unit/`.

- [ ] Build typed Account SAS builder with explicit services, resource types,
  permissions, protocol, IP range, start/expiry bounds, and canonical permission
  ordering.
- [ ] Build typed Service SAS builders per eligible Storage service (Blob,
  Queue, Table) with service-specific resource scopes and permission types.
- [ ] Add stored access policy CRUD where supported by the verified service
  contract.
- [ ] Return protected SAS values/URIs whose stringification is redacted via
  `SecretString` or equivalent opaque wrapper.
- [ ] Cross-check deterministic account/service SAS signatures against
  reference Azure SDK (.NET/Python/JS) test vectors.
- [ ] After Steps 6 and 8 land, implement Get User Delegation Key
  (`POST /?restype=service&comp=userdelegationkey`) and User-Delegation SAS
  builders for all three Storage services confirmed in Step 3 on our pinned
  `2025-11-05` REST version: Blob (`SignedService=b`, `>= 2018-11-09`), Queue
  (`SignedService=q`, `>= 2025-07-05`), and Table (`SignedService=t`,
  `>= 2025-07-05`).

Constraints: never accept free-form unvalidated hashes that silently change
signature meaning across REST versions; validate time windows, protocol, IP, and
size caps before signing.

Alternatives: one generic hash-based SAS signer reduces module count but makes
invalid permission/service combinations easy to generate silently; small typed
per-service builders catch mistakes before signing.

Focused validation: deterministic signature fixture tests matching reference
SDKs for identical inputs, boundary/error validation tests, and redaction tests.

Gate: generated account, service, and eligible user-delegation SAS values match
reference-SDK vectors and authorize Perl client requests.

[Back to roadmap overview](#roadmap-overview)

## 10. Validate Every Advertised Auth Mode Against Live Azure

Outcome: every advertised authentication mode for every public client is backed
by executable live-Azure evidence, not only mocks or emulators.

Status: 🟡 In progress. Initial-release Shared Key and precomputed SAS gates are
complete (maintainer-confirmed 2026-11-06); Entra, SAS issuance, and
user-delegation gates remain open until Steps 6-9 land.

Affected files and components: Aspire live AppHosts and xUnit suites under
`apphosts/` and `tests/aspire/`, opt-in live Perl scripts, and
`docs/guides/testing.md`.

- [x] Run Shared Key live regression gates for Blob, Queue, Table, and App
  Configuration (confirmed 2026-11-06).
- [x] Run precomputed account/service SAS live gates for Blob, Queue, and Table
  across all three inputs, negative cases, signed-IP, clock-skew, and
  reference-SDK cross-consumption (confirmed 2026-11-06).
- [x] Dispose initial-release live resources and purge local credentials
  (confirmed 2026-11-06).
- [ ] Run opt-in Azurite HTTPS `--oauth basic` smoke tests if useful for header
  wiring (explicitly labeled non-RBAC smoke coverage, not Entra proof).
- [ ] Run live-Azure Entra RBAC gates for Blob, Queue, Table, and App
  Configuration (including accounts with Shared Key / local auth disabled,
  unblocking Aspire-provisioned live resources):
  - Succeed with granted data-plane RBAC role (`Storage Blob/Queue/Table Data
    Contributor`, `App Configuration Data Owner`);
  - Fail cleanly (`403`) with insufficient RBAC role or wrong audience;
  - Fail cleanly (`401`) with expired token and recover when refreshed;
  - Verify at least one real hosted or federated flow (Managed Identity or
    Workload Identity without stored client secret) plus CLI flow.
- [ ] Run live-Azure gates for Perl-issued account SAS, service SAS, and
  eligible user-delegation SAS, plus reference-SDK cross-consumption.
- [ ] Verify disclosure redaction against real Azure error responses and delete
  all disposable Azure resources and local credentials after every campaign.

### Aspire AppHost Entra Implementation Blueprint

Because Aspire Hosting Integrations provide no Microsoft Entra ID emulator,
AppHosts separate local wire-level mocking (`AzureSdk:Target=emulator`) from
real Entra and RBAC enforcement (`AzureSdk:Target=live`):

1. **`AzureSdk:Target=emulator` (default `dotnet test` and CI — mocked, $0):**
   - **Mock Entra / IMDS / CAE stub resource:** Add a lightweight loopback HTTP
     stub resource (in `PerlAzureSdk.Testing.AppHost` or a dedicated identity
     AppHost fixture) that simulates `/oauth2/v2.0/token`, IMDS
     (`/metadata/identity/oauth2/token`), RFC 6749 error envelopes, and
     `401 WWW-Authenticate: Bearer ... claims="<base64-json>"` CAE step-up
     challenges. This lets `dotnet test` run real Perl child processes through
     Aspire environment injection and loopback sockets at $0.
   - **Service AppHost configuration tests (`*AppHostConfigurationTests`):**
     Verify in-process that `Target=live` Entra mode validates `perlsdklive*`
     HTTPS endpoints, masks secret parameters, omits Shared Key/HMAC secrets
     from Entra child processes, and applies `CertificateTrustScope.None`.
   - **Emulator limits:** Optional Azurite HTTPS `--oauth basic` checks validate
     header wiring only (not Entra JWT signatures or Azure RBAC). App
     Configuration Emulator 1.0.2 performs no auth and does not emit CAE
     challenges.
2. **`AzureSdk:Target=live` (opt-in release gate — real Entra + RBAC, no mocking):**
   - **Auth switch without breaking Shared Key:** Add an auth-mode selector
     (for example `AzureSdk:Auth=sharedkey|entra`, or separate Entra live
     parameters/resources) in `PerlAzureSdk.AppHost.Commands` mirroring
     `StorageLiveTestConfiguration` and `AppConfigurationLiveTestConfiguration`.
   - **Endpoint-only resource binding:** In Entra mode, validate and inject only
     the disposable `https://perlsdklive*.{blob,queue,table}.core.windows.net`
     or `https://perlsdklive*.azconfig.io` endpoint URL. Never inject AccountKey
     or App Configuration HMAC secrets into Entra consumer children, and test
     against accounts with Shared Key / local auth disabled
     (`allowSharedKeyAccess: false`, `disableLocalAuth: true`).
   - **Credential flows in `Target=live`:**
     - *CLI (`AzureCliCredential` / `AzureDeveloperCliCredential`):* Pass
       endpoint + optional `AZURE_TENANT_ID`; no client secret stored.
     - *Service Principal (`ClientSecretCredential` / `EnvironmentCredential`):*
       Register masked `ParameterResource` inputs (`AZURE_TENANT_ID`,
       `AZURE_CLIENT_ID`, secret `AZURE_CLIENT_SECRET`) via dashboard prompt or
       per-AppHost `dotnet user-secrets`, injected only into Entra test children.
     - *Federated / Hosted (`WorkloadIdentityCredential` / `ManagedIdentityCredential`):*
       Run the Perl integration suite from GitHub Actions OIDC ($0) or an
       ephemeral Azure Container Apps Consumption job ($0 within monthly free
       grant) against the disposable `perlsdklive*` endpoints with zero stored
       client secrets.
   - **TLS trust:** Apply `WithCertificateTrustScope(CertificateTrustScope.None)`
     to every live Perl consumer so Perl trusts public CAs for both
     `login.microsoftonline.com` and Azure data-plane endpoints.
   - **Real vs mocked claims:** `Target=live` validates real Entra tokens,
     audiences, RBAC `200`/`403` responses, and `401` expiry refresh on Entra ID
     Free ($0). Live Conditional Access / CAE `claims` step-up requires a paid
     Entra ID P1 or Workload ID Premium tenant, so CAE challenge parsing and
     single-retry logic remain gated by offline unit tests and `Target=emulator`
     loopback mocks unless a P1 test tenant is explicitly provided.

### Expected Cost Estimates And Guardrails

Entra ID and Azure RBAC add **$0** on Entra ID Free (included with every Azure
subscription: App Registrations, Service Principals, Federated Identity
Credentials, Managed Identities, `/oauth2/v2.0/token` issuance, Azure RBAC role
assignments, and `az`/`azd` CLI auth). Only live Conditional Access / CAE
step-up requires paid licensing (Entra ID P1 ~$6/user/mo or Workload ID Premium
~$3/identity/mo).

| Component | Recommended test SKU / setup | Ephemeral campaign cost | Idle 24/7 monthly cost | Notes |
| --- | --- | --- | --- | --- |
| Microsoft Entra ID + Azure RBAC | Entra ID Free (bundled) | **$0** | **$0** | Covers all Step 6–10 flows except live P1 Conditional Access CAE policies |
| Storage (Blob + Queue + Table) | 1× Standard GPv2 LRS (`perlsdklive*`) | **<$0.01** | **~$0.01–$0.10/mo** | Disabling Shared Key (`allowSharedKeyAccess: false`) is free |
| App Configuration | **Free** tier (3 stores/region) | **$0** | **$0** | 1,000 req/day, 10 MB + 10 MB snapshots; supports Entra, RBAC, and `disableLocalAuth` |
| App Configuration (if Standard) | Standard tier | **~$0.05/hr** | **~$36/mo (~$1.20/day)** | Avoid unless >1,000 req/day, soft-delete, or geo-replication is under test |
| Federated / Hosted compute | GitHub Actions OIDC or Container Apps Consumption | **$0** | **$0** | Container Apps free grant: 180k vCPU-s, 360k GiB-s, 2M reqs/mo |
| IMDS live VM (optional) | B1s/B2s Linux VM (only for live `169.254.169.254`) | **~$0.01–$0.04/hr** | **~$8–$30/mo** | Delete immediately after IMDS verification; do not leave running |
| Future: Key Vault | Standard tier (Entra-only) | **<$0.01** | **<$0.05/mo** | ~$0.03 per 10,000 operations |
| Future: Cosmos DB NoSQL | Free Tier or Serverless | **$0–<$0.05** | **$0–<$0.10/mo** | Avoid always-on provisioned throughput (~$24+/mo) |
| Future: Service Bus / Event Hubs | Basic (or ephemeral Standard for topics) | **<$0.05/hr** | **~$10–$22/mo (Standard)** | Create per campaign and delete RG immediately |

**Expected total for current 4 services + Workload ID / Container Apps:** **$0
to <$1/month**.

**Cost guardrails for Aspire AppHosts:**
- Do not call Aspire Azure provisioning (`AddAzureAppConfiguration()` without
  `.RunAsEmulator()`) with default settings during tests; Aspire defaults App
  Configuration to **Standard** (~$36/mo if forgotten). Keep `Target=live`
  pointing at manually created Free-tier / LRS `perlsdklive*` resources, or pin
  SKUs explicitly if Bicep/provisioning is added later.
- Never wire `AzureSdk:Target=live` into automatic per-commit CI; keep `dotnet
  test` locked to `Target=emulator`.
- Set a **$5/month Azure budget alert** on the disposable test subscription and
  delete the entire `perlsdklive*` resource group after every Step 10 campaign.

Constraints: credentials and tokens must never enter resource names, CLI args,
logs, TRX files, or checked-in fixtures; every live campaign ends with verified
teardown.

Alternatives: treating Azurite `--oauth basic` or mocked token endpoints as
sufficient would miss real Entra audience validation, RBAC propagation, Storage
`x-ms-date` enforcement, and App Configuration `WWW-Authenticate` behavior.

Focused validation: opt-in live test run per newly advertised `(service, auth)`
pair with recorded pass/fail and verified teardown.

Gate: every advertised `(service, auth)` pair has passing live-Azure evidence,
a documented unsupported reason, or an explicit post-v1 deferral.

[Back to roadmap overview](#roadmap-overview)

## Risks And Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Storage rejects Bearer requests missing `x-ms-date` | Every Entra Blob/Queue/Table call fails live even though mocks pass | Extract per-try Storage date policy in Step 4 and assert header presence in unit + live tests |
| `HTTP::Tiny` follows redirects or proxies IMDS | Bearer token leaks cross-origin, or IMDS fails behind corporate proxy | Disable automatic redirects and add explicit `proxy => undef` option in Step 4 |
| CAE `claims` challenge unhandled | Valid enterprise tokens fail with `401 insufficient_claims` | Specify and implement bounded single `WWW-Authenticate` retry in Steps 3 and 6 |
| Windows `az.cmd` quoting/timeout bugs | Command injection or hung processes in `AzureCliCredential` | Verify Win32 subprocess strategy in Step 3 and test on Windows CI in Step 7 |
| CPAN namespace collision on `Azure::Identity` | PAUSE indexing failure or broken module ownership if the rejected package split is later revived | Keep v1 under owned `Azure::SDK::Identity`; require a fresh namespace/release decision before any split |
| Post-v1 certificate JWT signing XS friction | `Net::SSLeay` (`1.94`/`1.96`) lacks raw message/JWT signing (`EVP_DigestSign*`/`EVP_Sign*`/`RSA_sign`), so `ClientCertificateCredential` will need an extra signing dependency | Defer `ClientCertificateCredential` and its signing backend (`Net::SSLeay` paired with `CryptX` vs `Crypt::OpenSSL::RSA`) to Phase 2; fail fast in `EnvironmentCredential` if `AZURE_CLIENT_CERTIFICATE_PATH` is set in v1 |
| Forked Perl workers share stale token state | Unexpected token reuse or race after `fork()` | Key/invalidate in-memory cache on `$$` (PID) in Step 6 |
| Emulator false confidence | Azurite/AppConfig emulators skip Entra signatures and RBAC | Keep emulators as smoke checks only; gate every Entra claim on live Azure in Step 10 |
| Aspire default Azure provisioning SKU | `AddAzureAppConfiguration()` without `.RunAsEmulator()` defaults to Standard (~$36/mo if left running) | Keep `Target=live` bound to manually created Free-tier / LRS `perlsdklive*` resources (or explicitly pin SKUs) and delete the RG after each campaign |
| Orphaned live compute or paid tiers | Forgotten IMDS VM (~$8–$30/mo) or Standard Service Bus/Event Hubs burns budget silently | Prefer $0 GitHub Actions OIDC or Container Apps Consumption, configure a $5/mo Azure budget alert, and enforce RG teardown in Step 10 |

## Phase 2 / Post-v1 Deferred Work

- **Gate 2.5 — Certificate crypto backend & `ClientCertificateCredential`**:
  Deferred out of v1 Entra scope because Gate 2.4 Option A targets the
  zero-new-XS v1 credential slice. In v1, `EnvironmentCredential` fails fast
  with `AuthenticationFailedError` when `AZURE_CLIENT_CERTIFICATE_PATH` is set,
  explicitly noting that Perl lacks a stdlib X.509/PKCS#12 API and review is
  ongoing for the smallest dependency to add. Verified symbol inspection of
  already-required `Net::SSLeay` (`1.94` local / `1.96` CPAN) confirms it covers
  PEM, PKCS#12 (`P_PKCS12_load_file`), `X509_digest` (`x5t#S256`),
  `PEM_get_string_X509` (`x5c`), and `RAND_bytes`, **but exposes no raw
  message/JWT signing API** (`EVP_DigestSign*`, `EVP_Sign*`, and `RSA_sign` are
  absent). When Phase 2 enters scope, pair `Net::SSLeay` with a signing library
  (leading candidate: `CryptX` for `RS256`/`PS256`/`ES256`, optionally as a
  `recommends` dependency; alternative: `Crypt::OpenSSL::RSA` for `RS256`-only)
  and run an OpenSSL 3.x legacy-PFX spike on Windows and Linux.
- **Additional Managed Identity hosts (Azure Arc, Cloud Shell, Service Fabric)**:
  Deferred to Phase 2 / post-v1 (v1 ships IMDS plus App Service / Azure
  Functions / Container Apps per Step 3).

## Non-Goals And Deferred Work

- **Server-side JWT validation** (validating inbound Entra tokens/claims in a
  Perl web API via JWKS discovery).
- **Interactive user authentication** (browser login, device code, auth code,
  on-behalf-of) and **IDE credentials** (Visual Studio, VS Code) unless a
  concrete delegated-user requirement enters scope.
- **Persistent on-disk token caches** (OS keychain / DPAPI / libsecret
  integration) in the initial Entra release.
- **Shared Key Lite** signing for Azure Storage.
- **Messaging SAS** for Service Bus and Event Hubs until those clients enter
  scope with an AMQP/HTTP transport decision.

## References

- [Microsoft identity platform OAuth 2.0 client credentials flow](https://learn.microsoft.com/entra/identity-platform/v2-oauth2-client-creds-grant-flow)
- [Microsoft identity platform OpenID Connect](https://learn.microsoft.com/entra/identity-platform/v2-protocols-oidc)
- [Microsoft Entra Continuous Access Evaluation and claims challenges](https://learn.microsoft.com/entra/identity-platform/claims-challenge)
- [Managed identities for Azure resources (IMDS and host endpoints)](https://learn.microsoft.com/entra/identity/managed-identities-azure-resources/how-to-use-vm-token)
- [Microsoft Entra Workload ID federation](https://learn.microsoft.com/entra/workload-id/workload-identity-federation)
- [Azure Storage authorization with Microsoft Entra ID](https://learn.microsoft.com/rest/api/storageservices/authorize-with-azure-active-directory)
- [Azure Storage Shared Key authorization](https://learn.microsoft.com/rest/api/storageservices/authorize-with-shared-key)
- [Azure Storage SAS overview](https://learn.microsoft.com/azure/storage/common/storage-sas-overview)
- [Azure App Configuration HMAC authentication](https://learn.microsoft.com/azure/azure-app-configuration/rest-api-authentication-hmac)
- [Azure App Configuration with Microsoft Entra ID and RBAC](https://learn.microsoft.com/azure/azure-app-configuration/concept-enable-rbac)
- [Azure Service Bus authentication and authorization](https://learn.microsoft.com/azure/service-bus-messaging/service-bus-authentication-and-authorization)
- [Azure Event Hubs SAS authorization](https://learn.microsoft.com/azure/event-hubs/authorize-access-shared-access-signature)

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2027-01-02 09:40:00 -06:00` | Condensed the 27 identical negative Storage HTTP opt-in `.pl` scripts into 3 parameterized `reject-invalid-configuration.pl` scripts (1 per service: Blobs, Queues, Tables) taking each scenario's unexpected-success message via Aspire `.WithArgs(...)` while preserving all 10 named Aspire resources and xUnit `[Theory]`/`[InlineData]` cases per service (6 `.pl` scripts total; all 30 tests PASS). |
| `2027-01-01 22:50:00 -06:00` | Moved Storage HTTP opt-in non-loopback connection-string rewriting and TCP relay plumbing out of Perl (`HttpOptInTestSupport.pm` / deleted `tcp-relay.pl`) into Aspire (`StorageHttpOptInConfiguration` + `StorageHttpOptInRelay` in `PerlAzureSdk.AppHost.Commands`); Perl scripts now consume Aspire-injected `TEST_STORAGE_CONNECTION_STRING` and `TEST_ALLOW_HTTP_ENDPOINT` with zero hardcoded loopback addresses; verified all 30 HTTP opt-in tests (`Storage.Blobs.Tests` 10/10, `Storage.Queues.Tests` 10/10, `Storage.Tables.Tests` 10/10, PASS). |
| `2027-01-01 12:39:33 -06:00` | Completed Step 6.5 (`✅ Done`, 5/5) and unblocked Steps 6.6–6.9: extended `PerlResourceTestFixture` with `RunResourceExpectingFailureAsync`, `PerlResourceExecutionResult`, and `AssertNoSecretLeakAsync`; replaced monolithic `tests/integration/storage/{blob,queue,table}-http-opt-in.t` with `HttpOptInTestSupport.pm`, `tcp-relay.pl` (eliminating previous silent Windows `azurite.localhost` `plan skip_all`), and 30 single-behavior `.pl` scripts across `blobs/`, `queues/`, and `tables/`; created dedicated `Storage.{Blobs,Queues,Tables}.HttpOptIn.AppHost` projects and `{Blob,Queue,Table}HttpOptInTests` xUnit `[Theory]`/`[Fact]` suites; updated `docs/guides/testing.md`; verified negative per-case failure attribution plus full runs (`PerlAzureSdk.AspireTesting.Tests` 6/6, `Storage.Blobs.Tests` 34/34, `Storage.Queues.Tests` 31/31, `Storage.Tables.Tests` 31/31, Perl offline suites `36 files, 340 tests`, all PASS). |
| `2027-01-01 09:55:00 -06:00` | Fractured Step 6.5 into Steps 6.5–6.9 to audit and split all Aspire integration test suites (`6.5` HTTP opt-in, `6.6` Blobs, `6.7` Queues, `6.8` Tables, `6.9` App Configuration & wiring): locked dedicated feature AppHosts with explicit `AddPerlScript` per behavior, pure single-behavior `.pl` scripts strictly separate from `prove` `.t` tests, and raw-failure xUnit `[Theory]` assertions; started Step 6.5 (`🟡 In progress`). |
| `2026-12-26 14:55:00 -06:00` | Added Step 6.5 (`⬜ Planned`) before Step 7 to surface explicit per-case xUnit `[Theory]` pass/failure assertions for Aspire-managed Perl integration tests (starting with the Step 5 non-loopback HTTP opt-in suites across Blobs, Queues, and Tables) instead of opaque single-`[Fact]` TAP wrappers. |
| `2026-12-26 14:15:00 -06:00` | Completed Step 5 (`✅ Done`, 6/6): enforced HTTPS by default outside loopback (`localhost`, `127.0.0.1`, `[::1]`) in Blob, Queue, and Table `Uri` and `ConnectionString` parsers (rejecting remote `http://` and derived `DefaultEndpointsProtocol=http`); added explicit endpoint-bound `allow_http_endpoint` opt-in across `Uri`, `ConnectionString`, and `Blobs`/`Queues`/`Tables` Shared Key constructors (rejected on SAS); added dedicated `test-emulator-{blob,queue,table}-http-opt-in` Aspire integration resources and xUnit tests proving real non-loopback `azurite.localhost` HTTP round-trips; documented loopback and non-Aspire container-network usage in `current-auth-options.md` and POD; verified full offline Perl suite (`36 files, 340 tests, PASS`) and all three Aspire Azurite suites (`Storage.Blobs.Tests` 25/25, `Storage.Queues.Tests` 22/22, `Storage.Tables.Tests` 22/22, PASS). |
| `2026-12-24 11:50:00 -06:00` | Completed Step 6 (`✅ Done`, 6/6) and unblocked Steps 7 and 8: implemented Core `AccessToken`, `TokenRequestContext`, `TokenCredential`, and `Policy::BearerToken` (remote HTTPS enforcement, Bearer-only check, `401 WWW-Authenticate` CAE claims & optional multi-tenant single-retry); implemented Identity `AuthenticationFailedError`, `CredentialUnavailableError`, fork-safe `TokenCache`, `OAuthClient` (sovereign allowlist, CAE `xms_cc` merge, RFC 6749 error normalization, internal transient retry, secret redaction), `ClientSecretCredential`, `WorkloadIdentityCredential` (K8s symlink tolerance, 64 KiB cap, 5-min TTL), and `EnvironmentCredential` (Gate 2.4 fail-fast on `AZURE_CLIENT_CERTIFICATE_PATH`); verified full unit suite (`30 files, 260 tests, PASS`). |
| `2026-12-24 10:42:00 -06:00` | Completed Step 4 (`✅ Done`, 6/6) and unblocked Step 6: set `max_redirect => 0` and added `no_proxy => 1` in `Core::Transport::Default`; added per-try `Storage::DateHeader` wired into Blob, Queue, and Table for non-SharedKey requests; enforced Gate 2.6 strict `ClientOptions->credential` rejection across all 4 service clients and `TokenCredential` rejection in `ClientOptions`; added standalone `Core::AuthenticationError` (no raw `body` field) and terminal check in `Core::Policy::Retry`; updated `MANIFEST`; verified full unit suite (`28 files, 248 tests, PASS`). |
| `2026-12-24 09:45:00 -06:00` | Merged verified Step 3 contracts (`✅ Done`), 8 synthetic wire fixtures (`tests/fixtures/identity/*.json`), Aspire Entra AppHost blueprint & cost estimates/guardrails, verified `Net::SSLeay` symbol inspection finding (`EVP_DigestSign*`/`RSA_sign` absent; Phase 2 pairs `Net::SSLeay` with `CryptX` or `Crypt::OpenSSL::RSA`), Blob/Queue/Table User-Delegation SAS eligibility on `2025-11-05`, and Step 4 items 1–2 (`StaticToken` HTTPS + `AppConfiguration::Uri` scheme/TLS fixes + unit tests, `🟡 In progress` 2/6) from Copilot App worktree while retaining THIS branch's locked Gate 2.7 Option A (standalone `Core::AuthenticationError` with no `body` field + 2-tier public exceptions + Step 4 `Retry.pm` terminal guard). |
| `2026-12-24 09:25:00 -06:00` | Completed Step 2 (`✅ Done`): locked Gates 2.4, 2.6, and 2.7 on Option A (zero-new-XS v1 slice with `EnvironmentCredential` fail-fast on `AZURE_CLIENT_CERTIFICATE_PATH`, strict `ClientOptions->credential` rejection on service clients, and Core-owned `AuthenticationError` base + 2-tier public `CredentialUnavailableError`/`AuthenticationFailedError` + internal pipeline retry + terminal `Core::Policy::Retry` guard); Gate 2.5 remains deferred to `Phase 2 / Post-v1 Deferred Work`. Updated Step 4 prerequisites and synced plans 03 and 04. |
| `2026-12-24 09:16:00 -06:00` | Recorded draft Option A selections for Gates 2.4 and 2.6; added `EnvironmentCredential` fail-fast rule for `AZURE_CLIENT_CERTIFICATE_PATH` (noting lack of Perl stdlib X.509/PKCS#12 and ongoing smallest-dependency review); moved Gate 2.5 (`ClientCertificateCredential` crypto backend) to `Phase 2 / Post-v1 Deferred Work`; remade Gate 2.7 card around Core/Identity error hierarchy, structural `body` redaction, all 6 official SDK comparisons, and `Core::Policy::Retry` double-retry guard. |
| `2026-12-23 09:55:48 -06:00` | Moved `auth-roadmap.md` into `docs/plans/auth-roadmap/`, updated cross-document links, and linked interactive HTML (`auth-roadmap.html`) and workspace Copilot Extension (`perl-azure-sdk-auth-roadmap`) visual roadmap/decision canvases. |
| `2026-12-13 00:16:45 -06:00` | Paused Step 2 after Gates 2.1-2.3; removed the legacy 8-step roadmap and promoted this document to the canonical `auth-roadmap.md`; aligned related plans and examples with the selected `Azure::SDK::Identity` namespace. Provider-slice and remaining contract decisions stay open for the next session. |
| `2026-12-13 00:08:27 -06:00` | Locked Gate 2.3: one per-credential normalized in-memory cache, `refresh_on` or 5-minute expiry skew, no stale-token fallback, `$$` PID invalidation, no implicit persistence, and stable `get_token` boundary for later cache layers. |
| `2026-12-12 23:28:34 -06:00` | Locked Gate 2.2: Core-owned `get_token($context)` and `AccessToken`; token secrets stay in `SecretString`, time uses UTC epoch, and `token_type` is represented while the v1 Bearer policy accepts only `Bearer`. |
| `2026-12-12 23:15:56 -06:00` | Started Step 2; selected `Azure::SDK::Identity::*` inside `Azure-SDK`, with shared token contracts owned by `Azure::SDK::Core`, and rejected a separate v1 `Azure-Identity` distribution pending demonstrated independent release demand. |
| `2026-12-12 23:05:27 -06:00` | Rewrote the authentication roadmap from scratch as an initial `auth-roadmap-v2.md` draft: moved architecture decisions (Step 2) and Azure protocol/claims/host research (Step 3) to earliest active steps; added dedicated Core prerequisite bug-fix step (Step 4: `StaticToken` TLS, `AppConfiguration::Uri` scheme check, `Transport::Default` redirect/no-proxy, Storage `x-ms-date`, `ClientOptions` credential conflicts, RFC 6749 error boundary); decoupled Entra client retrofit (Step 8) from SAS issuance (Step 9) and Shared Key HTTP hardening (Step 5); added CAE `claims` challenges, Perl sync/fork caching rules, Windows CLI subprocess constraints, and explicit risks/non-goals. |
