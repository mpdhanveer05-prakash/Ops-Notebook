---
id: C11-L16
course: C11
module: C11-M5
title: .NET CI for inventory-api
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L15, C12-L08]
environment: saas-free
cost: "Free (Azure DevOps free organisation, self-hosted agent, Nexus NuGet feed or the free Azure Artifacts allowance)."
tools: ["Azure DevOps Services", "Azure Pipelines self-hosted agent (C11-LAB15)", ".NET 10 SDK", "xUnit and coverlet", "git, bash"]
diagrams: []
labs: [C11-LAB16]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# .NET CI for inventory-api

## 1. Lesson introduction

The Brewbase `inventory-api` is a small ASP.NET Core service. On the developer's laptop `dotnet test` works. In the new Azure Pipelines project, the first run fails at restore with an authentication error. After somebody patches that, the build complains it cannot find the SDK it needs. After that, the build, test and publish stages are all green, and a colleague notices that the Tests tab is empty: the stage that was supposed to guard quality has been running no tests at all.

These are three different classes of problem (feeds and credentials, toolchain versions, test discovery), and each is typical of .NET CI. In this lesson you build the pipeline the right way: a pinned SDK, a locked and cached restore, analyzers and formatting as gates, test results and coverage published into the run summary, a versioned container image built without a Dockerfile, and a version derived from Git tags. Then you learn to diagnose the failures above quickly.

**The problem this lesson solves:** a .NET pipeline that is reproducible, that fails loudly when it should, and whose failures you can diagnose from the message.

## 2. Prerequisites

