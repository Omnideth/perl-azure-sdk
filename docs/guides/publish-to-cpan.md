# Publish Azure::SDK to CPAN

This guide describes the release path for publishing `Azure::SDK` through PAUSE
using the repository's `ExtUtils::MakeMaker` packaging.

## What Gets Published

The CPAN distribution is named `Azure-SDK` and installs the `Azure::SDK` module
tree from `src/lib/`.

The source repository keeps extra development assets for Aspire, local smoke and
live tests, planning docs, and optional Carton installs. `MANIFEST.SKIP` excludes
those repository-only files from the CPAN tarball. CPAN consumers install from
`Makefile.PL` / generated `META.json` prerequisites, not from
`cpanfile.snapshot`.

Archive creation is OS-neutral in this repo: `Makefile.PL` overrides
MakeMaker's default external `tar` / `gzip` commands and uses Perl's core
`Archive::Tar` and `IO::Compress::Gzip` modules instead. That avoids relying on
Unix tools being present on Windows and also normalizes archive member paths to
forward slashes.

## Prerequisites

- A PAUSE account from <https://pause.perl.org/>.
- Perl 5.42 or newer.
- A usable `make` implementation:
  - Windows Strawberry Perl commonly provides `gmake`.
  - Some Windows installs use `dmake`.
  - Unix-like environments usually use `make`.
- Optional CLI upload support via `CPAN::Uploader` if you do not want to upload
  through the PAUSE web UI.

Never commit PAUSE credentials, API tokens, or a `.pause` file to this
repository.

## Before Each Release

1. Update the distribution version in `src/lib/Azure/SDK.pm`:

   ```perl
   class Azure::SDK 0.002 {
   ```

   For CPAN trial versions that contain an underscore (such as `0.001_001`),
   Perl's `class NAME VERSION` syntax rejects underscores; declare
   `our $VERSION = '0.001_001';` inside `class Azure::SDK { ... }` instead.

2. Add a matching entry at the top of `Changes`:

   ```text
   0.002 2026-07-18
       - Summarize the user-visible changes.
   ```

