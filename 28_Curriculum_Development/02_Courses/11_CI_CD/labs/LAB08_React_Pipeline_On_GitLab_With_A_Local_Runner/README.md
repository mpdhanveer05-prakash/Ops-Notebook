# C11-LAB08: React pipeline on GitLab with a local runner

**Tier:** saas-free. **Cost:** Free on GitLab.com Free tier (jobs on your own local runner). **Time:** 60 to 90 minutes. **Automation:** manual.

## Objective

Mirror the Brewbase `web` component to a GitLab.com project, register a local Docker-executor GitLab Runner, and build a `.gitlab-ci.yml` pipeline that lints, unit-tests, builds the bundle, runs a Playwright smoke test against the NGINX image and pushes the image to the GitLab container registry on `main`. Success: merge-request pipelines run without duplicate branch pipelines, the `dist/` artifact and JUnit report appear on the pipeline page, and the NGINX image runs locally and serves the Brewbase menu.

## Environment and cost

- GitLab.com free organisation (account required).
- Ubuntu 24.04 host with Docker Engine (runs the local Docker-executor runner).
- GitLab Runner binary (installed on the host, connects outbound to GitLab.com).
- No compute minutes consumed when all jobs use the local runner.
- Pinned tools: GitLab Runner 17.x, Node.js 22-alpine, Playwright v1.44+.

## Prerequisites

C11-L08 (the lesson), C11-LAB03 (GitHub Actions CI for orders-api; establishes the basic CI patterns), and a GitLab.com account.

## What you will build

```text
.gitlab-ci.yml
 ├── workflow: rules (suppress duplicate pipelines)
 ├── stages: lint, test, build, smoke, publish
 ├── lint      (node:22-alpine, ESLint + Prettier)
 ├── test      (node:22-alpine, Vitest, JUnit report artifact)
 ├── build     (node:22-alpine, npm run build, dist/ artifact)
 ├── smoke     (Playwright, NGINX service, E2E test)
 └── publish   (docker:27 + dind, push to registry.gitlab.com)
```

## Steps

1. **Fork or mirror the Brewbase `web` component** to a new GitLab.com project.
2. **Register a local runner** (Settings > CI/CD > Runners > New project runner). Download the runner binary and register it with the Docker executor:
   ```bash
   gitlab-runner register \
     --non-interactive \
     --url https://gitlab.com \
     --token <token-from-ui> \
     --executor docker \
     --docker-image node:22-alpine \
     --description "local-docker" \
     --tag-list "local-docker"
   gitlab-runner start
   ```
3. **Write `.gitlab-ci.yml`** with `workflow: rules:` to suppress duplicate pipelines. Add `tags: [local-docker]` to all jobs.
4. **Push to a feature branch** and open a merge request. Confirm: only the MR pipeline runs (not a branch pipeline).
5. **Verify the artifacts**: the `dist/` path appears in the build job's artifacts; the JUnit report appears in the test job's summary tab.
6. **Merge to main** and confirm: the `publish` job runs and the image appears in the project's container registry.
7. **Verify the image**: `docker pull registry.gitlab.com/<namespace>/<project>/web:<sha>` and `docker run --rm -p 8080:80 <image>` — the Brewbase menu must be served at `http://localhost:8080`.

## Common mistakes

- Using `only/except` instead of `rules:` — leads to duplicate pipelines on MR + branch push.
- Forgetting `tags: [local-docker]` — jobs queue on shared runners and consume compute minutes.
- Not declaring `artifacts: paths: [dist/]` on the build job — the smoke test job cannot find the bundle.
- Using personal credentials for `docker login` instead of `CI_JOB_TOKEN`.

## Success criteria

- A merge request triggers exactly one pipeline (MR pipeline); no duplicate branch pipeline appears.
- The `dist/` artifact is downloadable from the pipeline page.
- The JUnit test report shows the Vitest results with pass/fail counts.
- The image is listed in the GitLab container registry with the commit SHA tag.
- `docker run` of the pushed image serves the Brewbase menu at port 8080.
- Planting a failing Vitest test fails the `test` job with a readable error.
