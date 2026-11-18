# C11-L08 GitLab CI/CD for the React web front end: knowledge check answers

1. `only/except` is **legacy** syntax deprecated in favour of `rules:`. The key difference is behaviour: `only/except` creates a job that runs by default and excludes conditions; `rules:` creates a job that is excluded by default and you add conditions to include it. `rules:` supports `changes:`, `exists:`, complex boolean expressions and `when: never` to suppress duplicates on merge requests. New pipelines should use `rules:` only.

2. A **cache** stores files between pipeline runs for the same project and branch (for example `node_modules/`). An **artifact** stores files produced by a job and passes them to downstream jobs in the same pipeline (for example a built `dist/`). Cache misses are safe — the job runs without the cache and rebuilds. A missing artifact causes the downstream job to fail. Use caches for dependencies; use artifacts for build outputs that later stages need.

3. The GitLab container registry URL for a project-level image is `registry.gitlab.com/<namespace>/<project>`. Inside a CI job, the job token (`$CI_JOB_TOKEN`) authenticates to it: `docker login -u gitlab-ci-token -p $CI_JOB_TOKEN registry.gitlab.com`. No separate secret is needed as long as the job has `read_registry` and `write_registry` scopes enabled in the project settings.

4. Without `needs:`, jobs in the same stage run in parallel, but jobs in different stages run in strict stage order. `needs:` creates a DAG: a job can start as soon as its listed dependencies finish, regardless of stage. This can significantly reduce wall-clock time when jobs in a later stage depend on only one job from an earlier stage rather than waiting for the whole stage to complete.

5. To avoid duplicate pipelines on merge requests: add `workflow: rules:` at the top of `.gitlab-ci.yml` to run pipelines only on `merge_request_event` and on pushes to `main` (not on feature branch pushes when an MR is open). The standard pattern:
   ```yaml
   workflow:
     rules:
       - if: '$CI_PIPELINE_SOURCE == "merge_request_event"'
       - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'
   ```
   Without this, pushing to a branch that has an open MR creates both a branch pipeline and an MR pipeline.

6. The runner authentication token workflow (not legacy registration tokens) is current. A runner token is generated per group or project in the GitLab UI (Settings > CI/CD > Runners > New project runner) and used with `gitlab-runner register --token <token>`. Legacy registration tokens (the shared `REGISTRATION_TOKEN`) are deprecated and disabled on GitLab.com. Tokens are scoped to a project or group and can be rotated without affecting other runners.

7. The GitLab CI Lint API endpoint is `POST /api/v4/projects/<id>/ci/lint`. It accepts a `content:` field with the YAML and returns `valid: true/false` and a list of errors. Use it in a pre-push hook or a local script: `curl -X POST --header "PRIVATE-TOKEN: $GITLAB_TOKEN" --header "Content-Type: application/json" -d '{"content":"'"$(cat .gitlab-ci.yml)"'"}' "https://gitlab.com/api/v4/projects/<id>/ci/lint"`.

8. Free compute minutes on GitLab.com (the monthly quota for the Free tier) are consumed by shared runner jobs. Using your own local runner avoids consuming the quota entirely. Shared runners are convenient for open-source projects (minutes are more generous) or for infrequent contributors who do not want to run a local runner. Self-hosted runners are better for private repositories on the Free tier, for jobs that need local resources (Docker images, Nexus access), and for heavy workloads that would exhaust the shared quota.
