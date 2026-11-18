---
id: C11-L28
course: C11
module: C11-M7
title: A production-style pipeline with automated rollback
level: advanced
type: hands-on
estimated_minutes: 300
prerequisites: [C11-L23, C11-L25, C11-L27]
environment: local-vm
cost: "Free (public GitHub repository and ephemeral self-hosted runner; staging and production are local VMs with NGINX, Compose and Prometheus)."
tools: ["GitHub Actions", "Docker Compose", "NGINX", "Prometheus", "Alertmanager", "git, bash", "jq", "curl"]
diagrams: []
labs: [C11-LAB28]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# A production-style pipeline with automated rollback

## 1. Lesson introduction

The `orders-api` pipeline built across this module has individual strengths: it builds once, pins the digest, runs tests, scans for vulnerabilities. But it is not yet a single end-to-end system. The security gate is a separate workflow. The staging deployment does not validate before promoting to production. If production breaks, an engineer must manually redeploy while Slack fills with incident noise. The DORA metrics lead cannot measure deployment frequency or change failure rate because the pipeline does not emit events.

This lesson assembles all the parts into one coherent pipeline and adds the two things that make it production-grade: automated rollback triggered by health and metric checks, and deployment events that allow DORA metrics to be derived from the pipeline's own data.

**The problem this lesson solves:** a pipeline that is not just a collection of jobs, but a system with a known failure mode (automated rollback), observable behaviour (deployment events) and a written runbook for the edge cases the automation cannot handle.

## 2. Prerequisites

- C11-L23: canary deployment with automated analysis and traffic splitting.
- C11-L25: pipeline security (OWASP CI/CD Top 10, security gates, SBOM, signing).
- C11-L27: pipeline optimisation (caching, parallelism, job sizing, cost).
- C11-L17 or C11-L18: multi-environment deployments and approvals.
- C11-L19: OIDC and secrets management.
- Prometheus at the concept level: metrics, alert rules, alertmanager. Full depth in C25.
- Blue-green and canary concepts from C11-L22 and C11-L23.

**Self-check:**

