# Azure Identity and Entra token credentials

This roadmap should be updated as work is done.

Overall status: 🟡 In progress. Core token contracts, `Policy::BearerToken`,
fork-safe `TokenCache`, `OAuthClient`, `ClientSecretCredential`,
`WorkloadIdentityCredential`, and `EnvironmentCredential` are implemented and
unit-tested (auth Step 6 done); `ManagedIdentityCredential` and
`DefaultCredential` follow in auth Step 7.
This plan owns token contracts/providers; the [auth roadmap](auth-roadmap/auth-roadmap.md)
owns service retrofit and release claims.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Define the token contract](#1-define-the-token-contract) | - | ✅ Done |
| 2 | [Implement selected providers](#2-implement-selected-providers) | 1 | 🟡 In progress |

## Purpose

Provide credential types that acquire and refresh Microsoft Entra access tokens for Azure SDK clients.

## How the comparison SDKs approach it

| SDK | Identity package | Common credential objects |
| --- | --- | --- |
| Rust | `azure_identity` | `DeveloperToolsCredential`, `ManagedIdentityCredential`, `WorkloadIdentityCredential`, service principal credentials |
| Python | `azure-identity` | `DefaultAzureCredential`, `ManagedIdentityCredential`, `ClientSecretCredential`, `WorkloadIdentityCredential`, user credentials |
| .NET | `Azure.Identity` | `DefaultAzureCredential`, `ManagedIdentityCredential`, `WorkloadIdentityCredential`, user and service principal credentials |

## Common core objects across languages

1. A **token credential contract**
2. **Access token** objects with token text and expiration
3. **Credential options** for tenant, authority, client id, and cloud selection
4. **Refresh logic** and transient-failure handling

## Design differences

### Rust

- Uses explicit credential structs with narrower, clearer surfaces.
- Currently centers more strongly on developer-tool and hosted credentials than Python/.NET do.

### Python

- Has the broadest dynamic auth surface and sync/async variants.
- Heavily optimized for ergonomic local development.

### .NET

- Has the deepest first-party integration with the rest of Azure client construction.
- Exposes a very mature credential catalog and cloud configuration story.

## Recommended Perl design

The v1 package layout is locked: providers use the `Azure::SDK::Identity::*`
namespace inside the existing `Azure-SDK` distribution. Shared credential
contracts live under `Azure::SDK::Core`, matching the separation used by
Python's `azure-core` and .NET's `Azure.Core` while preserving the current
single-CPAN-distribution baseline.

Start with a minimal token contract:

- `Azure::SDK::Core::TokenCredential`
- `Azure::SDK::Core::AccessToken`
- `Azure::SDK::Core::TokenRequestContext`

`TokenCredential->get_token($context)` accepts one explicit context object.
Its `scopes` are required, while `claims` and `tenant_id` are optional.
`AccessToken` wraps the token text in `SecretString`, represents
`expires_on` and optional `refresh_on` as UTC epoch seconds, and carries a
`token_type` defaulting to `Bearer`. The v1 Core policy accepts only `Bearer`;
PoP remains outside the implemented policy contract rather than being implied
by a free-form token-type value.

Each credential instance owns one in-memory cache. Normalize the cache key as
`(tenant, sorted/deduplicated scopes, claims)`; honor `refresh_on` when present
and otherwise treat the token as stale five minutes before `expires_on`. Never
continue serving a token after that threshold. Compare `$$` on cache access and
clear inherited state after `fork()`. Do not add fake cross-thread locks or
implicit disk persistence. A future service-policy cache, shared-cache adapter,
or explicit persistent cache can remain behind `get_token` without changing
callers.

Provider implementation order is locked (Step 2 Gate 2.4 Option A) to the
zero-new-XS v1 set:

1. `Azure::SDK::Identity::EnvironmentCredential` (service-principal env vars;
   fails fast with `AuthenticationFailedError` when
   `AZURE_CLIENT_CERTIFICATE_PATH` is set)
2. `Azure::SDK::Identity::ClientSecretCredential`
3. `Azure::SDK::Identity::WorkloadIdentityCredential` (owns
   `AZURE_FEDERATED_TOKEN_FILE`)
4. `Azure::SDK::Identity::ManagedIdentityCredential`
5. CLI-backed credentials owned by plan 04

`Azure::SDK::Identity::ClientCertificateCredential` is deferred to Phase 2 /
post-v1 under locked Gate 2.4 Option A (with Gate 2.5 crypto backend selection
moved to Phase 2). In v1, `EnvironmentCredential` fails fast with
`AuthenticationFailedError` when `AZURE_CLIENT_CERTIFICATE_PATH` is set — never
silently falling through in `DefaultCredential` — noting Perl lacks a stdlib
X.509/PKCS#12 API and review is ongoing for the smallest dependency to add.

Error taxonomy is locked (Step 2 Gate 2.7 Option A): Core owns
`Azure::SDK::Core::AuthenticationError` (with no raw `body` field, structurally
preventing token-endpoint payload leakage and keeping the one-way
`Identity -> Core` boundary). Identity exposes two public exception classes:
`Azure::SDK::Identity::CredentialUnavailableError` (chain continues) and
`Azure::SDK::Identity::AuthenticationFailedError` (chain stops fast and carries
redacted aggregate causes when all providers fail). Transient HTTP errors
(`429`/`5xx`/network/IMDS `404`/`410`) are retried inside the identity HTTP
pipeline, exhausting to `AuthenticationFailedError`; `Core::Policy::Retry`
treats `Core::AuthenticationError` as terminal so service calls never
double-retry auth failures.

Service-client credential precedence is locked (Step 2 Gate 2.6 Option A):
service clients strictly reject any non-undef `ClientOptions->credential` and
accept credentials only via explicit constructor parameters; `ClientOptions`
keeps `credential` strictly for low-level `Azure::SDK::Core` request-applying
credentials and rejects `TokenCredential`.
Keep the credential interface transport-agnostic so it can plug into any
future client package.

## Minimal-dependency guidance for Perl

### Prefer core Perl first

- `HTTP::Tiny`
- `JSON::PP`
- `Time::HiRes`
- `MIME::Base64`

### Certificate dependency deferred to Phase 2 / post-v1

No new crypto dependency is required for v1. Verified symbol inspection of
already-required `Net::SSLeay` (`1.94` local / `1.96` CPAN) confirms it handles
PEM, PKCS#12 (`P_PKCS12_load_file`), `X509_digest` (`x5t#S256`),
`PEM_get_string_X509` (`x5c`), and `RAND_bytes`, **but exposes no raw
message/JWT signing API** (`EVP_DigestSign*`, `EVP_Sign*`, and `RSA_sign` are
absent). When Phase 2 `ClientCertificateCredential` enters scope, pair
`Net::SSLeay` with a signing library (leading candidate: `CryptX` for
`RS256`/`PS256`/`ES256`, optionally as `recommends`; alternative:
`Crypt::OpenSSL::RSA` for `RS256`-only) and verify on Windows and Linux.

Reimplementing certificate/JWT signing in SDK code is not an option.

## Expected deliverables

1. Token credential interface
2. Token cache-in-memory behavior
3. Hosted and service-principal credentials
4. Sovereign cloud authority configuration
5. Consistent token refresh rules

## Perl-specific recommendation

Do not couple identity to a single service client. The Identity module family
must be reusable across the SDK and Aspire harness, while remaining in the
selected single `Azure-SDK` distribution.

## 1. Define The Token Contract

Outcome: one protected token/expiry type and a transport-neutral credential API.

- [ ] Specify scopes, expiry skew, cache keys, serialized refresh, and authority/cloud configuration.
- [ ] Define unavailable, transient, and terminal failures without token/secret disclosure.
- [ ] Keep service audiences outside credentials and place bearer refresh per try.

Gate: deterministic tests disprove incorrect caching, refresh timing, authority
selection, retry ordering, and redaction before provider APIs become public.

[Back to roadmap overview](#roadmap-overview)

## 2. Implement Selected Providers

Outcome: accepted environment, service-principal, managed, and workload providers.
Status: ⛔ Blocked on Step 1.

- [ ] Select the first provider subset; add certificate crypto only when required.
- [ ] Prove acquisition/failure branches offline and one accepted live identity flow.
- [ ] Delegate discovery to [plan 04](04-default-credential-chain.md); keep client retrofit in auth Steps 7-8.

Gate: provider tests pass and secrets/assertions never enter output or serialization.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Identity packaging | `Azure::SDK::Identity::*` inside `Azure-SDK`; token contracts in `Azure::SDK::Core` | Separate `Azure-Identity` distribution with `Azure::Identity::*` | Python/.NET use separate Identity packages, but Perl's current one-distribution baseline avoids PAUSE namespace claims and split-release overhead. Revisit after independent demand appears. |
| Token request shape | `TokenCredential->get_token($context)` with explicit Core request/token objects | Python-style direct named arguments or reuse request `apply` | Context matches .NET's extensible model and keeps scopes/challenge data out of request policy. `apply` cannot acquire or refresh a token for a service-owned scope. |
| Token scheme metadata | Store `token_type`, default to `Bearer`, and enforce Bearer-only in the v1 Core policy | Omit the field or advertise arbitrary schemes | .NET models token type and PoP details; Python's standard bearer policy still forces `Bearer`. Recording the scheme is future-ready without claiming unsupported PoP behavior. |
| Caching | Per-instance normalized in-memory cache, `refresh_on`/5-minute skew, and `$$` reset; optional layers later | Policy-only, dual-layer, process-shared, or persistent cache in v1 | Python/.NET benefit from MSAL/cache libraries not present for Perl. One provider cache delivers v1 auth behavior without persistent-secret or thread-sharing risk; later layers can remain internal. |
| Provider slice & certs | Zero-new-XS v1 set (`Environment`, `ClientSecret`, `WorkloadIdentity`, `ManagedIdentity`, CLI); fail fast on `AZURE_CLIENT_CERTIFICATE_PATH`; defer `ClientCertificateCredential` + Gate 2.5 to Phase 2 | Include `ClientCertificateCredential` in v1 | Avoids blocking Entra v1 on Windows/Linux OpenSSL 3.x legacy-PFX verification and XS weight; `EnvironmentCredential` reports lack of Perl stdlib X.509/PKCS#12 and ongoing smallest-dependency review. |
| Error taxonomy | Core `AuthenticationError` base (no `body` field) + 2-tier public `CredentialUnavailableError` / `AuthenticationFailedError` + internal identity-pipeline retry + terminal `Core::Policy::Retry` guard | Subclass `Core::Error` directly (Python-style), or expose public `TransientAuthenticationError` | Matches 6-of-6 official SDKs on 2-tier public errors + internal pipeline retry and 5-of-6 (.NET, JS/TS, Java, Go, Rust) on separating auth errors from HTTP response errors; prevents raw body leaks and double-retry loops while preserving `Identity -> Core` layering. |
| `ClientOptions->credential` | Strictly reject non-undef `ClientOptions->credential` on service clients; reject `TokenCredential` on `ClientOptions` | Silent override or fallback | Matches all 6 official Azure SDKs and prevents silent credential drops or cross-service mis-scoping. |
| Foundation | Shared token contract, injected HTTP/clock, in-memory cache | Service-specific login or static-token-only APIs | Static tokens cannot provide refresh; shared contracts avoid divergent credential behavior. |
| Dependencies | Existing HTTP/JSON plus maintained crypto only when needed | Reimplement assertion signing | Avoid unsafe crypto and unnecessary installation cost. |
| Managed Identity v1 hosts | IMDS (`msi_res_id`, `Metadata: true`, `proxy => undef`, retry `404`/`410`/`429`/`5xx`) + App Service / Functions / Container Apps (`IDENTITY_ENDPOINT`/`IDENTITY_HEADER`, `X-IDENTITY-HEADER`, `mi_res_id`, `api-version=2019-08-01`) | Include Azure Arc, Cloud Shell, and Service Fabric in v1 | Ships primary Azure compute hosts first while deferring Arc's 2-step OS-specific `.key` file protocol and legacy hosts to Phase 2 / post-v1. |
| Authority hosts & Workload ID | Allowlist `login.microsoftonline.com`, `login.microsoftonline.us`, `login.partner.microsoftonline.cn` (plus legacy alias `login.chinacloudapi.cn`); allow symlinks on `AZURE_FEDERATED_TOKEN_FILE` with 5-minute cache and 64 KiB read cap | Reject symlinks on `AZURE_FEDERATED_TOKEN_FILE` | Matches .NET/Python/Rust; Kubernetes projected ServiceAccount token volumes rotate tokens atomically via `..data` symlinks. |

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-24 11:50:00 -06:00` | Marked Step 1 `✅ Done` and Step 2 `🟡 In progress` after landing Core token contracts, `Policy::BearerToken`, `TokenCache`, `OAuthClient`, `ClientSecretCredential`, `WorkloadIdentityCredential`, and `EnvironmentCredential` (auth Step 6 complete, `30 files, 260 tests, PASS`). |
| `2026-12-24 09:45:00 -06:00` | Merged Step 3 verified wire contracts (v1 MI hosts IMDS `msi_res_id` + App Service/Functions/ACA `mi_res_id`, canonical China host `login.partner.microsoftonline.cn`, K8s `..data` symlink tolerance on `AZURE_FEDERATED_TOKEN_FILE`, `tests/fixtures/identity/*.json`) and verified `Net::SSLeay` symbol inspection (`EVP_DigestSign*`/`RSA_sign` absent; Phase 2 pairs `Net::SSLeay` with `CryptX` or `Crypt::OpenSSL::RSA`), retaining Gate 2.7 Option A. |
| `2026-12-24 09:25:00 -06:00` | Locked Step 2 Gates 2.4, 2.6, and 2.7 (Option A): zero-new-XS v1 provider slice, `EnvironmentCredential` fail-fast on `AZURE_CLIENT_CERTIFICATE_PATH`, strict `ClientOptions->credential` rejection on service clients, and Core `AuthenticationError` base with 2-tier public `CredentialUnavailableError`/`AuthenticationFailedError` + internal pipeline retries. |
| `2026-12-24 09:16:00 -06:00` | Recorded Gate 2.4 draft Option A fail-fast rule for `AZURE_CLIENT_CERTIFICATE_PATH` (noting lack of Perl stdlib X.509/PKCS#12 and ongoing smallest-dependency review) and moved Gate 2.5 / `ClientCertificateCredential` to Phase 2 / post-v1. |
| `2026-12-13 00:18:30 -06:00` | Marked the provider slice and certificate backend as pending Step 2 Gates 2.4-2.5 rather than accepted implementation scope. |
| `2026-12-13 00:08:27 -06:00` | Defined v1 provider cache semantics and the non-breaking path for later policy, shared, or persistent cache layers. |
| `2026-12-12 23:28:34 -06:00` | Defined the Step 2.2 Core token contract, including SecretString storage, UTC epoch expiry, optional refresh time, and token-type metadata with Bearer-only v1 enforcement. |
| `2026-12-12 23:15:56 -06:00` | Locked the v1 namespace/distribution boundary: `Azure::SDK::Identity::*` providers in `Azure-SDK`, shared token contracts in `Azure::SDK::Core`. |
