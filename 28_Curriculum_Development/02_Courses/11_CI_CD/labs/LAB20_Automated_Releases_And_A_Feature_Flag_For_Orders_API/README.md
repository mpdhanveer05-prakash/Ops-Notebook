# C11-LAB20: Automated releases and a feature flag for orders-api

**Tier:** saas-free. **Cost:** Free (GitHub Actions free tier). **Time:** 60 to 90 minutes. **Automation:** manual.

## Objective

Add two things to the orders-api GitHub Actions pipeline: (1) automated semantic versioning and GitHub release creation using `semantic-release` triggered by Conventional Commits; (2) a feature flag for a new `/v2/orders` endpoint backed by an environment variable so the flag can be toggled per environment without redeploying. Success: a `feat:` commit creates a minor release with a generated changelog; a `fix:` commit creates a patch release; the `/v2/orders` endpoint responds only when `FEATURE_V2_ORDERS=true` is set; and flipping the flag in the dev environment does not require a new image build.

## Environment and cost

- GitHub repository with the orders-api code and GitHub Actions.
- `semantic-release` and the `@semantic-release/changelog`, `@semantic-release/github` plugins (installed as dev dependencies, run in CI — no paid tier needed).
- The Docker Compose or Kubernetes dev environment from earlier labs for the flag test.

## Prerequisites

C11-L20 (the lesson), C11-LAB03 (GitHub Actions CI for orders-api), and familiarity with Conventional Commits (`feat:`, `fix:`, `chore:`).

## What you will build

```text
.releaserc.json              — semantic-release config (branches, plugins, changelog)
.github/workflows/release.yml — release workflow (triggered after CI passes on main)
src/routes/v2_orders.py      — new endpoint (or its equivalent in the orders-api language)
                               responds 200 when FEATURE_V2_ORDERS=true, 404 otherwise
```

## Steps

1. **Install semantic-release** as a dev dependency and create `.releaserc.json` with branches `["main"]` and the changelog + GitHub plugins.
2. **Create `.github/workflows/release.yml`** that runs `npx semantic-release` after the CI workflow succeeds on `main`. Grant `contents: write` and `issues: write` permissions.
3. **Write the `/v2/orders` endpoint** guarded by `if os.getenv("FEATURE_V2_ORDERS", "false").lower() != "true": return 404`.
4. **Add a test** that checks the endpoint returns 404 when the env var is absent and 200 when it is set.
5. **Commit using `feat: add v2 orders endpoint`** and push to main. Confirm: CI passes, semantic-release creates a GitHub release with a `CHANGELOG.md` entry and a `v1.1.0` (or appropriate minor bump) tag.
6. **Commit `fix: correct order total rounding`** and push. Confirm: a patch release `v1.1.1` is created.
7. **Toggle the flag per environment**: set `FEATURE_V2_ORDERS=true` in the dev Docker Compose file (or Kubernetes ConfigMap) and restart — the `/v2/orders` endpoint must respond 200 without rebuilding the image.
8. **Confirm the flag is off in staging**: the staging deployment has no `FEATURE_V2_ORDERS` variable set, so `/v2/orders` must return 404.

## Common mistakes

- Running `semantic-release` on pull requests — it creates releases for unmerged code. Restrict to `main` with `branches: ["main"]`.
- Using `git push --tags` manually alongside `semantic-release` — creates duplicate tags.
- Hard-coding `FEATURE_V2_ORDERS=false` in the image — the flag cannot be toggled without a rebuild.

## Success criteria

- A `feat:` commit on main creates a minor version GitHub release with a generated changelog.
- A `fix:` commit on main creates a patch version GitHub release.
- The `/v2/orders` endpoint returns 200 when `FEATURE_V2_ORDERS=true` and 404 otherwise, with no image rebuild between the two states.
- The staging environment has the endpoint disabled (no env var set) while dev has it enabled.