1. What is "build once"? (The image is built once in CI, tagged by digest, and every environment deploys that exact digest. No stage rebuilds the image.)
2. What is a DORA metric? (One of four delivery performance metrics: deployment frequency, lead time for changes, change failure rate, failed deployment recovery time. Defined by the DORA research program.)
3. What is expand-and-contract for database migrations? (A two-phase migration pattern: first expand the schema to support both old and new code simultaneously, deploy the new code, then contract by removing what the old code needed. Prevents breaking running instances during rollout.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Assemble a pipeline that builds once, gates on tests and security, promotes by digest and releases progressively.
2. Implement automated rollback to the last known-good release triggered by post-deployment health and metric checks.
3. Emit deployment events that allow DORA metrics to be calculated from the pipeline's own data.
4. Write the runbook and a design note that justify each stage, gate and rollback decision.

## 4. Conceptual explanation

### 4.1 End-to-end pipeline design

A production-style pipeline has seven concerns in sequence:

| Concern | Stage | Key gate |
|---|---|---|
| Code quality | PR checks | Tests pass, linting passes |
| Build and package | Main build | Image built and pushed by digest |
| Security | Security gates | SAST, SCA, SBOM, no critical CVEs |
| Publish | Publish | Digest and provenance recorded |
| Dev/staging | Progressive deployment | Health checks pass |
| Database migration | Schema stage | Expand-only, no destructive change |
| Production | Canary + rollback | Error rate and latency within thresholds |

Each stage is a gate: if it fails, the pipeline stops. The design principle is "fail fast and fail loudly": the cheapest checks (lint, unit tests) run first; the slowest checks (integration tests, security scans) run after. A pipeline that runs security scans before unit tests wastes time on most failures.

### 4.2 Artifact immutability and provenance

The build stage produces one artifact: an OCI image digest. Everything downstream uses that digest.

**Digest pinning in Compose:**

```yaml
services:
  orders-api:
    image: nexus.local:5000/brewbase/orders-api@sha256:${IMAGE_DIGEST}
```

**Provenance** is the record of where the artifact came from: which repository, which commit, which workflow. SLSA provenance attestations (C11-L25) are attached to the digest. For this lesson, the pipeline records the digest, the commit SHA, the workflow run URL and the author in a JSON envelope stored in the pipeline artifact store and in the GitHub Release.

### 4.3 Staging blue-green, production canary with analysis

**Staging uses blue-green.** Staging is an integration environment; speed of feedback matters more than traffic granularity. The current version runs on the blue slot; the new version is deployed to green. Health checks run against green; if they pass, NGINX switches traffic in one step. If they fail, green is torn down and blue stays live.

**Production uses canary.** Production has real users. The canary receives 10 % of traffic first. A 10-minute analysis window checks error rate and p99 latency against thresholds. If both are within bounds, the canary is promoted to 100 %; if either exceeds the threshold, automated rollback fires.

### 4.4 Automated rollback: last known-good record

Automated rollback requires three things:

1. **A known-good record**: the digest and version of the last successful production deployment, stored durably.
2. **A trigger**: the analysis window exceeds the error-rate or latency threshold, or the health check fails.
3. **An idempotent rollback job**: a job that, given the last known-good digest, runs the full deployment to 100 % with that digest. Idempotent means running it twice leaves the system in the same state.

**Storing the known-good record:**

```bash
# After a successful production promotion
echo "{\"digest\":\"$IMAGE_DIGEST\",\"version\":\"$VERSION\",\"deployed_at\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"}" \
  > /opt/brewbase/known-good.json
```

The known-good file lives on the production VM (outside the container) so it survives a container restart. A more robust option is a Git-backed config file or a secrets manager entry (C21), but the file is sufficient for the lab.

**Triggering rollback from a Prometheus alert:**

```yaml
# alerting rule
groups:
  - name: orders-api
    rules:
      - alert: OrdersApiHighErrorRate
        expr: sum(rate(http_requests_total{job="orders-api",status=~"5.."}[1m])) /
              sum(rate(http_requests_total{job="orders-api"}[1m])) > 0.05
        for: 2m
        labels:
          severity: critical
          service: orders-api
        annotations:
          summary: "orders-api error rate > 5% for 2 minutes"
```

Alertmanager receives the alert and calls a webhook: a small script on the production VM that reads `known-good.json` and triggers a GitHub Actions workflow dispatch with the last known-good digest.

### 4.5 Database migration: expand and contract

Database changes are the most dangerous part of a deployment. A migration that renames or removes a column will break old application instances still running. Expand-and-contract avoids this:

**Phase 1 (expand):**
- Add the new column (nullable or with a default).
- Write to both old and new columns in the application code.
- Deploy the new application code.
- Backfill the new column.

**Phase 2 (contract, in a later deployment):**
- Remove the old column.
- Remove the dual-write logic.

The pipeline enforces this: the migration stage runs `psql` to apply only expand migrations. A CI check (`scripts/check-migrations.sh`) rejects any migration that drops a column or changes a type until the contract phase is explicitly approved. The lab includes two migrations: one correct expand, one incorrect drop that the check rejects.

### 4.6 Deployment events and DORA metrics

DORA metrics require knowing when a deployment happened, whether it succeeded, and when a failure was resolved. The pipeline emits a structured event at each deployment outcome.

**Deployment event schema (emitted to Prometheus Pushgateway and to a log file):**

```json
{
  "event_type": "deployment",
  "service": "orders-api",
  "version": "1.5.0",
  "digest": "sha256:abc123",
  "environment": "production",
  "outcome": "success|failure|rollback",
  "deployed_at": "2026-11-18T14:32:00Z",
  "workflow_run_url": "https://github.com/org/repo/actions/runs/12345",
  "commit_sha": "9f3ab1c",
  "pr_merged_at": "2026-11-18T13:50:00Z"
}
```

**DORA metric derivation:**

| Metric | Derived from |
|---|---|
| Deployment frequency | Count of `outcome: success` events per time window |
| Lead time for changes | `deployed_at` - `pr_merged_at` from the event |
| Change failure rate | Count of `outcome: rollback` / count of all events |
| Failed deployment recovery time | Time between `outcome: failure` and next `outcome: success` for the same service |

An observability platform (Grafana + Loki or Grafana + Prometheus, covered in C25) can query these events to produce a DORA dashboard. For the lab, the events are written to a JSON log file and a simple `scripts/dora.sh` script computes the four metrics.

### 4.7 Notifications and runbook

**Notifications.** The pipeline sends a Slack (or generic webhook) message at three points: deployment started, deployment succeeded, and rollback triggered. The message includes the version, environment, workflow run URL and (for rollback) the reason.

**Runbook: manual override, freeze and break-glass.**

The runbook lives at `docs/runbook-orders-api-deploy.md` and covers:

1. **Manual promotion:** how to trigger a production deployment from the GitHub Actions UI with a specific digest.
2. **Freeze:** how to disable the pipeline's ability to deploy to production (disable the workflow, or add a protection rule with no approved hours) and how to re-enable it.
3. **Break-glass:** how to SSH to the production VM and run the rollback script manually if the pipeline is unavailable.
4. **Stale known-good record:** what to do if `known-good.json` is missing or outdated (the rollback job fails; fall back to manual deployment of the last released version).

### Key terms

| Term | Definition |
|---|---|
| build once | The image is built exactly once; every environment deploys the same digest |
| known-good record | The digest and version of the last successful production deployment, used as the rollback target |
| idempotent rollback | A rollback job that, run any number of times, leaves the system in the same (previous) state |
| DORA metrics | Deployment frequency, lead time for changes, change failure rate, failed deployment recovery time |
| expand-and-contract | A two-phase database migration pattern that avoids breaking running instances during schema changes |
| deployment event | A structured log entry or metric emitted at each deployment outcome, used to compute DORA metrics |
| break-glass | An emergency procedure to bypass the normal pipeline and deploy or rollback manually |

## 5. Architecture and working principles

```mermaid
%% C11-D15 Production-style delivery pipeline with rollback paths
flowchart TD
    PR["PR checks\nlint + unit tests\n< 3 min"]
    BUILD["Build stage\ndocker buildx + push\ncapture digest"]
    SEC["Security stage\nSAST trivy + grype\nSBOM + provenance\nfail on critical CVE"]
    SCHEMA["Schema stage\nexpand migration only\ncheck-migrations.sh gate"]
    STAGING["Staging: blue-green\nhealth check green slot\nswitch NGINX on pass\nrollback on fail"]
    CANARY["Production: canary 10%\n10-min analysis window\nPrometheus: error rate + p99"]
    PROMOTE["Promote to 100%\nupdate known-good.json\nemit success event"]
    ROLLBACK["Automated rollback\nread known-good.json\ndeploy previous digest\nemit rollback event"]
    NOTIFY["Slack notification\nstarted / success / rollback"]

    PR -->|merge to main| BUILD
    BUILD --> SEC
    SEC --> SCHEMA
    SCHEMA --> STAGING
    STAGING -->|pass| CANARY
    STAGING -->|fail| ROLLBACK
    CANARY -->|within thresholds| PROMOTE
    CANARY -->|exceeds threshold| ROLLBACK
    PROMOTE --> NOTIFY
    ROLLBACK --> NOTIFY
```

## 6. Real-world engineering examples

**Automated rollback preventing a midnight incident.** A platform team deployed a new checkout handler at 23:00. The canary analysis window detected a 7 % error rate (threshold: 5 %) within 8 minutes. The automated rollback triggered, deployed the previous digest, and sent a Slack message: "Rollback to 1.4.9 triggered: error rate 7.1% > 5% threshold. Run: https://...". The on-call engineer woke to a resolved incident rather than an active one.

**Expand-and-contract in practice.** A team removed a deprecated column in a Friday deployment. Three running API instances still read the column. All three started returning 500. Rollback restored the application code but not the database column. The incident lasted 45 minutes. After the incident, the team adopted expand-and-contract: the column was re-added, the new code was deployed, and the column was removed in the following sprint.

**DORA metrics from pipeline events.** An engineering director asked the team for their deployment frequency. The answer came from `scripts/dora.sh` in 10 seconds: 4.3 deployments per day, lead time 42 minutes, change failure rate 2.1 %, mean recovery time 12 minutes. The numbers drove a conversation about test coverage and not about the measurement process.

## 7. Technical demonstration

**Workflow excerpt: canary analysis and automated rollback**

```yaml
  deploy-production:
    runs-on: [self-hosted, brewbase]
    environment: production
    needs: [deploy-staging, migrate-schema]
    steps:
      - name: Deploy canary (10%)
        run: |
          export IMAGE_DIGEST="${{ needs.build.outputs.digest }}"
          bash scripts/deploy-canary.sh 10
          echo "CANARY_START=$(date +%s)" >> $GITHUB_ENV

      - name: Analysis window (10 min)
        run: |
          END=$(($(date +%s) + 600))
          while [ $(date +%s) -lt $END ]; do
            ERROR_RATE=$(curl -sf "http://prometheus:9090/api/v1/query" \
              --data-urlencode 'query=sum(rate(http_requests_total{job="orders-api",status=~"5.."}[1m]))/sum(rate(http_requests_total{job="orders-api"}[1m]))' \
              | jq -r '.data.result[0].value[1] // "0"')
            P99=$(curl -sf "http://prometheus:9090/api/v1/query" \
              --data-urlencode 'query=histogram_quantile(0.99,sum(rate(http_request_duration_seconds_bucket{job="orders-api"}[1m]))by(le))' \
              | jq -r '.data.result[0].value[1] // "0"')
            echo "error_rate=$ERROR_RATE p99=$P99"
            if (( $(echo "$ERROR_RATE > 0.05" | bc -l) )); then
              echo "ERROR_RATE_EXCEEDED=true" >> $GITHUB_ENV
              exit 1
            fi
            sleep 30
          done

      - name: Promote canary to 100%
        if: success()
        run: |
          bash scripts/deploy-canary.sh 100
          DIGEST="${{ needs.build.outputs.digest }}"
          VERSION="${{ needs.build.outputs.version }}"
          echo "{\"digest\":\"$DIGEST\",\"version\":\"$VERSION\",\"deployed_at\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"}" \
            > /opt/brewbase/known-good.json
          bash scripts/emit-deploy-event.sh success "$DIGEST" "$VERSION" production

      - name: Automated rollback
        if: failure()
        run: |
          KNOWN_GOOD=$(cat /opt/brewbase/known-good.json)
          PREV_DIGEST=$(echo $KNOWN_GOOD | jq -r .digest)
          PREV_VERSION=$(echo $KNOWN_GOOD | jq -r .version)
          echo "Rolling back to $PREV_VERSION ($PREV_DIGEST)"
          IMAGE_DIGEST=$PREV_DIGEST bash scripts/deploy-canary.sh 100
          bash scripts/emit-deploy-event.sh rollback "$PREV_DIGEST" "$PREV_VERSION" production
```

**Expected output on rollback:**

```
error_rate=0.071 p99=0.312
error_rate=0.068 p99=0.298
Error: ERROR_RATE_EXCEEDED
Rolling back to 1.4.9 (sha256:prev123)
Switched NGINX upstream to 1.4.9
Deployment event emitted: rollback 1.4.9 production
```

**DORA metrics script:**

```bash
#!/usr/bin/env bash
# scripts/dora.sh - compute DORA metrics from deploy-events.jsonl
LOG=/opt/brewbase/deploy-events.jsonl
WINDOW="${1:-7d}"   # last 7 days by default

jq -s "
  map(select(.deployed_at >= \"$(date -u -d \"-$WINDOW\" +%Y-%m-%dT%H:%M:%SZ)\")) |
  {
    deployments: length,
    successes: map(select(.outcome==\"success\")) | length,
    rollbacks:  map(select(.outcome==\"rollback\")) | length,
    change_failure_rate: (map(select(.outcome==\"rollback\")) | length) / length * 100
  }
" $LOG
```

**Expected output:**

```json
{
  "deployments": 23,
  "successes": 22,
  "rollbacks": 1,
  "change_failure_rate": 4.35
}
```

## 8. Hands-on lab

**C11-LAB28: Ship orders-api like production**

Full instructions: `labs/LAB28_Ship_Orders_Api_Like_Production/README.md`

**Overview.** You build the full end-to-end pipeline: PR checks, main build with security gate, schema migration check, staging blue-green deployment, production canary with analysis, automated rollback and DORA event emission. You set up Prometheus and an alertmanager webhook on the production VM. You trigger a successful release, then trigger a rollback by injecting a high error rate into the canary. You verify that `known-good.json` is updated after success and unchanged after rollback, and run `scripts/dora.sh` to show the metrics. As a stretch goal, write the Alertmanager webhook handler that triggers `workflow_dispatch` from an alert.

**Tier:** local-vm. **Cost:** Free (public GitHub repository and ephemeral self-hosted runner; staging and production are local VMs).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Rollback deploys the wrong version | `known-good.json` was updated before the analysis window completed | Write `known-good.json` only in the `Promote to 100%` step, not in the `Deploy canary` step |
| Analysis window always passes even during errors | Prometheus scrape interval is longer than the analysis check interval | Ensure Prometheus scrapes `orders-api` every 15 s; check `scrape_interval` in `prometheus.yml` |
| `bc` not found in the runner | Alpine-based runner image lacks `bc` | Install `bc` in the runner provisioning script, or use `awk` for the comparison |
| Schema stage blocks on a correct expand migration | `check-migrations.sh` has a false-positive regex matching `CREATE` as destructive | Audit the script's pattern; `DROP`, `ALTER COLUMN ... DROP DEFAULT` and `ALTER TABLE ... RENAME COLUMN` are destructive; `CREATE` and `ADD COLUMN` are not |
| DORA change failure rate is 0% | No rollback events are in the log file | Trigger a deliberate rollback and confirm the event is written |
| `workflow_dispatch` from alertmanager webhook fails | The PAT used in the webhook has expired or insufficient permissions | Use a fine-grained PAT with `actions: write` on the repository; check expiry |
| Known-good record is stale after a manual deployment | Manual deployment bypassed the pipeline's `known-good.json` update step | The runbook must include updating `known-good.json` manually after a break-glass deployment |

## 10. Best practices

1. **Fail the cheapest checks first.** Run lint and unit tests in the PR check before merging. Run integration tests and security scans in the main build stage after merge. Never scan before unit tests pass.
2. **Store the known-good record outside the container.** On the host filesystem (`/opt/brewbase/`) or in a secrets manager. A container restart must not lose it.
3. **Make rollback idempotent.** The rollback script must produce the same outcome whether run once or three times. Avoid state-dependent steps in rollback.
4. **Emit deployment events at the step level, not the workflow level.** An event emitted at workflow end does not capture which step failed. Emit at promotion success, at rollback trigger and at any failure that requires a human.
5. **Test the rollback path before you need it.** Run a quarterly drill: inject an error rate above the threshold and verify the rollback fires. Update the runbook if it does not.
6. **Document the break-glass procedure.** The runbook must tell an on-call engineer, unfamiliar with the pipeline, how to deploy or rollback manually from an SSH session. Write it for 3 AM.
7. **Keep migration stages separate from application stages.** A migration that fails should not roll back the application code. The expand phase is applied before the application deploys; the contract phase is a separate pipeline run.

## 11. Knowledge check

Answers are in `exercises/L28_answers.md`.

1. **(Multiple choice)** At which point in the pipeline should `known-good.json` be updated?
   a) After the canary is deployed at 10%  b) After the analysis window passes and the canary is promoted to 100%  c) After staging passes  d) After the security gate passes

