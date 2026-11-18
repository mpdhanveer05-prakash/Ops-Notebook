# C11-L08 React pipeline on GitLab with a local runner: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the runner is registered but no jobs are picked up</summary>

Check the runner's tags. If the pipeline jobs specify a `tags:` list (for example `tags: [local-docker]`), the runner must have that tag. Register the runner with `--tag-list local-docker` or add `tags: [local-docker]` to the runner in the GitLab UI (Settings > CI/CD > Runners > edit runner). Alternatively, enable "Run untagged jobs" on the runner if the jobs have no tags.
</details>

<details>
<summary>Hint 2: MR pipeline and branch pipeline both run on every push</summary>

Add a `workflow: rules:` block at the top of `.gitlab-ci.yml`. The standard pattern suppresses branch pipelines when an MR is open:
```yaml
workflow:
  rules:
    - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
    - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'
```
Without it, pushing to a branch with an open MR creates two pipelines.
</details>

<details>
<summary>Hint 3: the dist artifact is not available in the downstream job</summary>

Artifacts in GitLab are passed between jobs by name. The job that runs `npm run build` must declare `artifacts: paths: [dist/]`. The downstream job (Playwright smoke test) receives it automatically if it runs in a later stage, or via `needs: [build-job]` with `artifacts: true`.
</details>

<details>
<summary>Hint 4: docker push to the GitLab registry returns unauthorized</summary>

Inside a CI job, use the job token for authentication: `docker login -u gitlab-ci-token -p $CI_JOB_TOKEN registry.gitlab.com`. Do not use your personal credentials. If the push still fails, check that the project's package registry settings allow write access from CI: Settings > CI/CD > Token Access, and check that the stage that runs `docker push` is not on a protected branch-only runner that lacks the write permission.
</details>

<details>
<summary>Hint 5: the Playwright smoke test fails to reach the NGINX server</summary>

The smoke test job must wait for NGINX to be ready. Use a `services:` block to start the NGINX container before the test step, or use `docker compose up -d nginx` in a `before_script:` and poll with `curl --retry 10 --retry-delay 2 http://localhost/`. The base URL passed to Playwright must match the exposed port.
</details>
