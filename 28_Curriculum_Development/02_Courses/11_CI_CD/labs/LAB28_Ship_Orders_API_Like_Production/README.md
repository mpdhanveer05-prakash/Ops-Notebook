# C11-LAB28: Ship orders-api like production

**Tier:** saas-free. **Cost:** Free (GitHub Actions free tier; local Ubuntu 24.04 VMs). **Time:** 240 to 300 minutes. **Automation:** manual.

## Objective

Build a production-grade GitHub Actions pipeline for orders-api that covers every phase of a real delivery cycle: semantic versioning, canary deployment to two local NGINX-fronted hosts, real-time Prometheus error-rate monitoring, automated rollback when the error rate exceeds the threshold, and a post-incident CHANGELOG entry. Success: a `feat:` commit flows end-to-end through the pipeline; the canary receives 10% of traffic; a planted 500-error bug triggers an automatic rollback within the monitoring window; and the rollback commit appears in the CHANGELOG.

## Environment and cost

- GitHub repository and GitHub Actions (free tier).
- Two Ubuntu 24.04 VMs (or WSL2 instances) acting as `app-host-1` and `app-host-2`.
- NGINX running on each host as the reverse proxy.
- A local Prometheus container scraping both hosts.
- A self-hosted GitHub Actions runner on one of the hosts.

## Prerequisites

C11-L28 (the lesson), C11-LAB18 (multi-environment deployment), C11-LAB20 (automated releases), C11-LAB19 (OIDC, optional), and Prometheus basics (from the Observability course or prior knowledge).

## Architecture

```text
GitHub Actions
  │
  ├── stage: CI          (lint, test, build, push image)
  ├── stage: Release     (semantic-release, tag, CHANGELOG)
  ├── stage: CanaryDeploy
  │    └── deploy 10% traffic to app-host-2 (NGINX upstream weight)
  ├── stage: Monitor     (poll Prometheus for 5xx rate; timeout 5 min)
  │    ├── if rate < 1%  → proceed to FullDeploy
  │    └── if rate ≥ 1%  → trigger Rollback
  ├── stage: FullDeploy  (promote to 100% on both hosts)
  └── stage: Rollback    (redeploy previous image tag on both hosts)
```

## Steps

1. **Provision two Ubuntu 24.04 hosts** with Docker Engine and NGINX. Configure NGINX on each host to proxy to the orders-api container. Configure NGINX upstream weights: host-1 at 90, host-2 at 10 for the canary phase.
2. **Deploy Prometheus** in a local container. Add a scrape config for both hosts (the orders-api `/metrics` endpoint).
3. **Register a self-hosted runner** on host-1. Add the runner to the `production` runner group in the GitHub repository.
4. **Write the pipeline** with the stages above. Use `repository_dispatch` or a `workflow_dispatch` input to trigger rollback manually during testing.
5. **Implement the Monitor stage** as a Bash loop that calls `curl http://prometheus:9090/api/v1/query?query=rate(http_requests_total{status=~"5.."}[1m])` every 30 seconds for 5 minutes and fails if any sample exceeds 0.01 (1%).
6. **Test the happy path**: push a `feat:` commit, confirm the canary deploys to host-2 at 10%, confirm the Monitor stage passes, confirm full deploy to both hosts.
7. **Plant a bug**: add a route that always returns HTTP 500. Push a `fix:` commit. Confirm: the canary deploys, Prometheus detects the spike, the Monitor stage fails, and the Rollback stage redeploys the previous image on both hosts automatically.
8. **Confirm rollback**: the previous image tag is running on both hosts (check `docker inspect` for the image digest).

## Common mistakes

- Polling Prometheus with `--fail` on curl — Prometheus returns HTTP 200 even for empty query results; check the JSON `result` array instead.
- Setting the canary weight on NGINX per-request rather than per-upstream — load is not evenly split.
- Not waiting for Prometheus to scrape before polling — add a 60-second warm-up sleep before the first poll.

## Success criteria

- Happy path: a `feat:` commit creates a semantic release, deploys the canary to 10% traffic, passes the error-rate check, and promotes to 100% on both hosts.
- Failure path: a planted 500-error bug triggers an automatic rollback; the previous image is running on both hosts; the pipeline reports which stage failed.
- The CHANGELOG reflects both commits (the feature and the rollback).
- No static credentials exist in the pipeline (use OIDC or a scoped deploy key).