2. **(Conceptual)** Explain expand-and-contract with a concrete example. What breaks if a team runs both phases in one deployment?

3. **(Practical)** Write the GitHub Actions YAML for the analysis-window step that runs for 10 minutes, samples Prometheus every 30 seconds, and exits non-zero if the error rate exceeds 5 %.

4. **(Scenario)** The rollback job fires but `known-good.json` is missing. What should the rollback script do, and what does the runbook say the on-call engineer should do?

5. **(Conceptual)** Name the four DORA metrics and explain how each is derived from the deployment event schema defined in this lesson.

6. **(Scenario)** A developer manually SSH'd to the production VM and ran `docker compose up -d` with a newer image, bypassing the pipeline. The next automated rollback read the stale `known-good.json` and deployed an old version. What process change prevents this?

7. **(Practical)** Write the deployment event JSON for a successful production deployment of version 1.5.1 at 2026-11-18T14:32:00Z with digest `sha256:abc123`.

8. **(Conceptual)** What is a break-glass procedure and when should it be used? List three conditions under which the pipeline's automated flow cannot handle a production incident.

## 12. Practical assignment

**Scenario.** The Brewbase platform team needs a production-grade pipeline for `orders-api` with automated rollback and DORA instrumentation.

**Requirements.** Complete **C11-LAB28** and in addition:

