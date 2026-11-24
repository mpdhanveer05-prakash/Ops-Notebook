---
id: C19-L13
title: "Cloud Run services for Brewbase"
course: C19
module: C19-M4
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Cloud Run is Google Cloud's fully managed container platform. You bring a container; Cloud Run handles provisioning, scaling from zero, TLS termination, and traffic routing. For Brewbase, the stateless API services — the orders API, the menu API, and the notification sender — are ideal Cloud Run workloads. This lesson covers deploying, configuring, and operating Cloud Run services: revision management, traffic splitting, VPC connectivity for database access, and minimum instances to eliminate cold starts.

## 2. Prerequisites

- C19-L12 completed: container image in Artifact Registry
- C19-L10 completed: Cloud SQL for Brewbase
- C19-L05 completed: VPC networking

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy a Cloud Run service from an Artifact Registry image with a service account, environment variables from Secret Manager, and VPC connector
2. Manage revisions: deploy an update and split traffic between two revisions
3. Configure minimum instances to prevent cold starts on latency-sensitive services
4. Connect a Cloud Run service to Cloud SQL via Auth Proxy (the sidecar pattern)
5. Use Cloud Run Jobs for batch workloads

## 4. Conceptual explanation

### Cloud Run model

A **Cloud Run service** is a named endpoint. Each deployment creates a new **revision** — an immutable snapshot of the container, configuration, and environment. Traffic is routed to revisions by percentage.

```
Service: brewbase-orders-api
  └── Revision: brewbase-orders-api-00001-abc (100% traffic)
  └── Revision: brewbase-orders-api-00002-xyz (0% traffic — canary)
```

Scaling: Cloud Run scales from 0 to max-instances based on request concurrency. Scale-to-zero means no VM charges when no requests are arriving — but it means a cold start for the next request.

### Cold starts and minimum instances

A **cold start** is the time it takes to boot a new container instance: typically 500ms–3s depending on image size and framework. For latency-sensitive APIs, set `--min-instances=1` to keep one instance warm at all times. This incurs a small idle charge.

**Rule of thumb:**
- APIs serving interactive users: `--min-instances=1` (or more for high traffic)
- Batch processors, webhooks, low-priority backends: `--min-instances=0`

### VPC connector (Serverless VPC Access)

By default, Cloud Run requests go through the public internet, even to private resources in your VPC. To reach Cloud SQL on private IP or any other VPC resource, attach a **Serverless VPC Access connector**:

```bash
gcloud compute networks vpc-access connectors create brewbase-connector \
  --network=brewbase-vpc \
  --region=us-central1 \
  --range=10.8.0.0/28   # /28 reserved exclusively for the connector
```

Then reference it in the service: `--vpc-connector=brewbase-connector --vpc-egress=private-ranges-only`.

### Secret Manager integration

Cloud Run can inject secrets as environment variables or volume-mounted files, pulled at startup from Secret Manager. This eliminates secrets in environment variables baked into the image:

```bash
gcloud run deploy brewbase-api \
  --set-secrets=DB_PASSWORD=brewbase-db-password:latest
```

The Cloud Run service account needs `roles/secretmanager.secretAccessor` on the secret.

### Cloud Run Jobs

**Cloud Run Jobs** run a container to completion and exit — no HTTP listener needed. Use for database migrations, batch imports, report generation, and scheduled tasks. Triggered manually, via Cloud Scheduler, or from a Pub/Sub message.

## 5. Architecture and working principles

