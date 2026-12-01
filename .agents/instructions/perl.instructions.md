---
applyTo: "**/*.pl,**/*.pm,**/*.pod,**/cpanfile"
---

# Perl instructions

These instructions apply to Perl source files, module files, POD documents, and `cpanfile`.

## Baseline compatibility

- Support only **64-bit Perl distributions**.
- Target **Perl 5.42.x and newer** for supported runtimes and dependencies.
- Treat **Perl 5.36** as the source-language floor because its feature bundle enables signatures, `isa`, strict behavior, and warnings while disabling problematic legacy features such as indirect object syntax and multidimensional hash-key emulation.
- Do not introduce compatibility workarounds for Perl versions older than 5.42 unless they are explicitly needed for tooling that does not execute project code.

## Default source style

- Default to:

  ```perl
  use v5.36;
  ```

- Do **not** write separate `use strict;` or `use warnings;` lines in new files; `use v5.36;` provides the intended strictness and warnings baseline.
- Prefer lexical variables, lexical filehandles, three-argument `open`, and explicit returns where they improve readability.
- Prefer small, named helper subs over long, deeply nested blocks.
- Prefer clear data flow over clever Perl tricks.
- Use strict, predictable code even when Perl allows looser forms.

## Version-change posture

- Keep code compatible with the breaking and incompatible changes introduced in Perl 5.36, 5.38, 5.40, and 5.42.
- Avoid patterns called out by those releases, including:
  - physically empty `sort`
  - implicit use of `@_` inside signatured subs
  - relying on `readline()` to clear stream error or EOF flags
  - control flow out of `defer` or `finally`
  - repeated or downgraded `use VERSION` declarations
  - `reset EXPR` behavior that assumes magic is not applied
  - calling `import`/`unimport` with arguments on unknown packages
  - `return` followed by indirect-object syntax
  - bareword filehandle behavior under `no feature "bareword_filehandles"`
  - `goto` into inner scopes
  - debugger visibility of enclosing lexical functions without `eval EXPR`
- Prefer spelling out intent over relying on historical parser quirks.

## Modern Perl guidance

- Favor readable, modern Perl over historical idioms.
- Prefer:
  - named methods and helper subs
  - stable subroutine signatures
  - composition over inheritance
  - small modules with focused responsibilities
- Avoid:
  - indirect object syntax
  - bareword filehandles
  - symbolic references
  - `given`/`when`
  - smartmatch
  - source filters
  - unnecessary prototypes
  - magic one-liners in library code

## Subroutines and signatures

- Prefer stable subroutine signatures for new code:

  ```perl
  sub fetch_resource ($client, $resource_id) {
      ...
  }
  ```

- Do not mix signatures with implicit legacy argument access:
  - avoid `@_` inside signatured subs
  - avoid `shift` or `pop` without an explicit argument inside signatured subs
  - prefer defaults and named values expressed directly in the signature or at the call boundary
- Prefer consistency within a file over mixing multiple calling conventions.

## Object-oriented code

- Prefer trying Perl's core `class` feature for new OO code when it keeps the design clearer than package-and-bless boilerplate.
- Use the Perl 5.42-era class feature deliberately:

  ```perl
  use v5.36;
  use feature 'class';
  no warnings 'experimental::class';

  class Azure::SDK::Example {
      field $name :reader :writer :param;

      method describe () {
          return "example $name";
      }
  }
  ```

- Prefer core class features such as `field`, `method`, `ADJUST`, `:param`, `:reader`, `:writer`, `__CLASS__`, and lexical `my method` where they improve encapsulation.
- Keep class-feature usage localized and easy to refactor while the feature remains experimental.
- Use classic package/bless OO when it better matches existing code or avoids unnecessary churn.
- Avoid class frameworks unless they clearly reduce complexity more than they add.
- Do **not** reach for `Moose`, `Moo`, `Mouse`, or `Object::Pad` by default.
- If a class framework is proposed, justify it in terms of:
  - boilerplate reduction that cannot be achieved simply
  - correctness benefits
  - maintainability
  - compatibility with the Perl 5.42+ support target

## API design

- Prefer stable, explicit public APIs.
- Prefer named arguments for constructors and complex methods.
- Validate inputs at boundaries.
- Use `Carp` (`croak`, `confess`) for caller-facing errors instead of vague `die` messages.
- Do not swallow errors silently.
- Keep return-value conventions consistent within a module.

## Dependency policy

- Keep dependencies **minimal and intentional**.
- Prefer core modules first when they are good enough.
- Good default core choices include:
  - `Carp`
  - `Exporter`
  - `Scalar::Util`
  - `List::Util`
  - `Time::HiRes`
  - `JSON::PP`
  - `HTTP::Tiny`
  - `File::Temp`
  - `parent`
- Add a non-core dependency only when it provides meaningful value that would be error-prone or expensive to reimplement.
- Prefer **small, focused dependencies** over large frameworks.
- Keep test-only dependencies out of runtime dependencies.

## Suggested dependency stance

- Favor core Perl for:
  - basic HTTP
  - JSON
  - filesystem work
  - argument handling
  - simple OO
- Accept narrowly scoped dependencies when they solve hard problems well, especially:
  - TLS and HTTPS edge cases
  - cryptography
  - standards-heavy protocol handling
- Avoid speculative dependencies "for future flexibility".

## Module layout and packages

- Keep one primary package per `.pm` file unless there is a strong reason otherwise.
- Match package names to file paths.
- Keep imports explicit and minimal.
- Export nothing by default unless the module is intentionally an exporter-style utility.
- Prefer methods or explicitly named functions over broad export surfaces.

## Scripts (`.pl`)

- Include a shebang when appropriate for executable scripts:

  ```perl
  #!/usr/bin/env perl
  ```

- Keep scripts thin; move reusable logic into modules under `lib/`.
- Parse configuration explicitly and fail with actionable messages.
- Avoid burying business logic directly in entrypoint scripts.

## `cpanfile`

- Declare the supported Perl version explicitly:

  ```perl
  requires 'perl', '5.042000';
  ```

- Separate runtime and test dependencies with `on test => sub { ... }` when appropriate.
- Pin versions only when compatibility or behavior requires it.
- Do not add optional dependencies casually; explain why they are needed.

## Documentation and POD

- Use **POD**, not Markdown, for Perl module and Perl document reference material.
- For `.pod` files and module POD, prefer:

  ```pod
  =encoding utf8

  =head1 NAME

  Module::Name - Short description
  ```

- Use conventional sections when they fit:
  - `NAME`
  - `SYNOPSIS`
  - `DESCRIPTION`
  - `METHODS` or `FUNCTIONS`
  - `CONFIGURATION`
  - `ERRORS`
  - `RETURN VALUE`
  - `SEE ALSO`
- Follow normal POD formatting:
  - `C<>` for code and literals
  - `L<>` for links and cross-references
  - short, meaningful examples
- Prefer American English for consistency.
- Write documentation in the present tense and lead with the recommended/common path first.
- Keep examples realistic; do not use placeholder-heavy examples when a concrete one is clearer.

## Style for examples

- Example variable names should be meaningful.
- Show the preferred approach before alternative or legacy approaches.
- Keep examples compatible with the supported Perl baseline.

## Formatting guidance

- Prefer moderate line lengths and readable wrapping.
- Keep indentation consistent within a file.
- Use blank lines to separate conceptual units.
- Do not align code with excessive horizontal whitespace just for visual effects.

## When in doubt

Choose the option that is:

1. easier to read on 64-bit Perl 5.42+
2. easier to test
3. lower dependency
4. less magical
5. closer to standard Perl and CPAN conventions
