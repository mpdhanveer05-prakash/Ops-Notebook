# C11-L18 dev, staging and production for orders-api: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the workflow fails with "environment protection rules are not met"</summary>

This means either the required reviewer has not approved the deployment yet (normal — wait for or simulate approval), or the deployment branch policy is blocking a branch other than `main`. Check the environment's "Deployment branches and tags" setting in repository Settings > Environments. If you are running from a feature branch during testing, temporarily change the policy to "No restriction" or add the feature branch, then revert it.
</details>

<details>
<summary>Hint 2: the environment variable is not visible inside the deploy job</summary>

Environment variables and secrets are only available to jobs that specify `environment: <name>`. If the job does not specify `environment:`, it receives repository-level variables but not environment-level ones. Add `environment: production` (or `staging` / `dev`) to the deploy job. Also check that the variable name is spelled exactly as defined in the environment settings — variable names are case-sensitive.
</details>

<details>
<summary>Hint 3: a workflow from a fork PR can reach the self-hosted runner</summary>

Add `environment: staging` with required reviewers to the deploy job. This prevents any workflow — including fork PR workflows — from running the deploy job without an approval. Alternatively, use `if: github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository` to skip deployment for external fork PRs. The `environment:` with required reviewers is the safer, server-side approach.
</details>

<details>
<summary>Hint 4: all three environments report different digests at /version</summary>

Check that the deploy job in each environment is reading the digest from the same workflow output or artifact. If the digest is computed separately in each deploy job (for example, by pulling the image again and running `docker inspect`), the value may differ if the tag was updated. The correct pattern: the build job outputs the digest once, and each deploy job reads that exact value via `needs.build.outputs.digest` or a downloaded artifact.
</details>
