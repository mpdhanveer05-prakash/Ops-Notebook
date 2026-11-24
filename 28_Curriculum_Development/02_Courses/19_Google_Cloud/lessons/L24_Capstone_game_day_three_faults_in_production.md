---
id: C19-L24
title: "Capstone game day: three faults in production"
course: C19
module: C19-M6
lesson_number: 24
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

A game day is a planned exercise where the team deliberately injects faults into a production-like environment and practices diagnosing and recovering from them. This final lesson is a game day for the Brewbase architecture deployed in C19-L23. Three faults are injected in sequence. For each fault, you must: detect it using the observability tools from C19-L17, diagnose it using the diagnostic skills from C19-L04, L07, L11, L16, and L20, and recover within a target time. By the end, you will have exercised your incident response muscle across the full Brewbase stack.

## 2. Prerequisites

C19-L23 completed: Brewbase fully deployed and healthy.

## 3. Learning objectives

By completing this game day, you will demonstrate that you can:

1. Detect a service degradation from Cloud Monitoring before receiving an alert
2. Diagnose a Cloud SQL connection failure from application logs and service state
3. Roll back a bad Cloud Run deployment within 5 minutes
4. Identify and remediate an IAM misconfiguration from Cloud Audit Logs
5. Write a post-incident review for each fault using the template from C19-L20

## 4. Conceptual explanation

### Game day structure

Each fault follows a four-phase cycle:

| Phase | Action | Time budget |
|---|---|---|
| **Inject** | The fault is applied (by you, following the lab instructions) | — |
| **Detect** | Identify that something is wrong using dashboards and logs | 5 minutes |
| **Diagnose** | Identify the root cause | 10 minutes |
| **Recover** | Apply the fix and verify service returns to normal | 10 minutes |

Total time per fault: ~25 minutes. Total game day: ~90 minutes (plus 30 minutes for post-incident reviews).

### The three faults

| Fault | Description | Skills exercised |
|---|---|---|
| **Fault 1: Database connection exhaustion** | Cloud SQL Auth Proxy connection pool limit hit; app returns 500 | C19-L10, C19-L11, C19-L17 |
| **Fault 2: Bad deployment** | A new Cloud Run revision introduces a panic on order creation | C19-L13, C19-L16, C19-L20 |
| **Fault 3: Overly permissive IAM grant** | A service account is granted `roles/owner`; SCC raises a HIGH finding | C19-L02, C19-L19, C19-L20 |

## 5. Architecture and working principles

```mermaid
%% Game day fault injection and recovery
flowchart TD
    subgraph Fault 1
        F1[Inject: set max_connections=5\non Cloud SQL] --> D1[Detect: 5xx spike\nin Cloud Monitoring]
        D1 --> G1[Diagnose: Cloud Logging\npg_too_many_connections]
        G1 --> R1[Recover: increase max_connections\nor reduce Cloud Run concurrency]
    end

    subgraph Fault 2
        F2[Inject: deploy bad revision\nat 20% traffic] --> D2[Detect: error rate alert\nfires within 2 min]
        D2 --> G2[Diagnose: Cloud Run logs\npanic in /orders handler]
        G2 --> R2[Recover: gcloud run services\nupdate-traffic STABLE=100]
    end

    subgraph Fault 3
        F3[Inject: grant roles/owner\nto test SA] --> D3[Detect: SCC HIGH finding\nor log-based alert]
        D3 --> G3[Diagnose: Admin Activity log\nSetIamPolicy bindingDelta]
        G3 --> R3[Recover: revoke binding\nconfirm no active use]
    end

    style F1 fill:#ea4335,color:#fff
    style F2 fill:#ea4335,color:#fff
    style F3 fill:#ea4335,color:#fff
    style R1 fill:#34a853,color:#fff
    style R2 fill:#34a853,color:#fff
    style R3 fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The database connection surprise:** At a fintech startup, a Cloud Run service deployed with `--concurrency=80` and `--max-instances=10` could theoretically open 800 simultaneous connections to Cloud SQL. Cloud SQL's default `max_connections` for a `db-g1-small` instance is 25. Under a load test, the app saturated connections in 45 seconds. The fix: set `--concurrency=5` on Cloud Run (reducing max connections to 50), or use a connection pooler (PgBouncer) as a sidecar, or upgrade the Cloud SQL tier. This game day exercises exactly this scenario.

**The 3 AM bad revision:** An engineer deployed a new version of the Brewbase orders API at 3 AM to avoid user impact. The revision had a nil pointer dereference on order creation. With the rollout at 10% traffic, the on-call engineer's alert fired at 3:05 AM. The rollback command (`gcloud run services update-traffic ... STABLE=100`) took 8 seconds to run. By 3:08 AM the service was fully recovered. Total blast radius: 3 minutes at 10% traffic = effectively invisible to users. This game day reproduces the detection, diagnosis, and recovery.

**The service account scope creep:** A developer granted their personal service account `roles/owner` on the production project "just for one task" and forgot to revoke it. Three weeks later, a security audit discovered the grant via SCC's Security Health Analytics. The IAM audit log showed the grant was made from an external IP address at 11:45 PM. Fortunately the account had not been compromised — but the process to investigate, confirm, and revoke took 4 hours. After the game day, the team could do it in 15 minutes.

## 7. Technical demonstration (game day script)

```bash
set -euo pipefail
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# ============================================================
# FAULT 1: Database connection exhaustion
# ============================================================

