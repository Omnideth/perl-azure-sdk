---
applyTo: "**/*.t"
---

# Perl testing instructions

These instructions apply to Perl test files.

## Baseline compatibility

- Tests must support **64-bit Perl 5.42.x and newer**.
- Keep test code compatible with the runtime compatibility target, not just the latest local Perl.
- Do not add skips or compatibility branches for older Perl versions unless they are for tooling that does not execute project code.

## Default testing framework

- Prefer **`Test::More` as the default testing framework**.
- Reasoning:
  - it is familiar and widely available
  - it keeps dependencies minimal
  - it is a strong default for Perl 5.42+
  - modern `Test::More` sits on the newer Test2 ecosystem, so it remains a modern baseline without forcing a larger test dependency surface

## When `Test2` is appropriate

- Use `Test2::V0` or other Test2 tools only when they provide a clear benefit that `Test::More` does not cover cleanly.
- Good reasons to use Test2 include:
  - richer object and structure comparisons
  - event-level or tool-level testing
  - custom testing tools/plugins
  - clearer expressive power for complex assertions
- If a test file uses Test2, keep it intentional and keep the dependency in the **test-only** section of `cpanfile`.
- Do not mix `Test::More` and `Test2::V0` styles casually within the same file.

## Standard test preamble

- Prefer a simple, explicit preamble such as:

  ```perl
  use v5.36;

  use Test::More;
  use lib 'lib';
  ```

- Do **not** write separate `use strict;` or `use warnings;` lines in new tests; `use v5.36;` provides the intended strictness and warnings baseline.
- Add only the imports a test file actually uses.
- Use `FindBin` or explicit `lib` handling only when needed.

## Test structure

- Keep one test file focused on one module, feature, or behavior cluster.
- Use `subtest` to group related scenarios.
- Prefer `done_testing` unless a fixed plan adds real clarity.
- Keep tests deterministic and easy to diagnose.

## Assertion guidance

- Prefer precise assertions over vague truthy checks.
- Use:
  - `is`
  - `is_deeply`
  - `like`
  - `unlike`
  - `ok`
  - `cmp_ok`
  - `subtest`
- Prefer checking user-visible behavior over internal implementation details.
- Avoid brittle assertions tied to formatting or incidental internals unless that formatting is itself part of the contract.

## Error and exception testing

- Prefer stable `try`/`catch` syntax when it keeps exception tests readable.
- A plain `eval` pattern is still acceptable for very small exception tests when it is clearer or avoids extra dependencies.
- Add a dedicated exception-testing dependency only when exception assertions are common enough to justify it.
- Error assertions should verify meaningful behavior:
  - the operation failed
  - the failure message is actionable
  - partial side effects are controlled

## Fixtures and environment control

- Keep tests self-contained.
- Prefer core helpers such as:
  - `File::Temp`
  - `JSON::PP`
  - `Time::HiRes`
- Use `local %ENV` or localized environment changes when configuration must be changed for a test.
- Clean up temporary files and directories automatically where possible.

## External systems

- Unit tests should not depend on the network, live cloud resources, wall-clock sleeps, or machine-local assumptions.
- If a test truly requires external prerequisites:
  - isolate it clearly
  - skip it when prerequisites are unavailable
  - document what enables it
- Prefer small integration tests over large, environment-sensitive test scripts.

## Skips, TODOs, and compatibility

- Use `SKIP:` blocks for missing prerequisites or unsupported environments.
- Use `TODO:` only for known temporary gaps that still provide useful signal.
- Make the reason for a skip or TODO explicit and actionable.

## Naming and readability

- Test names should describe behavior, not implementation trivia.
- Keep assertion messages short and specific.
- Use meaningful variable names in tests; test code is documentation too.
- Do not compress many unrelated checks into one large assertion block.

## Test file organization

- Prefer:
  - setup
  - act
  - assert
- Keep helper subs near the bottom of the test file unless early placement makes the file easier to read.
- If helper logic becomes substantial or shared across files, move it into a test helper module rather than duplicating it.
- Use stable signatures in test helpers when they improve clarity, and do not inspect `@_` inside signatured helper subs.

## Dependency policy for tests

- Default to core or near-core testing tools.
- Start with `Test::More`.
- Reach for `Test2::V0` first when richer test semantics are justified.
- Avoid piling on many specialized test dependencies unless they clearly pay for themselves.

## Current recommendation for this repository

- **Default:** `Test::More`
- **Escalate to:** `Test2::V0` when richer assertions or testing-tool internals justify it

This matches the project's preference for minimal dependencies while still acknowledging that modern Perl projects, such as `perl-opentelemetry-sdk`, successfully use Test2 when they need its broader testing surface.

## When in doubt

Choose the test approach that is:

1. compatible with 64-bit Perl 5.42+
2. easy to read
3. low dependency
4. deterministic
5. focused on observable behavior
