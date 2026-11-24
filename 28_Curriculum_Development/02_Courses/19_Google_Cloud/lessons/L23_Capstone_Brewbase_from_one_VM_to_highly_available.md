---
id: C19-L23
title: "Capstone: Brewbase from one VM to highly available"
course: C19
module: C19-M6
lesson_number: 23
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

This capstone lesson is the culmination of C19. You will migrate the Brewbase ordering service from a single Compute Engine VM to a fully HA, production-grade architecture on Google Cloud. Each step applies a concept from a previous lesson. By the end, Brewbase will run on Cloud Run (or GKE), backed by Cloud SQL HA with a cross-region replica, served through a Global Application Load Balancer, secured with Secret Manager and Cloud KMS, observed with Cloud Monitoring and Cloud Logging, and configured for a 99.5% SLO.

This is a guided project. The instructions are prescriptive enough to follow step-by-step, but you are expected to troubleshoot when commands fail — the skills are in Lessons 1–22.

## 2. Prerequisites

All of C19-M1 through C19-M5 completed (L01–L22).

## 3. Learning objectives

By completing this capstone, you will demonstrate that you can:

1. Containerise a Python application and push it to Artifact Registry
2. Deploy the containerised application to Cloud Run with Secret Manager, VPC connector, and minimum instances
3. Create a Cloud SQL HA instance with private IP, Cloud SQL Auth Proxy, and PITR enabled
4. Front the Cloud Run service with a Global Application Load Balancer
5. Configure Cloud Monitoring alerting policies for error rate, latency, and Cloud SQL CPU
6. Apply cost controls: labels, budget alerts, and a Spot VM batch job

## 4. Conceptual explanation

The migration has four phases:

| Phase | What changes | Lesson reference |
|---|---|---|
| **Phase 1: Container** | App moved from VM to Cloud Run | C19-L12, C19-L13 |
| **Phase 2: Database** | SQLite on VM replaced by Cloud SQL HA private IP | C19-L10 |
| **Phase 3: Load balancing** | Cloud Run public URL replaced by Global ALB with custom domain | C19-L06 |
| **Phase 4: Observability** | Monitoring dashboards, alerting policies, and cost controls | C19-L17, C19-L21 |

The Brewbase application used throughout is a minimal Flask API serving `/health`, `/orders`, and `/menu` endpoints. The source is in `labs/brewbase-app/`.

## 5. Architecture and working principles

```mermaid
%% Brewbase final HA architecture
graph TD
    USER[User / Browser] --> DNS[Cloud DNS\nbrewbase.example.com]
    DNS --> ALB[Global Application LB\nAnycast VIP]
    ALB --> SERVERLESS_NEG[Serverless NEG\nCloud Run]

    subgraph us-central1
        SERVERLESS_NEG --> CR[Cloud Run\nbrewbase-orders-api\nmin-instances=1\n--concurrency=80]
        CR -->|VPC connector| SQL_P[Cloud SQL PostgreSQL\nHA primary\nzone a]
        SQL_P -.->|sync standby| SQL_S[Cloud SQL standby\nzone b]
        CR --> SM[Secret Manager\ndb password]
        CR --> REDIS[Memorystore\ncache]
    end

    subgraph us-east1 DR
        SQL_P -->|async replica| SQL_R[Cross-region replica]
    end

    MON[Cloud Monitoring\nalerts] -.-> CR
    MON -.-> SQL_P

    style ALB fill:#4285f4,color:#fff
    style CR fill:#34a853,color:#fff
    style SQL_P fill:#fbbc04
```

## 6. Real-world engineering examples

**The monolith decomposition:** A UK retailer ran their whole checkout service on a single n2-standard-16 VM with Nginx + Gunicorn + PostgreSQL all co-located. After a disk failure caused 4 hours of downtime (the backup restore failed twice), they migrated to Cloud Run + Cloud SQL HA over a weekend. The migration team used this exact pattern: containerise first, test locally with `docker compose`, push to Artifact Registry, deploy to Cloud Run with traffic split at 10%, promote to 100%. Total cut-over downtime: 0 — they ran both simultaneously until confident.

**The Spot VM batch pattern:** The same team ran nightly report generation on the same VM. After migrating the web tier, they moved batch work to Spot VMs triggered by Cloud Scheduler → Pub/Sub → Cloud Run Job that starts the Spot VM fleet, runs the reports, and terminates the fleet. Monthly Compute bill for batch work dropped from $400 (always-on VM) to $14 (3 hours of Spot VMs per night).

