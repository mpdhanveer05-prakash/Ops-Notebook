# C11-L09 Worker CI on Bitbucket with a self-hosted runner: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: registering a self-hosted runner and making jobs use it</summary>

Go to Workspace Settings > Runners > Add runner. Download the runner binary for Linux and run the registration script. The runner gets a label (for example `self.hosted`). In your pipeline step add `runs-on: self.hosted` (the runner's system labels are always available; you can also add custom labels). Without `runs-on`, the step uses Atlassian cloud infrastructure and consumes your monthly minutes.
</details>

<details>
<summary>Hint 2: ruff and mypy run, but the parallel steps always pass even with errors</summary>

Check whether the script command exits non-zero on failure. `ruff check .` exits 1 on lint errors; `mypy` exits 1 on type errors. If you wrap them in `bash -c "... || true"` or similar, the step always passes. Remove any error suppression. Also check that `pipefail` is set if you pipe output: `options: {shellMode: bash}` or `set -euo pipefail` at the top of the script.
</details>

<details>
<summary>Hint 3: the deployment to the test environment is not recorded</summary>

A deployment environment record requires the `deployment:` key in the step, not just a step named "deploy". Add `deployment: test` to the step that records the deployment. This key links the step to the deployment environment configured under Repository Settings > Deployments and shows it in the Deployments dashboard.
</details>

<details>
<summary>Hint 4: build minutes are being consumed even with a self-hosted runner</summary>

Verify the step actually specifies `runs-on: self.hosted`. Open the pipeline's step log and look for the runner name in the first line — it should show your registered runner's name, not "SYSTEM" or an Atlassian runner ID. If it shows an Atlassian runner, the `runs-on` key is missing or misspelled.
</details>
