---
id: C19-L16
title: "Troubleshooting: services that will not deploy"
course: C19
module: C19-M4
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

A deployment pipeline that worked yesterday may fail today because an image tag changed, a Workload Identity annotation was missed, a container port was wrong, or the Cloud Build service account lost a permission. This lesson teaches a methodical approach to diagnosing failed Cloud Run deployments, failed Cloud Build jobs, and stuck Kubernetes pods — the three most common deployment failure modes in Brewbase's platform.

## 2. Prerequisites

- C19-L12 completed: Artifact Registry and Cloud Build
- C19-L13 completed: Cloud Run services
- C19-L15 completed: GKE Autopilot

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose a failed Cloud Build step by reading build logs and finding the failing step
2. Fix five Cloud Run deployment failures: image pull error, missing permission, wrong port, failed health check, missing VPC connector
3. Diagnose a pod stuck in `Pending`, `CrashLoopBackOff`, `ImagePullBackOff`, and `OOMKilled`
4. Use `kubectl describe`, `kubectl logs`, and `kubectl events` to find root causes in GKE
5. Write a deployment failure runbook with five failure patterns

## 4. Conceptual explanation

### Cloud Build failure diagnosis

Cloud Build failures appear in the build log. Each step shows its output and exit code. A step exits non-zero when it fails; subsequent steps are skipped.

**Reading a failed build:**
1. Open the build in the Console: Cloud Build → History → click the failing build
2. Find the first red step — this is the failing step, not the last one
3. Read that step's log output — it contains the actual error message
4. Common failures: missing permissions (`denied: Permission denied`), missing image tag (`not found`), test failure, substitution variable undefined

**Cloud Build SA permissions needed for Brewbase:**
- `roles/artifactregistry.writer` — push images
- `roles/run.developer` — deploy Cloud Run services
- `roles/secretmanager.secretAccessor` — read secrets during build
- `roles/cloudsql.client` — run database migrations during build

### Cloud Run deployment failure patterns

| Failure | Cloud Run error | Root cause |
|---|---|---|
| Image pull | `The image you provided could not be pulled` | Image tag does not exist; SA missing `artifactregistry.reader` |
| Health check | `Container failed to start` | App not listening on `$PORT`; `PORT` not set; startup crash |
| VPC connector | `The VPC Access connector does not exist` | Connector name wrong or in different region |
| Secret access | `Error: failed to retrieve secret` | SA missing `secretmanager.secretAccessor` on the secret |
| Permission | `PERMISSION_DENIED when deploying` | Deploying SA missing `roles/run.developer` |

The key Cloud Run diagnostic tool: **Cloud Logging** with filter `resource.type="cloud_run_revision"`.

### Kubernetes pod states

| State | Meaning | Diagnosis |
|---|---|---|
| `Pending` | Pod not scheduled onto a node | `kubectl describe pod` → Events: insufficient resources, node selector mismatch |
| `ImagePullBackOff` | Cannot pull image | Wrong image name/tag; missing `imagePullSecrets` or Workload Identity |
| `CrashLoopBackOff` | Container starts then exits; Kubernetes keeps retrying | `kubectl logs` → check exit code and last log lines |
| `OOMKilled` | Container exceeded memory limit | Increase `resources.limits.memory` or fix memory leak |
| `Running` but not `Ready` | Readiness probe failing | `kubectl describe pod` → probe result; check endpoint |

## 5. Architecture and working principles