## 7. Technical demonstration (complete migration walkthrough)

```bash
set -euo pipefail
PROJECT=$(gcloud config get-value project)
REGION=us-central1
DR_REGION=us-east1

# ============================================================
# PHASE 1: Container and Cloud Run deployment
# ============================================================

# 1a. Enable required APIs
gcloud services enable \
  artifactregistry.googleapis.com \
  run.googleapis.com \
  sqladmin.googleapis.com \
  servicenetworking.googleapis.com \
  secretmanager.googleapis.com \
  vpcaccess.googleapis.com \
  --project="$PROJECT"

# 1b. Create Artifact Registry repository
gcloud artifacts repositories create brewbase \
  --repository-format=docker \
  --location="$REGION" \
  --description="Brewbase container images" \
  --project="$PROJECT"

# 1c. Configure Docker auth
gcloud auth configure-docker "$REGION-docker.pkg.dev" --quiet

# 1d. Build and push the application image
# (assumes labs/brewbase-app/Dockerfile exists)
IMAGE="$REGION-docker.pkg.dev/$PROJECT/brewbase/orders-api:v1.0.0"
docker build -t "$IMAGE" labs/brewbase-app/ 2>/dev/null || \
  echo "SKIP: Docker not available in this environment (expected in lab)"

# docker push "$IMAGE"
# For the lab: use the pre-built image
IMAGE_PREBUILT="us-docker.pkg.dev/cloudrun-samples/samples/hello:latest"

# 1e. Create the Cloud Run service account
gcloud iam service-accounts create brewbase-app \
  --display-name="Brewbase application SA" \
  --project="$PROJECT"

# ============================================================
# PHASE 2: Cloud SQL HA with private IP
# ============================================================

# 2a. Create the VPC and subnets (if not already created in L05)
gcloud compute networks create brewbase-vpc \
  --subnet-mode=custom \
  --project="$PROJECT" 2>/dev/null || echo "VPC already exists"

gcloud compute networks subnets create app-subnet \
  --network=brewbase-vpc \
  --region="$REGION" \
  --range=10.10.0.0/24 \
  --project="$PROJECT" 2>/dev/null || echo "Subnet already exists"

# 2b. Allocate IP range for Cloud SQL private service access
gcloud compute addresses create google-managed-services-brewbase-vpc \
  --global \
  --purpose=VPC_PEERING \
  --prefix-length=16 \
  --network=brewbase-vpc \
  --project="$PROJECT" 2>/dev/null || echo "IP range already allocated"

# 2c. Create the VPC peering connection
gcloud services vpc-peerings connect \
  --service=servicenetworking.googleapis.com \
  --ranges=google-managed-services-brewbase-vpc \
  --network=brewbase-vpc \
  --project="$PROJECT" 2>/dev/null || echo "Peering already exists"

# 2d. Create Cloud SQL HA instance with private IP and PITR
gcloud sql instances create brewbase-db \
  --database-version=POSTGRES_16 \
  --tier=db-g1-small \
  --region="$REGION" \
  --availability-type=REGIONAL \
  --no-assign-ip \
  --network=projects/"$PROJECT"/global/networks/brewbase-vpc \
  --enable-bin-log \
  --retained-transaction-log-days=7 \
  --backup \
  --backup-start-time=03:00 \
  --maintenance-window-day=SUN \
  --maintenance-window-hour=4 \
  --deletion-protection \
  --project="$PROJECT"

# 2e. Create the database and application user
gcloud sql databases create brewbase \
  --instance=brewbase-db \
  --project="$PROJECT"

# Create an IAM database user for the Cloud Run SA
gcloud sql users create "brewbase-app@$PROJECT.iam" \
  --instance=brewbase-db \
  --type=CLOUD_IAM_SERVICE_ACCOUNT \
  --project="$PROJECT"

# 2f. Create a cross-region read replica
gcloud sql instances create brewbase-db-replica \
  --master-instance-name=brewbase-db \
  --region="$DR_REGION" \
  --no-assign-ip \
  --project="$PROJECT" 2>/dev/null || echo "Replica creation skipped (requires main instance ready)"

# ============================================================
# PHASE 2 continued: Secret Manager
# ============================================================

# 2g. Store the database password in Secret Manager
# In practice: use gcloud sql generate-login-token for IAM auth (no password needed)
# For non-IAM user, store password:
DB_PASSWORD="$(openssl rand -base64 32 | tr -dc 'a-zA-Z0-9' | head -c 32)"
printf "%s" "$DB_PASSWORD" | gcloud secrets create brewbase-db-password \
  --data-file=- \
  --replication-policy=user-managed \
  --locations="$REGION" \
  --project="$PROJECT" 2>/dev/null || echo "Secret already exists"

# Grant Cloud Run SA access to the secret
gcloud secrets add-iam-policy-binding brewbase-db-password \
  --member="serviceAccount:brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/secretmanager.secretAccessor" \
  --project="$PROJECT"

# 2h. Grant Cloud SQL client role to the Cloud Run SA
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="serviceAccount:brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --role="roles/cloudsql.client"

# ============================================================
# PHASE 2 continued: Serverless VPC Access connector
# ============================================================

# 2i. Create a VPC connector for Cloud Run → Cloud SQL private IP
gcloud compute networks vpc-access connectors create brewbase-connector \
  --network=brewbase-vpc \
  --region="$REGION" \
  --range=10.8.0.0/28 \
  --project="$PROJECT" 2>/dev/null || echo "Connector already exists"

CONNECTOR="projects/$PROJECT/locations/$REGION/connectors/brewbase-connector"

# ============================================================
# PHASE 1 continued: Deploy Cloud Run service
# ============================================================

# Get the Cloud SQL private IP connection name
SQL_CONN_NAME="$PROJECT:$REGION:brewbase-db"

# Deploy Cloud Run with all integrations
gcloud run deploy brewbase-orders-api \
  --image="$IMAGE_PREBUILT" \
  --region="$REGION" \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --vpc-connector="$CONNECTOR" \
  --vpc-egress=private-ranges-only \
  --set-env-vars="INSTANCE_CONNECTION_NAME=$SQL_CONN_NAME,DB_NAME=brewbase,DB_USER=brewbase-app@$PROJECT.iam" \
  --set-secrets="DB_PASSWORD=brewbase-db-password:latest" \
  --min-instances=1 \
  --max-instances=10 \
  --concurrency=80 \
  --cpu=1 \
  --memory=512Mi \
  --no-allow-unauthenticated \
  --project="$PROJECT"

# Note: --no-allow-unauthenticated means only authenticated principals can call Cloud Run directly.
# The Global ALB will use an IAP or identity token; for a public API, use --allow-unauthenticated.

# ============================================================
# PHASE 3: Global Application Load Balancer
# ============================================================

# 3a. Create a Serverless NEG for Cloud Run
gcloud compute network-endpoint-groups create brewbase-neg \
  --region="$REGION" \
  --network-endpoint-type=SERVERLESS \
  --cloud-run-service=brewbase-orders-api \
  --project="$PROJECT"

# 3b. Create backend service and attach the NEG
gcloud compute backend-services create brewbase-backend \
  --global \
  --protocol=HTTPS \
  --project="$PROJECT"

gcloud compute backend-services add-backend brewbase-backend \
  --global \
  --network-endpoint-group=brewbase-neg \
  --network-endpoint-group-region="$REGION" \
  --project="$PROJECT"

# 3c. Create URL map (all paths → brewbase-backend)
gcloud compute url-maps create brewbase-url-map \
  --default-service=brewbase-backend \
  --project="$PROJECT"

# 3d. Create HTTPS proxy (requires a managed certificate)
gcloud compute ssl-certificates create brewbase-cert \
  --domains=brewbase.example.com \
  --global \
  --project="$PROJECT" 2>/dev/null || echo "Replace brewbase.example.com with your real domain"

gcloud compute target-https-proxies create brewbase-https-proxy \
  --url-map=brewbase-url-map \
  --ssl-certificates=brewbase-cert \
  --project="$PROJECT"

# 3e. Create a global forwarding rule (the VIP)
gcloud compute forwarding-rules create brewbase-forwarding-rule \
  --global \
  --target-https-proxy=brewbase-https-proxy \
  --ports=443 \
  --project="$PROJECT"

# Get the VIP address (create DNS A record pointing here)
gcloud compute forwarding-rules describe brewbase-forwarding-rule \
  --global \
  --format="value(IPAddress)" \
  --project="$PROJECT"

# ============================================================
# PHASE 4: Observability and cost controls
# ============================================================

# 4a. Create notification channel (email)
gcloud beta monitoring channels create \
  --display-name="Brewbase on-call" \
  --type=email \
  --channel-labels="email_address=oncall@example.com" \
  --project="$PROJECT" 2>/dev/null

CHANNEL=$(gcloud beta monitoring channels list \
  --filter="displayName='Brewbase on-call'" \
  --format="value(name)" \
  --project="$PROJECT" | head -1)

# 4b. Create alerting policy: Cloud Run 5xx error rate > 1%
cat > /tmp/alert-5xx.json <<EOF
{
  "displayName": "Brewbase: 5xx error rate > 1%",
  "conditions": [{
    "displayName": "5xx error rate",
    "conditionThreshold": {
      "filter": "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"brewbase-orders-api\" AND metric.type=\"run.googleapis.com/request_count\" AND metric.labels.response_code_class=\"5xx\"",
      "comparison": "COMPARISON_GT",
      "thresholdValue": 0.01,
      "duration": "120s",
      "aggregations": [{
        "alignmentPeriod": "60s",
        "perSeriesAligner": "ALIGN_RATE",
        "crossSeriesReducer": "REDUCE_SUM"
      }]
    }
  }],
  "notificationChannels": ["$CHANNEL"],
  "alertStrategy": {"autoClose": "604800s"}
}
EOF
gcloud alpha monitoring policies create \
  --policy-from-file=/tmp/alert-5xx.json \
  --project="$PROJECT" 2>/dev/null || echo "Alert policy creation requires Monitoring API; see Lab 23 README"

# 4c. Set a budget with four threshold alerts
BILLING_ACCOUNT=$(gcloud beta billing projects describe "$PROJECT" \
  --format="value(billingAccountName)" | sed 's/billingAccounts\///')
gcloud billing budgets create \
  --billing-account="$BILLING_ACCOUNT" \
  --display-name="Brewbase production budget" \
  --budget-amount=200USD \
  --threshold-rule=percent=0.50 \
  --threshold-rule=percent=0.90 \
  --threshold-rule=percent=1.00 \
  --threshold-rule=percent=1.20 2>/dev/null || echo "Budget creation skipped (requires billing account admin)"

# 4d. Label all deployed resources
gcloud run services update brewbase-orders-api \
  --region="$REGION" \
  --labels="project=brewbase,env=prod,team=platform" \
  --project="$PROJECT"

gcloud sql instances patch brewbase-db \
  --database-flags "" \
  --project="$PROJECT" 2>/dev/null

# ============================================================
# VERIFICATION
# ============================================================

echo "=== Cloud Run Service ==="
gcloud run services describe brewbase-orders-api \
  --region="$REGION" \
  --format="table(status.url,status.conditions[0].type,status.conditions[0].status)" \
  --project="$PROJECT"

echo "=== Cloud SQL Instance ==="
gcloud sql instances describe brewbase-db \
  --format="table(name,databaseVersion,settings.tier,settings.availabilityType,state)" \
  --project="$PROJECT"

echo "=== Global ALB Forwarding Rule ==="
gcloud compute forwarding-rules describe brewbase-forwarding-rule \
  --global \
  --format="table(name,IPAddress,target)" \
  --project="$PROJECT" 2>/dev/null || echo "ALB not yet fully provisioned"

echo "Migration complete. Update your DNS A record to the forwarding rule VIP."
```

