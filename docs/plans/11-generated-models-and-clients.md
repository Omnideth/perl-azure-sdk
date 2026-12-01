# Strongly-typed generated models and clients

This roadmap should be updated as work is done.

Overall status: ⬜ Planned. Current models and serializers are hand-written;
their existence does not establish a generator. This plan owns tooling and
migration; [plan 17](17-blob-storage-deferred-work.md#2-reassess-hand-written-models-and-generation)
owns the Blob-specific reassessment trigger.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Justify generation scope](#1-justify-generation-scope) | - | ⬜ Planned |
| 2 | [Prototype and migrate deliberately](#2-prototype-and-migrate-deliberately) | 1 | ⛔ Blocked |

## Purpose

Define how Perl service clients and data models are generated from Azure REST specifications without creating an unmaintainable object graph or falling back to unstructured hash bags.

## How the comparison SDKs approach it

| SDK | Generation style |
| --- | --- |
| Rust | Typed structs, service clients, compile-time field guarantees |
| Python | Generated clients and models with more dynamic behaviors |
| .NET | Strongly typed client and model generation with Azure.Core integration |

## Common core objects across languages

1. Service client classes
2. Request/response serializers
3. Data model types
4. API version selection

## Design differences

### Rust

- Very explicit models.
- Strong compiler help, but more surface complexity.

### Python

- More forgiving serialization and model mutation story.
- Better reference for a dynamic language runtime.

### .NET

- Very polished generated clients with clear conventions and shared primitives like `BinaryData`.

## Recommended Perl design

Generate:

- one service client package per service area
- one model namespace per service area
- one serializer/deserializer layer per package

Prefer generated core `class` models with declared fields and deliberate accessors over blessed-hash models or heavy accessor frameworks.

```perl
use v5.36;
use feature 'class';
no warnings 'experimental::class';

class Azure::SDK::Storage::Blobs::BlobProperties {
    field $name :reader :param;
    field $etag :reader :param;
    field $content_length :reader :param;
}
```

Generated model constructors should validate required fields, keep optional fields explicit, and keep wire-format translation in serializers rather than leaking raw response hashes into public objects.

## Minimal-dependency guidance for Perl

### Prefer core first

- `JSON::PP`
- `Scalar::Util`
- `Carp`

### Avoid by default

- `Class::Accessor::Lite`
- `Moose`
- `Moo`

Only add an accessor or object framework if the core class feature cannot meet a concrete maintainability need.

## Expected deliverables

1. Naming rules for packages and models
2. Serializer/deserializer conventions
3. Support for required vs optional fields
4. Raw-response access when deserialization is insufficient

## Perl-specific recommendation

Favor Python-like practicality over .NET/Rust strictness. The Perl win is a smaller, clearer generated surface with predictable class objects and serializer boundaries, not maximal type simulation.

## 1. Justify Generation Scope

Outcome: a measurable model/version-maintenance problem and a chosen spec source.

- [ ] Compare continued hand-writing, selective generation, and narrow raw-response access.
- [ ] Define required/optional fields, serializers, naming, extension points, and public compatibility.
- [ ] Keep generation optional for new small clients; do not make Entra or every service wait on this plan.

Gate: a bounded prototype has an acceptance case and a recorded benefit over current models.

[Back to roadmap overview](#roadmap-overview)

## 2. Prototype And Migrate Deliberately

Outcome: reproducible generated output without a consumer-time toolchain.
Status: ⛔ Blocked on Step 1.

- [ ] Keep tooling/spec dependencies out of runtime installs; record exact reproducible inputs.
- [ ] Compare generated fixtures/models against existing serializer and malformed-response tests.
- [ ] Preserve constructors/readers or version intentional breaks before migrating any client.

Gate: reproducible generation, compatible model behavior, and clean packaged installation pass for one service.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Adoption | Generate only after model drift justifies it | Require codegen before more services | Hand-written small slices are already viable and avoid speculative emitter cost. |

## Changelog

| Timestamp | Summary |
| --- | --- |