```mermaid
%% Cloud Run services for Brewbase
graph TD
    ALB[Global Load Balancer] --> ORDERS[Cloud Run\nbrewbase-orders-api]
    ALB --> MENU[Cloud Run\nbrewbase-menu-api]

    ORDERS -->|VPC connector| VPC[brewbase-vpc]
    MENU -->|VPC connector| VPC
    VPC --> SQL[Cloud SQL\nbrewbase-db]
    VPC --> PUBSUB[Pub/Sub topic\norder-events]

    ORDERS -->|Secret Manager| SM[brewbase-db-password\nbrewbase-jwt-secret]

    CS[Cloud Scheduler] -->|trigger| JOB[Cloud Run Job\nbrewbase-nightly-report]
    JOB -->|VPC connector| SQL

    style ALB fill:#4285f4,color:#fff
    style ORDERS fill:#34a853,color:#fff
    style MENU fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The cold start SLA breach:** A fintech API running on Cloud Run with zero minimum instances was acceptable during development. At launch, the first morning's traffic spike (users opening the app after overnight inactivity) produced 3–4 second response times as containers cold-started. Setting `--min-instances=2` eliminated the 99th-percentile latency spike and brought the service within its 500ms SLA.

**The traffic split canary:** A team needed to deploy a riskier database migration change to a small fraction of traffic first. They deployed a new revision, split traffic 95/5 between old and new, monitored error rates for 30 minutes, then shifted to 100% on the new revision when no anomalies appeared. Rolling back was instant: set traffic back to 100% on the previous revision.

**The secret in the image layer:** An engineer baked a database password into the Docker image as an environment variable. The image was pushed to a shared Artifact Registry, where colleagues with `artifactregistry.reader` could inspect environment variables using `docker inspect`. Migrating to `--set-secrets` removed the secret from the image entirely.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
AR_IMAGE="$REGION-docker.pkg.dev/$PROJECT/brewbase/api:latest"
SA="brewbase-app@$PROJECT.iam.gserviceaccount.com"

# --- Enable APIs ---
gcloud services enable \
  run.googleapis.com \
  vpcaccess.googleapis.com \
  --project="$PROJECT"

# --- Create Serverless VPC Access connector ---
gcloud compute networks vpc-access connectors create brewbase-connector \
  --network=brewbase-vpc \
  --region="$REGION" \
  --range=10.8.0.0/28 \
  --min-instances=2 \
  --max-instances=10 \
  --project="$PROJECT"

# --- Create a secret for DB password ---
echo -n "supersecretpassword" | \
  gcloud secrets create brewbase-db-password \
  --data-file=- \
  --project="$PROJECT"

gcloud secrets add-iam-policy-binding brewbase-db-password \
  --member="serviceAccount:$SA" \
  --role="roles/secretmanager.secretAccessor" \
  --project="$PROJECT"

# --- Deploy Cloud Run service ---
gcloud run deploy brewbase-orders-api \
  --image="$AR_IMAGE" \
  --region="$REGION" \
  --service-account="$SA" \
  --vpc-connector=brewbase-connector \
  --vpc-egress=private-ranges-only \
  --set-env-vars="PORT=8080,DB_HOST=10.0.3.5,DB_NAME=brewbase" \
  --set-secrets="DB_PASSWORD=brewbase-db-password:latest" \
  --min-instances=1 \
  --max-instances=20 \
  --concurrency=80 \
  --timeout=30s \
  --no-allow-unauthenticated \
  --project="$PROJECT"

# Get the service URL
SERVICE_URL=$(gcloud run services describe brewbase-orders-api \
  --region="$REGION" \
  --format="value(status.url)" \
  --project="$PROJECT")

# --- Deploy a new revision and split traffic ---
gcloud run deploy brewbase-orders-api \
  --image="$AR_IMAGE" \
  --region="$REGION" \
  --service-account="$SA" \
  --no-traffic \
  --tag=canary \
  --project="$PROJECT"

# Split 90/10
gcloud run services update-traffic brewbase-orders-api \
  --region="$REGION" \
  --to-revisions=LATEST=10 \
  --project="$PROJECT"

# Full traffic to latest on success
gcloud run services update-traffic brewbase-orders-api \
  --region="$REGION" \
  --to-latest \
  --project="$PROJECT"

# --- List revisions ---
gcloud run revisions list \
  --service=brewbase-orders-api \
  --region="$REGION" \
  --project="$PROJECT"

# --- Create a Cloud Run Job ---
gcloud run jobs create brewbase-nightly-report \
  --image="$AR_IMAGE" \
  --region="$REGION" \
  --service-account="$SA" \
  --vpc-connector=brewbase-connector \
  --set-env-vars="REPORT_TYPE=nightly,DB_HOST=10.0.3.5" \
  --set-secrets="DB_PASSWORD=brewbase-db-password:latest" \
  --max-retries=3 \
  --task-timeout=600s \
  --project="$PROJECT"

# Run the job manually
gcloud run jobs execute brewbase-nightly-report \
  --region="$REGION" \
  --project="$PROJECT"

# --- Cleanup ---
# gcloud run services delete brewbase-orders-api --region="$REGION" --quiet
# gcloud run jobs delete brewbase-nightly-report --region="$REGION" --quiet
# gcloud compute networks vpc-access connectors delete brewbase-connector --region="$REGION" --quiet
# gcloud secrets delete brewbase-db-password --quiet
```

## 8. Hands-on lab

See [labs/LAB13_Brewbase_API_on_Cloud_Run/README.md](../labs/LAB13_Brewbase_API_on_Cloud_Run/README.md).

**Goal:** Deploy the Brewbase API image to Cloud Run with a VPC connector, inject the database password via Secret Manager, verify the service responds, deploy a second revision, split traffic 90/10, then shift to 100%.