echo "=== INJECTING FAULT 1: Database connection limit ==="

# Reduce max_connections to 5 (simulates a small instance under load)
gcloud sql instances patch brewbase-db \
  --database-flags=max_connections=5 \
  --project="$PROJECT"

echo "Fault 1 injected. max_connections is now 5."
echo "Generate load: open 10+ concurrent requests to /orders"
echo "Expected: HTTP 500 with 'too many connections' in Cloud Logging"

# --- Detect ---
# Cloud Monitoring: watch run.googleapis.com/request_count[5xx] spike
# Cloud Logging:
gcloud logging read \
  "resource.type=\"cloud_run_revision\"
   resource.labels.service_name=\"brewbase-orders-api\"
   textPayload=~\"too many connections|FATAL.*connection\"" \
  --freshness=5m \
  --format="table(timestamp,textPayload)" \
  --project="$PROJECT"

# --- Diagnose ---
# Check Cloud SQL metrics
gcloud logging read \
  "resource.type=\"cloudsql_database\"
   resource.labels.database_id=\"$PROJECT:brewbase-db\"
   severity>=ERROR" \
  --freshness=10m \
  --project="$PROJECT" | head -20

# Check active connections (if psql available via Auth Proxy)
# psql "host=127.0.0.1 dbname=brewbase user=postgres" -c "SELECT count(*) FROM pg_stat_activity"

# --- Recover ---
echo "=== RECOVERING FROM FAULT 1 ==="

# Option A: Increase max_connections
gcloud sql instances patch brewbase-db \
  --database-flags=max_connections=100 \
  --project="$PROJECT"

# Option B: Reduce Cloud Run concurrency (fewer connections per instance)
# gcloud run services update brewbase-orders-api \
#   --region="$REGION" \
#   --concurrency=5 \
#   --project="$PROJECT"

echo "Fault 1 recovered. Verify error rate returns to 0% in Cloud Monitoring."

# ============================================================
# FAULT 2: Bad deployment
# ============================================================

echo ""
echo "=== INJECTING FAULT 2: Bad Cloud Run revision ==="

# Deploy a "bad" revision that crashes under load (use a misconfigured image)
# In the real lab, brewbase-app-bad:v2.0.0 is a pre-built image that panics on /orders
BAD_IMAGE="us-docker.pkg.dev/google-samples/containers/gke/hello-app:2.0"

# Save the current stable revision name
STABLE_REVISION=$(gcloud run services describe brewbase-orders-api \
  --region="$REGION" \
  --format="value(status.traffic[0].revisionName)" \
  --project="$PROJECT")
echo "Current stable revision: $STABLE_REVISION"

# Deploy bad revision at 20% traffic
gcloud run deploy brewbase-orders-api \
  --image="$BAD_IMAGE" \
  --region="$REGION" \
  --no-traffic \
  --tag=bad-v2 \
  --project="$PROJECT" 2>/dev/null

NEW_BAD_REVISION=$(gcloud run revisions list \
  --service=brewbase-orders-api \
  --region="$REGION" \
  --format="value(name)" \
  --project="$PROJECT" | head -1)

gcloud run services update-traffic brewbase-orders-api \
  --region="$REGION" \
  --to-revisions="$STABLE_REVISION=80,$NEW_BAD_REVISION=20" \
  --project="$PROJECT"

echo "Fault 2 injected. Bad revision $NEW_BAD_REVISION at 20% traffic."
echo "Expected: 5xx spike on ~20% of requests"

# --- Detect ---
echo "Watch: Cloud Monitoring → run.googleapis.com/request_count[5xx] > 1%"
gcloud logging read \
  "resource.type=\"cloud_run_revision\"
   resource.labels.service_name=\"brewbase-orders-api\"
   httpRequest.status>=500" \
  --freshness=5m \
  --format="table(timestamp,httpRequest.status,httpRequest.requestUrl)" \
  --project="$PROJECT"

# --- Diagnose ---
echo "Checking which revision is producing errors..."
gcloud logging read \
  "resource.type=\"cloud_run_revision\"
   resource.labels.service_name=\"brewbase-orders-api\"
   httpRequest.status>=500" \
  --freshness=5m \
  --format="table(timestamp,resource.labels.revision_name,httpRequest.status)" \
  --project="$PROJECT"