```mermaid
%% Deployment failure diagnosis tree
flowchart TD
    FAIL[Deployment fails] --> WHERE{Where does it fail?}
    WHERE -->|Cloud Build| CBLOG[Read build log\nFind first failing step]
    CBLOG --> CBPERM{Permission denied?}
    CBPERM -- Yes --> GRANT[Grant required role to\nCloud Build SA]
    CBPERM -- No --> CBMSG[Read error message:\nimage/tag/test failure]

    WHERE -->|Cloud Run| CRLOG[gcloud logging read\nresource.type=cloud_run_revision]
    CRLOG --> PORT{App on PORT?}
    PORT -- No --> SETPORT[Set PORT env var\nor fix app listen address]
    PORT -- Yes --> IMGPULL{Image pull failure?}
    IMGPULL -- Yes --> ARTIAM[Grant artifactregistry.reader\nto Cloud Run SA]

    WHERE -->|GKE pod| KUBECTL[kubectl describe pod\nkubectl logs]
    KUBECTL --> STATE{Pod state?}
    STATE -->|Pending| RESOURCES[Check node resources\nand taints]
    STATE -->|ImagePullBackOff| WLID[Check Workload Identity\nor imagePullSecrets]
    STATE -->|CrashLoopBackOff| LOGS[kubectl logs --previous\ncheck exit code]
    STATE -->|OOMKilled| MEM[Increase memory limit]

    style FAIL fill:#ea4335,color:#fff
    style GRANT fill:#34a853,color:#fff
    style SETPORT fill:#34a853,color:#fff
    style ARTIAM fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The `$PORT` gotcha:** A developer deployed a Cloud Run service from a Python Flask app that hardcoded `app.run(port=5000)`. Cloud Run injects the `PORT` environment variable (usually 8080) and routes all traffic to that port. Because the app was not listening on `$PORT`, the health check failed and the deployment was rolled back. The fix: change the app to `app.run(port=int(os.environ.get("PORT", 8080)))`.

**The CrashLoopBackOff with no logs:** A pod reached `CrashLoopBackOff` but `kubectl logs` showed nothing. The container was crashing so fast that Kubernetes deleted the previous log before it could be read. `kubectl logs --previous` showed the last 10 lines before the crash: a missing config file. The fix: mount the config from a ConfigMap.

**The pending pod with no capacity:** An Autopilot cluster was receiving new pods with `resources.requests.cpu: "32"` (32 cores — a typo for `"32m"`). No node could accommodate 32-core pods; they stayed `Pending`. `kubectl describe pod` showed `0/N nodes available: N Insufficient cpu`. The fix: correct the resource request to `"32m"` and the pods scheduled immediately.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Fault 1: Diagnose a failing Cloud Build step ---
# List recent builds and find failures
gcloud builds list \
  --filter="status=FAILURE" \
  --limit=5 \
  --format="table(id,startTime,status,logUrl)" \
  --project="$PROJECT"

# Read the log for the most recent failure
BUILD_ID=$(gcloud builds list --filter="status=FAILURE" --limit=1 \
  --format="value(id)" --project="$PROJECT")
gcloud builds log "$BUILD_ID" --project="$PROJECT" 2>/dev/null || \
  echo "No failed builds found"

# Check Cloud Build SA permissions
PROJECT_NUMBER=$(gcloud projects describe "$PROJECT" --format="value(projectNumber)")
CB_SA="${PROJECT_NUMBER}@cloudbuild.gserviceaccount.com"
gcloud projects get-iam-policy "$PROJECT" \
  --flatten="bindings[].members" \
  --filter="bindings.members:$CB_SA" \
  --format="table(bindings.role)"

# --- Fault 2: Diagnose a failed Cloud Run deployment ---
SERVICE="brewbase-orders-api"

# Read Cloud Run revision logs
gcloud logging read \
  "resource.type=\"cloud_run_revision\"
   resource.labels.service_name=\"$SERVICE\"
   severity>=WARNING" \
  --freshness=30m \
  --format="table(timestamp,textPayload,httpRequest.status)" \
  --project="$PROJECT" 2>/dev/null || echo "No recent Cloud Run warning logs"

# Check if service is using the wrong port
gcloud run services describe "$SERVICE" \
  --region="$REGION" \
  --format="value(spec.template.spec.containers[0].ports[0].containerPort)" \
  --project="$PROJECT" 2>/dev/null

# --- Fault 3: Diagnose GKE pod states ---
CLUSTER=brewbase-cluster
gcloud container clusters get-credentials "$CLUSTER" \
  --region="$REGION" \
  --project="$PROJECT" 2>/dev/null || echo "Cluster not available"

# List pods with non-Running states
kubectl get pods --namespace=brewbase 2>/dev/null | grep -v "Running\|Completed" || \
  echo "kubectl not available or no non-Running pods"

# Describe a specific failing pod
# kubectl describe pod POD_NAME --namespace=brewbase

# Get previous container logs (useful for CrashLoopBackOff)
# kubectl logs POD_NAME --namespace=brewbase --previous --tail=50

# Check events for the namespace
# kubectl get events --namespace=brewbase --sort-by='.lastTimestamp'

# --- Fault 4: Check OOMKilled pods ---
# kubectl get pods --namespace=brewbase -o json | \
#   python3 -c "
# import sys,json
# pods = json.load(sys.stdin)
# for pod in pods.get('items', []):
#     for cs in pod.get('status', {}).get('containerStatuses', []):
#         term = cs.get('lastState', {}).get('terminated', {})
#         if term.get('reason') == 'OOMKilled':
#             print(f\"{pod['metadata']['name']}: OOMKilled, exitCode={term['exitCode']}\")
# "

# --- Fault 5: Verify Workload Identity for ImagePullBackOff ---
# kubectl get serviceaccount brewbase-api --namespace=brewbase -o yaml | \
#   grep iam.gke.io

# --- Cloud Run health check diagnosis ---
# Deploy a service with a wrong health check path to simulate the fault
gcloud run deploy cr-debug-svc \
  --image="gcr.io/google-samples/hello-app:1.0" \
  --region="$REGION" \
  --no-allow-unauthenticated \
  --port=8080 \
  --project="$PROJECT" 2>/dev/null

gcloud run services describe cr-debug-svc \
  --region="$REGION" \
  --format="value(status.conditions)" \
  --project="$PROJECT" 2>/dev/null

# Clean up debug service
gcloud run services delete cr-debug-svc \
  --region="$REGION" --quiet 2>/dev/null || true
```