**Success criteria:**
- `curl -H "Authorization: Bearer $(gcloud auth print-identity-token)" $SERVICE_URL` returns HTTP 200
- Two revisions listed with correct traffic percentages during the split
- `gcloud run services describe` shows no public access and VPC connector attached
- Service deleted and Cloud Run billing confirmed stopped

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `--allow-unauthenticated` on internal API | Public internet access to database API | Use `--no-allow-unauthenticated`; protect with an internal load balancer or IAP |
| VPC connector range overlaps existing subnet | Connector creation fails | Use a /28 range that does not overlap any existing subnet CIDR |
| Secret not accessible to service account | Service fails at startup with Secret Manager error | Grant `roles/secretmanager.secretAccessor` on the secret resource, not just the project |
| Cold starts causing timeouts | First request every few minutes times out | Set `--min-instances=1` for latency-sensitive services |
| VPC egress set to `all-traffic` | All outbound traffic routes through VPC; external internet broken | Use `--vpc-egress=private-ranges-only` unless all traffic must go through VPC |

## 10. Best practices

1. **Never allow unauthenticated access on internal APIs** — use `--no-allow-unauthenticated` and protect with Cloud IAP or internal load balancer.
2. **Inject all secrets from Secret Manager** — `--set-secrets` pulls the latest version at startup; no secrets in the image or environment variables.
3. **Set `--max-instances` to prevent runaway scaling** — without a limit, a traffic spike can spawn thousands of instances and produce unexpected costs.
4. **Use `--concurrency=80` as a starting point** — the right value depends on how much memory/CPU each request uses; monitor and tune.
5. **Tag revisions for traffic control** — `--tag=canary` gives a revision a stable URL for testing before shifting traffic.
6. **Use Cloud Run Jobs for batch work** — do not poll a Cloud Run service with a cron; use a Cloud Run Job triggered by Cloud Scheduler.

## 11. Knowledge check

1. A Cloud Run revision is:
   a) A running container instance
   b) An immutable snapshot of a service's container, configuration, and environment created on each deploy
   c) A traffic routing rule between services
   d) A named version of a container image in Artifact Registry

2. Minimum instances in Cloud Run:
   a) Set the maximum number of concurrent requests per instance
   b) Keep the specified number of instances warm to eliminate cold starts, at the cost of idle instance charges
   c) Define the minimum memory allocation per instance
   d) Prevent the service from scaling below a minimum request rate

3. A Serverless VPC Access connector:
   a) Exposes a Cloud Run service to the public internet
   b) Allows Cloud Run services to reach resources in a VPC using private IP addresses
   c) Provides a managed certificate for the Cloud Run service URL
   d) Routes Cloud SQL traffic without an Auth Proxy

4. Cloud Run Jobs:
   a) Run continuously and serve HTTP requests
   b) Run a container to completion and exit; suitable for batch, migration, and scheduled work
   c) Replace Cloud Run services for stateless workloads
   d) Are triggered only by Pub/Sub messages

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Enable **Cloud Armor** WAF protection on the Global Load Balancer in front of the Cloud Run service. Add a rule to block requests with `User-Agent: sqlmap`. Verify the rule blocks a test request.
2. Configure a **Cloud Run scheduled job** using Cloud Scheduler to run `brewbase-nightly-report` at 02:00 UTC every day. Verify the schedule in Cloud Scheduler and run it manually to confirm.
3. Use **Cloud Run volumes** (Secret Manager volume mount instead of environment variable) to inject the database password as a file at `/secrets/db-password`. Update the application to read from this file and redeploy.

## 13. Lesson summary

Cloud Run manages container scaling, TLS, and traffic routing. Each deploy creates an immutable revision; traffic is split between revisions by percentage for canary deployments. Cold starts are eliminated with `--min-instances=1` for latency-sensitive services. Serverless VPC Access connectors connect Cloud Run services to VPC resources using private IP. Secrets are injected via `--set-secrets` from Secret Manager — never baked into images or plain environment variables. Cloud Run Jobs run containers to completion for batch work. Always set `--max-instances` to prevent runaway scaling costs.

## 14. Further learning

- [Cloud Run services](https://cloud.google.com/run/docs/deploying) — deployment options and configuration
- [Traffic management](https://cloud.google.com/run/docs/rollouts-rollbacks-traffic-migration) — revisions, splits, and rollbacks
- [Serverless VPC Access](https://cloud.google.com/vpc/docs/serverless-vpc-access) — connector setup and egress options
- [Cloud Run Jobs](https://cloud.google.com/run/docs/create-jobs) — job creation, triggering, and scheduling
- [Secret Manager integration](https://cloud.google.com/run/docs/configuring/services/secrets) — environment variable and volume mount options
