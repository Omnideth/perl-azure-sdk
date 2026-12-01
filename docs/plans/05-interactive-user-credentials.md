# Interactive user credentials

This roadmap should be updated as work is done.

Overall status: ⛔ Blocked on [plan 03](03-identity-credentials.md) and an
accepted delegated-user scenario. Explicitly post-v1 unless scope changes;
no initial-release or hosted-credential dependency runs through this plan.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Select a delegated-user flow](#1-select-a-delegated-user-flow) | Concrete caller scenario | ⛔ Blocked |
| 2 | [Implement the selected exchange](#2-implement-the-selected-exchange) | 1; plan 03 | ⛔ Blocked |

## Purpose

Support user-centric authentication flows such as device code, browser auth, authorization code, and on-behalf-of.

## How the comparison SDKs approach it

| SDK | Coverage |
| --- | --- |
| Rust | Limited today |
| Python | `DeviceCodeCredential`, `InteractiveBrowserCredential`, `AuthorizationCodeCredential`, `OnBehalfOfCredential` |
| .NET | Same major set, with polished desktop and developer-tool integration |

## Common core objects across languages

1. A **user credential** implementing the token contract
2. **Prompt or callback support** for interactive steps
3. A secure way to store or reuse **tokens and refresh state**
4. Redirect URI, tenant, and client app configuration

## Design differences

### Python

- Flexible and easy to script.
- Async and sync flows are both first-class.

### .NET

- Best desktop integration story.
- Stronger alignment with Microsoft developer tooling.

### Rust

- Useful as a warning not to over-prioritize this phase early.

## Recommended Perl design

Implement in this order:

1. `DeviceCodeCredential`
2. `AuthorizationCodeCredential`
3. `OnBehalfOfCredential`

Treat browser-based interactive login as optional until there is a clear redirect story for CLI and service scenarios.

## Minimal-dependency guidance for Perl

### Prefer core first

- core HTTP and JSON modules
- core process and environment handling

### Likely recommended dependency

- `URI`

`URI` is already a runtime dependency. Reuse it for approved redirect handling;
do not introduce a second URL parser or a browser framework by default.

## Expected deliverables

1. Device code polling flow
2. Authorization code token exchange
3. On-behalf-of token exchange
4. Consistent error messages for user-driven failures

## Perl-specific recommendation

Do not chase complete GUI or IDE parity. Device code plus auth-code flows cover most practical developer and delegated-user scenarios with much less complexity.

## 1. Select A Delegated-User Flow

Outcome: a bounded device-code, authorization-code, or on-behalf-of contract.
Status: ⛔ Blocked until a caller scenario is accepted.

- [ ] Define tenant, scopes, prompting/callbacks, cancellation, and redirect ownership.
- [ ] Keep browser launch and persistent token storage optional; never treat an ID token as a service access token.

Gate: an accepted scenario specifies both expected success and denied/canceled behavior.

[Back to roadmap overview](#roadmap-overview)

## 2. Implement The Selected Exchange

Outcome: a credential implementing the common token contract.
Status: ⛔ Blocked on Step 1 and plan 03.

- [ ] Reuse protected token caching and refresh; validate redirect/state/PKCE requirements for the chosen flow.
- [ ] Bound polling, honor expiry/cancellation, and test denial, malformed responses, and secret-safe failures.
- [ ] Validate the selected flow live before documenting support; leave unselected flows deferred.

Gate: deterministic negative tests and one scoped live flow pass without exposing authorization codes or tokens.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Scope | One justified flow, device code first when appropriate | Full browser/IDE parity | Avoid unnecessary platform and persistent-cache commitments. |

## Changelog

| Timestamp | Summary |
| --- | --- |
