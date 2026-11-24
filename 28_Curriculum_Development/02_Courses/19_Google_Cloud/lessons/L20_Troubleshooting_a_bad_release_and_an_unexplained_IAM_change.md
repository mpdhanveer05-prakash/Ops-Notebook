---
id: C19-L20
title: "Troubleshooting: a bad release and an unexplained IAM change"
course: C19
module: C19-M5
lesson_number: 20
status: draft
validated_on: null
level: intermediate
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

Two of the most consequential incidents in cloud operations are a bad release that degrades a production service, and an unexplained IAM change that grants unexpected access. The first requires fast diagnosis and rollback using observability data. The second is a security investigation that uses Cloud Audit Logs to reconstruct exactly who did what and when. This lesson walks through both scenarios as a simulation: a Brewbase deployment goes wrong, and separately, an IAM binding appears that no one on the team recognises.

## 2. Prerequisites

- C19-L17 completed: Cloud Monitoring and Cloud Logging
- C19-L19 completed: Security Command Center and audit logs
- C19-L13 completed: Cloud Run traffic management (rollback mechanics)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Detect a bad release using Cloud Monitoring dashboards and error rate alerts
2. Roll back a Cloud Run service and a GKE Deployment within 5 minutes of detection
3. Use Cloud Audit Logs to reconstruct an IAM change: who made it, from which IP, using which credential
4. Determine whether an IAM change was authorised or potentially malicious
5. Write a post-incident review (PIR) covering timeline, root cause, and prevention

## 4. Conceptual explanation

### Detecting a bad release

After a deployment, watch these indicators for the first 10 minutes:

| Indicator | Tool | Threshold |
|---|---|---|
| Error rate | Cloud Monitoring → `run.googleapis.com/request_count[5xx]` | > 1% of requests |
| p99 latency | Cloud Monitoring → `run.googleapis.com/request_latencies` | > 2× baseline |
| Health check | Load balancer backend health | Any backend `UNHEALTHY` |
| Application logs | Cloud Logging → `severity=ERROR` | Errors absent before deploy |

**Decision rule:** If error rate exceeds 1% for more than 2 minutes after deployment, roll back. Do not wait for a full root cause analysis during the incident.

### Rolling back Cloud Run

```bash
# List revisions and their traffic allocation
gcloud run revisions list --service=SERVICE --region=REGION

# Roll back: shift 100% traffic to the previous stable revision
gcloud run services update-traffic SERVICE \
  --region=REGION \
  --to-revisions=STABLE_REVISION_ID=100
```

Cloud Run traffic split is instantaneous — rollback completes in seconds.

### Rolling back a GKE Deployment

```bash
# Check rollout status
kubectl rollout status deployment/DEPLOYMENT_NAME --namespace=NAMESPACE

# Roll back to the previous version
kubectl rollout undo deployment/DEPLOYMENT_NAME --namespace=NAMESPACE

# Verify rollback
kubectl rollout status deployment/DEPLOYMENT_NAME --namespace=NAMESPACE
```

GKE rollout undo uses the previous `ReplicaSet` — a copy of the previous pod spec is kept in Kubernetes. By default, 10 `RevisionHistoryLimit` versions are retained.

### Investigating an IAM change

Cloud Audit Logs record every IAM change as an **Admin Activity** log with `methodName=SetIamPolicy`. The log entry contains:

- `protoPayload.authenticationInfo.principalEmail` — who made the change
- `protoPayload.requestMetadata.callerIp` — from which IP
- `protoPayload.requestMetadata.callerSuppliedUserAgent` — which tool (gcloud, Console, Terraform)
- `protoPayload.serviceData.policyDelta.bindingDeltas` — exactly which members and roles were added or removed
- `timestamp` — when it happened

