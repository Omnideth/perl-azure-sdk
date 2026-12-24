# Azure SDK Interoperability Roadmap

This roadmap should be updated as work is done.

Overall status: 🟡 In progress

This document tracks observable compatibility concerns between the Perl SDK,
Azure services, Azurite, and the .NET, Python, Java, and JavaScript Azure SDKs.
Implementation scheduling belongs in
[`delayed-implementation-features.md`](delayed-implementation-features.md).

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Maintain the concern register](#1-maintain-the-concern-register) | - | ✅ Done |
| 2 | [Close Queue message interoperability gaps](#2-close-queue-message-interoperability-gaps) | 1 | ⬜ Planned |
| 3 | [Close Table operation parity gaps](#3-close-table-operation-parity-gaps) | 1 | ⬜ Planned |
| 4 | [Broaden authentication interoperability](#4-broaden-authentication-interoperability) | Authentication roadmap Steps 3 and 5 | 🟡 In progress |
| 5 | [Evaluate Storage administration breadth](#5-evaluate-storage-administration-breadth) | 4 | ⬜ Planned |
| 6 | [Decide alternative service compatibility](#6-decide-alternative-service-compatibility) | Explicit product scope | ⛔ Blocked |
| 7 | [Decide asynchronous API compatibility](#7-decide-asynchronous-api-compatibility) | Perl runtime decision | ⛔ Blocked |
| 8 | [Close App Configuration parity gaps](#8-close-app-configuration-parity-gaps) | 1; v1 scope decision | ⬜ Planned |
| 9 | [Validate against live Azure and reference SDKs](#9-validate-against-live-azure-and-reference-sdks) | Newly accepted concerns from 2-8 | 🟡 In progress |

## Concern Register

Initial-release labels refer to the first public CPAN release, not future v1
parity. `Out of scope` excludes an initial-release compatibility claim.

| ID | Area | Current behavior | Interoperability concern | Owner or trigger | Initial release | Status |
| --- | --- | --- | --- | --- | --- | --- |
| INT-001 | Queue message encoding | UTF-8/XML text | .NET, Python, and Java offer opt-in Base64 policies. Raw text remains a valid and common default. | Future Storage parity increment or explicit deferral | Post-release | ⬜ Planned |
| INT-002 | Table entity upsert | Upsert actions exist only in transactions | .NET, Python, Java, and JavaScript expose direct merge/replace upsert operations. | Future Storage parity increment | Post-release | ⬜ Planned |
| INT-003 | Storage authentication | Shared Key and three precomputed account/service SAS inputs implemented; initial-release live gate maintainer-confirmed | Reference SDKs also expose Entra and additional optional auth breadth. | Authentication roadmap Step 3 closed; Steps 5-7 own post-release Entra | First-release slice complete; Entra remains deferred | 🟡 In progress |
| INT-004 | Storage SAS and access policy APIs | Not exposed | Reference SDKs generate service SAS values and manage stored access policies for Queue and Table resources. | Post-initial-release SAS issuance design | Post-release | ⬜ Planned |
| INT-005 | Queue service administration | Queue CRUD and messages only | Mature SDKs expose service properties, service statistics, and secondary endpoints. SAS and user delegation are owned by the authentication roadmap. | Concrete user scenario or v1 scope decision | Post-release | ⬜ Planned |
| INT-006 | Queue metadata casing | Returned keys normalize to lowercase | Reference SDK behavior varies by operation; JavaScript documents lowercase property keys but case-preserving list results. | Live Azure capture plus public API decision | Post-release; document any observed live difference | ⬜ Planned |
| INT-007 | Cosmos DB Table API | Not claimed | Official Table SDKs support Azure Storage Tables and Cosmos DB Table API. Signing, endpoint, EDM, and transaction behavior may differ. | Explicit Cosmos Table product scope | Out of scope | ⛔ Blocked |
| INT-008 | Async clients | Synchronous only | Official SDK families expose async clients or methods. Perl has no selected common runtime. | Async runtime decision | Post-release | ⛔ Blocked |
| INT-009 | Service versions and Azure/Azurite behavior | Pinned first-release behavior has confirmed live validation; broad version matrices remain future work | Emulator acceptance alone does not establish parity across versions or services. | Future release/version validation | First-release slice complete; broader matrices post-release | 🟡 In progress |
| INT-010 | App Configuration snapshots | API `2023-10-01` offline contracts and maintainer-confirmed first-release live gate; emulator 1.0.2 still has no snapshot route | Local emulator evidence cannot replace the separate live result. | Initial-release Step 5, confirmed 2026-11-06 | First-release live gate complete | ✅ Done |
| INT-011 | App Configuration read-only lifecycle | Setting responses expose `locked`, but the client cannot lock or unlock a setting | .NET, Python, Java, and JavaScript clients expose read-only state mutation backed by the service lock routes. | Future App Configuration parity increment or deferral | Post-release | ⬜ Planned |
| INT-012 | App Configuration revisions and historical reads | Current values and snapshots are implemented; revision enumeration and point-in-time reads are not | Reference SDKs expose revision listing and `Accept-Datetime` historical access. Snapshots do not replace per-setting revision workflows. | Future App Configuration parity increment or deferral | Post-release | ⬜ Planned |
| INT-013 | App Configuration selectors and list change checks | Lists support key/label filters and continuations, return full models, and use GET only | Current service/reference SDKs expose tag filters, field selection, page ETags, and conditional HEAD/GET checks for efficient change detection. | Future App Configuration v1 scope decision | Post-release | ⬜ Planned |
| INT-014 | App Configuration service versions | Key-values/labels pin `1.0`; snapshots pin `2023-10-01`; selected first-release behavior live-validated | Newer-version parity still requires a contract diff and new evidence; no latest-service-parity claim follows. | Future App Configuration version increment | Post-release | ⬜ Planned |
| INT-015 | Storage SAS signed IP restriction | Azurite wrong-IP acceptance remains an emulator limitation; Azure gate confirmed by maintainer on 2026-11-06 | Do not infer production IP enforcement from emulator behavior. | Initial-release Step 5 | First-release gate complete | ✅ Done |
| INT-016 | Table service SAS transactions | Azurite rejects table-SAS `$batch`; the live validation/disposition clause is covered by the confirmed release gate | Preserve the emulator divergence; no new Azure assertion counts are claimed here. | Initial-release Step 5 | First-release gate complete | ✅ Done |

New concerns must receive an ID, an observable compatibility statement, an
owner or trigger, and a status. When a concern becomes implementation work, add
or update its entry in
[`delayed-implementation-features.md`](delayed-implementation-features.md)
instead of burying it in a completed service phase.

## 1. Maintain The Concern Register

Outcome: one durable list distinguishes defects from optional SDK breadth and
records where each concern will be resolved or consciously deferred.

- [x] Seed Queue and Table concerns from the Phase 4 security and SDK-parity review.
- [x] Separate protocol defects from optional convenience or administration APIs.
- [x] Link concerns to implementation owners and validation phases.

Standing rules: update the register after each cross-SDK review or live-service
divergence, and close entries only with evidence or an explicit disposition.
Completed register setup is separate from ongoing maintenance.

The [initial-release live gate](../initial-release-roadmap.md#5-validate-against-live-azure)
was confirmed complete on 2026-11-06. That confirmation closes its scoped SAS,
snapshot, and interoperability clauses, not every future concern in this table.

Gate: every new compatibility finding can be located by ID and has a next
decision point.

[Back to roadmap overview](#roadmap-overview)

## 2. Close Queue Message Interoperability Gaps

Outcome: Queue messages can cross applications written with different Azure
SDKs without callers recreating client-specific encoding behavior.

- [ ] Define an opt-in `none`/`base64` message encoding policy; keep `none` as the default for .NET and Python parity.
- [ ] Apply the same policy to send, receive, peek, and message-content update.
- [ ] Define whether the 64 KiB limit applies before or after Base64 expansion and match the service wire limit.
- [ ] Add cross-policy tests for Unicode, XML markup, empty text, and payloads near the limit.
- [ ] Document raw-text compatibility with JavaScript callers, which perform Base64 explicitly.

Decision: prefer one client-level encoding policy over per-call booleans. A
single policy prevents send/decode mismatches and matches the shape of the .NET,
Python, and Java clients.

Gate: messages written with each supported policy are read correctly by the
Perl client and one reference SDK against the same Aspire-managed Queue.

[Back to roadmap overview](#roadmap-overview)

## 3. Close Table Operation Parity Gaps

Outcome: common single-entity workflows do not require a one-operation
transaction when every reference SDK offers a direct operation.

- [ ] Add direct insert-or-merge and insert-or-replace client methods.
- [ ] Reuse the transaction serializer's proven wire semantics without routing the request through `$batch`.
- [ ] Preserve the same entity validation, typed serialization, retry signing, and response ETag handling as existing mutations.
- [ ] Add focused protocol and live-Azurite coverage for create and update branches of both modes.

Decision: expose explicit Perl method names consistent with the existing
`merge_entity` and `replace_entity` API. A generic mode string can be added only
if it removes real duplication without weakening validation.

Gate: both upsert modes pass focused tests and produce behavior equivalent to
direct upsert in .NET, Python, Java, and JavaScript.

[Back to roadmap overview](#roadmap-overview)

## 4. Broaden Authentication Interoperability

Outcome: eligible clients accept the same practical authentication categories
as the reference SDKs while preserving one auditable Core policy path.

- [x] Define the Shared Key/HMAC, SAS delegation, Entra OAuth, and OIDC model in [`auth-roadmap.md`](auth-roadmap/auth-roadmap.md).
- [x] Select precomputed account/service SAS consumption for Blob, Queue, and
  Table as the initial-release interoperability slice.
- [x] Implement precomputed SAS-bearing URLs, SAS credentials, and SAS
  connection strings for Blob, Queue, and Table before the initial release.
- [ ] Implement the shared Entra token credential contract in Phase 13.
- [ ] Add per-service scopes or audiences rather than embedding Storage assumptions in the credential.
- [ ] Back-apply token authentication to Blob, Queue, and Table clients.
- [ ] After the initial release, implement typed Storage SAS builders and
  user-delegation SAS where the verified service contracts support them.
- [ ] Keep Storage query SAS distinct from future Service Bus/Event Hubs messaging SAS policies.
- [ ] Evaluate anonymous endpoints separately from production authentication credentials.
- [ ] Register every subsequently implemented service in the back-application matrix.

Security constraint: secrets and acquired tokens use `SecretString`, never
appear in diagnostics, and refresh or signing runs inside the per-try boundary.

Gate: precomputed account/service SAS passes service-specific unit, Azurite,
and live-Azure gates for Blob, Queue, and Table before the initial release.
Every later advertised credential type passes the same service-specific and
live-Azure standard before its release claim.

Offline constructor and retry tests and keyless account SAS Azurite tests pass
as of 2026-09-25, including expired, tampered, wrong-service, and denied-write
cases. Future-start and HTTPS-only SAS values also fail against Azurite;
signed-IP enforcement did not hold in a Table emulator probe (INT-015).
Container-, queue-, and table-scoped service SAS now pass Azurite object
operations through all three inputs, with read-only, wrong-resource, tampered,
expired, and service-level requests denied; Table transactions under a
service SAS fail on Azurite (INT-016). Independently generated live
account/service SAS and cross-SDK checks were subsequently covered by the
maintainer-confirmed release gate. Step 4 remains in progress for Entra and
other future credential modes, not for the completed precomputed-SAS slice.

[Back to roadmap overview](#roadmap-overview)

## 5. Evaluate Storage Administration Breadth

Outcome: v1 scope explicitly includes or defers Storage APIs that mature SDKs
expose beyond core data operations.

- [ ] Decide whether Queue and Table stored access policy APIs are required for v1.
- [x] Keep client-side service/account SAS generation after the initial public
  release; reconsider it with the broader v1 authentication portfolio.
- [ ] Decide whether Queue service properties, statistics, and secondary endpoint access belong in v1.
- [ ] Add only APIs with a concrete scenario, protocol fixture, bounded parser, and live-service validation path.

Decision: do not equate method count with compatibility. Prefer complete,
tested workflows over thin wrappers around every REST operation.

Gate: each item has either passing implementation evidence or a documented
post-v1 disposition in the delayed-feature roadmap.

[Back to roadmap overview](#roadmap-overview)

## 6. Decide Alternative Service Compatibility

Outcome: compatibility claims name the actual service endpoint and do not imply
Cosmos DB Table API support from Azure Storage tests alone.

- [ ] Record Cosmos DB Table API as unsupported until an explicit product scope is accepted.
- [ ] If accepted, compare endpoint discovery, credentials, EDM values, query semantics, transactions, throttling, and errors.
- [ ] Use separate fixtures and live gates for Azure Storage Tables and Cosmos DB Table API.

Gate: documentation either states Azure Storage Tables only or cites passing
Cosmos DB Table API validation.

[Back to roadmap overview](#roadmap-overview)

## 7. Decide Asynchronous API Compatibility

Outcome: sync-only behavior remains intentional until a maintained Perl async
runtime and transport can support cancellation, paging, streaming, and token
refresh consistently.

- [ ] Revisit the runtime decision when a real service requires concurrency or streaming.
- [ ] Prototype at the Core transport boundary before adding service-specific async methods.
- [ ] Back-apply the selected model to all existing clients or document a stable sync-only v1 contract.

Gate: one runtime-neutral design is accepted and its client migration cost is
measured before public async APIs ship.

[Back to roadmap overview](#roadmap-overview)

## 8. Close App Configuration Parity Gaps

Outcome: the completed Phase 5 slice remains honest about omitted reference-SDK
breadth, and every omission receives a v1 or post-v1 decision before live
validation.

- [ ] Decide and implement or defer lock/unlock operations (INT-011).
- [ ] Decide and implement or defer revision listing and `Accept-Datetime` historical reads (INT-012).
- [ ] Decide and implement or defer tag filters, field selectors, page ETags, and conditional list checks (INT-013).
- [ ] Diff API `1.0` and snapshot API `2023-10-01` against the selected current stable service version; document retained pins and add any required model fields or operations (INT-014).
- [ ] Add focused protocol tests for every accepted feature and assign its live-Azure evidence to Step 9 and Phase 14.
- [ ] Keep README and POD capability claims limited to implemented operations.

Decision: do not reopen Phase 5 merely to match reference-SDK method count.
Treat lock lifecycle, history, advanced query/change detection, and version
migration as explicit parity work with independent release dispositions.

Gate: INT-011 through INT-014 each have implementation evidence or an explicit
v1, post-v1, or out-of-scope decision, and accepted behavior passes focused
tests with an assigned live-Azure check.

[Back to roadmap overview](#roadmap-overview)

## 9. Validate Against Live Azure And Reference SDKs

Outcome: interoperability claims are demonstrated on real Azure rather than
inferred from Azurite or local fixtures.

- [x] Add Queue and Table live gates with disposable resources and redacted evidence for the confirmed first-release scope.
- [x] Validate the first-release App Configuration snapshot lifecycle and paging gate, as confirmed by the maintainer.
- [ ] Validate App Configuration Sync-Token read-after-write behavior, null-label filtering, and problem-details errors against a disposable live store.
- [ ] Run cross-language round trips for every implemented wire-format concern.
- [ ] Cross-consume precomputed and generated Storage SAS values with at least one reference SDK for Blob, Queue, and Table.
- [x] For the initial release, cross-consume independently generated account and
  service SAS values through endpoint-plus-token, SAS-bearing URL, and
  `SharedAccessSignature` connection-string inputs.
- [ ] Validate one Entra credential flow against every eligible implemented client.
- [ ] Capture service-version, metadata casing, continuation, ETag, error-envelope, and authentication differences.
- [x] Verify signed-IP SAS restrictions against live Azure; INT-015 records an
  Azurite wrong-IP acceptance, not production authorization behavior.
- [ ] Update this register and the delayed-feature roadmap after each run.

Status: 🟡 In progress. Initial-release clauses above are closed from the
maintainer's confirmation, not new runs in this audit. Future Entra, generated
SAS, version matrices, and additional wire-format evidence remain separate gates.

Gate: every v1 interoperability claim has a live-Azure result, and every known
divergence has an ID and disposition.

[Back to roadmap overview](#roadmap-overview)

## Changelog

| Timestamp | Summary |
| --- | --- |