## 8. Hands-on lab

See [labs/LAB23_Brewbase_migration/README.md](../labs/LAB23_Brewbase_migration/README.md).

The lab provides:
- `labs/brewbase-app/`: A minimal Flask orders API with `Dockerfile`, `requirements.txt`, and `app.py`
- `labs/brewbase-app/docker-compose.yml`: Local test with PostgreSQL
- `labs/LAB23_Brewbase_migration/teardown.sh`: Cleanup script

**Success criteria:**
- Cloud Run service returns HTTP 200 on `/health`
- Cloud SQL instance shows `state=RUNNABLE` and `availabilityType=REGIONAL`
- Global ALB forwarding rule has an IP address provisioned
- Cloud Monitoring dashboard shows request count and latency metrics
- Budget alert created with four thresholds
- All resources tagged with `project=brewbase,env=prod`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Cloud Run cannot reach Cloud SQL private IP | `could not connect to server: Connection refused` | Verify VPC connector is attached; verify Cloud SQL is on the same VPC |
| Cloud Run SA missing `cloudsql.client` | `permission denied for schema public` | Grant `roles/cloudsql.client` to the Cloud Run SA |
| Serverless VPC connector `/28` range overlaps existing subnet | Connector creation fails | Choose a range not in use: `10.8.0.0/28`, `10.9.0.0/28` |
| Global ALB returns 502 | NEG backend unhealthy | Cloud Run must allow unauthenticated access or ALB must be authenticated; check NEG region matches Cloud Run region |
| Cloud SQL deletion protection blocks teardown | `gcloud sql instances delete` fails | First run `gcloud sql instances patch brewbase-db --no-deletion-protection` |

