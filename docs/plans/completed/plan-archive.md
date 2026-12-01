# Completed Plans

Compact record of completed deliverables and decisions. Active implementation,
validation, and release decisions remain in the [plan index](../roadmap.md).
Archiving sync-first or the native-AppHost non-goal does not mean async or a
Perl-native AppHost was implemented.

| Plan | Completion basis |
| --- | --- |
| [Shared core pipeline](#shared-core-pipeline) | Request/response, transport, retries, normalized errors, and client options implemented. |
| [Custom policies and middleware](#custom-policies-and-middleware) | Ordered per-call/per-try execution and built-in policies implemented. |
| [Async APIs](#async-apis) | Sync-first decision complete; async implementation deferred. |
| [Paging abstractions](#paging-abstractions) | Generic lazy paging, continuation/resume, and cycle protection implemented. |
| [Aspire-friendly test harness participation](#aspire-friendly-test-harness-participation) | AppHosts, configuration/readiness, Perl entrypoints, and integration tests established. |
| [Native Aspire application model integration](#native-aspire-application-model-integration) | .NET orchestration/Perl workload boundary decided. |
| [Targeted Aspire integration tests](#targeted-aspire-integration-tests) | Service-scoped AppHosts/xUnit projects and explicit resource gates established. |

## Shared Core Pipeline

Implemented in [Core](../../../src/lib/Azure/SDK/Core) and covered by the
[offline tests](../../../tests/unit); the
[testing guide](../../guides/testing.md#test-ownership-and-duplication)
owns layer boundaries after retirement of the one-off audit inventory.

## Custom Policies And Middleware

[Pipeline policies](../../../src/lib/Azure/SDK/Core/Policy) and
[policy tests](../../../tests/unit/core-policies.t) own ordering and built-ins.

## Async APIs

The SDK remains synchronous with an injectable transport. A future async
runtime requires a new justified decision, not an unchecked legacy task.
See the [architecture boundary](../../guides/architecture.md#core-contracts).

## Paging Abstractions

[Pager](../../../src/lib/Azure/SDK/Core/Pager.pm) and its
[tests](../../../tests/unit/core-pager.t) cover generic traversal/resume.

## Aspire-Friendly Test Harness Participation

[Service AppHosts](../../../apphosts) manage infrastructure;
[testing guidance](../../guides/testing.md) documents independent Perl workloads.

## Native Aspire Application Model Integration

.NET owns orchestration; a native Perl AppHost is not a parity goal.
The [architecture guide](../../guides/architecture.md#aspire-boundary) records that decision.

## Targeted Aspire Integration Tests

The [xUnit projects](../../../tests/aspire) run named Perl resources and check
exit state, bounded diagnostics, timeout, and disposal without duplicating TAP.
Phase 5A completion was maintainer-confirmed; the [implementation history](../implementation-roadmap.md)
retains rollout evidence instead of the deleted migration plan.

## Changelog

| Timestamp | Summary |
| --- | --- |