# --- Recover ---
echo "=== RECOVERING FROM FAULT 2 ==="

gcloud run services update-traffic brewbase-orders-api \
  --region="$REGION" \
  --to-revisions="$STABLE_REVISION=100" \
  --project="$PROJECT"

echo "Fault 2 recovered. All traffic shifted back to $STABLE_REVISION."
echo "Verify: gcloud run services describe shows STABLE_REVISION at 100%"

# ============================================================
# FAULT 3: Overly permissive IAM grant
# ============================================================

echo ""
echo "=== INJECTING FAULT 3: Overly permissive IAM grant ==="

# Create a test service account
gcloud iam service-accounts create game-day-test-sa \
  --display-name="Game day test SA (temporary)" \
  --project="$PROJECT" 2>/dev/null

TEST_SA="game-day-test-sa@$PROJECT.iam.gserviceaccount.com"

# Grant roles/owner (this is the fault — never do this in production)
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:$TEST_SA" \
  --role="roles/owner" \
  --project="$PROJECT"

echo "Fault 3 injected. $TEST_SA has roles/owner."
echo "Expected: SCC Security Health Analytics HIGH finding within ~24h"
echo "Immediate detection: query Admin Activity logs"

# --- Detect ---
echo "=== DETECTING FAULT 3: IAM audit log ==="

gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Factivity\"
   protoPayload.methodName=\"SetIamPolicy\"" \
  --freshness=5m \
  --format="table(timestamp,protoPayload.authenticationInfo.principalEmail,protoPayload.requestMetadata.callerIp)" \
  --project="$PROJECT"

# --- Diagnose ---
echo "Checking binding delta for the most recent SetIamPolicy..."
gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Factivity\"
   protoPayload.methodName=\"SetIamPolicy\"" \
  --freshness=5m \
  --format=json \
  --limit=1 \
  --project="$PROJECT" | \
  python3 -c "