**Key questions for an IAM investigation:**
1. Was this a known CI/CD pipeline action? Check the `callerSuppliedUserAgent`.
2. Was the IP internal or external? Check `callerIp` against known office/VPN ranges.
3. Was the principal a service account or a human? Service accounts in pipelines are expected; unexpected human-account changes are higher risk.
4. Did the change grant a broad role (owner, editor) or a narrow one? Broad grants are higher risk.

## 5. Architecture and working principles

```mermaid
%% Incident response workflow
flowchart TD
    ALERT[Alert fires:\n5xx rate > 1%] --> DETECT[Identify: which service,\nwhich revision, since when]
    DETECT --> COMPARE{Is error rate\nfrom new revision?}
    COMPARE -- Yes --> ROLLBACK[Roll back:\ngcloud run services\nupdate-traffic]
    COMPARE -- No --> DEEPER[Investigate upstream:\nCloud SQL, Pub/Sub, dependencies]
    ROLLBACK --> VERIFY[Verify: error rate\nreturns to baseline]
    VERIFY --> PIR[Write post-incident review]

    IAM_ALERT[SCC Alert:\nunexpected IAM binding] --> AUDIT[Query Admin Activity logs:\nSetIamPolicy]
    AUDIT --> WHO[Identify: principal, IP, tool, time]
    WHO --> KNOWN{Known pipeline\nor authorised change?}
    KNOWN -- Yes --> DOCUMENT[Document: expected change, close]
    KNOWN -- No --> ESCALATE[Escalate: security incident\nrevoke binding, investigate]

    style ALERT fill:#ea4335,color:#fff
    style IAM_ALERT fill:#ea4335,color:#fff
    style ROLLBACK fill:#34a853,color:#fff
    style ESCALATE fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The 3-minute rollback:** A team deployed a Cloud Run revision that introduced a database connection leak. The connection pool exhausted within 2 minutes of the deployment; Cloud SQL refused new connections; Cloud Run returned 503. The on-call engineer had an alert policy on 5xx rate with a 2-minute condition window. The alert fired; the engineer identified the new revision in the Cloud Monitoring deployment marker overlay; the rollback command ran in 15 seconds. Total duration: 7 minutes from deploy to full recovery.

**The Terraform service account:** A security analyst noticed an IAM binding granting `roles/owner` to an unfamiliar service account. The Admin Activity log showed: `callerSuppliedUserAgent: "terraform/1.9.0"`, `callerIp: "10.5.0.12"` (internal CI/CD runner), `principalEmail: "terraform-ci@project.iam.gserviceaccount.com"`. The service account name matched the CI/CD SA; the IP matched the CI/CD network. The change was legitimate but poorly scoped — the team updated the Terraform configuration to use `roles/compute.admin` instead of `roles/owner` and documented the change.

**The external owner grant:** A different analyst found an `roles/owner` grant to `attacker@gmail.com` in the Admin Activity logs. `callerIp: "194.0.0.1"` was an external IP not in any known range. `callerSuppliedUserAgent: "Mozilla/5.0 (Console)"` indicated manual Console action. The compromised account was `admin-dev@company.com`, which had no MFA enabled. The grant was revoked within 5 minutes; the account was suspended; password and MFA were reset. Lessons: enforce MFA on all privileged accounts and alert on `roles/owner` grants from external IPs.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Scenario 1: Detect and roll back a bad Cloud Run release ---

# Simulate a bad deployment (a revision that crashes)
gcloud run deploy brewbase-orders-api \
  --image="gcr.io/google-samples/hello-app:1.0" \
  --region="$REGION" \
  --no-traffic \
  --tag=bad-release \
  --project="$PROJECT" 2>/dev/null

# Check revisions
gcloud run revisions list \
  --service=brewbase-orders-api \
  --region="$REGION" \
  --format="table(name,active,trafficPercent,creationTimestamp)" \
  --project="$PROJECT" 2>/dev/null

# Roll back to the previous stable revision (replace REVISION_NAME)
# STABLE=$(gcloud run revisions list --service=brewbase-orders-api --region="$REGION" \
#   --filter="trafficPercent=100" --format="value(name)" --project="$PROJECT" | tail -1)
# gcloud run services update-traffic brewbase-orders-api \
#   --region="$REGION" \
#   --to-revisions="$STABLE=100" \
#   --project="$PROJECT"

# Verify error rate after rollback
gcloud logging read \
  "resource.type=\"cloud_run_revision\"
   resource.labels.service_name=\"brewbase-orders-api\"
   httpRequest.status>=500" \
  --freshness=5m \
  --format="table(timestamp,httpRequest.status,httpRequest.requestUrl)" \
  --project="$PROJECT" 2>/dev/null | head -20

# --- Scenario 2: Investigate an IAM change ---

# Query Admin Activity logs for all IAM policy changes
gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Factivity\"
   protoPayload.methodName=\"SetIamPolicy\"" \
  --freshness=24h \
  --format="table(timestamp,protoPayload.authenticationInfo.principalEmail,protoPayload.requestMetadata.callerIp,protoPayload.requestMetadata.callerSuppliedUserAgent)" \
  --project="$PROJECT"

# Get detailed binding changes for the most recent IAM change
gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Factivity\"
   protoPayload.methodName=\"SetIamPolicy\"" \
  --freshness=1h \
  --format=json \
  --limit=1 \
  --project="$PROJECT" | \
  python3 -c "
import sys, json
entries = json.load(sys.stdin)
if entries:
    e = entries[0]
    pp = e.get('protoPayload', {})
    print('Principal:', pp.get('authenticationInfo', {}).get('principalEmail'))
    print('IP:', pp.get('requestMetadata', {}).get('callerIp'))
    print('Agent:', pp.get('requestMetadata', {}).get('callerSuppliedUserAgent', '')[:80])
    deltas = pp.get('serviceData', {}).get('policyDelta', {}).get('bindingDeltas', [])
    for d in deltas:
        print(f\"{d.get('action')}: {d.get('member')} → {d.get('role')}\")
"

# Check for owner/editor grants in the last 7 days (potential over-permissive grants)
gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Factivity\"
   protoPayload.methodName=\"SetIamPolicy\"
   protoPayload.serviceData.policyDelta.bindingDeltas.role=(roles/owner OR roles/editor)" \
  --freshness=168h \
  --format="table(timestamp,protoPayload.authenticationInfo.principalEmail,protoPayload.requestMetadata.callerIp)" \
  --project="$PROJECT"

# --- Create an alert for owner/editor grants from external IPs ---
# (This is a Findings-based query; for a real alert, use SCC or a log-based alert policy)
# gcloud alpha monitoring policies create --policy-from-file=... (see Lab 20 for full policy JSON)
```