- C11-L15: Azure Pipelines YAML, tasks and scripts, self-hosted agent, variables.
- C12-L08: building a .NET API into a container image (multi-stage Dockerfile); here you meet the alternative that needs no Dockerfile.
- C11-L04: lock files and pinned toolchains as ideas; C11-L05: why a green run with no tests is a failure.
- Basic C#/.NET CLI: `dotnet build`, `dotnet test`, project and solution files.
- Locally: the .NET 10 SDK (to run the lab's local check).

**Self-check:**

1. What does a lock file protect you from? (A restore that silently picks newer dependency versions than the ones you tested.)
2. HTTP 401 versus 403 from a package feed? (401: not authenticated, credentials missing or wrong; 403: authenticated, but not allowed.)
3. Why derive a build's version from a Git tag rather than from a manually edited file? (One source of truth that cannot be forgotten or edited inconsistently; each build is traceable to a commit.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build, test and package a .NET service with locked NuGet restore, analyzers and formatting checks.
2. Publish test results and code coverage to the pipeline summary.
3. Produce a versioned container image with `dotnet publish` container support or a Dockerfile, and a NuGet package to a feed.
4. Diagnose restore, SDK-version and test-discovery failures in a .NET pipeline.

## 4. Conceptual explanation

### 4.1 Pin the SDK: global.json and UseDotNet

The **.NET SDK** (compiler, CLI, build targets) and the **runtime** are separate. A project targets a framework (`net10.0`); the SDK builds it. Different SDK versions can produce different results, so the pipeline must say which one it uses.

`global.json` at the repository root pins the SDK for every `dotnet` command run under that folder:

```json
{
  "sdk": {
    "version": "10.0.100",
    "rollForward": "latestFeature"
  }
}
```

`version` is the minimum; `rollForward` says how far a newer installed SDK may be used instead. `latestFeature` accepts a newer feature band and patch of the same major and minor (10.0.1xx to 10.0.4xx, for instance), which lets security patches in without editing the file; `disable` demands exactly that version. If no installed SDK matches, every `dotnet` command stops with a message that a compatible SDK was not found and points to the SDK-resolution help: the symptom you will meet in the lab.

On a self-hosted agent the SDK may not be installed or may be a different one. The **`UseDotNet@2`** task installs an SDK for the run:

```yaml
- task: UseDotNet@2
  inputs:
    useGlobalJson: true
```

With `useGlobalJson: true` the task reads the pinned version from `global.json`. Order matters: install the SDK **before** any `dotnet` step.

**Support policy.** .NET has long-term support (LTS) releases, supported for three years, and standard-term support (STS) releases, supported for two years (even and odd major versions respectively). As checked on 2026-11-17 on Microsoft's support-policy page: .NET 8 (LTS) and .NET 9 (STS) reach end of support on 2026-11-10 (already past); **.NET 10 (LTS) is supported until 2028-11-14**; .NET 11 (STS) was released on 2026-11-10 and is supported until 2028-11-14. Brewbase targets .NET 10 because it is the LTS in its active phase. A pipeline that still builds .NET 8 is building on an unsupported runtime: plan the upgrade as a task, not as a surprise.

### 4.2 Restore: locked mode, caching and feeds

`dotnet restore` downloads the NuGet packages the projects reference from the **feeds** listed in `nuget.config`.

**Lock files.** With `RestorePackagesWithLockFile` set to true (the lab does it in `Directory.Build.props`), restore writes `packages.lock.json` next to each project, recording every direct and transitive package version (and a content hash). In CI you run:

```bash
dotnet restore --locked-mode
```

In locked mode restore **fails** if the lock file does not match the resolved dependencies (for example, someone changed a package version but did not regenerate the lock file) instead of silently updating. Developers regenerate with `dotnet restore --force-evaluate` and commit the result in the same pull request that changes the dependency.

**Caching.** Downloading hundreds of packages every run is slow. The **`Cache@2`** task stores and restores a folder keyed on a hash of the lock files:

```yaml
variables:
  NUGET_PACKAGES: $(Pipeline.Workspace)/.nuget/packages
steps:
  - task: Cache@2
    inputs:
      key: 'nuget | "$(Agent.OS)" | **/packages.lock.json,!**/bin/**,!**/obj/**'
      restoreKeys: |
        nuget | "$(Agent.OS)"
      path: $(NUGET_PACKAGES)
```

The environment variable `NUGET_PACKAGES` moves the package cache folder to a place the Cache task can save. If the key matches (lock files unchanged) the folder is restored before `dotnet restore`, which then finds nothing to download. `restoreKeys` falls back to the most recent partial match. (On a long-lived self-hosted agent the machine's own package cache already acts as a cache, and Cache@2 mostly helps hosted or disposable agents. Measure before adding complexity: C11-L26.)

**Feeds and `nuget.config`.** Public packages come from nuget.org. Teams add **private feeds** for internal packages and as a controlled proxy for public ones: **Azure Artifacts** (a feed in the project; a free storage allowance applies, check the current limits) or the **Nexus** NuGet group from C11-L06. The sources live in `nuget.config`:

```xml
<configuration>
  <packageSources>
    <clear />
    <add key="brewbase" value="https://pkgs.dev.azure.com/<org>/_packaging/brewbase/nuget/v3/index.json" />
  </packageSources>
</configuration>
```

`<clear />` removes inherited sources, so the file alone defines where packages come from (a security property: no surprise sources). Never put credentials in `nuget.config` in the repository.

**Authentication in the pipeline.** A private Azure Artifacts feed needs credentials. The **`NuGetAuthenticate@1`** task, run before restore, configures NuGet in the job to use the pipeline's identity (the project's *Build Service* account) for feeds in the same organisation, and can use service connections for external feeds. Two things must both be true: the task is present, and the identity has permission on the feed (Reader to restore; Contributor to push). The failures:

- **401 Unauthorized**: no credentials reached NuGet (task missing, task after restore, or the feed is in another organisation without a connection).
- **403 Forbidden**: credentials arrived, but the identity lacks permission on the feed (grant the Build Service identity Reader or Contributor on the feed).
- **Unable to load the service index**: the URL is wrong or unreachable from the agent (DNS, firewall, proxy, a typo in the feed name).

### 4.3 Build with analyzers, format check, tests and coverage

**Warnings as errors and analyzers.** `Directory.Build.props` applies settings to every project:

```xml
<Project>
  <PropertyGroup>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <RestorePackagesWithLockFile>true</RestorePackagesWithLockFile>
    <AnalysisLevel>latest-recommended</AnalysisLevel>
    <EnforceCodeStyleInBuild>true</EnforceCodeStyleInBuild>
  </PropertyGroup>
</Project>
```

The .NET SDK ships **Roslyn analyzers** that flag bugs and style issues at build time; with `TreatWarningsAsErrors` they stop the build. A rule that does not suit a project (for instance method names with underscores in tests) is turned off precisely in `.editorconfig` (`dotnet_diagnostic.CA1707.severity = none` under a `[tests/**/*.cs]` section) rather than globally. Be aware that turning on warnings-as-errors with a newer SDK can break the build when the SDK adds a rule: pinning the SDK (4.1) is what keeps that under your control.

**Formatting.** `dotnet format --verify-no-changes` checks the code against `.editorconfig` and exits non-zero if formatting would change anything. It is a gate, not a fixer, in CI: developers run `dotnet format` locally. Run it after restore, with `--no-restore`.

**Tests.** `dotnet test` builds (unless `--no-build`) and runs tests through a test platform; for xUnit the test project references `Microsoft.NET.Test.Sdk`, `xunit` and `xunit.runner.visualstudio`. Results are written by a **logger**: `--logger "trx;LogFileName=results.trx"` produces a **TRX** file (Visual Studio test results XML), the format the Azure task understands. Code coverage comes from **coverlet**: the template test project already references `coverlet.collector`, enabled with `--collect:"XPlat Code Coverage"`, which writes a `coverage.cobertura.xml` under the results directory (inside a GUID-named folder, hence the `**` in the search pattern).

```bash
dotnet test -c Release --no-build \
  --logger "trx;LogFileName=results.trx" \
  --collect:"XPlat Code Coverage" \
  --results-directory "$AGENT_TEMPDIRECTORY/results"
```

**Publishing results to the run summary.**

```yaml
- task: PublishTestResults@2
  condition: succeededOrFailed()
  inputs:
    testResultsFormat: VSTest
    testResultsFiles: '**/*.trx'
    searchFolder: $(Agent.TempDirectory)/results
    failTaskOnFailedTests: true
    failTaskOnMissingResultsFile: true

- task: PublishCodeCoverageResults@2
  condition: succeededOrFailed()
  inputs:
    summaryFileLocation: $(Agent.TempDirectory)/results/**/coverage.cobertura.xml
```

`condition: succeededOrFailed()` makes sure results are published when tests fail (otherwise the failing test would not be visible). **`failTaskOnMissingResultsFile: true`** is the guard against the empty green run: if no TRX file exists the task fails the pipeline. Without it, "no tests were discovered" passes silently. `testResultsFormat: VSTest` is the format value for TRX files in this task.

### 4.4 Publishing: framework-dependent, self-contained and containers

`dotnet publish` produces the deployable output.

- **Framework-dependent** (default): small output; requires the matching .NET runtime on the machine (or in the container base image). Preferred for containers, where the base image supplies the runtime and is patched centrally.
- **Self-contained**: bundles the runtime (`--self-contained -r linux-x64`); larger, runs on machines without .NET, but you own runtime patching because the runtime travels with each build.

**Containers without a Dockerfile.** The SDK can build an OCI image for a web project directly:

```bash
dotnet publish src/InventoryApi -c Release \
  -t:PublishContainer \
  -p:ContainerRepository=brewbase/inventory-api \
  -p:ContainerImageTags="1.4.2" \
  -p:ContainerArchiveOutputPath=./inventory-api-1.4.2.tar.gz
```

The SDK picks a Microsoft base image for the framework version (the ASP.NET runtime image), layers the published output on it and either pushes to a registry, loads into the local Docker daemon, or (with `ContainerArchiveOutputPath`) writes an archive. It needs access to the base image's registry, but not a Docker daemon, which makes it convenient on agents without Docker. Tags are given in `ContainerImageTags` (semicolon-separated for several). Trade-offs against C12-L08's multi-stage Dockerfile: less to write and maintain, sensible defaults (a non-root user in recent SDKs, check the behaviour for your base image), but less control over unusual needs (extra OS packages, custom entrypoints). Use the Dockerfile when you need that control; the pipeline then runs `docker build` instead.

**NuGet packages.** A shared library project is packed with `dotnet pack -c Release -p:Version=$(Version)` and pushed to the feed (`NuGetCommand@2` with `command: push`, or `dotnet nuget push` after `NuGetAuthenticate@1`). The version of a published package is immutable on most feeds: you cannot republish `1.4.2` with different content, which is exactly why the version must come from a single trusted source.

### 4.5 Versioning from Git tags

Instead of editing a version in a file, the pipeline derives it from tags (semantic versioning, C09): a commit tagged `v1.4.2` is version `1.4.2`; a commit after the tag is `1.4.2-<commits since>.<short sha>`. The lab's `scripts/version.sh`:

```bash
tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)
sha=$(git rev-parse --short HEAD)
if [ -z "$tag" ]; then echo "0.0.0-$(git rev-list --count HEAD).$sha"; exit 0; fi
base=${tag#v}; ahead=$(git rev-list --count "$tag..HEAD")
if [ "$ahead" -eq 0 ]; then echo "$base"; else echo "$base-$ahead.$sha"; fi
```

It needs **full history and tags**, so the checkout step uses `fetchDepth: 0` (shallow clones would not find the tag). The pipeline then exports the value as a pipeline variable with the logging command `##vso[task.setvariable variable=Version]<value>`, which later steps read as `$(Version)`. The result contains no `+`, because the version is used as a container image tag. The same value names the image, the pipeline artifact and the NuGet package, so "which commit is this image?" has an answer.

## 5. Architecture and working principles

### 5.1 The pipeline end to end

```text
checkout (full history, tags)
  -> UseDotNet (SDK from global.json)
  -> NuGetAuthenticate (feed credentials for this job)
  -> Cache (packages keyed on lock files)
  -> restore --locked-mode  -> format --verify-no-changes -> build (analyzers, warnings are errors)
  -> test (TRX + coverage)  -> PublishTestResults (fails on failures AND on missing results) -> PublishCodeCoverageResults
  -> version from tags      -> publish container image (tag = version) -> publish pipeline artifact
```

Each stage is a gate with a distinct meaning, and each fails with a distinct message, which is the point: when something goes red, the stage name already tells you which of the three problem classes you are in.

### 5.2 Where each class of failure shows

| Class | Stage that fails | Typical message | Underlying cause |
|---|---|---|---|
| Credentials and feeds | Restore | `401 (Unauthorized)`, `403`, `Unable to load the service index` | Missing `NuGetAuthenticate`, missing permission, wrong or unreachable URL |
| Toolchain | Any `dotnet` step, or the first one | `A compatible .NET SDK was not found` | `global.json` pins a version the agent lacks; `UseDotNet` missing or after the step |
| Locked restore | Restore | `NU1004` (lock file out of date) | Dependency changed without regenerating the lock file |
| Test discovery | Test or Publish results | Empty Tests tab; "no test is available"; **or no error at all** | Test project not in the solution, missing `Microsoft.NET.Test.Sdk` or a filter that excludes all tests |
| Environment | Build/Test | `The process cannot access the file ... because it is being used by another process`, `Permission denied` | A previous run's process still holds files on a reused agent; work directory owned by another user |

### 5.3 Self-hosted agent hygiene for .NET

A self-hosted agent keeps state between runs: NuGet caches, the `obj` and `bin` folders in a reused workspace, leftover `dotnet` build servers (MSBuild node reuse and the compiler server stay alive after a build to speed up the next one). Consequences and controls: use `checkout: self` with `clean: true` or clean `bin` and `obj`; pass `-nodeReuse:false` or `--disable-build-servers` on agents that run untrusted or parallel builds; keep one workspace per agent job; and keep the agent user's permissions limited. File-locking errors on Windows agents are usually a lingering build server or antivirus scanning the output folder.

## 6. Real-world engineering examples

**Green with no tests.** After a refactor, the test project was removed from the solution file and the pipeline ran `dotnet test` at the solution root. It printed nothing, exited 0, and published no results. For three weeks nothing was tested. Adding `failTaskOnMissingResultsFile: true` and a check for a minimum number of tests turned the silence into a failure on the first run.

**The SDK that moved.** A pipeline used the SDK that happened to be installed on the agent. A new SDK feature band added an analyzer rule, and with warnings-as-errors the build broke on a Monday with no code change. Pinning with `global.json` and `UseDotNet` meant the team chose when to adopt the new SDK.

**The feed nobody could reach.** A migration moved the `inventory-api` repository into a new project and its feed stayed in the old one. Restore returned 401 on every run. The fix was the *permission*, not the task: the new project's Build Service identity was given Reader on the feed, and the team documented that every pipeline needing the feed must have it.

**One version everywhere.** The image tag, the pipeline artifact and the NuGet package all used the output of `version.sh`. An incident review could go from the image in production to the exact commit in one step, which the previous scheme (a hand-edited `<Version>` in a project file) could not.

## 7. Technical demonstration

What follows was **run locally** on the authoring machine (Windows with Git Bash, .NET SDK 10.0.403) against the lab's project: restore, build, test, coverage, format check, the version script and the three faults. The Azure DevOps tasks, the container image step and the feed authentication were **not run** (no account, no Docker).

### 7.1 The healthy project

```bash
cd labs/LAB16_Fix_And_Finish_The_Inventory_Api_Pipeline/files/inventory-api
dotnet restore --locked-mode
dotnet build -c Release --no-restore
dotnet test -c Release --no-build --logger "trx;LogFileName=results.trx" \
  --collect:"XPlat Code Coverage" --results-directory ./results
dotnet format --verify-no-changes
```

```text
Passed!  - Failed:     0, Passed:     6, Skipped:     0, Total:     6, Duration: 1 s - InventoryApi.Tests.dll (net10.0)
Attachments:
  .../results/<guid>/coverage.cobertura.xml
```

`dotnet format --verify-no-changes` printed nothing and exited 0. A TRX file and a Cobertura XML file were created: those two paths are what the publish tasks read.

### 7.2 Fault 1: restore cannot use the feed

With `nuget.config` pointing at a private feed that is not reachable:

```text
error NU1900: Warning As Error: Error occurred while getting package vulnerability data:
Unable to load the service index for source https://pkgs.dev.azure.com/brewbase-lab-example/_packaging/brewbase/nuget/v3/index.json.
Failed to restore .../InventoryApi.Tests.csproj
```

(On a real private Azure Artifacts feed without credentials, the message mentions `401 (Unauthorized)` instead; the lab's stand-in fault is "unreachable", which fails the same stage.) Reading it: the failure is at the *source* named in the message, so the questions are "is the URL right and reachable from the agent?" and "does the job have credentials?". Fix: use a source the agent can reach, add `NuGetAuthenticate@1` before restore, and give the build identity permission on the feed.

### 7.3 Fault 2: the wrong SDK

`global.json` pinning `9.0.100` with `"rollForward": "disable"` on a machine that has only 10.0.403:

```text
A compatible .NET SDK was not found.
...
Learn about SDK resolution:
https://aka.ms/dotnet/sdk-not-found
```

Every `dotnet` command in that folder fails the same way, even `dotnet --version`. Fix: pin an SDK that the agent has or installs (`UseDotNet@2` with `useGlobalJson: true`), and choose `rollForward: latestFeature` unless you need an exact SDK.

### 7.4 Fault 3: the green run with no tests

With the test project removed from `InventoryApi.slnx`:

```text
$ dotnet test -c Release --no-build --logger "trx;LogFileName=r.trx"
$ echo $?
0
```

No output of interest, exit code 0, **no `.trx` file anywhere**. The stage is green. Only `failTaskOnMissingResultsFile: true` (or a script that counts tests) turns this into a failure. (Compare: removing `Microsoft.NET.Test.Sdk` from the test project does *not* produce this silent state with xUnit v2: the test run aborts with an error, which is a visible failure. The dangerous case is the one that produces *nothing*.)

### 7.5 The version script

In a scratch repository:

```text
$ bash scripts/version.sh                 # one commit, no tag
0.0.0-1.b25eded
$ git tag v1.2.0 && bash scripts/version.sh
1.2.0
$ git commit --allow-empty -m b && bash scripts/version.sh
1.2.0-1.d350fb3
```

(The short SHAs differ on your machine.) The same script is called by the pipeline after a full-depth checkout.

### 7.6 The container step (not run)

```bash
dotnet publish src/InventoryApi -c Release --no-restore -t:PublishContainer \
  -p:ContainerRepository=brewbase/inventory-api -p:ContainerImageTags="$VERSION" \
  -p:ContainerArchiveOutputPath="./inventory-api-$VERSION.tar.gz"
```

Expected: an archive file named with the version; `docker load -i` on a machine with Docker imports it as `brewbase/inventory-api:<version>`. This needs network access to the base image registry (`mcr.microsoft.com`). The step was not executed during authoring because it pulls base-image layers; check it in the lab.

### 7.7 The pipeline file

The complete `azure-pipelines.yml` is in `labs/LAB16_.../files/inventory-api/`. Its shape: checkout with `fetchDepth: 0`, `UseDotNet@2` (useGlobalJson), `NuGetAuthenticate@1`, `Cache@2`, restore (locked), format check, build, test, `PublishTestResults@2` and `PublishCodeCoverageResults@2` with `succeededOrFailed()`, a version step using `##vso[task.setvariable ...]`, the container publish and a pipeline artifact. It parses as YAML; the tasks are unverified against a live organisation.

### 7.8 Common errors

- `NU1004: The project ... lock file ... is out of date`: run `dotnet restore --force-evaluate` and commit `packages.lock.json`.
- `error NETSDK1045: The current .NET SDK does not support targeting .NET 10.0`: the SDK is older than the target framework; install the pinned SDK.
- `Unable to load the service index`: the feed URL is wrong or unreachable.
- `401 (Unauthorized)` / `403 (Forbidden)`: credentials missing / permission missing (4.2).
- `The test source file ... was not found` or `No test is available in ...`: build output path or filter wrong, or the project did not build as a test project.
- `##[error]No test result files matching '**/*.trx' were found`: nothing was produced (4.3, 7.4).
- Coverage tab empty: the Cobertura file path does not match `summaryFileLocation`, or coverlet was not collected (`--collect:"XPlat Code Coverage"` missing).
- `The process cannot access the file ... being used by another process`: a lingering build server or process on a reused agent.

## 8. Hands-on lab

**C11-LAB16: Fix and finish the inventory-api pipeline** (tier: saas-free, free, about 2 to 3 hours; broken start). Full instructions: `labs/LAB16_Fix_And_Finish_The_Inventory_Api_Pipeline/README.md`.

Summary: `setup.sh` creates a working copy of `inventory-api` with a private feed in `nuget.config`, a missing SDK pin and a solution file that omits the tests, plus a weak pipeline. You reproduce the symptoms locally in order, fix them, finish the pipeline (UseDotNet, NuGetAuthenticate, Cache, locked restore, format, build, test, TRX and coverage publishing, version from tags, container image), push it to Azure DevOps, run it on your self-hosted agent, plant a failing test, and confirm the image tag matches the version.

```bash
cd labs/LAB16_Fix_And_Finish_The_Inventory_Api_Pipeline
bash setup.sh      # faults injected
bash check.sh      # FAILS (13 failures)
bash solution.sh   # reference fix
bash check.sh      # passes
bash cleanup.sh
```

**Honest status.** `lab.yaml`: `automation: partial`, `broken_start: true`. The scripted part was **run** on the authoring machine: after `setup.sh` the check reported 13 failures; after `solution.sh` it passed all 14 checks (SDK 10.0.403, 6 tests passed, coverage produced). The Azure DevOps run, the feed authentication, the container image and the package push were not run.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Restore 401/403 | Task missing, wrong organisation, no feed permission | `NuGetAuthenticate@1` before restore; feed permissions for the Build Service identity |
| `A compatible .NET SDK was not found` | `global.json` and agent disagree | `UseDotNet` with `useGlobalJson`; `rollForward` |
| Lock-mode failure after a dependency change | Lock file not regenerated | `dotnet restore --force-evaluate`, commit |
| Green stage, empty Tests tab | No tests discovered | `failTaskOnMissingResultsFile: true`; test project in the solution; count tests |
| Failed tests not visible in the run | Publish task skipped on failure | `condition: succeededOrFailed()` |
| Coverage tab empty | Wrong pattern or collector missing | Search under the results directory; `--collect:"XPlat Code Coverage"` |
| `dotnet format` fails in CI only | Different SDK, line endings or `.editorconfig` ignored | Pin the SDK; `end_of_line = lf`; run the same command locally |
| Build breaks with no code change | SDK or analyzer version moved | Pin the SDK; review the new warning; suppress deliberately in `.editorconfig` |
| Version is `0.0.0-...` in CI | Shallow clone, tags missing | `fetchDepth: 0`; tags pushed |
| Image build cannot pull the base | No outbound access to the registry | Allow `mcr.microsoft.com` or mirror it |
| File locked on a reused agent | Build server or antivirus holds files | Clean workspace; `--disable-build-servers`; exclusions for agent folders |

## 10. Best practices

- Pin the SDK in `global.json` and install it in the pipeline; target the LTS in its active phase (.NET 10 until 2028-11-14) and schedule upgrades before end of support.
- Use `--locked-mode` in CI and commit lock files; update dependencies in dedicated, reviewed pull requests.
- Put feeds in `nuget.config` with `<clear />`; keep credentials out of the repository; grant the build identity the least permission it needs.
- Treat analyzers and format checks as gates; adjust rules narrowly in `.editorconfig`.
- Publish results with `succeededOrFailed()`; fail on missing results; consider a minimum test count.
- Publish coverage, and enforce a threshold only when the team agrees on one.
- Derive versions from tags; one version for the image, artifact and package; full-depth checkout.
- Prefer framework-dependent publish and a patched base image for containers; choose the SDK container build or a Dockerfile deliberately.
- Keep self-hosted agents clean: per-job workspace cleanup, disable lingering build servers where isolation matters.
- Make failure messages part of the runbook: SDK, feed (401, 403, service index), lock file, discovery.

## 11. Knowledge check

Answers are in `exercises/L16_answers.md`.

1. **(Multiple choice)** What does `dotnet restore --locked-mode` do when `packages.lock.json` does not match the resolved dependencies?
   a) Updates the lock file silently  b) Fails the restore  c) Ignores the lock file  d) Deletes the lock file

