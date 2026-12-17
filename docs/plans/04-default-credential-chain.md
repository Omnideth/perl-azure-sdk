# Default credential chain for local and hosted auth

This roadmap should be updated as work is done.

Overall status: ⛔ Blocked on [plan 03](03-identity-credentials.md)'s token and
provider foundation. Chain design remains useful; no discovery implementation exists.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Specify provider selection](#1-specify-provider-selection) | - | ⬜ Planned |
| 2 | [Implement and validate discovery](#2-implement-and-validate-discovery) | 1; plan 03 | ⛔ Blocked |

## Purpose

Offer one "just work" credential that tries a sensible sequence of local-development and hosted-environment authentication sources.

## How the comparison SDKs approach it

| SDK | Primary object | Notes |
| --- | --- | --- |
| Rust | `DeveloperToolsCredential` plus hosted credentials | Simpler than Python/.NET, more focused on developer tools |
| Python | `DefaultAzureCredential` | Broad chain with developer and hosted providers |
| .NET | `DefaultAzureCredential` | Broad chain with mature option flags and host targeting |

## Common core objects across languages

1. A **chain credential**
2. Ordered **sub-credential list**
3. Rules for **continue vs stop on failure**
4. Options for **excluding providers**

## Design differences

### Rust

- More conservative and less sprawling.
- Good reference for keeping the chain understandable.

### Python

- Very developer-friendly.
- Has nuanced continuation rules for local developer credentials.

### .NET

- Similar to Python conceptually, but with stronger option surfaces and integration with IDE tooling.

## Recommended Perl design

Create `Azure::SDK::Identity::DefaultCredential` backed by:

1. `EnvironmentCredential`
2. `WorkloadIdentityCredential`
3. `ManagedIdentityCredential`
4. `AzureCliCredential`
5. `AzureDeveloperCliCredential`

Skip IDE-specific credentials initially. Perl does not need to mimic Visual Studio integration to achieve practical parity.

## Minimal-dependency guidance for Perl

This phase can mostly stay core-only.

### Optional dependencies

- none required if CLI-backed credentials shell out to installed tools

Use Perl's core process execution and environment variable support rather than adding helper libraries.

## Expected deliverables

1. Credential ordering contract
2. Failure classification rules
3. Exclude flags or constructor options
4. Debuggable error summary when no provider succeeds

## Perl-specific recommendation

Mirror Python/.NET behavior where developer credentials keep trying, but hosted
credentials fail fast once they are clearly the active environment and token
acquisition fails.

Locked Step 2 error classification (Gate 2.7):

- `Azure::SDK::Identity::CredentialUnavailableError` (`:isa(Azure::SDK::Core::AuthenticationError)`) — provider not configured or tool/host absent; `DefaultCredential` continues to the next provider.
- `Azure::SDK::Identity::TransientAuthenticationError` (`:isa(Azure::SDK::Core::AuthenticationError)`) — retriable network/timeout/429/5xx failure; retried inside the provider pipeline, and fails fast if retries exhaust on an active hosted credential (never silently falling back to a different identity).
- `Azure::SDK::Identity::AuthenticationFailedError` (`:isa(Azure::SDK::Core::AuthenticationError)`) — terminal failure (including explicit v1 failure when `AZURE_CLIENT_CERTIFICATE_PATH` is set in `EnvironmentCredential` per Gate 2.4, and aggregate exhaustion when all providers fail); fails fast in `DefaultCredential`.
- All error classes strip/redact tokens, secrets, assertions, and `Authorization` headers before storing `message` or `body`.

## 1. Specify Provider Selection

Outcome: deterministic ordering, exclusions, and continue-versus-stop behavior.

- [ ] Define Environment, Workload Identity, Managed Identity, Azure CLI, and Azure Developer CLI ordering.
- [ ] Separate unavailable providers from broken configured hosted credentials.
- [ ] Specify redacted aggregate failures; exclude IDE/interactive discovery initially.

Gate: table-driven contract cases establish every continuation and terminal branch.

[Back to roadmap overview](#roadmap-overview)

## 2. Implement And Validate Discovery

Outcome: one reusable `DefaultCredential`. Status: ⛔ Blocked on Step 1 and plan 03.

- [ ] Reuse provider caching/refresh, not a second token implementation.
- [ ] Invoke installed CLIs without shell interpolation; bound time/output and reject failed or malformed responses.
- [ ] Test absent tools, exclusions, hosted fail-fast, fallback order, and redaction; prove a live hosted/federated flow.

Gate: deterministic failure tests and the selected live flow pass before clients advertise discovery.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Namespace | `Azure::SDK::Identity::DefaultCredential` in the `Azure-SDK` distribution | `Azure::Identity::DefaultCredential` in a separate distribution | Python/.NET split Identity packaging, but Perl v1 keeps one CPAN namespace/release until independent Identity demand justifies a split. |
| Discovery | Explicit portable provider list | Copy every IDE provider | Avoid platform coupling and ambiguous fallback. |
| Failures | Stop on a broken selected hosted credential (`AuthenticationFailedError` or exhausted `TransientAuthenticationError`); continue only on `CredentialUnavailableError` | Continue after every failure | Silent fallback can authenticate as the wrong identity; explicit v1 failure on `AZURE_CLIENT_CERTIFICATE_PATH` avoids silently ignoring certificate config. |
| Error hierarchy | `Azure::SDK::Core::AuthenticationError` base plus `Azure::SDK::Identity::{AuthenticationFailedError, CredentialUnavailableError, TransientAuthenticationError}` | Place all three classes in `Azure::SDK::Core::*` | Keeps `Core` free of `Identity` imports while giving callers one auth base class and strict secret redaction across all subclasses. |
| CLI subprocess contract | `az account get-access-token --output json --resource <res>` (preferring UTC `expires_on`, local-time fallback for `expiresOn`) and `azd auth token --output json --no-prompt --scope <scope>...` (RFC 3339 `expiresOn`), strict ASCII arg allowlists, 10s timeout, 1 MiB cap | `az --scope` only or naive `expiresOn` UTC parsing | Matches Python/.NET/JS compatibility across older `az` versions while avoiding the timezone-naive `expiresOn` bug; strict regex validation protects Windows `.cmd` execution. |

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-16 21:34:35 -06:00` | Applied Step 3 verified CLI and Managed Identity contracts: documented `az --resource` (`expires_on` epoch preferred, local-time `expiresOn` fallback), `azd --no-prompt --scope` (RFC 3339 `expiresOn`), strict ASCII argument validation, 10s timeout / 1 MiB cap, and v1 Managed Identity host subset (IMDS + App Service/Functions/ACA). |
| `2026-12-16 21:04:38 -06:00` | Applied Step 2 Gates 2.4 and 2.7: recorded the Core/Identity authentication error hierarchy (`CredentialUnavailableError`, `TransientAuthenticationError`, `AuthenticationFailedError`), chain continuation vs fail-fast rules, and explicit v1 failure when `AZURE_CLIENT_CERTIFICATE_PATH` is set in `EnvironmentCredential`. |
| `2026-12-12 23:15:56 -06:00` | Applied the Step 2.1 packaging decision to the chain name and documented the Core/Identity distribution boundary. |
