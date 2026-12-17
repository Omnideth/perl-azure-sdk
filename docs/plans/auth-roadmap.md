# Authentication Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

This document owns the authentication architecture, decision gates, prerequisite
bug fixes, and delivery sequence for the Perl Azure SDK. It covers Shared Key
request signing, shared access signatures (SAS), and Microsoft Entra OAuth 2.0
bearer authentication across current and future service clients.

Public milestones live in [`perl-azure-sdk-roadmap.md`](perl-azure-sdk-roadmap.md),
deferred feature IDs and back-application status in
[`delayed-implementation-features.md`](delayed-implementation-features.md),
protocol differences in [`interoperability-roadmap.md`](interoperability-roadmap.md),
implemented client behavior in [`current-auth-options.md`](../guides/current-auth-options.md),
and initial-release evidence in [`initial-release-roadmap.md`](../initial-release-roadmap.md).

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Lock authentication model and completed baseline](#1-lock-authentication-model-and-completed-baseline) | - | ✅ Done |
| 2 | [Resolve Entra architecture and packaging decisions](#2-resolve-entra-architecture-and-packaging-decisions) | 1 | 🟡 In progress |
| 3 | [Verify Azure protocol, claims, and host-environment contracts](#3-verify-azure-protocol-claims-and-host-environment-contracts) | 1 | ⬜ Planned |
| 4 | [Fix Core transport, TLS, header, and error prerequisites](#4-fix-core-transport-tls-header-and-error-prerequisites) | 2, 3 | ⛔ Blocked |
| 5 | [Harden Shared Key remote-HTTP enforcement](#5-harden-shared-key-remote-http-enforcement) | 1 | 🟡 In progress |
| 6 | [Build Core bearer policy and token credential foundation](#6-build-core-bearer-policy-and-token-credential-foundation) | 2, 3, 4 | ⛔ Blocked |
| 7 | [Implement hosted, federated, and CLI credential chain](#7-implement-hosted-federated-and-cli-credential-chain) | 3, 6 | ⛔ Blocked |
| 8 | [Retrofit existing clients for Entra authentication](#8-retrofit-existing-clients-for-entra-authentication) | 4, 6; 7 for `DefaultCredential` | ⛔ Blocked |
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
(maintainer confirmed [initial-release Step 5](../initial-release-roadmap.md#5-validate-against-live-azure)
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
| Certificate crypto | Defer `ClientCertificateCredential` from initial Entra slice, then evaluate existing `Net::SSLeay` vs `CryptX` + PKCS#12 | Require `CryptX` up front for all Entra credentials | `CryptX` does not parse PKCS#12 (`.pfx`) and adds XS build weight, whereas `ClientSecret` and `WorkloadIdentity` need zero new XS dependencies |
| Managed Identity scope | Implement explicit host subset first (IMDS + App Service/Functions/ACA), add Arc/Service Fabric only with dedicated security tests | Claim universal Managed Identity from IMDS alone | Five+ Azure host protocols differ in headers, TLS, retries, and local-file challenges; Arc requires strict file-path allowlisting |
| CLI subprocess on Windows | Explicit Win32 `.cmd`/arg-safety + bounded timeout contract, or opt-in/explicitly tested Win32 support | Naive `open '-|', 'az', ...` + `alarm` | On Windows `az` is `az.cmd`; `cmd.exe` metacharacter quoting and non-interruptible pipes break naive POSIX patterns |
| Emulator vs live validation | Offline mock Entra/IMDS servers + live Azure RBAC gates; optional Azurite HTTPS `--oauth basic` smoke check | Rely on Azurite or App Config emulator for Entra claims | Azurite does minimal JWT checks without Entra signatures/RBAC; App Config emulator performs no auth |
| Aspire Entra mocking (`Target=emulator`) | Run a local loopback mock Entra OAuth 2.0 / IMDS / CAE `401 WWW-Authenticate` HTTP stub inside Aspire `dotnet test` suites; label it wire/process integration, not RBAC proof | Call live Entra from CI `dotnet test` or skip Aspire-level Entra integration | Aspire has no Entra emulator; loopback mocking exercises real Perl child processes, Aspire env injection, and CAE claims challenges deterministically at $0 while keeping live RBAC in opt-in `Target=live` |
| Aspire live Entra provisioning (`Target=live`) | Keep `Target=live` wired to manually created disposable `perlsdklive*` endpoints with masked dashboard/user-secret inputs (or explicitly SKU-pinned IaC) | Let Aspire `AddAzureAppConfiguration()` auto-provision default resources during tests | Aspire's default App Configuration SKU is Standard (~$36/mo if left running), whereas disposable Free-tier App Configuration + Standard GPv2 LRS Storage costs $0 to pennies per campaign |

## 1. Lock Authentication Model And Completed Baseline

Outcome: contributors share one exact vocabulary across Shared Key, SAS, Entra
OAuth 2.0, OIDC assertions, and CAE claims challenges, and completed release
evidence is preserved without overclaiming unimplemented modes.

Affected files and components: `docs/plans/auth-roadmap.md`,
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

Status: 🟡 In progress. Gates 2.1-2.3 are closed; four contract decisions remain open.

Affected files and components: `Makefile.PL`, `cpanfile`,
`docs/plans/03-identity-credentials.md`, `docs/plans/04-default-credential-chain.md`,
and `docs/plans/auth-roadmap.md`.

- [x] Decide Identity namespace and distribution layout:
  `Azure::SDK::Identity::*` inside `Azure-SDK` (matching the repo baseline in
  [`roadmap.md`](roadmap.md)); reject top-level `Azure::Identity::*` as a v1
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
- [ ] Decide initial Entra v1 credential slice: confirm starting with
  zero-new-XS-dependency providers (`ClientSecretCredential`,
  `WorkloadIdentityCredential`, `EnvironmentCredential`, selected
  `ManagedIdentityCredential` hosts, CLI credentials) and explicitly decide
  whether `ClientCertificateCredential` ships in v1 or post-v1.
- [ ] If `ClientCertificateCredential` is in scope, decide crypto backend:
  reuse already-required `Net::SSLeay` (OpenSSL X.509/PKCS#12/RSA/CSPRNG)
  versus adding `CryptX` plus a PKCS#12 parser, verified on Windows and Linux.
- [ ] Define `ClientOptions->credential` versus service-constructor `credential`
  precedence/rejection rules so no client silently ignores a supplied credential.
- [ ] Define identity error taxonomy: separate `CredentialUnavailableError`
  (chain continues), `TransientAuthenticationError` (retriable inside identity
  pipeline), and `AuthenticationFailedError` (terminal, fail-fast in chain).

Constraints: preserve Perl 5.42+ compatibility, minimal CPAN installation
friction on Windows/Linux/macOS, and strict secret redaction across all error
and token objects.

Alternatives: implementing `ClientCertificateCredential` first with `CryptX`
was weighed against shipping zero-new-XS credentials first; deferring or using
existing `Net::SSLeay` avoids blocking Entra on Windows XS packaging and missing
PKCS#12 support in `CryptX`.

Focused validation: design review checklist confirming every item above has one
recorded decision in `03-identity-credentials.md`, `04-default-credential-chain.md`,
and this roadmap with no unresolved "TBD" choices.

Gate: all seven decisions recorded with chosen option and rejection rationale;
Steps 4 and 6 may begin once Step 3 also closes.

[Back to roadmap overview](#roadmap-overview)

## 3. Verify Azure Protocol, Claims, And Host-Environment Contracts

Outcome: exact wire contracts for Entra token acquisition, Azure service Bearer
requests, CAE claims challenges, Managed Identity hosts, CLI tools, and
user-delegation SAS are verified against official Microsoft docs and reference
SDKs before writing code.

Affected files and components: `docs/plans/auth-roadmap.md`,
`docs/plans/03-identity-credentials.md`, `docs/plans/04-default-credential-chain.md`,
and test fixtures under `tests/fixtures/`.

- [ ] Verify Storage Bearer REST requirements across Blob, Queue, and Table:
  exact required headers (`Authorization: Bearer`, `x-ms-date` refreshed per
  try, `x-ms-version >= 2017-11-09` for Blob/Queue and `>= 2020-12-06` for
  Table), scope (`https://storage.azure.com/.default` across public and
  sovereign clouds, authority host changes per cloud), and data-plane RBAC roles.
- [ ] Verify App Configuration Bearer REST requirements: supported audiences
  (`https://appconfig.azure.com/.default`, per-store
  `https://<store>.azconfig.io/.default`, sovereign cloud equivalents),
  `WWW-Authenticate` challenge format, and compatibility with pinned API
  versions (`1.0` and `2023-10-01`).
- [ ] Verify `401` `WWW-Authenticate` Bearer challenge parsing rules:
  Continuous Access Evaluation `claims="<base64-json>"` decoding, multi-tenant
  `authorization_uri` tenant extraction, error codes (`insufficient_claims`,
  `invalid_token`), and single-retry loop guard.
- [ ] Verify Entra OAuth 2.0 `/oauth2/v2.0/token` request and response schemas:
  form-encoded grant types (`client_credentials`, `client_assertion` JWT-bearer),
  `expires_in` / `refresh_in` (proactive refresh), RFC 6749 error payloads
  (`error`, `error_description`, `error_codes`, `correlation_id`), and sovereign
  authority hosts (`login.microsoftonline.com`, `login.microsoftonline.us`,
  `login.chinacloudapi.cn`).
- [ ] Verify Managed Identity wire protocols and choose v1 host subset:
  - IMDS (`http://169.254.169.254/metadata/identity/oauth2/token`,
    `Metadata: true`, `api-version=2018-02-01`, v1 `resource` parameter stripping
    `/.default`, retry on `404`/`410`/`429`/`5xx`, bypass HTTP proxy);
  - App Service / Azure Functions / Container Apps (`IDENTITY_ENDPOINT` +
    `IDENTITY_HEADER`, `X-IDENTITY-HEADER`, `api-version=2019-08-01`);
  - Azure Arc (`IMDS_ENDPOINT`/`IDENTITY_ENDPOINT`, 2-step `WWW-Authenticate`
    local `.key` file read with strict directory allowlist);
  - Cloud Shell / Service Fabric (mark deferred unless selected).
- [ ] Verify Workload Identity (`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`,
  `AZURE_FEDERATED_TOKEN_FILE`, `AZURE_AUTHORITY_HOST`): projected token file
  re-read on refresh, max file size cap, and symlink handling.
- [ ] Verify `az` (`AzureCliCredential`) and `azd` (`AzureDeveloperCliCredential`)
  invocations across POSIX and Windows (`MSWin32`): `.cmd` batch resolution,
  argument-injection prevention without shell interpolation, bounded execution
  timeout and stdout/stderr caps, and `expires_on` epoch parsing (avoiding
  timezone-less `expiresOn` pitfalls).
- [ ] Verify Storage User-Delegation SAS contract per service: confirm exact
  REST versions for Blob and Queue (and confirm Table Storage has no Get User
  Delegation Key API so Table is not falsely promised).

Constraints: verify against primary Microsoft Learn specifications and at least
one official Azure SDK (.NET, Python, or Rust), never from emulator behavior.

Alternatives: discovering protocol quirks during implementation creates churn
across transport, retry, and client code; capturing wire fixtures up front keeps
Steps 4, 6, and 7 deterministic.

Focused validation: recorded protocol table and synthetic wire fixtures covering
valid tokens, RFC 6749 errors, `WWW-Authenticate` CAE claims challenges, IMDS
`404`/`410` retries, and `az` JSON output.

Gate: every wire contract above is documented with exact headers, status codes,
and selected v1 host/service scope.

[Back to roadmap overview](#roadmap-overview)

## 4. Fix Core Transport, TLS, Header, And Error Prerequisites

Outcome: existing Core and service-client defects that would cause insecure or
broken Entra authentication are fixed and regression-tested before any identity
provider is built.

Status: ⛔ Blocked on Steps 2 and 3.

Affected files and components:
`src/lib/Azure/SDK/Core/Credential/StaticToken.pm`,
`src/lib/Azure/SDK/AppConfiguration/Uri.pm`,
`src/lib/Azure/SDK/Core/Transport/Default.pm`,
`src/lib/Azure/SDK/Core/ClientOptions.pm`,
`src/lib/Azure/SDK/Core/Policy/Retry.pm`,
`src/lib/Azure/SDK/Core.pm`,
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}.pm`,
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}/SharedKey.pm`,
and unit tests under `tests/unit/`.

- [ ] **Fix `StaticToken` plaintext leak**: enforce HTTPS for all non-loopback
  request URLs in `Azure::SDK::Core::Credential::StaticToken->apply` (matching
  `Credential::Sas` and the Security Baseline).
- [ ] **Fix `AppConfiguration::Uri` missing scheme validation**: reject
  non-`http`/`https` schemes and non-loopback `http://` endpoints in
  `Azure::SDK::AppConfiguration::Uri` itself, not only in `ConnectionString`, so
  future `endpoint => ..., credential => ...` construction cannot bypass TLS.
- [ ] **Fix `Transport::Default` redirect and proxy hazards**:
  - Set `max_redirect => 0` (or explicitly strip `Authorization` on cross-origin
    or HTTPS→HTTP redirects) in `HTTP::Tiny` so bearer tokens cannot leak via
    automatic redirects;
  - Support an explicit no-proxy transport option (`proxy => undef`) required
    for link-local IMDS requests (`169.254.169.254`).
- [ ] **Fix missing Storage `x-ms-date` outside Shared Key**: extract or add a
  per-try Storage UTC date header policy so Blob, Queue, and Table requests set
  a fresh `x-ms-date` on every retry even when Shared Key signing is not active.
- [ ] **Fix silent `ClientOptions->credential` drop**: fail fast with a clear
  error when a service client receives a conflicting or unsupported credential
  via `ClientOptions` instead of silently discarding it.
- [ ] **Prepare Core error/retry boundaries for Identity**: ensure Identity
  token acquisition uses its own RFC 6749 error parser and retry policy (never
  routing raw token-endpoint bodies through `Core::_raise_error`, and respecting
  that `Policy::Retry` treats `Core::Error` as terminal and does not retry
  `401`).

Constraints: preserve 100% backward compatibility for existing Shared Key,
precomputed SAS, and Aspire loopback emulator paths.

Alternatives: patching these defects inline while building `DefaultCredential`
mixes security fixes with new feature risk; landing them first gives clean,
isolated regression coverage.

Focused validation: unit tests proving `StaticToken` rejects remote `http://`,
`AppConfiguration::Uri` rejects remote `http://` and non-HTTP schemes,
`Transport::Default` never leaks `Authorization` across redirects and honors
no-proxy mode, Storage requests refresh `x-ms-date` per try without Shared Key,
and conflicting `ClientOptions` credentials throw instead of being ignored.

Gate: all prerequisite bug-fix unit tests and existing offline/emulator suites
pass with zero regressions.

[Back to roadmap overview](#roadmap-overview)

## 5. Harden Shared Key Remote-HTTP Enforcement

Outcome: Storage Shared Key connection strings reject remote plaintext HTTP
endpoints while preserving explicit opt-in support for Aspire-managed container
emulator hostnames.

Status: 🟡 In progress. Independent of Entra work; does not block Steps 6-8.

Affected files and components:
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}/ConnectionString.pm`,
`src/lib/Azure/SDK/Storage/{Blobs,Queues,Tables}/Uri.pm`,
Aspire test helpers, and unit tests.

- [x] Protect Storage account keys with `SecretString` and re-sign every retry.
- [x] Document two-key rotation workflow and keep Shared Key Lite out of v1.
- [x] Pass initial-release live Shared Key regression gates for Storage and App
  Configuration (confirmed 2026-11-06).
- [ ] Design and add an explicit, endpoint-bound emulator HTTP opt-in so
  non-loopback container hostnames used by Aspire emulators continue working.
- [ ] Reject remote plaintext `http://` and `DefaultEndpointsProtocol=http` in
  Blob, Queue, and Table Shared Key parsers when the explicit emulator opt-in is
  absent.
- [ ] Update emulator tests and `current-auth-options.md` to reflect enforced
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

Status: ⛔ Blocked on Steps 2, 3, and 4.

Affected files and components: new identity package modules (namespace chosen in
Step 2), `src/lib/Azure/SDK/Core/Policy/BearerToken.pm` (or equivalent),
`src/lib/Azure/SDK/Core/ClientOptions.pm`, and `tests/unit/`.

- [ ] Implement `AccessToken` (`SecretString` token, UTC `expires_on`, optional
  `refresh_on`), `TokenRequestContext` (`scopes`, `claims`, `tenant_id`), and
  base `TokenCredential` contract.
- [ ] Implement Core `BearerToken` per-try policy:
  - Refuse non-HTTPS remote URLs before calling `get_token` or sending headers;
  - Acquire token for service-owned scopes on every try (relying on credential
    cache and expiry skew);
  - Handle `401` `WWW-Authenticate: Bearer` challenges (`claims` CAE step-up and
    configured multi-tenant challenge), decode base64 claims, bypass cache, and
    retry at most once per call.
- [ ] Implement shared Entra OAuth 2.0 token-endpoint client with injected
  transport and clock, authority host allowlist (public + sovereign clouds),
  strict tenant ID validation, RFC 6749 error normalization, transient retry
  (`429`/`5xx`/network honoring `Retry-After`), and full secret redaction.
- [ ] Implement in-memory token cache with expiry skew, proactive `refresh_in`
  support, and `$$` PID invalidation after `fork()`.
- [ ] Implement zero-new-XS-dep v1 providers:
  - `ClientSecretCredential` (tenant, client ID, `SecretString` secret);
  - `WorkloadIdentityCredential` (reads projected `AZURE_FEDERATED_TOKEN_FILE`
    fresh on each token acquisition, enforces file-size cap, sends
    `jwt-bearer` client assertion);
  - `EnvironmentCredential` (selects configured service-principal or workload
    env vars with deterministic precedence).
- [ ] Implement `ClientCertificateCredential` only if approved in Step 2, using
  the chosen crypto backend (`Net::SSLeay` vs `CryptX`+PKCS#12), CSPRNG `jti`,
  `x5t`/`x5t#S256`, and optional `x5c` (SN+I).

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

Gate: all foundation unit tests pass with zero secret leakage; Steps 7 and 8
unblock.

[Back to roadmap overview](#roadmap-overview)

## 7. Implement Hosted, Federated, And CLI Credential Chain

Outcome: applications can authenticate seamlessly across local development,
Azure hosts, and federated CI/Kubernetes environments through one deterministic
credential chain.

Status: ⛔ Blocked on Steps 3 and 6. Detailed chain rules live in
[`04-default-credential-chain.md`](04-default-credential-chain.md).

Affected files and components: identity hosted/CLI/chain modules,
`docs/plans/04-default-credential-chain.md`, and `tests/unit/`.

- [ ] Implement `ManagedIdentityCredential` for the Step 3 host subset:
  - IMDS with `Metadata: true`, `proxy => undef`, v1 `resource` derivation
    (rejecting multi-scope calls), and IMDS retry policy (`404`, `410`, `429`,
    `5xx`);
  - App Service / Azure Functions / Container Apps (`IDENTITY_ENDPOINT` +
    `IDENTITY_HEADER`);
  - Optional Azure Arc support only with strict token-file directory allowlist
    and symlink rejection.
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

Status: ⛔ Blocked on Steps 4 and 6 (`DefaultCredential` examples/tests also wait
on Step 7).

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
- [ ] After Steps 6 and 8 land, implement Get User Delegation Key and
  User-Delegation SAS builders for every service confirmed in Step 3 (Blob, and
  Queue if supported by pinned REST version; explicitly exclude Table Storage).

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
| `CryptX` XS / PKCS#12 install failures | Breaks CPAN installs on Windows or fails `.pfx` loading | Ship zero-new-XS providers first; evaluate `Net::SSLeay` vs `CryptX`+PKCS#12 in Step 2 |
| Forked Perl workers share stale token state | Unexpected token reuse or race after `fork()` | Key/invalidate in-memory cache on `$$` (PID) in Step 6 |
| Emulator false confidence | Azurite/AppConfig emulators skip Entra signatures and RBAC | Keep emulators as smoke checks only; gate every Entra claim on live Azure in Step 10 |
| Aspire default Azure provisioning SKU | `AddAzureAppConfiguration()` without `.RunAsEmulator()` defaults to Standard (~$36/mo if left running) | Keep `Target=live` bound to manually created Free-tier / LRS `perlsdklive*` resources (or explicitly pin SKUs) and delete the RG after each campaign |
| Orphaned live compute or paid tiers | Forgotten IMDS VM (~$8–$30/mo) or Standard Service Bus/Event Hubs burns budget silently | Prefer $0 GitHub Actions OIDC or Container Apps Consumption, configure a $5/mo Azure budget alert, and enforce RG teardown in Step 10 |

## Non-Goals And Deferred Work

- **Server-side JWT validation** (validating inbound Entra tokens/claims in a
  Perl web API via JWKS discovery).
- **Interactive user authentication** (browser login, device code, auth code,
  on-behalf-of) and **IDE credentials** (Visual Studio, VS Code) unless a
  concrete delegated-user requirement enters scope.
- **Persistent on-disk token caches** (OS keychain / DPAPI / libsecret
  integration) in the initial Entra release.
- **Shared Key Lite** signing for Azure Storage.
- **Table Storage user-delegation SAS** (unsupported by Azure Table Storage).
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
| `2026-12-16 20:22:06 -06:00` | Added Aspire AppHost Entra implementation blueprint (`Target=emulator` loopback mock Entra/IMDS/CAE stub vs `Target=live` real Entra/RBAC endpoint-only mode), detailed cost estimates ($0 Entra ID Free + RBAC, <$1/mo disposable current services, future service estimates), and Aspire SKU/teardown cost guardrails across Decisions, Steps 8 and 10, and Risks. |
| `2026-12-13 00:16:45 -06:00` | Paused Step 2 after Gates 2.1-2.3; removed the legacy 8-step roadmap and promoted this document to the canonical `auth-roadmap.md`; aligned related plans and examples with the selected `Azure::SDK::Identity` namespace. Provider-slice and remaining contract decisions stay open for the next session. |
| `2026-12-13 00:08:27 -06:00` | Locked Gate 2.3: one per-credential normalized in-memory cache, `refresh_on` or 5-minute expiry skew, no stale-token fallback, `$$` PID invalidation, no implicit persistence, and stable `get_token` boundary for later cache layers. |
| `2026-12-12 23:28:34 -06:00` | Locked Gate 2.2: Core-owned `get_token($context)` and `AccessToken`; token secrets stay in `SecretString`, time uses UTC epoch, and `token_type` is represented while the v1 Bearer policy accepts only `Bearer`. |
| `2026-12-12 23:15:56 -06:00` | Started Step 2; selected `Azure::SDK::Identity::*` inside `Azure-SDK`, with shared token contracts owned by `Azure::SDK::Core`, and rejected a separate v1 `Azure-Identity` distribution pending demonstrated independent release demand. |
| `2026-12-12 23:05:27 -06:00` | Rewrote the authentication roadmap from scratch as an initial `auth-roadmap-v2.md` draft: moved architecture decisions (Step 2) and Azure protocol/claims/host research (Step 3) to earliest active steps; added dedicated Core prerequisite bug-fix step (Step 4: `StaticToken` TLS, `AppConfiguration::Uri` scheme check, `Transport::Default` redirect/no-proxy, Storage `x-ms-date`, `ClientOptions` credential conflicts, RFC 6749 error boundary); decoupled Entra client retrofit (Step 8) from SAS issuance (Step 9) and Shared Key HTTP hardening (Step 5); added CAE `claims` challenges, Perl sync/fork caching rules, Windows CLI subprocess constraints, and explicit risks/non-goals. |
