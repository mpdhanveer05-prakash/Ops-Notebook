# C13-L16 IaC pipelines and GitOps for infrastructure: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: GitHub Actions workflow structure</summary>

Create `.github/workflows/terraform.yml`. Use two jobs: `plan` (triggers on `pull_request`) and `apply` (triggers on `push` to `main`, with `needs: plan` or uses an `environment` gate). Pass the plan binary as an artifact between jobs with `actions/upload-artifact` and `actions/download-artifact`.
</details>

<details>
<summary>Hint 2: posting the plan summary to the PR</summary>

After `terraform plan -out=plan.bin`, run `terraform show -no-color plan.bin > plan.txt` and post the content as a PR comment using the GitHub API or the `actions/github-script` action:
```yaml
- uses: actions/github-script@v7
  with:
    script: |
      const plan = require('fs').readFileSync('plan.txt', 'utf8');
      github.rest.issues.createComment({
        issue_number: context.issue.number,
        owner: context.repo.owner,
        repo: context.repo.repo,
        body: '```\n' + plan + '\n```'
      });
```
</details>

<details>
<summary>Hint 3: OIDC authentication</summary>

For the lab (kind cluster inside the runner), no cloud credentials are needed; the kind provider uses the local kubeconfig. For a real cloud, add the OIDC permission to the workflow:
```yaml
permissions:
  id-token: write
  contents: read
```
Then use the cloud provider's official action (`aws-actions/configure-aws-credentials`, `azure/login`, or `google-github-actions/auth`) to exchange the OIDC token for a short-lived credential.
</details>

<details>
<summary>Hint 4: nightly drift detection</summary>

Add a second workflow file (`.github/workflows/drift.yml`) with a `schedule` trigger:
```yaml
on:
  schedule:
    - cron: '0 2 * * *'   # 02:00 UTC every night
```
Run `terraform plan -detailed-exitcode` and open an issue on exit code 2 using `actions/github-script`. Test manually with `workflow_dispatch`.
</details>