## 8. Hands-on lab

See [labs/LAB20_Bad_release_and_IAM_investigation/README.md](../labs/LAB20_Bad_release_and_IAM_investigation/README.md).

**Goal:** Part A — a Cloud Run deployment is set to 20% traffic on a broken revision; use Cloud Monitoring to detect the elevated error rate and roll back traffic to 0% on the bad revision. Part B — a Terraform run has applied an IAM binding that the team does not recognise; use Admin Activity logs to identify the principal, IP, and tool that made the change.

**Success criteria:**
- Error rate returns to baseline within 5 minutes of rolling back
- Admin Activity log query returns the exact principal and IP that made the IAM change
- Post-incident review document completed with 5-section template (timeline, root cause, impact, fix, prevention)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Rolling back to a revision that was also bad | Error rate stays high | Check which revision had zero errors before the bad deploy; roll back to that one |
| IAM audit log query too narrow | No results | Widen the time window; audit logs may take 5–10 minutes to appear |
| Revoking the IAM binding before confirming it is malicious | Legitimate pipeline breaks | Always identify the principal first; confirm it is not a known automation before revoking |
| PIR written without specific timeline | Root cause analysis incomplete | Use Cloud Logging timestamps and Cloud Monitoring metric timeline to reconstruct exact sequence |