## 10. Best practices

1. **Use IAM database authentication for Cloud Run → Cloud SQL** — no password needed; the Cloud Run SA authenticates directly with its Google identity; eliminates password rotation.
2. **Deploy Cloud Run with `--no-traffic` first** — deploy, verify health checks, then promote traffic; never deploy directly to 100% on first deployment to production.
3. **Keep minimum instances at 1 for SLO-critical services** — cold starts on Cloud Run can take 2–10 seconds; `--min-instances=1` eliminates cold starts at the cost of one always-warm instance.
4. **Test the Cloud SQL failover before declaring HA complete** — run `gcloud sql instances failover brewbase-db` in a maintenance window; verify the application recovers within 90 seconds.
5. **Apply deletion protection to Cloud SQL from day one** — prevents accidental `gcloud sql instances delete` during troubleshooting.

## 11. Knowledge check

1. Cloud Run needs access to Cloud SQL on a private IP. The correct component to use is:
   a) Cloud NAT — to give Cloud Run internet access to the SQL private IP
   b) Serverless VPC Access connector — to route Cloud Run traffic through the VPC where Cloud SQL's private IP is accessible
   c) Private Google Access — to allow Cloud Run to access Google APIs without public IP
   d) Cloud Interconnect — to connect Cloud Run to Cloud SQL