2. **(Multiple choice)** Which task makes `dotnet restore` use the pipeline's identity for an Azure Artifacts feed?
   a) `UseDotNet@2`  b) `Cache@2`  c) `NuGetAuthenticate@1`  d) `PublishTestResults@2`

3. **(Conceptual)** Distinguish 401, 403 and "Unable to load the service index" from a NuGet restore, with one fix for each.

4. **(Scenario)** The Test stage is green but the Tests tab is empty. Give three possible causes and the pipeline setting that would have made the run fail.

5. **(Practical)** Write a `global.json` that requires at least SDK 10.0.100 and allows newer feature bands of .NET 10, and explain what `rollForward: disable` would do instead.

6. **(Scenario)** `dotnet format --verify-no-changes` passes on the developer's machine and fails in CI. List three causes.

7. **(Conceptual)** Compare framework-dependent and self-contained publish for a container image. Which would you choose for Brewbase and why?

8. **(Practical)** Write the shell snippet that sets a pipeline variable `Version` from a script, and say why the checkout needs `fetchDepth: 0`.

9. **(Calculation)** The repository's last tag is `v2.3.0`. Seven commits later the pipeline runs at commit `9f3ab1c`. What does `scripts/version.sh` print? What does it print on the tagged commit itself?

10. **(Scenario)** A pipeline passes with .NET 8 in November 2026. A manager says "it works, leave it". Respond using the support policy.

