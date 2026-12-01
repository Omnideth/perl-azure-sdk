# Distributed tracing hooks

This roadmap should be updated as work is done.

Overall status: ⛔ Blocked on the event/attribute contract in
[plan 09](09-structured-diagnostics-logging-telemetry.md). Redacted text logs
and an Aspire dashboard do not themselves implement SDK spans or OTLP export.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Define trace hooks](#1-define-trace-hooks) | Plan 09 event contract | ⛔ Blocked |
| 2 | [Validate an optional adapter](#2-validate-an-optional-adapter) | 1; accepted collector workflow | ⛔ Blocked |

## Purpose

Let SDK operations participate in distributed traces that can be viewed in tools such as OpenTelemetry collectors and the Aspire dashboard.

## How the comparison SDKs approach it

| SDK | Tracing approach |
| --- | --- |
| Rust | Partial, still less mature than Python/.NET |
| Python | OpenTelemetry-aware pipeline hooks |
| .NET | Strong `ActivitySource` and OpenTelemetry integration |

## Common core objects across languages

1. Span or activity creation
2. Trace context propagation headers
3. Request/response attributes
4. Error and retry annotations

## Design differences

### Rust

- More manual and lower-level in current practice.

### Python

- Integrates tracing through pipeline hooks and community conventions.

### .NET

- Best overall observability reference, especially for Aspire-friendly local workflows.

## Recommended Perl design

Keep tracing behind a minimal interface:

- start span
- attach attributes
- mark status
- inject trace headers
- end span

Do not make OpenTelemetry a hard dependency of the whole SDK core.

## Minimal-dependency guidance for Perl

### Preferred initial approach

- no tracing dependency in the core package

### If tracing becomes required

- `OpenTelemetry::SDK`

Only adopt this once the Aspire harness is ready to consume emitted spans.

## Expected deliverables

1. Trace hook interface
2. W3C trace-context header propagation
3. Mapping of retries and failures to span events
4. Optional OpenTelemetry adapter package

## Perl-specific recommendation

Model tracing as an adapter boundary, not a core assumption. That keeps the base SDK usable in small scripts and low-dependency environments.

## 1. Define Trace Hooks

Outcome: a no-op-by-default adapter contract for context and operation/attempt spans.
Status: ⛔ Blocked on plan 09's richer events.

- [ ] Specify span lifetime, W3C propagation, retry/error mapping, and bounded redacted attributes.
- [ ] Define behavior when an adapter fails without silently hiding SDK failures.
- [ ] Keep dependency-free execution and existing diagnostics unchanged.

Gate: fake-adapter tests cover ordering, disabled mode, retry boundaries, errors, and disclosure.

[Back to roadmap overview](#roadmap-overview)

## 2. Validate An Optional Adapter

Outcome: maintained optional telemetry integration, not a mandatory Core dependency.
Status: ⛔ Blocked on Step 1 and a selected collector scenario.

- [ ] Verify current Perl OpenTelemetry compatibility before selecting a package.
- [ ] Demonstrate propagation and spans through Aspire/collector without secrets or unbounded payloads.
- [ ] Keep adapter installation/exporter configuration outside the base distribution's required runtime path.

Gate: one end-to-end trace is inspectable and ordinary Perl-only tests/installations remain exporter-free.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Integration | Optional maintained adapter | Hand-roll OTLP or require an exporter everywhere | Avoid protocol maintenance and mandatory dependencies for small scripts. |

## Changelog

| Timestamp | Summary |
| --- | --- |