## 10. Best practices

1. **Deploy with traffic splitting, not 100% all-at-once** — a 95/5 split (or canary) limits blast radius; roll back affects only 5% of users.
2. **Set an alerting policy on error rate before each major release** — lower the threshold temporarily during the deployment window.
3. **Never revoke an IAM binding during a live incident without confirmation** — revoking the wrong binding can break a legitimate service and compound the incident.
4. **Require MFA on all human accounts with IAM Admin access** — most unexpected IAM changes trace back to compromised accounts without MFA.
5. **Alert on broad role grants** — create a log-based alert policy that fires when `roles/owner` or `roles/editor` is granted; require approval before suppressing.

## 11. Knowledge check

1. The fastest way to roll back a bad Cloud Run revision is:
   a) Delete the revision and redeploy the previous image
   b) Update traffic allocation to shift 100% to the previous stable revision
   c) Redeploy the previous image as a new revision
   d) Restart the Cloud Run service

2. Cloud Audit Admin Activity logs record an IAM change with:
   a) The changed IAM policy in full but not who made the change
   b) The principal, IP, tool, timestamp, and exact binding deltas
   c) Only the new binding; the previous binding is not recorded
   d) Only changes made via the Console, not via gcloud or Terraform

3. `protoPayload.requestMetadata.callerSuppliedUserAgent` in an IAM audit log entry reveals:
   a) The user's browser version
   b) The tool used to make the change (gcloud, Terraform, Console, SDK)
   c) The service account's application name
   d) The region from which the change was made

4. During a bad release investigation, you should:
   a) Identify root cause before rolling back
   b) Roll back first if error rate exceeds threshold, then investigate
   c) Wait for the development team to confirm the issue before acting
   d) Restart all Cloud Run instances and re-evaluate

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a **deployment safety script** `safe-deploy.sh` that: deploys to 10% traffic, waits 3 minutes, checks the 5xx error rate, shifts to 100% if error rate < 1%, or rolls back if error rate ≥ 1%.
2. Create a **log-based alert policy** that fires when an `SetIamPolicy` Admin Activity log entry contains `roles/owner` or `roles/editor` in the `bindingDeltas`. Test by temporarily granting `roles/viewer` and confirm the alert does not fire (too low risk), then grant `roles/editor` and confirm it fires.
3. Write a post-incident review template as a Markdown document with sections: Incident Title, Severity, Timeline, Root Cause, Impact, Immediate Fix, Long-term Prevention, and Contributing Factors. Use it for a practice scenario.

## 13. Lesson summary

A bad release is best detected by an alerting policy on error rate with a 2-minute condition window; the response is to roll back traffic allocation to the previous stable revision. Cloud Run rollback is instantaneous — shift traffic with one `gcloud` command. GKE rollback uses `kubectl rollout undo`. An unexplained IAM change is investigated through Admin Activity logs: query `methodName=SetIamPolicy`, extract the principal, IP, and tool, and determine whether the change was authorised. Never revoke a binding during investigation without confirming it is not from a legitimate pipeline. Write a post-incident review after every incident above a severity threshold.

## 14. Further learning

- [Cloud Run traffic management](https://cloud.google.com/run/docs/rollouts-rollbacks-traffic-migration) — rollback and traffic split commands
- [Kubernetes rollout undo](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/#rolling-back-a-deployment) — revision history and rollback mechanics
- [Cloud Audit Logs: IAM changes](https://cloud.google.com/iam/docs/audit-logging) — log structure and investigation queries
- [Google SRE Book: Incident Management](https://sre.google/sre-book/managing-incidents/) — incident response framework
- [Post-Incident Review template](https://sre.google/workbook/postmortem-culture/) — Google SRE postmortem format and blameless culture
