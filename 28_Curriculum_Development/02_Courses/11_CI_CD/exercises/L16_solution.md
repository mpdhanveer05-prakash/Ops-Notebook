# C11-L16 .NET CI for inventory-api: reference solution and marking notes

`labs/LAB16_Fix_And_Finish_The_Inventory_Api_Pipeline/solution.sh` applies the reference fixes (removes the private `nuget.config`, restores `global.json` with `rollForward: latestFeature`, restores the solution file that includes the tests, installs the finished `azure-pipelines.yml` and `scripts/version.sh`). On the authoring machine `setup.sh` followed by `check.sh` produced 13 failures and `solution.sh` followed by `check.sh` passed all 14 checks (SDK 10.0.403, 6 tests passed, coverage produced). The Azure DevOps run, feed authentication, container image and package push were not executed.

## The three symptoms

| Order | Message | Stage | Cause | Fix |
|---|---|---|---|---|
| 1 | `Unable to load the service index for source ...` (401 on a real private feed) | Restore | `nuget.config` names a private feed that the agent cannot use | Reachable source; `NuGetAuthenticate@1`; Build Service permission on the feed |
| 2 | `A compatible .NET SDK was not found` | First `dotnet` command | `global.json` pins 9.0.100 with `rollForward: disable` | Pin 10.0.100 with `latestFeature`; `UseDotNet@2` with `useGlobalJson` |
| 3 | None: `dotnet test` exits 0, no `.trx` | Test (green) | Tests project is missing from the solution | Add it; `failTaskOnMissingResultsFile: true`; minimum count step |

## Model minimum-test-count step

```bash
passed=$(grep -ho 'outcome="Passed"' "$RESULTS_DIR"/*.trx 2>/dev/null | wc -l)
echo "tests passed: $passed"
[ "$passed" -ge 6 ] || { echo "##vso[task.logissue type=error]fewer than 6 tests ran"; exit 1; }
```

(Use `find "$RESULTS_DIR" -name '*.trx'` if results are in nested folders.) Demonstrating it: on a scratch branch remove the tests project from `InventoryApi.slnx`; the step must fail.

## Marking notes

- Evidence for each requirement is needed: the three messages with stage names, the failed and fixed runs, the tag run showing `1.0.0`.
- The pipeline must publish with `succeededOrFailed()` and contain `failTaskOnMissingResultsFile: true`; accept either a Nexus group, nuget.org or Azure Artifacts as long as the credentials, permissions and one risk are explained.
- Deduct for credentials in `nuget.config`, a floating SDK (no `global.json`), `--locked-mode` missing in CI, or a version edited by hand.
- A learner who claims the container step or the feed authentication worked must supply the log lines.
