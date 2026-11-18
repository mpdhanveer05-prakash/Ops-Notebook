# C11-L16 .NET CI for inventory-api: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: reproduce locally, in order</summary>

Run the commands one at a time in the working folder and fix only what the *current* message says. The faults hide each other: while restore fails you cannot see the SDK problem, and while the SDK problem exists you cannot see the empty test run. Record each message in `NOTES.md` before you change anything.
</details>

<details>
<summary>Hint 2: the feed</summary>

The error names the source URL. If you do not have a private feed, the simplest valid fix is a `nuget.config` with only nuget.org. If you choose Azure Artifacts, create the feed first, grant `<Project> Build Service` Reader, and keep `NuGetAuthenticate@1` before restore. Never put a token in `nuget.config`.
</details>

<details>
<summary>Hint 3: the SDK pin</summary>

`rollForward: latestFeature` with `version: 10.0.100` accepts the SDK installed on most machines. On the agent, `UseDotNet@2` with `useGlobalJson: true` installs what the file asks for; place it before the first `dotnet` step.
</details>

<details>
<summary>Hint 4: test discovery and the minimum count</summary>

Open `InventoryApi.slnx`: is the tests project listed? To count tests in a TRX file, `grep -o 'outcome="Passed"' file.trx | wc -l` is enough. Make the script exit 1 when the count is below your minimum, and run it in the pipeline after `dotnet test` and before publishing.
</details>

<details>
<summary>Hint 5: coverage and the summary</summary>

Coverlet writes `coverage.cobertura.xml` under a GUID-named folder inside the results directory, so the pattern needs `**`. `PublishCodeCoverageResults@2` takes `summaryFileLocation`. If the Coverage tab is empty, list the results directory on the agent (`find $(Agent.TempDirectory)/results`) in a debugging step.
</details>

<details>
<summary>Hint 6: version and image</summary>

Tag locally and push the tag (`git push origin v1.0.0`) so the pipeline triggers on it. Check `Version` in the log of the version step. The image archive name contains the version; compare it with the `Version` value and with the tag you pushed.
</details>
