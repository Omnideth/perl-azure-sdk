# Azure Identity and Entra token credentials

This roadmap should be updated as work is done.

Overall status: ⬜ Planned. No `Azure::SDK::Identity` package exists yet; Core's
static bearer credential does not acquire, cache, or refresh tokens.
This plan owns token contracts/providers; the [auth roadmap](auth-roadmap.md)
owns service retrofit and release claims.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Define the token contract](#1-define-the-token-contract) | - | ⬜ Planned |
| 2 | [Implement selected providers](#2-implement-selected-providers) | 1 | ⛔ Blocked |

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

The v1 provider slice is locked (Step 2 Gates 2.4–2.7) to zero-new-XS-dependency
providers:

1. `Azure::SDK::Identity::EnvironmentCredential`
2. `Azure::SDK::Identity::ClientSecretCredential`
3. `Azure::SDK::Identity::WorkloadIdentityCredential`
4. `Azure::SDK::Identity::ManagedIdentityCredential`
5. CLI-backed credentials owned by plan 04

`Azure::SDK::Identity::ClientCertificateCredential` and its signing backend
choice are deferred to an additive post-v1 increment (Gates 2.4–2.5). During
v1, `EnvironmentCredential` must fail explicitly with
`AuthenticationFailedError` if `AZURE_CLIENT_CERTIFICATE_PATH` is set rather
than silently skipping certificate configuration.

Authentication error and constructor boundaries are also locked:

- `Azure::SDK::Core::AuthenticationError` (`:isa(Azure::SDK::Core::Error)`)
  lives in Core for `Core::Policy::BearerToken` so Core never imports
  `Azure::SDK::Identity`.
- `Azure::SDK::Identity::AuthenticationFailedError`,
  `Azure::SDK::Identity::CredentialUnavailableError`, and
  `Azure::SDK::Identity::TransientAuthenticationError` subclass
  `Azure::SDK::Core::AuthenticationError`, redacting tokens, secrets,
  assertions, and `Authorization` headers before storing `message` or `body`.
- Service clients accept `credential` as a top-level constructor parameter only
  and `croak` immediately if `ClientOptions->credential` is set (retaining
  `ClientOptions->credential` solely for low-level `Azure::SDK::Core` callers).

Keep the credential interface transport-agnostic so it can plug into any
future client package.

## Minimal-dependency guidance for Perl

### Prefer core Perl first

- `HTTP::Tiny`
- `JSON::PP`
- `Time::HiRes`
- `MIME::Base64`

### Certificate dependency deferred to post-v1

No new crypto dependency is required for v1. Verified inspection of already-required
`Net::SSLeay` (`1.94` local / `1.96` CPAN) confirms it handles PEM, PKCS#12
(`P_PKCS12_load_file`), `X509_digest` (`x5t#S256`), `PEM_get_string_X509`
(`x5c`), and `RAND_bytes`, but exposes no raw message/JWT signing API
(`EVP_DigestSign*`, `EVP_Sign*`, `RSA_sign` are absent). When post-v1
`ClientCertificateCredential` enters scope, select a signing partner to pair
with `Net::SSLeay` (leading candidate: `CryptX` for `RS256`/`PS256`/`ES256`,
optionally as `recommends`; alternative: `Crypt::OpenSSL::RSA` for `RS256`
only) and verify on Windows and Linux.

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
| Foundation | Shared token contract, injected HTTP/clock, in-memory cache | Service-specific login or static-token-only APIs | Static tokens cannot provide refresh; shared contracts avoid divergent credential behavior. |
| Provider slice & cert crypto | Zero-new-XS v1 slice; defer `ClientCertificateCredential` and signing backend (`Net::SSLeay` + `CryptX` vs `Crypt::OpenSSL::RSA`) to post-v1 | Ship certificate auth in v1 or assume `Net::SSLeay` alone signs JWTs | Verified `Net::SSLeay` lacks `EVP_DigestSign*`/`RSA_sign`, so certificate auth requires an extra signing partner; deferring avoids new XS build weight in v1 while `EnvironmentCredential` fails explicitly if `AZURE_CLIENT_CERTIFICATE_PATH` is set. |
| Service-client credential placement | Service constructors accept top-level `credential` only and `croak` if `ClientOptions->credential` is set | Accept `credential` in either constructor or `ClientOptions` | Matches all official Azure SDKs (none put `credential` on `ClientOptions`), prevents silent credential drops, and avoids cross-client credential leakage via shared `ClientOptions`. |
| Identity error taxonomy | `Azure::SDK::Core::AuthenticationError` base plus `Azure::SDK::Identity::{AuthenticationFailedError, CredentialUnavailableError, TransientAuthenticationError}` | Place all three classes in `Azure::SDK::Core::*` | Preserves Python/Java Core-vs-Identity layering (`Core` never imports `Identity`), gives callers one auth base class, and keeps future distribution splits non-breaking. |
| Dependencies | Existing HTTP/JSON plus maintained crypto only when needed | Reimplement assertion signing | Avoid unsafe crypto and unnecessary installation cost. |
| Managed Identity v1 hosts | IMDS (`msi_res_id`, `Metadata: true`, `proxy => undef`, retry `404`/`410`/`429`/`5xx`) + App Service / Functions / Container Apps (`IDENTITY_ENDPOINT`/`IDENTITY_HEADER`, `X-IDENTITY-HEADER`, `mi_res_id`, `api-version=2019-08-01`) | Include Azure Arc, Cloud Shell, and Service Fabric in v1 | Ships primary Azure compute hosts first while deferring Arc's 2-step OS-specific `.key` file protocol and legacy hosts to post-v1. |
| Authority hosts & Workload ID | Allowlist `login.microsoftonline.com`, `login.microsoftonline.us`, `login.partner.microsoftonline.cn` (plus legacy alias `login.chinacloudapi.cn`); allow symlinks on `AZURE_FEDERATED_TOKEN_FILE` with 5-minute cache and 64 KiB read cap | Reject symlinks on `AZURE_FEDERATED_TOKEN_FILE` | Matches .NET/Python/Rust; Kubernetes projected ServiceAccount token volumes rotate tokens via `..data` symlinks. |

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-16 21:34:35 -06:00` | Applied Step 3 verified wire contracts: locked v1 Managed Identity hosts (IMDS `msi_res_id` + App Service/Functions/ACA `mi_res_id`, deferring Arc/Cloud Shell/Service Fabric), allowlisted authority hosts (`login.partner.microsoftonline.cn` canonical China host), K8s symlink tolerance on `AZURE_FEDERATED_TOKEN_FILE`, and recorded synthetic fixtures under `tests/fixtures/identity/`. |
| `2026-12-16 21:04:38 -06:00` | Applied Step 2 Gates 2.4–2.7: locked zero-new-XS v1 provider slice, deferred `ClientCertificateCredential` and signing backend (recording `Net::SSLeay`'s lack of raw JWT signing), locked strict top-level service-client `credential` rejection of `ClientOptions->credential`, and locked the Core/Identity authentication error hierarchy. |
| `2026-12-13 00:18:30 -06:00` | Marked the provider slice and certificate backend as pending Step 2 Gates 2.4-2.5 rather than accepted implementation scope. |
| `2026-12-13 00:08:27 -06:00` | Defined v1 provider cache semantics and the non-breaking path for later policy, shared, or persistent cache layers. |
| `2026-12-12 23:28:34 -06:00` | Defined the Step 2.2 Core token contract, including SecretString storage, UTC epoch expiry, optional refresh time, and token-type metadata with Bearer-only v1 enforcement. |
| `2026-12-12 23:15:56 -06:00` | Locked the v1 namespace/distribution boundary: `Azure::SDK::Identity::*` providers in `Azure-SDK`, shared token contracts in `Azure::SDK::Core`. |
