# Structured diagnostics, logging, and telemetry

This roadmap should be updated as work is done.

Overall status: 🟡 In progress. Correlated request/response text logging,
query redaction, diagnostics toggling, and configurable user-agent already
exist in [ClientOptions](../../src/lib/Azure/SDK/Core/ClientOptions.pm) and
[Diagnostics](../../src/lib/Azure/SDK/Core/Policy/Diagnostics.pm).
The options below are proposals, not currently accepted constructor parameters.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Preserve existing diagnostics](#1-preserve-existing-diagnostics) | - | ✅ Done |
| 2 | [Specify richer events and controls](#2-specify-richer-events-and-controls) | 1 | ⬜ Planned |

## Purpose

Expose consistent logs, request IDs, user-agent shaping, and optional telemetry controls across the SDK.

## How the comparison SDKs approach it

| SDK | Diagnostics style |
| --- | --- |
| Rust | Core diagnostics and policy-based header/log behavior |
| Python | Logging via `logging`, per-operation toggles, pipeline policy integration |
| .NET | Deep diagnostics options in `Azure.Core`, client options, global environment support |

## Common core objects across languages

1. Diagnostics options on the client
2. Request IDs and correlation identifiers
3. User-agent / application ID composition
4. Opt-in or opt-out telemetry switches

## Design differences

### Rust

- Keeps the model lighter and more explicit.
- Gives consumers ways to alter headers or remove user-agent behavior with custom policies.

### Python

- Feels native to the language's logging conventions.
- Exposes a very flexible but somewhat loosely structured configuration model.

### .NET

- Has the most cohesive diagnostics story.
- Strongest bridge into tracing and platform-wide observability tooling.

## Recommended Perl design

Define diagnostics in `Azure::SDK::Core::ClientOptions`:

- `application_id`
- `telemetry_enabled`
- `logging_enabled`
- `request_id_enabled`
- `log_level`

Emit:

- `x-ms-client-request-id`
- `User-Agent`
- structured log events around request start, retry, response, and failure

## Minimal-dependency guidance for Perl

### Prefer core first

- `warn`
- `Carp`
- `Time::HiRes`
- `POSIX` for timestamps if needed

### Optional dependency if structured logging becomes important

- `JSON::MaybeXS`

Only take this if log serialization needs to be faster or more flexible than `JSON::PP`.

## Expected deliverables

1. Diagnostics options model
2. Default user-agent format
3. Request/response event hooks
4. Redaction rules for secrets and tokens

## Perl-specific recommendation

Keep diagnostics output text-first and structured-second. A simple stable schema is more valuable than a large logging dependency stack.

## 1. Preserve Existing Diagnostics

Outcome: existing text/logger and request-id contracts remain usable.

- [x] Provide diagnostics enablement, logger callback, user-agent selection, and request-id correlation.
- [x] Redact URL queries and avoid logging authorization headers or bodies.

Evidence: [core policy tests](../../tests/unit/core-policies.t) own these
contracts. This audit inspected source, not a new test run.

[Back to roadmap overview](#roadmap-overview)

## 2. Specify Richer Events And Controls

Outcome: an additive event schema supporting future tracing without breaking log callbacks.

- [ ] Decide which proposed application-id, telemetry, log-level, and request-id controls a real caller needs.
- [ ] Define request/retry/response/failure events, bounded attributes, and redaction before adding options.
- [ ] Preserve default text behavior; add focused ordering, disabled-output, failure, and disclosure regressions.

Gate: documented options match actual constructors and structured events remain bounded and secret-safe.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Compatibility | Add structured events beside existing callbacks | Replace text callbacks | Existing consumers should not need a logging framework migration. |
| Dependencies | Keep current core/JSON facilities | Add a logging or faster JSON stack now | Add dependencies only after a measured requirement. |

## Changelog

| Timestamp | Summary |
| --- | --- |
