# C11-L15 Azure DevOps and Azure Pipelines fundamentals: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: get the agent online first</summary>

Nothing else matters until the pool shows an Online agent. Read `docker compose logs azp-agent`: it should end with the agent listening. If it exits, the message says whether the URL, the token or the download failed. Create the PAT with the single scope Agent Pools (Read & manage) and a short expiry.
</details>

<details>
<summary>Hint 2: the first run needs permissions</summary>

The first run may stop with "needs permission to access a resource". Open the run, choose View, then Permit for the pool and the variable group. This is expected behaviour, not an error.
</details>

<details>
<summary>Hint 3: parameters versus variables</summary>

`${{ parameters.greeting }}` is substituted before the job starts; `$(buildConfiguration)` is substituted at run time. In the log of the script step, compare how each looks. If a `$(...)` stays literal, the variable is not defined in that scope.
</details>

<details>
<summary>Hint 4: the demand</summary>

Tick the boolean when you queue the run. The job `NeverRuns` has the demand `Brewbase.NotInstalled`. Capture the run summary text and the agent's capability list. To prove demands work both ways, add a user capability `Brewbase.NotInstalled` to the agent in the portal, queue again, and watch the job run.
</details>

<details>
<summary>Hint 5: secret mapping</summary>

Create a secret variable in the group (lock icon). In the script step add `env:` with `MY_SECRET: $(MySecret)` and print only `${#MY_SECRET}`. Try printing the value in a scratch run to see the masking, then delete that run.
</details>

<details>
<summary>Hint 6: AZURE.md</summary>

Open the Microsoft "Configure and pay for parallel jobs" article and copy the numbers with the date you read it. Risks of a self-hosted agent: it executes code from repositories (isolate it, run unprivileged, use `--once`), and its token or the host can be a stepping stone (short PAT expiry, narrow scope, no secrets on the host).
</details>