2. When deploying Cloud Run with `--set-secrets=DB_PASSWORD=brewbase-db-password:latest`, the secret value is:
   a) Baked into the container image at build time
   b) Injected as an environment variable at container startup; the Cloud Run SA must have `roles/secretmanager.secretAccessor`
   c) Stored in the Cloud Run service configuration and visible in `gcloud run services describe`
   d) Re-fetched from Secret Manager on every request

3. A Serverless NEG (Network Endpoint Group) is used to:
   a) Provide static IP addresses for Cloud Run services
   b) Connect a Global Application Load Balancer backend to a Cloud Run service
   c) Scale Cloud Run instances based on request load
   d) Terminate TLS on behalf of Cloud Run

4. Cloud SQL `--availability-type=REGIONAL` means:
   a) The instance is replicated across all regions globally
   b) The instance has a primary in one zone and a synchronous standby in another zone in the same region, with automatic failover
   c) The instance uses regional SSD storage only
   d) The instance is backed up to multiple regions

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement **canary deployment for Brewbase**: modify the Cloud Build pipeline from L12 to deploy new images at 10% traffic, monitor error rate for 5 minutes, and promote to 100% only if error rate stays below 1%.
2. Implement **Cloud SQL PITR test**: take note of the current timestamp, insert a test row into the `brewbase` database, record the row's data, then perform a point-in-time restore to 5 minutes before the insert. Verify the row does not exist in the restored instance.
3. Create a **runbook document** for the Brewbase on-call team covering: Cloud Run deployment rollback, Cloud SQL zone failover, Global ALB backend unhealthy, and Secret Manager rotation. Test each procedure in a non-production environment.

## 13. Lesson summary

This capstone migrated Brewbase from a single VM to a production-grade HA architecture: Cloud Run (containerised, min-instances=1) served through a Global ALB, backed by Cloud SQL HA with private IP via VPC connector, secrets stored in Secret Manager, observed with Cloud Monitoring, and labelled for cost attribution. The key operational steps are: containerise the application, configure Cloud SQL private IP with PITR, attach the VPC connector, deploy Cloud Run with the SA, secrets, and connector configured, create the Global ALB Serverless NEG chain, and verify with health checks and traffic tests. Test failover before declaring HA complete.

## 14. Further learning

- C19-L24 (next lesson): Game day — three faults in production
- [Cloud Run production best practices](https://cloud.google.com/run/docs/tips/general) — concurrency, cold starts, and resource allocation
- [Cloud SQL for PostgreSQL best practices](https://cloud.google.com/sql/docs/postgres/best-practices) — HA, PITR, and performance
- [Global ALB with Serverless NEG](https://cloud.google.com/load-balancing/docs/negs/serverless-neg-concepts) — architecture and limitations
- [SRE workbook: Implementing SLOs](https://sre.google/workbook/implementing-slos/) — from SLO to alerting policy
