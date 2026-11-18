# C11-L16 .NET CI for inventory-api: knowledge check answers

1. **b.** In locked mode restore fails if the lock file is out of date (error NU1004), instead of updating anything. That is what makes CI restores reproducible.

2. **c.** `NuGetAuthenticate@1` configures NuGet in the job to authenticate to feeds in the organisation with the pipeline's identity. `UseDotNet@2` installs an SDK, `Cache@2` caches folders, `PublishTestResults@2` publishes results.

3. **401**: the request had no valid credentials; add `NuGetAuthenticate@1` before restore (or a service connection for a feed outside the organisation). **403**: credentials arrived but the identity has no permission on the feed; grant the project's Build Service identity Reader (restore) or Contributor (push). **Unable to load the service index**: the URL is wrong or not reachable from the agent (typo, DNS, firewall or proxy); correct the source in `nuget.config` and test it from the agent.

4. Causes: the test project is not part of the solution that `dotnet test` runs; the tests were filtered out or not discovered; the results file is written elsewhere than the publish pattern; the publish task is missing or skipped; the command swallowed an error. The setting that makes the run fail: `failTaskOnMissingResultsFile: true` on `PublishTestResults@2` (plus a step that fails when fewer than the expected number of tests ran).

5. ```json
   { "sdk": { "version": "10.0.100", "rollForward": "latestFeature" } }
   ```
   `rollForward: disable` would accept only exactly 10.0.100: a machine with 10.0.403 installed would fail with "A compatible .NET SDK was not found".

6. Different SDK version (the formatter rules differ), line endings (CRLF locally versus LF in the repository and `.editorconfig` expecting LF), the `.editorconfig` not being picked up in CI (file not committed or located elsewhere), an analyzer or style rule enabled only in one environment, or files generated in one environment. Fix by pinning the SDK, committing `.editorconfig`, normalising line endings, and running the same command locally.

7. Framework-dependent: only your app, small layers; the runtime comes from the base image, which is rebuilt and patched centrally; the runtime version is a property of the image. Self-contained: bundles the runtime; larger; works without a runtime installed; you own patching because each build carries its own runtime. For container images Brewbase chooses framework-dependent on the ASP.NET base image: smaller, base-image patching, and consistency with C12-L08.

8. ```bash
   VERSION=$(bash scripts/version.sh)
   echo "##vso[task.setvariable variable=Version]$VERSION"
   ```
   Later steps read `$(Version)`. `fetchDepth: 0` fetches the whole history and tags; a shallow clone may not contain the tag, so `git describe` finds nothing and the version falls back to `0.0.0-...`.

9. Seven commits after `v2.3.0`: `2.3.0-7.9f3ab1c` (base, commits ahead, short SHA; the SHA is the one given). On the tagged commit: `2.3.0`.

10. .NET 8 (LTS) and .NET 9 (STS) reached end of support on 2026-11-10, so a pipeline building and shipping .NET 8 produces software on a runtime that no longer receives security patches. "It works" is not the criterion: .NET 10 (LTS) is supported to 2028-11-14, and the upgrade should be planned and tested now (pin the SDK, upgrade the target framework, review analyzer changes), with the work scheduled rather than forced by an incident.

11. Without `succeededOrFailed()` the publish task is skipped when the test step fails, so the failing test would not appear in the Tests tab and engineers would have to read raw logs. `failTaskOnFailedTests: true` makes the publish task itself fail the pipeline when any published test failed, so the result is red even when the test command's own exit code was masked, and the failure is attached to the summary.