## 8. Hands-on lab

See [labs/LAB16_Five_deployment_failures/README.md](../labs/LAB16_Five_deployment_failures/README.md).

**Goal:** A setup script creates five deployment failures: a Cloud Build step missing the AR Writer role, a Cloud Run service with the wrong port, a Cloud Run service with a missing VPC connector, a GKE pod in CrashLoopBackOff, and a GKE pod in ImagePullBackOff. Learners diagnose and fix each.

**Success criteria:**
- Cloud Build completes with all steps green
- Cloud Run service responds to `curl` with HTTP 200
- GKE pods both show `Running` and `Ready`
- Five-fault runbook completed with symptom, evidence, root cause, minimum fix, prevention

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Hardcoded port in Cloud Run app | Health check fails; `Container failed to start` | Use `int(os.environ.get("PORT", 8080))` or equivalent |
| Reading only the last failing step in Cloud Build | Fixing the wrong thing | Always find the FIRST failing step in the log |
| `kubectl logs` with no `--previous` on CrashLoopBackOff | No log output | Add `--previous` to see the last container's logs before it crashed |
| Fixing Cloud Run by redeploying without understanding cause | Same error on next deploy | Read the log first; fix configuration before redeploying |
| Missing `--namespace` on kubectl commands | Commands act on `default` namespace | Always specify `--namespace=brewbase` |

## 10. Best practices

1. **Never deploy without reading the previous revision's health check status** — a failing health check on the new revision means Cloud Run immediately rolls back; read the log before attempting a fix.
2. **Use `kubectl events` as the first GKE diagnostic step** — events are chronological and show the reason for every scheduling, pulling, and starting decision.
3. **Check the Cloud Build SA's IAM before the build runs** — a CI/CD preflight script that verifies permissions before building saves time.
4. **Set `--timeout` on Cloud Run deployments** — a deployment that hangs waiting for a health check times out gracefully rather than blocking indefinitely.
5. **Write a runbook entry for every new deployment failure pattern** — the same failures recur as new engineers join the team or new environments are provisioned.

## 11. Knowledge check

1. A Cloud Run service returns `Container failed to start` on deployment. The most likely cause is:
   a) The image tag does not exist in Artifact Registry
   b) The application is not listening on the port specified by the `PORT` environment variable
   c) The VPC connector is misconfigured
   d) The service account is missing `roles/run.invoker`

2. A GKE pod in `ImagePullBackOff` state most likely indicates:
   a) The pod's memory limit was exceeded
   b) The container image name or tag is wrong, or the service account lacks permission to pull from Artifact Registry
   c) The readiness probe is failing
   d) The node has insufficient CPU

3. `kubectl logs --previous` shows logs from:
   a) The currently running container instance
   b) The previous terminated container instance (useful when a pod is CrashLoopBackOff)
   c) All previous deployments of the pod
   d) The init container

4. In a Cloud Build log, the first failing step is:
   a) Always the last step in the YAML
   b) The step whose exit code is non-zero; subsequent steps are skipped
   c) The step that takes the longest
   d) The step with the most log output

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Cloud Build step that runs before the Docker build and checks whether the Cloud Build SA has `roles/artifactregistry.writer`. The step should exit non-zero (failing the build) if the role is missing, with a clear error message.
2. Create a `Makefile` target `diagnose-deployment` that: checks the last Cloud Run revision's health, lists non-Running pods in the `brewbase` namespace, and reports the last 5 Cloud Build failures with their log URLs.
3. Configure **Cloud Build notifications** via Pub/Sub to send a message to a Slack-compatible webhook when a build fails. Test by introducing a syntax error in `cloudbuild.yaml`.

## 13. Lesson summary

Deployment failures fall into three categories: Cloud Build step failures (read the log, find the first failing step, check SA permissions), Cloud Run deployment failures (service not listening on `$PORT`, image pull failure, missing VPC connector), and Kubernetes pod failures (Pending — insufficient resources, ImagePullBackOff — wrong image or Workload Identity, CrashLoopBackOff — read `kubectl logs --previous`, OOMKilled — increase memory limit). Always read the full error message before making changes. Fix one thing at a time and re-verify. Write a runbook entry for each new failure pattern.

## 14. Further learning

- [Cloud Build troubleshooting](https://cloud.google.com/build/docs/troubleshooting) — build failure patterns and log locations
- [Cloud Run deployment troubleshooting](https://cloud.google.com/run/docs/troubleshooting) — container startup failure patterns
- [Kubernetes pod lifecycle](https://kubernetes.io/docs/concepts/workloads/pods/pod-lifecycle/) — pod phases, conditions, and container states
- [GKE troubleshooting](https://cloud.google.com/kubernetes-engine/docs/troubleshooting) — cluster, node, and workload issues
- [kubectl cheat sheet](https://kubernetes.io/docs/reference/kubectl/cheatsheet/) — commands for describe, logs, events, and exec