1. The pipeline has seven stages in the order: PR checks, build, security gate, schema migration, staging blue-green, production canary, promote/rollback.
2. The security gate fails on a critical CVE (demonstrate by injecting a known vulnerable package version and showing the pipeline stop).
3. The schema migration stage rejects a migration that drops a column; show the rejection message.
4. Staging uses blue-green; show NGINX switching from blue to green slot after health checks pass.
5. Production uses a 10-minute canary at 10 %; inject an error rate above 5 % after 3 minutes and show the automated rollback.
6. `known-good.json` is updated after a successful promotion and unchanged after rollback.
7. Each deployment outcome writes an event to `deploy-events.jsonl`; `scripts/dora.sh` prints all four DORA metrics.
8. The runbook (`docs/runbook-orders-api-deploy.md`) covers manual promotion, freeze, break-glass and stale known-good.
9. `bash check.sh` prints PASS for every check.

Acceptance: pipeline run screenshots for each stage; evidence of CVE gate stopping the pipeline; evidence of rollback; DORA metrics output; check script passes. Hints: `exercises/L28_hints.md`. Reference solution: `exercises/L28_solution.md`.

## 13. Lesson summary

- A production-style pipeline has seven concerns in order: PR checks, build, security, publish, schema migration, staging deployment, production canary; each is a gate.
- Build once: the image digest is captured in the build stage and every downstream stage uses that digest; no stage rebuilds the image.
- Automated rollback needs three things: a known-good record (digest outside the container), a trigger (health or metric threshold), and an idempotent rollback job.
- Expand-and-contract is the safe pattern for database migrations; running both phases in one deployment breaks running instances.
- Deployment events (a structured JSON log at each outcome) allow DORA metrics (frequency, lead time, change failure rate, recovery time) to be computed from the pipeline's own data.
- The runbook documents manual override, freeze and break-glass; it must be readable by an on-call engineer at 3 AM with no prior context.

**Next:** C11-L29 is the pipeline troubleshooting capstone.

## 14. Further learning

All optional.

- **DORA research program** (Google Cloud DevOps Research): the four metrics, how to measure them, what drives improvement. https://dora.dev/
- **SLSA (Supply-chain Levels for Software Artifacts)** (OpenSSF): provenance, build integrity levels, attestation format. https://slsa.dev/
- **GitHub Actions workflow dispatch** (GitHub): triggering workflows programmatically via API. https://docs.github.com/en/actions/using-workflows/events-that-trigger-workflows#workflow_dispatch
- **Prometheus alerting rules** (Prometheus): rule syntax, `for` clause, annotations, alertmanager integration. https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/
- **Expand-and-contract pattern** (Martin Fowler): detailed description with migration examples. https://www.martinfowler.com/bliki/ParallelChange.html