11. **(Conceptual)** Why publish test results with `succeededOrFailed()`, and what does `failTaskOnFailedTests: true` add?

## 12. Practical assignment

**Scenario.** The Brewbase platform team needs a trustworthy .NET pipeline for `inventory-api` and a guarantee that an empty test run can never be green again.

**Requirements.** Complete **C11-LAB16** and in addition:

1. `azure-pipelines.yml` contains all of: pinned SDK (`useGlobalJson`), feed authentication, cache, locked restore, format check, warnings-as-errors build, TRX and coverage published with `succeededOrFailed()`, `failTaskOnMissingResultsFile: true`, a version from Git tags, a container image tagged with the version.
2. Show the three original symptoms in `NOTES.md`: the exact message, the stage, the cause and the fix for each.
3. Add a script step that fails the pipeline if fewer than six tests ran (read the TRX counts), and demonstrate it by removing the test project from the solution on a scratch branch.
4. Plant a failing test on a branch; show the failed run, the Tests tab entry, and that fixing it turns the run green.
5. Tag `v1.0.0` and show the run's version and image tag are `1.0.0`; show an untagged commit's version.
6. Decide where packages come from (nuget.org, Nexus group or Azure Artifacts) and document, in half a page, the credentials, permissions and one risk of your choice.
7. `bash check.sh` prints PASS for every check.

