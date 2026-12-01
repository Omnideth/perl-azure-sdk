# Long-running operation polling

This roadmap should be updated as work is done.

Overall status: ⬜ Planned for a generic Core poller. App Configuration already
has [CreateSnapshotOperation](../../src/lib/Azure/SDK/AppConfiguration/CreateSnapshotOperation.pm)
with bounded polling and timeout; there is no `Azure::SDK::Core::Poller`,
generic resume format, or complete ARM polling strategy.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Define a reusable polling contract](#1-define-a-reusable-polling-contract) | A second protocol/consumer to justify extraction | ⬜ Planned |
| 2 | [Implement supported strategies](#2-implement-supported-strategies) | 1 | ⛔ Blocked |

## Purpose

Support operations that return an accepted status and require repeated polling until completion.

## How the comparison SDKs approach it

| SDK | Common LRO object |
| --- | --- |
| Rust | `Poller<T>` |
| Python | operation pollers with continuation support |
| .NET | `Operation<T>` and specialized ARM polling patterns |

## Common core objects across languages

1. A **poller object**
2. Polling interval and retry control
3. **Continuation token** or resume state
4. Final response/model projection

## Design differences

### Rust

- Makes the poller explicit and stream-friendly.
- Good reference for a compact, understandable design.

### Python

- Often hides protocol details from the caller.
- Good ergonomics, but the implementation can become policy-heavy.

### .NET

- Very mature ARM and data-plane LRO story.
- Strongest model for resume tokens and result typing.

## Recommended Perl design

Create `Azure::SDK::Core::Poller` with:

- `poll`
- `wait`
- `done`
- `status`
- `continuation_token`
- `result`

Support the standard Azure patterns:

- `Azure-AsyncOperation`
- `Operation-Location`
- `Location`

## Minimal-dependency guidance for Perl

Core modules are enough. Use `Time::HiRes` for sleep/backoff precision.

## Expected deliverables

1. Generic poller type
2. Resume token format
3. Polling strategy abstraction
4. Support for service-specific terminal-state mapping

## Perl-specific recommendation

Keep continuation tokens serializable as plain Perl hashes or JSON blobs. That makes CLI tooling and harness recovery much easier.

## 1. Define A Reusable Polling Contract

Outcome: an explicit contract justified by a second service/ARM use case.

- [ ] Compare the snapshot operation with the proposed poll/status/result API; preserve existing public behavior.
- [ ] Specify deadlines, retry delays, cancellation, terminal failures, and versioned resume state.
- [ ] Confine all operation/result links and restored state to the configured endpoint; keep credentials out of resume tokens.

Gate: fixtures cover pending, success, failure, cancellation, timeout, malformed state, and foreign links before extraction.

[Back to roadmap overview](#roadmap-overview)

## 2. Implement Supported Strategies

Outcome: only verified `Operation-Location`, `Location`, or `Azure-AsyncOperation` strategies.
Status: ⛔ Blocked on Step 1.

- [ ] Extract shared behavior rather than duplicate the service poller.
- [ ] Add deterministic clock/sleeper tests, bounded parsing, resume compatibility, and owning-service integrations.
- [ ] Prove each advertised strategy against its service; keep unsupported patterns explicit.

Gate: existing snapshot behavior is preserved and every new strategy passes its own protocol and service tests.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Extraction | Keep service polling until a second consumer proves the seam | Build every ARM strategy immediately | Avoid speculative public APIs and breaking a working snapshot contract. |
| Resume | Versioned protected/validated state | Serialize arbitrary operation objects | Prevent credential leakage and unsafe endpoint restoration. |

## Changelog

| Timestamp | Summary |
| --- | --- |
