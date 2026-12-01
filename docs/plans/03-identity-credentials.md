# Azure Identity and Entra token credentials

This roadmap should be updated as work is done.

Overall status: ⬜ Planned. No `Azure::Identity` package exists yet; Core's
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

Start with a minimal token contract:

- `Azure::Identity::TokenCredential`
- `Azure::Identity::AccessToken`

Then implement:

1. `EnvironmentCredential`
2. `ClientSecretCredential`
3. `ClientCertificateCredential`
4. `ManagedIdentityCredential`
5. `WorkloadIdentityCredential`

Keep the credential interface transport-agnostic so it can plug into any future client package.

## Minimal-dependency guidance for Perl

### Prefer core Perl first

- `HTTP::Tiny`
- `JSON::PP`
- `Time::HiRes`
- `MIME::Base64`

### Recommended dependency

- `CryptX`

`CryptX` is the one dependency worth accepting early if certificate-based auth or JWT signing is required. Reimplementing modern crypto correctly in pure SDK code is a bad trade.

## Expected deliverables

1. Token credential interface
2. Token cache-in-memory behavior
3. Hosted and service-principal credentials
4. Sovereign cloud authority configuration
5. Consistent token refresh rules

## Perl-specific recommendation

Do not couple identity to a single service client. Identity should be a standalone package usable everywhere in the SDK and in the Aspire harness.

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
| Foundation | Shared token contract, injected HTTP/clock, in-memory cache | Service-specific login or static-token-only APIs | Static tokens cannot provide refresh; shared contracts avoid divergent credential behavior. |
| Dependencies | Existing HTTP/JSON plus maintained crypto only when needed | Reimplement assertion signing | Avoid unsafe crypto and unnecessary installation cost. |

## Changelog

| Timestamp | Summary |
| --- | --- |
