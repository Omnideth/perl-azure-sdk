---
name: AspiredScaffolding
description: "Use this skill when a user wants to scaffold an Aspire-based development harness around a library, SDK, CLI, or non-.NET runtime so emulator-backed integrations can be used as repeatable local testing grounds. Use it for repo layout, script resources, local package feeds, emulator-first test strategy, wiring library code under src/ with tests under tests/, and validating harness behavior through the Aspire CLI with describe and logs output."
---

# AspiredScaffolding

Use this skill when the task is to turn Aspire into a reusable local proving ground for library development rather than only hosting a finished application.

## Use this skill for

- Scaffolding a repository where Aspire drives emulator-backed live tests for a library or SDK.
- Organizing source code under `src/`, harness scripts under a script folder, and repeatable tests under `tests/`.
- Adding non-.NET resources such as Perl, Python, shell, or other script-driven harnesses to an AppHost.
- Wiring environment variables, connection strings, and emulator endpoints from Aspire resources into language-specific test runners.
- Planning emulator-first rollout order so the first supported service validates the shared transport and diagnostics model.
- Documenting local package feed setup when an integration package exists only in a private or unreleased form.

## Do not use this skill for

- Ordinary application hosting where Aspire is only running finished services.
- Broad SDK architecture work that is not tied to a local Aspire harness.
- Full production deployment planning.

## Default workflow

1. Identify the AppHost and keep it at the repo entry point unless there is a concrete reason to hide it.
2. Create a language-specific source root under `src/` and a script root for harness entry points.
3. Create `tests/unit`, `tests/smoke`, `tests/integration`, and `tests/live/azure` so local orchestration and cloud validation remain distinct.
4. Add the language integration package to the AppHost, using a local package feed when the package is unreleased.
5. Fix local package resolution completely: package source path, source mapping, and pinned package version.
6. Add one script resource that can run without the full cloud surface and prints or validates the injected environment.
7. Start the AppHost with the Aspire CLI and validate the script resource through resource state and logs before adding more infrastructure.
8. Add the first emulator-backed service only after the script resource itself is working.
9. Use that first service to prove the shared library core before expanding to more service clients.

## Local package feed guidance

- If an unreleased package must come from disk, use an environment-based dedicated local feed path such as `%HOME%/.nuget/local-feed` in `nuget.config` rather than `~`, because NuGet consumes the XML directly and does not perform shell tilde expansion.
- If `packageSourceMapping` is enabled, adding a local source is not enough; add a mapping entry for the package family.
- Pin preview or dev package versions in the AppHost so the harness is reproducible.

## Harness design guidance

- Treat the script resource as the boundary between Aspire and the library under development.
- Keep the first script resource minimal: load the local library, inspect the injected environment, and exit cleanly.
- Add emulator-backed resources in the smallest useful order, usually storage first, then more stateful services.
- Prefer environment-variable injection and Aspire references over hard-coded ports or connection details.
- When a script depends on a local source tree, pass a path through an environment variable and resolve it relative to the script directory when it is not absolute.

## Aspire CLI validation loop

Use the Aspire CLI to validate actual harness behavior instead of assuming that an AppHost edit worked.

1. Start or restart the AppHost with `aspire start --apphost <apphost-project> --isolated`.
2. Inspect the resource state with `aspire describe --apphost <apphost-project>`.
3. Pull the script-resource logs with `aspire logs <resource-name> --apphost <apphost-project>`.
4. Confirm that the logs show the expected environment-driven configuration, resolved paths, and presence-only endpoint or credential markers without printing raw secrets.
5. Do not add more emulator resources until the script output matches expectations.

For a harness like `perl-live-harness`, the first successful log inspection should show the injected test mode, test suite, configured SDK path, resolved SDK path, and the currently available Azure connection variables.

## Expected outputs

- A project AppHost that can restore and start.
- A source tree with a clear library namespace.
- A script entry point that Aspire can execute.
- Unit, smoke, and live test folders that match the intended development loop.
- Documentation for local package feeds and preview-package pinning.

## Validation order

1. Validate package restore inputs.
2. Validate the AppHost file for syntax or symbol issues.
3. Validate the script entry point with the language runtime directly.
4. Validate the same behavior through the Aspire CLI with `aspire start`, `aspire describe`, and `aspire logs`.
5. Validate a smoke test before attempting a full live test run.