import sys, json
entries = json.load(sys.stdin)
if entries:
    e = entries[0]
    pp = e.get('protoPayload', {})
    deltas = pp.get('serviceData', {}).get('policyDelta', {}).get('bindingDeltas', [])
    for d in deltas:
        print(f\"{d.get('action')}: {d.get('member')} -> {d.get('role')}\")
" 2>/dev/null || echo "No recent IAM changes detected in log window"

# --- Recover ---
echo "=== RECOVERING FROM FAULT 3 ==="

# Revoke the roles/owner grant
gcloud projects remove-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:$TEST_SA" \
  --role="roles/owner" \
  --project="$PROJECT"

# Delete the test SA
gcloud iam service-accounts delete "$TEST_SA" \
  --quiet \
  --project="$PROJECT"

echo "Fault 3 recovered. roles/owner revoked; test SA deleted."
echo "Confirm: gcloud projects get-iam-policy shows no roles/owner for game-day-test-sa"
gcloud projects get-iam-policy "$PROJECT" \
  --flatten="bindings[].members" \
  --filter="bindings.role=roles/owner" \
  --format="table(bindings.members,bindings.role)"

# ============================================================
# POST-GAME DAY SUMMARY
# ============================================================

echo ""
echo "=== GAME DAY COMPLETE ==="
echo "Complete a post-incident review for each fault using the PIR template:"
echo "  1. Fault 1: Database connection exhaustion"
echo "  2. Fault 2: Bad Cloud Run revision at 20% traffic"
echo "  3. Fault 3: Overly permissive IAM grant"
echo ""
echo "PIR sections: Incident Title, Severity, Timeline, Root Cause,"
echo "  Impact, Immediate Fix, Long-term Prevention, Contributing Factors"
```

## 8. Hands-on lab

See [labs/LAB24_Game_day/README.md](../labs/LAB24_Game_day/README.md).

The lab provides:
- Load generator script: `labs/LAB24_Game_day/load-gen.sh` — sends 20 concurrent requests to Brewbase `/orders` for 60 seconds
- Bad image: `labs/LAB24_Game_day/bad-revision/Dockerfile` — a Flask app that panics on `/orders` with a 500
- PIR template: `labs/LAB24_Game_day/pir-template.md`
- Cleanup script: `labs/LAB24_Game_day/teardown.sh`

**Success criteria:**
- For each fault: detection time < 5 min, diagnosis time < 10 min, recovery time < 10 min
- Cloud Monitoring shows error rate returns to 0% after each recovery
- Three completed PIR documents
- Teardown script runs without errors; `gcloud sql instances list` shows no Brewbase instances

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Fault 1 not detected without load | Error rate stays at 0% | Run the load generator; connection errors only appear under concurrent load |
| Fault 2 rollback targets wrong revision | Error rate stays elevated | List all revisions with traffic; identify the stable one by its pre-fault creation time |
| Fault 3 Admin Activity log query returns no results | No recent IAM entries | Increase `--freshness` to `30m`; audit logs may take 5–10 minutes to appear |
| Teardown fails on Cloud SQL deletion protection | `gcloud sql instances delete` returns error | First run `gcloud sql instances patch brewbase-db --no-deletion-protection` |
| Cloud Run still shows bad revision at non-zero traffic | Traffic shift command ran but not applied | Re-run `gcloud run services update-traffic ... --to-revisions=STABLE=100` |

## 10. Best practices

1. **Run game days on a production-like staging environment** — the goal is to exercise real incident response without risking user impact; staging must be production-equivalent to surface real issues.
2. **Time each phase with a stopwatch** — the target times (5 min detect, 10 min diagnose, 10 min recover) are real SRE targets; exceeding them reveals gaps in tooling, runbooks, or access.
3. **Write PIRs immediately after the game day** — the timeline is fresh; a PIR written a week later loses precision.
4. **Rotate the fault injector role** — the person who injects the fault should not be the person who diagnoses it; they should simulate a real on-call scenario.
5. **Increase difficulty progressively** — start with one fault per game day; advance to multiple simultaneous faults to simulate correlated failures.
6. **Archive PIRs and review them before each game day** — patterns in past PIRs (the same detection step always takes 8 minutes, the runbook URL is stale) reveal systemic improvements.

## 11. Knowledge check

1. During Fault 1 (connection exhaustion), the most useful Cloud Logging query is:
   a) Search for `severity=CRITICAL` in all logs
   b) Search for `too many connections` or `FATAL.*connection` in Cloud Run revision logs
   c) Search for `resource.type=cloudsql_database` with no additional filter
   d) Check the Cloud SQL slow query log

2. The correct recovery command for Fault 2 (bad deployment) is:
   a) `gcloud run services delete brewbase-orders-api --region=REGION`
   b) `gcloud run services update-traffic brewbase-orders-api --to-revisions=STABLE_REVISION=100 --region=REGION`
   c) `gcloud run revisions delete BAD_REVISION --region=REGION`
   d) Redeploy the same image as a new revision

3. During Fault 3 (IAM misconfiguration), the Admin Activity log entry records:
   a) Which resources the service account accessed after the grant
   b) The principal who made the grant, their IP, the tool used, and the exact binding delta
   c) Only that the IAM policy changed, not what changed
   d) The grant only if made via the Google Cloud Console

4. After completing all three game day faults, the most valuable deliverable is:
   a) A graph of system metrics during the game day
   b) A post-incident review for each fault documenting timeline, root cause, impact, and prevention
   c) A list of commands that resolved each fault
   d) Screenshots of the Cloud Monitoring dashboard

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. **Conduct the full game day solo or in pairs**: inject each fault, detect, diagnose, and recover within the target times. Record your actual detection, diagnosis, and recovery times in a table.
2. **Write three post-incident reviews** using the PIR template from the lab. For each one, write a one-sentence prevention measure and implement at least one of them (for example: add the connection exhaustion alert policy, or add an alert on `roles/owner` grants).
3. **Design a Fault 4**: propose a fault not covered in this lesson (for example: Cloud Storage CMEK key disabled, Pub/Sub dead-letter queue full, GKE node pool drained). Write the inject script, the detection method, the diagnostic steps, and the recovery procedure.

## 13. Lesson summary

A game day exercises incident response in a controlled setting. This game day covered three common Brewbase faults: database connection exhaustion (detect via 5xx spike in Cloud Monitoring → diagnose from Cloud Logging `too many connections` → recover by increasing `max_connections` or reducing Cloud Run concurrency), bad deployment at 20% traffic (detect via error rate alert → diagnose from revision-tagged logs → recover by shifting traffic to the stable revision in one command), and overly permissive IAM grant (detect from Admin Activity logs or SCC → diagnose by extracting principal, IP, and binding delta → recover by revoking the binding). Each fault should be followed by a post-incident review. The skills exercised in this lesson span all six modules of C19.

## 14. Further learning

- C19 course complete — next course: C20 or the capstone project
- [Google SRE Book: Testing for Reliability](https://sre.google/sre-book/testing-reliability/) — game days, chaos engineering, and DiRT (Disaster Recovery Testing)
- [Chaos Engineering on Google Cloud](https://cloud.google.com/architecture/application-failure-injection-testing) — fault injection patterns for GCP services
- [Postmortem culture](https://sre.google/sre-book/postmortem-culture/) — blameless PIRs and learning from failures
- [Google Cloud Incident response guide](https://cloud.google.com/architecture/incident-response) — structured on-call incident management
