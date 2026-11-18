# C11-LAB16: Fix and finish the inventory-api pipeline

**Tier:** saas-free. **Cost:** free (Azure DevOps free organisation and the self-hosted agent from C11-LAB15; nuget.org, a Nexus NuGet group or the free Azure Artifacts allowance). **Time:** 2 to 3 hours. **Automation:** partial, broken-start (see `lab.yaml`).

## Objective

Start from an inventory-api pipeline that fails. Symptoms: restore fails (a private feed that the pipeline cannot use), then the wrong SDK is selected, and finally zero tests run while the stage is green. Fix the feed authentication, pin the SDK with `global.json`, fix test discovery, then add coverage publishing and an image build. Success: the pipeline summary shows test results and coverage, a planted failing test fails the run, and the image tag matches the pipeline's version.

## Environment and prerequisites

- C11-LAB15 finished: the `BrewbaseLocal` pool with an online agent. The agent image from LAB15 has no .NET SDK: `UseDotNet@2` installs it per run. For the image-build step the agent also needs Docker (or use the `.tar.gz` output path, which does not need a daemon to pull from but does need access to the base image registry).
- Locally: the .NET 10 SDK, `git`, `bash`, network access to nuget.org.
- Lesson C11-L16.

## Steps

1. **Prepare.** `bash setup.sh` creates `~/c11-lab16/inventory-api` with three faults and a deliberately weak pipeline.
2. **See the symptoms locally, in order.** In that folder run `dotnet restore --locked-mode`; read the error. Fix the cause; then `dotnet --version`; read the error. Fix; then `dotnet test` and read what it did (and did not do). Write each symptom, its message and your diagnosis in `NOTES.md`.
3. **Fix the pipeline** (`azure-pipelines.yml`): `UseDotNet@2` with `useGlobalJson: true`; `NuGetAuthenticate@1` before restore (needed whenever `nuget.config` names an Azure Artifacts feed); `Cache@2` keyed on `packages.lock.json`; `dotnet restore --locked-mode`; format check; build; test with `trx` and coverage; `PublishTestResults@2` with `failTaskOnMissingResultsFile: true`; `PublishCodeCoverageResults@2`; a version step; and the container build.
4. **Feed.** Choose one: nuget.org only (no authentication), your Nexus NuGet group (C11-L06; add a credential through `NuGetAuthenticate` or a service connection), or an Azure Artifacts feed in your project (grant the project's Build Service identity Contributor on the feed; create it first). Put the source in `nuget.config`, not in a script.
5. **Push to Azure.** Create a repository in your project, push the folder, and create the pipeline from `azure-pipelines.yml` (as in LAB15). Run it until it is green. Open the **Tests** and **Code Coverage** tabs.
6. **Plant a failure.** Change an assertion in `StockTests.cs` so it fails; push; the run must fail at the publish step and show the failing test. Revert.
7. **Version and image.** Tag a commit `v1.0.0` and push the tag; the run's `Version` is `1.0.0`. On an untagged commit it is `1.0.0-<n>.<sha>`. Confirm the image tag in the `image` artifact matches.
8. **Prove locally.** `bash check.sh` must pass.

`bash solution.sh` applies the reference fixes to the working folder.

## Validation

`bash check.sh` (local). It checks: a compatible SDK is selected; restore `--locked-mode` works; build passes with warnings as errors; at least 6 tests pass and none fail; a coverage report exists; the pipeline file contains `UseDotNet@2`, `NuGetAuthenticate@1`, `Cache@2`, `PublishTestResults@2`, `PublishCodeCoverageResults@2`, `--locked-mode`, `PublishContainer`, `failTaskOnMissingResultsFile: true`, and uses `scripts/version.sh`.

The portal evidence (Tests tab, Coverage tab, failing run, image tag) is yours to capture.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `NU1301: Unable to load the service index` | The feed URL is unreachable from here | Remove or replace the feed in `nuget.config` |
| `401 (Unauthorized)` in the pipeline on an Azure Artifacts feed | No `NuGetAuthenticate@1`, or the build identity has no access to the feed | Add the task; grant the project's Build Service identity Contributor/Reader on the feed |
| `A compatible .NET SDK was not found` | `global.json` pins a version that is not installed and `rollForward` is `disable` | Pin an installed major with `rollForward: latestFeature`, and install it with `UseDotNet@2` |
| `NU1004` with `--locked-mode` | `packages.lock.json` does not match the project | `dotnet restore --force-evaluate`, commit the lock file |
| Test stage green, Tests tab empty | The test project is not in the solution, or no results file | Add it to `InventoryApi.slnx`; `failTaskOnMissingResultsFile: true` |
| `dotnet format` reports changes | Code style differs from `.editorconfig` | Run `dotnet format` and commit |
| File locked or access denied on a reused agent | A previous process holds files | Clean the workspace (`checkout: clean: true`), kill stray `dotnet` processes |
| `PublishContainer` cannot reach the base image registry | The agent has no outbound access to the registry | Allow `mcr.microsoft.com` or mirror the base image |

## Cleanup

```bash
bash cleanup.sh      # local folder
```

Delete the Azure DevOps repository and pipeline in the portal if you no longer need them.

## Stretch goals

- Pack a shared class library with `dotnet pack` and push it to a feed with `NuGetCommand@2` (version from the same script).
- Fail the build when line coverage drops below a threshold you choose (coverlet `--threshold` or a script that reads the Cobertura XML).
- Add `dotnet list package --vulnerable --include-transitive` as a gate.
