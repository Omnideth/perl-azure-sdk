# Blob Storage Deferred Work

This roadmap should be updated as work is done.

Status: ⬜ Planned. These independent follow-ups do not reopen completed
Phase 3 work or add first-release blockers.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Evaluate offline record and replay](#1-evaluate-offline-record-and-replay) | - | ⬜ Planned |
| 2 | [Reassess hand-written models and generation](#2-reassess-hand-written-models-and-generation) | - | ⬜ Planned |
| 3 | [Resolve smaller parity gaps when needed](#3-resolve-smaller-parity-gaps-when-needed) | - | ⬜ Planned |
| 4 | [Research development-storage shorthand](#4-research-development-storage-shorthand) | - | ⬜ Planned |

These are decision tracks, not a required implementation sequence. Each has
its own adoption trigger and validation gate below.

## Scope And Current Baseline

This plan preserves Further Considerations F1-F4 and the deferred boundaries
from the retired Phase 3 Blob roadmap. Completed implementation tasks and
historical test counts are not carried forward as unfinished work.

- Blob CRUD, signing, paging, upload commands, the watcher, and manual reading
  already exist. Current execution instructions live in the
  [testing guide](../guides/testing.md#blob-emulator-workflow).
- [Client tests](../../tests/unit/storage-blobs-client.t) already construct and
  inspect requests offline using a recording transport;
  [signing tests](../../tests/unit/storage-blobs-signing.t) assert canonical
  strings and authentication. The old claim that request construction is
  tested only against Azurite is no longer accurate.
- Precomputed SAS credentials, SAS URLs, and `SharedAccessSignature`
  connection strings are implemented. The former F3 SAS item is not deferred
  work; see [current authentication options](../guides/current-auth-options.md).
- Explicit endpoints and `EndpointSuffix` are supported. Automatic
  secondary/feature-suffix handling remains a separate decision.
- The [release checklist](../initial-release-roadmap.md#5-validate-against-live-azure)
  owns live-Azure gate status. None of these follow-ups invalidates its
  maintainer-confirmed completion.
- Earlier revisit triggers tied to Phase 3 completion or adding a second
  service have elapsed. Use the concrete need and decision gates below
  instead of reopening those phases.

## 1. Evaluate Offline Record And Replay

Outcome: decide whether replay adds useful coverage beyond the existing
request-recording transports and sanitized response fixtures.

Revisit when a service regression is difficult to reproduce with current
offline tests, or repeated capture maintenance justifies shared replay.
The Core transport seam already exists; Steps 2-4 are not prerequisites.

- [ ] Identify a failing scenario current client/signing tests cannot express
  clearly; do not replace working offline assertions merely to adopt replay.
- [ ] Define a bounded recording format and deterministic matching for method,
  URL, canonical path/query, headers, body, and ordered responses.
- [ ] Prefer a small fixture-replay transport at the existing transport seam,
  with no new runtime dependency. Decide whether it belongs in test support
  before introducing a public `Azure::SDK::Core::Transport::Replay` API.
- [ ] Capture representative responses through Aspire-managed integrations.
  Remove credentials, SAS queries, authorization material, and private payloads
  before committing fixtures; assert signing with synthetic keys and dates.
- [ ] Fail explicitly on unmatched, reordered, or unconsumed requests. Never
  fall back to a real network request from an offline replay test.

### Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| First decision | Keep current offline tests unless a concrete gap warrants replay | Introduce replay immediately | Request construction and signing already have offline coverage; replay must demonstrate additional value. |
| Replay implementation | Small fixture transport using the existing seam | Full Azure SDK test-proxy integration | The proxy offers shared formats and sanitizers but adds tooling and container dependencies to the offline loop. |
| Correctness evidence | Independent request/signing assertions plus captured responses | Trust replay alone | A recording can preserve the same bug as its producer; emulator and Azure gates remain necessary. |

Validation: run the affected offline tests with networking and emulators
unavailable. Alter method, path, query encoding, authentication, and response
order separately and prove mismatches fail without network access or secrets
in diagnostics.

Gate: adopt replay only after demonstrating a regression it catches, a
reviewed sanitization policy, bounded parsing, and no new container requirement
for Perl-only tests. Otherwise record why existing transports remain sufficient.

[Back to roadmap overview](#roadmap-overview)

## 2. Reassess Hand-Written Models And Generation

Outcome: retain a manageable model surface or hand a justified generation
proposal to [plan 11](11-generated-models-and-clients.md), which owns the
generator, naming, and serializer conventions.

Revisit when model/version drift or new service coverage costs more to maintain
than a generation toolchain. This assessment is independent; adopting generated
output depends on plan 11's contracts and compatibility checks.

- [ ] Measure maintenance burden in Blob models/pages/serializers and the
  other implemented services rather than assuming a second service requires
  generation.
- [ ] Keep hand-written typed models limited to fields operations consume
  while the scope remains small.
- [ ] Compare continued hand-writing, generation from TypeSpec/OpenAPI, and a
  narrower modeled surface with deliberate raw-response access.
- [ ] Before generation, define a representative prototype, reproducible
  tooling, supported-platform setup, required/optional fields, wire mappings,
  and migration rules preserving public constructors and readers.
- [ ] Record the decision in plan 11; do not create a competing generator or
  require code-generation tooling for CPAN consumers.

### Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Current scope | Continue focused hand-written models | Generate all models now | Small reviewed classes avoid an emitter/toolchain investment until maintenance cost justifies it. |
| Scaling | Prototype generation under plan 11 when needed | Expose all unmodeled data as hashes | Raw-response access is useful, but replacing established typed models loses their public contract. |

Validation: compare prototype output against existing serializer/model tests
for required and optional fields, wire values, malformed responses, and public
API compatibility. Prove generation is reproducible and packaged installs do
not invoke the generator.

Gate: retain hand-written models with a recorded revisit trigger, or approve
the prototype and migration through plan 11 before replacing production models.

[Back to roadmap overview](#roadmap-overview)

## 3. Resolve Smaller Parity Gaps When Needed

Outcome: make a separate supported-scenario decision for each remaining F3
gap without broadening the initial-release contract.

| Gap | Work and revisit trigger | Required evidence before adoption |
| --- | --- | --- |
| Non-throwing connection-string parsing | Define a `try_parse` result/error contract when a caller needs to probe optional configuration; preserve throwing `parse`. | Missing, malformed, valid, Shared Key, and SAS inputs have explicit results without credential disclosure. |
| Secondary and feature-suffix endpoints | Reassess automatic `-secondary`, `-ipv6`, and `-dualstack` handling when geo-redundant reads or those endpoint layouts enter scope. Explicit service endpoints already work. | Parse/build round trips, correct account/signing identity, preserved credential scope, and service verification for each advertised endpoint. |
| Multiple service versions | Keep the current pinned `2025-11-05` until a second `x-ms-version` is needed. | Parameterize affected request/response and signing tests; verify each advertised version against compatible emulator and live Azure targets. |
| Reserved containers | Add `$root`, `$logs`, or `$web` only when root, analytics, or static-website workflows enter scope. | Permit only intended reserved names, retain ordinary container validation, and prove supported operations against Azure. |
| `.` and `..` Blob-name segments | Keep rejection until exact-name access is needed and encoded-dot handling is proven safe. Endpoint-path traversal remains rejected. | `%2E` encoding must survive transport/intermediaries without normalization, address the intended Blob, and use the exact signed path in emulator and live-Azure tests. |

- [ ] Revalidate the selected gap against current source and a concrete caller.
- [ ] Record the supported input/output shape, compatibility impact, and
  security constraints before changing parsers, URI helpers, or client options.
- [ ] Add focused offline regressions and affected service integrations;
  use the [live runbook](../guides/testing.md#live-azure-tests) where required.
- [ ] Update public documentation only after the selected behavior passes its
  own gate. Do not mark unrelated gaps complete.

### Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Scope | Add each capability for a verified use case | Seek parity with every reference SDK now | Optional parser helpers and specialized endpoints add API obligations without helping the current bounded slice. |
| URI safety | Retain conservative rejection until exact wire/signing behavior is proven | Relax name/path validation from documentation alone | Encoding and intermediary normalization can change the addressed resource; live evidence is required. |

Gate: close only the selected gap after its listed evidence passes. None of
these rows requires the other gaps or Steps 1, 2, or 4.

[Back to roadmap overview](#roadmap-overview)

## 4. Research Development-Storage Shorthand

Outcome: decide whether an explicit fixed-port development profile and
`UseDevelopmentStorage=true` support are worth their operational cost.

Current behavior remains rejection in
[`ConnectionString`](../../src/lib/Azure/SDK/Storage/Blobs/ConnectionString.pm).
Normal Aspire tests keep dynamic ports and injected connection strings.
Revisit only when external tooling cannot practically use those injected
values; Storage Explorer inspection already has
[documented dynamic-port steps](../guides/testing.md#blob-emulator-workflow).

The shorthand implies Blob endpoint
`http://127.0.0.1:10000/devstoreaccount1`, account `devstoreaccount1`, and the
well-known Azurite development key. A dynamic host port is not that endpoint.

- [ ] Research an opt-in Blob AppHost profile with a fixed Blob host port,
  persistent container lifetime, and data volume; confirm current Aspire APIs
  before editing the AppHost.
- [ ] Verify whether the emulator's development identity/key remains stable
  with persistence and whether port-binding changes require container recreation.
- [ ] Prove restart behavior, multiple-AppHost port collisions, and interaction
  with `--isolated`; do not change ordinary xUnit isolation or readiness.
- [ ] Decide whether shorthand parsing is unconditional or requires explicit
  opt-in, how conflicting fields are rejected, and how deployed misconfiguration
  is reported without silently redirecting to localhost.
- [ ] Keep endpoint/credential ownership in Aspire, prevent secret output, and
  document persistent-container/data cleanup if the profile is adopted.

### Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Current default | Keep dynamic ports and reject shorthand | Pin the normal test AppHost to port 10000 | Fixed ports collide and undermine isolated parallel tests. |
| Research direction | Opt-in fixed-port/persistent profile plus verified parser support | Continue explicit injected connection strings only | The profile may help external tools, but persistence, port ownership, and teardown must justify added configuration. |
| Parser-only expansion | Do not treat it as a solution for a dynamic Aspire endpoint | Expand to port 10000 regardless of AppHost mapping | Parsing successfully does not make the endpoint correct for the current AppHost. |

Validation: verify expansion and conflicting-input rejection offline, then
exercise the optional profile through Aspire across restarts, isolation,
occupied-port failures, and explicit cleanup. Never start a separate unmanaged
Azurite instance to make the shorthand appear to work.

Gate: adopt only with a documented need, verified identity/port behavior,
explicit cleanup, and unchanged default emulator tests. Otherwise retain
rejection and record the decision; this does not block the other tracks.

[Back to roadmap overview](#roadmap-overview)

## Other Deferred Boundaries

These former Phase 3 non-goals remain deferred, not implied commitments of the
four tracks above:

| Boundary | Owner or revisit condition |
| --- | --- |
| Entra credentials and identity chains | [Identity plan](03-identity-credentials.md) and [credential-chain plan](04-default-credential-chain.md); public clients need their own authentication gates. |
| Event Grid or push-based notifications | Revisit when polling is insufficient; requires a separate event-delivery/topology design, not an extension of the local polling loop. |
| Multiple watcher replicas, leasing, distributed checkpoints, or exactly-once processing | Revisit with a production consumer and shared-state design. Current JSON state is single-process; console output and checkpoint replacement cannot form one transaction. |
| Streaming large payloads and staged block upload/commit | Requires a Core transport/body contract and Blob API design before removing current buffering/size limits; retries must account for replayable bodies. |
| Binary console rendering or a NUL-heavy-content policy | Revisit for an actual inspection requirement; preserve bounded bytes or offer an explicit safe summary rather than silently decoding content. |
| OTLP tracing beyond existing diagnostics hooks | [Tracing plan](10-distributed-tracing-hooks.md), after its diagnostics prerequisite. |
| Batch/glob upload and relative-path Blob naming | Add only for a caller needing more than one explicit data-relative file; preserve path confinement, explicit naming, and clear per-file failures. |
| MIME-detection dependency | Revisit only when the deterministic extension map is insufficient; preserve byte content and justify installation cost. |
| Watcher checkpoint pruning | Define retention and replay behavior when stale entries create a real storage problem; current deleted-Blob entries are retained. |
| Alternative Aspire process-command API | Revisit only if current APIs can resolve dynamic resource expressions asynchronously and retain child-only credentials, cancellation, bounded output, and explicit failure reporting. |

## Risks And Mitigations

| Risk | Mitigation |
| --- | --- |
| Deferred work becomes accidental release scope | Keep concrete triggers and separate decisions; the release checklist owns publication gates. |
| Recordings leak secrets or reproduce the same protocol bug | Sanitize before commit, use synthetic signing inputs, and preserve independent emulator/live evidence. |
| Optional tooling leaks into consumer installs | Keep replay/generation tooling separate from runtime dependencies until justified. |
| Fixed ports, persistent data, or shared checkpoints affect other runs | Preserve default isolated dynamic resources; require explicit opt-in, ownership, and cleanup. |

## Changelog

| Timestamp | Summary |
| --- | --- |