Acceptance: local checks pass; portal evidence for each requirement is present; the minimum-test-count step demonstrably fails on a run with no tests. Hints: `exercises/L16_hints.md`. Reference solution: `exercises/L16_solution.md`.

## 13. Lesson summary

- Pin the SDK with `global.json` (`rollForward`) and install it with `UseDotNet@2`; target a supported release (.NET 10 LTS to 2028-11-14; .NET 8 and 9 ended 2026-11-10).
- `dotnet restore --locked-mode` plus committed `packages.lock.json` gives reproducible restore; `Cache@2` speeds it up.
- Feeds belong in `nuget.config`; authenticate with `NuGetAuthenticate@1` and grant the build identity permission. 401 = no credentials, 403 = no permission, service index = unreachable or wrong URL.
- Analyzers with warnings-as-errors and `dotnet format --verify-no-changes` are cheap gates; tune rules narrowly.
- Tests produce TRX and coverlet Cobertura files; publish with `succeededOrFailed()` and fail on missing results: the zero-test run exits 0 and produces no file.
- Publish framework-dependent; build images with `-t:PublishContainer` (no Dockerfile) or a Dockerfile; pack libraries with `dotnet pack` and push to a feed.
- Derive the version from Git tags with a full-depth checkout, and use it for the image, artifact and package.
- Keep self-hosted agents clean to avoid file-locking and state leaks.

**Next:** C11-L17 promotes this artifact through dev, staging and production with environments, approvals and checks.

## 14. Further learning

All optional.

- **Azure Pipelines documentation** (Microsoft): the .NET Core and NuGet tasks, caching, publishing test and coverage results. https://learn.microsoft.com/en-us/azure/devops/pipelines/
- **Azure DevOps documentation** (Microsoft): Azure Artifacts feeds, permissions and limits. https://learn.microsoft.com/en-us/azure/devops/
- **Semantic Versioning 2.0.0** (Tom Preston-Werner and community): the rules behind tag-derived versions. https://semver.org/
