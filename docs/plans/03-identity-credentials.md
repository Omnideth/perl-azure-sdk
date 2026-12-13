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

Provider implementation order is pending the Step 2 provider-slice decision.
The candidate zero-new-XS v1 set is:

1. `Azure::SDK::Identity::EnvironmentCredential`
2. `Azure::SDK::Identity::ClientSecretCredential`
3. `Azure::SDK::Identity::WorkloadIdentityCredential`
4. `Azure::SDK::Identity::ManagedIdentityCredential`
5. CLI-backed credentials owned by plan 04

`Azure::SDK::Identity::ClientCertificateCredential` remains conditional:
Gate 2.4 must decide v1 versus post-v1, and Gate 2.5 must select a backend
only if v1 is chosen.
Keep the credential interface transport-agnostic so it can plug into any
future client package.

## Minimal-dependency guidance for Perl

### Prefer core Perl first

- `HTTP::Tiny`
- `JSON::PP`
- `Time::HiRes`
- `MIME::Base64`

### Certificate dependency remains undecided

No new crypto dependency is approved yet. If certificate authentication is
accepted for v1, compare the existing `Net::SSLeay` stack with `CryptX` plus a
PKCS#12 parser and verify both Windows and Linux.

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
| Dependencies | Existing HTTP/JSON plus maintained crypto only when needed | Reimplement assertion signing | Avoid unsafe crypto and unnecessary installation cost. |

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-13 00:18:30 -06:00` | Marked the provider slice and certificate backend as pending Step 2 Gates 2.4-2.5 rather than accepted implementation scope. |
| `2026-12-13 00:08:27 -06:00` | Defined v1 provider cache semantics and the non-breaking path for later policy, shared, or persistent cache layers. |
| `2026-12-12 23:28:34 -06:00` | Defined the Step 2.2 Core token contract, including SecretString storage, UTC epoch expiry, optional refresh time, and token-type metadata with Bearer-only v1 enforcement. |
| `2026-12-12 23:15:56 -06:00` | Locked the v1 namespace/distribution boundary: `Azure::SDK::Identity::*` providers in `Azure-SDK`, shared token contracts in `Azure::SDK::Core`. |
