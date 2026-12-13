# First-party examples and package-per-service layout

This roadmap should be updated as work is done.

Overall status: 🟡 In progress. Namespace layout, runnable examples, POD,
and single-distribution tooling exist. A future package split is a decision,
not an unfinished prerequisite for the initial `Azure-SDK` release.

## Roadmap Overview

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | [Preserve current distribution conventions](#1-preserve-current-distribution-conventions) | - | ✅ Done |
| 2 | [Decide whether service distributions are needed](#2-decide-whether-service-distributions-are-needed) | Concrete dependency/release-cadence need | ⬜ Planned |

## Purpose

Standardize how the Perl SDK is split into packages and how examples are organized so users can discover capabilities quickly.

## How the comparison SDKs approach it

| SDK | Layout approach |
| --- | --- |
| Rust | Separate crates by service in `/sdk` |
| Python | Separate packages by service family and service |
| .NET | Separate packages and folders by service, client, and management plane |

## Common core objects across languages

1. A shared core package
2. A shared identity package
3. Service-specific packages
4. Examples or samples colocated with each service package

## Design differences

### Rust

- Very clean crate separation.
- Good for a minimal, explicit release model.

### Python

- Best reference for a dynamic-language package layout.
- Rich set of examples and README-driven discovery.

### .NET

- Broadest package surface, but also the heaviest repo structure.

## Recommended Perl design

Adopt a simple CPAN-style namespace layout:

- `Azure::SDK::Core`
- `Azure::SDK::Storage::Blobs`, `Queues`, and `Tables`
- `Azure::SDK::AppConfiguration`
- `Azure::SDK::Identity::*` providers and additional service namespaces
  only after their scope is accepted

Keep current examples under `examples/` and module references in POD.
Preserve established `Azure::SDK::*` client names; package splitting must not
silently rename public modules.

## Minimal-dependency guidance for Perl

No extra dependency is required for layout itself.

## Expected deliverables

1. Namespace and distribution naming conventions
2. README template per service package
3. Example template for auth, basic operation, and diagnostics
4. Release/versioning rules across packages

## Perl-specific recommendation

The first release deliberately uses one `Azure-SDK` distribution. Separate
service distributions may reduce dependencies or allow independent releases
later, but require a deliberate compatibility and dependency decision.

## 1. Preserve Current Distribution Conventions

Outcome: the existing packaged SDK remains installable independently of Aspire.

- [x] Use `src/lib/Azure/SDK*`, service POD, and four public examples.
- [x] Provide MakeMaker metadata, an archive allowlist, and isolated installation checks.

Evidence: [publication guide](../guides/publish-to-cpan.md) and
[`Makefile.PL`](../../Makefile.PL). No new release or package build is claimed here.

[Back to roadmap overview](#roadmap-overview)

## 2. Decide Whether Service Distributions Are Needed

Outcome: retain one distribution or define a compatible split from demonstrated need.

- [ ] Measure dependency/cadence costs before choosing independent packages.
- [ ] Specify Core/Identity dependencies, versions, namespace ownership, example/POD templates, and migration.
- [ ] Run clean installation and packaging checks for every accepted distribution; never require generation or Aspire at consumer install time.

Gate: record a no-split decision or prove an installable compatible package graph.
Identity/generation plans are dependencies only if their packages are selected.

[Back to roadmap overview](#roadmap-overview)

## Alternatives And Decisions

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |
| Initial release | Existing single `Azure-SDK` distribution | Split before publication | Avoid unnecessary namespace, dependency, and release churn. |

## Changelog

| Timestamp | Summary |
| --- | --- |
| `2026-12-13 00:16:45 -06:00` | Aligned the package-layout recommendation with Step 2.1: v1 Identity remains under `Azure::SDK::Identity::*` inside `Azure-SDK`. |
