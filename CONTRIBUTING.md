# Contributing

This is a community-maintained SDK, not an official Microsoft Azure SDK.
Contributions follow the [Code of Conduct](CODE_OF_CONDUCT.md). The
[public roadmap](docs/plans/perl-azure-sdk-roadmap.md) describes the current scope;
the [release checklist](docs/initial-release-roadmap.md) owns release gates.

## Support And Reports

GitHub issue intake is not open yet. There are no defect or service-request
templates, and contributors do not need an issue number to submit a focused
pull request. Do not open an issue to request a new service.

For a reproducible, non-security defect or a contribution-scope question,
contact [Omnideth](mailto:omnideth@gmail.com). Include the SDK version or commit,
64-bit Perl version, operating system, affected client, expected and actual
behavior, and a minimal reproduction with synthetic data. Remove connection
strings, keys, SAS query strings, tokens, and private payloads from all output.
Use the [security policy](SECURITY.md) for suspected vulnerabilities instead.

Support and reviews are best effort, with no response-time or compatibility
guarantee. Before 1.0, APIs can change; breaking changes must still be documented
in [Changes](Changes). New services remain outside the first-release scope.
Issue templates and public intake can be added when triage capacity exists.

## Environment And Paths

Use 64-bit Perl 5.42 or newer and a CPAN client. From the repository root:

```powershell
perl -v
cpanm --installdeps .
```

The Perl-only development path does not need .NET, Aspire, Docker, Node.js,
VS Code, or C# Dev Kit. Optional Carton setup and integration prerequisites are
in the [testing guide](docs/guides/testing.md). [Node.js](https://nodejs.org/)
20.10+ (22 LTS recommended) is only required when developing or running Copilot
Canvas extensions under `.github/extensions/` or regenerating standalone roadmap
HTML (`node .github/extensions/auth-roadmap-canvas/build-standalone.mjs`).

| Path | Responsibility |
| --- | --- |
| [src/lib/](src/lib) | SDK modules and POD reference documentation |
| [examples/](examples) | Runnable public-client examples |
| [tests/unit/](tests/unit) | Offline SDK tests shipped in the CPAN distribution |
| [tests/fixtures/](tests/fixtures) | Sanitized local protocol fixtures |
| [tests/tooling/](tests/tooling) and [tests/smoke/](tests/smoke) | Repository tooling and harness checks |
| [tests/integration/](tests/integration) | Perl behavior tests run through Aspire |
| [tests/aspire/](tests/aspire) | .NET lifecycle and integration-test projects |
| [apphosts/](apphosts) | Service-scoped Aspire resource graphs |
| [.github/extensions/](.github/extensions) | Optional Copilot SDK Canvas extensions (Node.js 20.10+) |
| [docs/](docs) | Guides, release gates, and implementation plans |

## Focused Validation

Run the smallest relevant test first, then the affected layer:

```powershell
prove -v -I src\lib tests\unit\storage-blobs-protocol.t
prove -r -I src\lib tests\unit\ tests\tooling\ tests\smoke\
podchecker src\lib\Azure\SDK.pod
```

For emulator-backed behavior, install the .NET SDK and container prerequisites
from the [testing guide](docs/guides/testing.md#aspire-integration-setup-and-tests),
then run the owning project, for example:

```powershell
dotnet test tests\aspire\Storage.Blobs.Tests\Storage.Blobs.Tests.csproj
```

Perl tests own SDK assertions. xUnit owns AppHost startup, explicit resource
execution, bounded redacted failure output, and disposal. Update both sides of
an affected integration boundary; add new service projects to the solution and
[CI matrix](.github/workflows/targeted-integration-tests.yml).

Service dependencies, dynamic endpoints, credentials, and connection data must
remain Aspire-managed. Use `WithReference(...)`; do not launch separate
emulator containers, hard-code ports or connection strings, or inject a live
credential into ordinary unit or emulator tests. Normal `dotnet test` runs stay
emulator-only. Live Azure tests are opt-in, manual, destructive, and billable:
follow the [live testing runbook](docs/guides/testing.md#live-azure-tests), use
disposable resources and secret parameters, and verify cleanup. Emulator
success alone does not establish Azure compatibility.

Packaging changes must pass the
[distribution build and isolated installation checks](docs/guides/publish-to-cpan.md#build-and-test-the-distribution).
Do not upload to PAUSE or change release versions as part of an unrelated PR.

## Style And Compatibility

- Follow neighboring code, indentation, and naming. Keep changes focused.
- New Perl code uses `use v5.36;` as its source-language baseline, stable
  signatures, lexical variables, and explicit boundary validation. The supported
  runtime remains 64-bit Perl 5.42+ because the SDK uses core `class` features.
- Prefer small, focused classes and minimal, intentional dependencies. Do not
  add a framework or older-Perl workaround without a demonstrated need.
- Use `Test::More` by default. Add focused regression cases for changed
  behavior; do not duplicate assertions across Perl and xUnit.
- Keep public API references in POD and contributor guidance in Markdown.
  Update examples, authentication claims, and [Changes](Changes) when behavior
  changes. Never claim Microsoft SDK parity without evidence.
- Preserve TLS verification, bounded parsing, credential redaction, and explicit
  failure reporting. Fixtures must not contain real account data or credentials.

## Pull Requests

Describe the problem, the chosen scope, user-visible behavior changes, and
limitations. List exact validation commands and results, including checks not
run and why. Include regression coverage and directly related documentation;
avoid unrelated refactors, generated build output, and dependency-lock churn.

Small fixes and documentation improvements fit the current release track.
Discuss new dependencies, API redesigns, or post-release services by email
before implementing them. Review is best effort; a pull request does not
guarantee acceptance or a release date.

The SDK uses the [MIT License](LICENSE). Contributions are provided under that
license; the adopted [Code of Conduct](CODE_OF_CONDUCT.md#attribution) retains
its upstream attribution.