3. Confirm `Makefile.PL` metadata is ready for the public repo. At minimum,
   review `AUTHOR`, `ABSTRACT`, `LICENSE`, and the `META_MERGE` `resources`
   (homepage, repository, and bugtracker URLs that MetaCPAN links from the
   distribution sidebar). The author/contact is Omnideth
   (`omnideth@gmail.com`); keep the bugtracker resource pointed at the
   [support policy](../../CONTRIBUTING.md#support-and-reports), not GitHub
   issues, until public issue intake opens. A MetaCPAN author profile is
   optional additional discovery, not a replacement for distribution metadata
   or the private [security-reporting route](../../SECURITY.md).

4. Review the landing documentation in `src/lib/Azure/SDK.pod` so its service
   list, authentication notes, and support links match the release. See
   [CPAN Documentation](#cpan-documentation).

5. Install prerequisites from the distribution metadata:

   ```powershell
   cpanm --installdeps .
   ```

   Optional Carton setup has a separate local library; see the
   [testing guide](testing.md#perl-only-setup) before mixing it with direct
   `prove` commands.

6. Run the offline test suite:

   ```powershell
   prove -r -I src\lib tests\unit\ tests\tooling\ tests\smoke\
   ```

   Follow the [testing guide](testing.md) for emulator integrations and the
   [live-Azure matrix](testing.md#live-azure-release-matrix). The
   [release checklist](../initial-release-roadmap.md) owns release-gate status;
   offline tests and packaging checks alone do not prove Azure compatibility.

7. Make sure the working tree is clean except for intentional release changes:

   ```powershell
   git status --short -- . ':!local'
   ```

## CPAN Documentation

MetaCPAN renders POD for modules and promotes root Markdown files under its
Documentation section. Because this repository's root Markdown files
(`README.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`) target
GitHub contributors and document Aspire emulators plus repository-only `docs/`
links, `MANIFEST.SKIP` excludes them from the CPAN tarball. Instead:

- `https://metacpan.org/dist/Azure-SDK` shows the documentation for the main
  module, `Azure::SDK`, plus links to every other documented module.
- `https://metacpan.org/pod/Azure::SDK::Storage::Blobs` (and so on) shows each
  module's own POD.
- `make manifest` renders a plain-text `README` from `src/lib/Azure/SDK.pod`
  so the tarball ships Perl-only documentation and satisfies CPANTS `README`
  checks without duplicating repository-only Markdown.
- `Makefile.PL` writes explicit `META_MERGE` `provides` entries for every `.pm`
  module under `src/lib/` so PAUSE and MetaCPAN index `class ... :isa(...)`
  modules reliably.
- The sidebar's Repository, Issues, and Homepage links come from the
  `resources` block that `Makefile.PL` writes into `META.json`.
- `README` and `Changes` appear as plain links in the sidebar.

The repository follows the common CPAN layout of keeping long-form module
documentation in a `.pod` file next to the `.pm` file:

| File | Role |
| --- | --- |
| `src/lib/Azure/SDK.pm` | Code only; owns the distribution `$VERSION`. |
| `src/lib/Azure/SDK.pod` | Distribution landing page: synopsis, service client index, authentication, support links back to GitHub, and license. |
| `src/lib/Azure/SDK/**/*.pm` | Code plus inline POD reference for each client and model class. |

When a `.pod` file exists, both `perldoc` and MetaCPAN prefer it over POD in the
matching `.pm`. `Makefile.PL` installs `.pod` files alongside modules, and the
release task fails if `Azure/SDK.pod` is missing from the tarball or install.

Preview the rendered landing page locally before release:

```powershell
podchecker src/lib/Azure/SDK.pod
perldoc -F src/lib/Azure/SDK.pod
```

## Build and Test the Distribution

The easiest local release check is the VS Code task `Perl: Build CPAN Release`.
It runs `src/scripts/build-cpan-release.pl`, which performs the full local
release build:

1. Removes stale release artifacts for the current version.
2. Runs `perl Makefile.PL`.
3. Runs the packaged unit tests through the generated Makefile.
4. Generates `README` from `src/lib/Azure/SDK.pod` and regenerates `MANIFEST`
   from `MANIFEST.SKIP`.
5. Runs `disttest` in a temporary release tree.
6. Builds `Azure-SDK-VERSION.tar.gz`.
7. Reads the generated tarball, rejects any entry outside the release
   allowlist (top-level release files including generated `README`,
   `src/lib/Azure/SDK.pm`, `src/lib/Azure/SDK.pod`, nested SDK `.pm`/`.pod`
   files, `tests/unit/*.t`,
   `tests/fixtures/{app-configuration,blob,queue,table}/*`, and
   `examples/*.pl`), validates `META.json` against `CPAN::Meta::Validator`, and
   verifies `META.json` and `META.yml` `provides` cover every `.pm` module in
   the tarball.
8. Extracts the tarball, installs it into an empty temporary `INSTALL_BASE`,
   and loads every packaged module from that library.

For clean-state evidence, run the builder in a directory that contains only
tracked and non-ignored files, such as a fresh clone. A stale root `blib/`,
`Makefile`, `MYMETA*`, or release tree can hide defects. Any stray file in the
build tree is added to `MANIFEST` and then rejected by the allowlist.

To prove that CPAN metadata alone resolves prerequisites, install the tarball
into an empty self-contained library and rerun its packaged tests:

```powershell
cpanm --notest -L $env:TEMP\azure-sdk-empty-lib Azure-SDK-0.002.tar.gz
cpanm --test-only -L $env:TEMP\azure-sdk-empty-lib Azure-SDK-0.002.tar.gz
```

The `CPAN distribution build` job in
[`targeted-integration-tests.yml`](../../.github/workflows/targeted-integration-tests.yml)
repeats the builder and this install on a clean Ubuntu runner.

The task does not upload to PAUSE. It stops with a local tarball ready for
manual inspection and upload.

The same flow can be run manually with the commands below.

Run `Makefile.PL` from the repository root:

```powershell
perl Makefile.PL
```

Then run tests through the generated Makefile. Pick the make command that exists
in your Perl environment:

```powershell
gmake test
```

or:

```powershell
dmake test
```

or:

```powershell
make test
```

The remaining examples use `gmake`; substitute `dmake` or `make` consistently if
that is the make command your Perl environment uses.

Generate the release manifest from the current tree and `MANIFEST.SKIP`:

```powershell
gmake manifest
```

The generated `MANIFEST` is a local release artifact and is ignored by Git.
Review it before building if you changed packaging rules.

Run a distribution test before uploading. This builds a temporary release tree,
installs from the generated metadata, and runs the packaged tests there:

```powershell
gmake disttest
```

## Generate the Release Tarball

After `disttest` passes, build the tarball:

```powershell
gmake dist
```

The output should look like this, with the current version in the filename:

```text
Azure-SDK-0.002.tar.gz
```

Inspect the tarball before uploading:

```powershell
tar -tf Azure-SDK-0.002.tar.gz
```

The tarball should include `Makefile.PL`, `META.json`, `META.yml`, `MANIFEST`,
`MANIFEST.SKIP`, `LICENSE`, generated `README`, `Changes`, `cpanfile`,
`src/lib/...` (`.pm` modules and `.pod` documentation), the packaged unit tests
and fixtures, and `examples/`. It should not include `README.md`,
`CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `local/`, `.git/`,
`.vscode/`, `.devcontainer/`, `artifacts/`, Aspire assets,
`cpanfile.snapshot`, tooling/smoke/integration/live/manual tests, or
`pr-comments.md`.

## Generated Files

Running `perl Makefile.PL`, the release task, or the manual MakeMaker commands
creates local build and release artifacts. These are intentionally ignored by
Git unless noted otherwise.

| File or directory | Created by | Purpose | Commit? |
| --- | --- | --- | --- |
| `Makefile` | `perl Makefile.PL` | Local build recipe generated from `Makefile.PL`; drives `test`, `manifest`, `disttest`, and `dist`. | No |
| `MYMETA.json` / `MYMETA.yml` | `perl Makefile.PL` | Local dependency metadata after configuration. Useful to CPAN clients during local builds, but regenerated on each platform. | No |
| `blib/` | `make test` / `make` | Staging area containing modules copied from `src/lib/` as they would be installed. Tests run against this tree. | No |
| `pm_to_blib`, `pm_to_blib.ts`, `blibdirs.ts` | MakeMaker build steps | MakeMaker bookkeeping that tracks module copies into `blib/`. | No |
| `MANIFEST` | `make manifest` | Generated list of files that will be copied into the CPAN distribution. Review it before release, but regenerate it from `MANIFEST.SKIP`. | No |
| `README` | `make manifest` | Plain-text README rendered from `src/lib/Azure/SDK.pod` for the CPAN distribution. Removed by `make realclean`. | No |
| `META.json` / `META.yml` | `make disttest` / `make dist` | CPAN metadata generated into the release tree from `Makefile.PL`, including dependencies, explicit `provides`, version, license, and install metadata. | No |
| `Azure-SDK-VERSION/` | `make disttest` / `make dist` | Temporary release tree copied from `MANIFEST`. `disttest` builds and tests inside it. | No |
| `Azure-SDK-VERSION.tar` | `make dist` | Intermediate uncompressed tar archive. The release task removes it after creating the `.tar.gz`. | No |
| `Azure-SDK-VERSION.tar.gz` | `make dist` | Final release artifact uploaded to PAUSE after inspection. | No |
| `Changes`, `Makefile.PL`, `MANIFEST.SKIP`, `cpanfile`, `LICENSE`, `src/lib/Azure/SDK.pod` | Authored source files | Source-controlled release inputs used to generate the artifacts above. | Yes |

`carton install` can generate a local `cpanfile.snapshot`, but it is not tracked
and `MANIFEST.SKIP` excludes it from CPAN releases. CPAN consumers should resolve
from `Makefile.PL` / generated `META.json` prerequisites.

## Upload Through the PAUSE Web UI

1. Go to <https://pause.perl.org/> and sign in.
2. Open "Upload a file to CPAN".
3. Choose the generated `Azure-SDK-0.002.tar.gz` file.
4. Submit the upload.
5. Wait for PAUSE indexing email. The first successful upload should grant your
   PAUSE user first-come permissions for the `Azure::SDK` namespace.

## Upload With CPAN::Uploader

Install the uploader if you want a command-line upload path:

```powershell
cpanm CPAN::Uploader
```

Upload the tarball:

```powershell
cpan-upload -u YOUR_PAUSE_ID Azure-SDK-0.002.tar.gz
```

Let the tool prompt for your PAUSE password or token. Do not place credentials
in shell history, committed files, logs, or chat transcripts.

## After Upload

1. Read the PAUSE indexing email carefully.
2. If indexing fails, fix the reported package/version/permission issue and
   upload a new version. Do not re-upload a modified tarball with the same
   version.
3. Check MetaCPAN once indexing completes.
4. Tag the release in Git after the uploaded artifact is accepted:

   ```powershell
   git tag v0.002
   git push origin v0.002
   ```

## Cleaning Generated Files

To remove MakeMaker build output locally:

```powershell
gmake realclean
```

If `realclean` is not available because `Makefile.PL` has not been run, remove
the generated files manually or rerun `perl Makefile.PL` and then `gmake
realclean`. Generated MakeMaker files are ignored by `.gitignore`.
