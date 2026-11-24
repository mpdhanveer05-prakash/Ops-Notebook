---
id: C19-L08
title: "Compute Engine and managed instance groups"
course: C19
module: C19-M3
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Compute Engine is Google Cloud's IaaS layer. While Brewbase's long-term destination is Cloud Run and GKE, Compute Engine remains the foundation for lift-and-shift migrations, stateful workloads that do not containerise cleanly, and the underlying infrastructure of managed services. This lesson covers VM machine families, instance templates, managed instance groups (MIGs) with autohealing and autoscaling, OS Login for SSH access control, and the metadata server — the in-VM API that provides credentials and startup context without storing secrets in the image.

## 2. Prerequisites

- C19-L05 completed: VPC networks and firewall rules
- C16-L18 or equivalent: virtualisation fundamentals
- Understanding of instance templates from C19-L06 (MIG creation)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Select the right machine family (general-purpose E2/N2, compute-optimised C3, memory-optimised M3) for a workload
2. Create an instance template with a startup script, service account, and disk configuration
3. Create a regional MIG with autohealing (health check), autoscaling (CPU target), and rolling updates
4. Configure OS Login and explain how it replaces SSH key management with IAM
5. Use the metadata server to retrieve instance metadata and access tokens from inside a VM

## 4. Conceptual explanation

### Machine families

| Family | Use case | Key characteristic |
|---|---|---|
| **E2** | Dev/test, low-traffic web, batch | Shared-core and standard; lowest cost |
| **N2 / N2D** | General workloads, Brewbase app tier | Balanced CPU/memory; AMD N2D cheaper |
| **C3** | Compute-intensive: ML inference, compilation | Newest Intel; highest single-thread performance |
| **M3** | In-memory databases, SAP HANA | Up to 12 TB RAM |
| **A2 / A3** | GPU workloads, ML training | NVIDIA A100 / H100 |
| **T2A / T2D** | Arm-based, cost-sensitive batch | Arm64 (T2A) or AMD (T2D); up to 60% cheaper |

For Brewbase's web and app tier, **E2** (dev) and **N2** (production) are the right choices.

### Instance templates

An **instance template** is an immutable, versioned specification for a VM: machine type, image, disk, network, service account, metadata, and startup script. Templates are referenced by MIGs. You cannot modify a template — create a new version and update the MIG to roll out the change.

**Key fields:**

```bash
gcloud compute instance-templates create TEMPLATE_NAME \
  --machine-type=e2-medium \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --boot-disk-size=20GB \
  --boot-disk-type=pd-balanced \
  --network=brewbase-vpc \
  --subnet=app-subnet \
  --no-address \
  --service-account=SA_EMAIL \
  --scopes=cloud-platform \
  --metadata-from-file=startup-script=startup.sh
```

### Managed instance groups (MIGs)

A **managed instance group** creates and manages a set of identical VMs from an instance template. Features:

- **Autohealing** — a health check determines VM health; MIG recreates unhealthy instances
- **Autoscaling** — MIG scales in/out based on CPU utilisation, load balancer capacity, or a custom metric
- **Rolling updates** — deploy a new template version to a percentage of instances at a time
- **Multi-zone** (regional MIG) — instances spread across zones for availability

**Rolling update types:**
- `PROACTIVE` — MIG updates existing VMs automatically
- `OPPORTUNISTIC` — MIG updates VMs only when they are recreated (e.g. autohealing)

### OS Login

**OS Login** links SSH access to Google identities instead of SSH keys in metadata:

- SSH public keys are stored in the user's Google Account, not in VM metadata
- Access is controlled by `roles/compute.osLogin` (non-root) or `roles/compute.osAdminLogin` (root)
- 2FA can be enforced via Cloud Identity settings
- Audit logs record every SSH session

Enable OS Login on the project (applies to all VMs) or on individual instances via metadata.

### The metadata server

The **metadata server** (`http://metadata.google.internal/computeMetadata/v1/`) is an HTTP API available only inside a VM. It provides:

- Instance attributes (name, zone, project, tags, service account email)
- Startup scripts and custom metadata
- **Access tokens** for the attached service account — no key file needed

```bash
# Get the attached service account's access token
TOKEN=$(curl -s -H "Metadata-Flavor: Google" \
  "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token" | \
  python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

# Call Cloud Storage using the token
curl -s -H "Authorization: Bearer $TOKEN" \
  "https://storage.googleapis.com/storage/v1/b/brewbase-images/o"
```

Always include the `Metadata-Flavor: Google` header — the server rejects requests without it as a security measure against SSRF.

## 5. Architecture and working principles

```mermaid
%% C19-D05 — Regional MIG with autohealing and autoscaling
graph TD
    ALB[Global Application LB] --> MIG[Regional MIG\nbrewbase-web-mig]
    MIG --> ZA[Zone a VM]
    MIG --> ZB[Zone b VM]
    MIG --> ZC[Zone c VM]
    HC[Health check\nGET /readyz] -->|probe| ZA
    HC -->|probe| ZB
    HC -->|probe| ZC
    AS[Autoscaler\nCPU target 70%] -.->|scale| MIG
    MIG -.->|recreate\nunhealthy| ZA

    ZA -->|metadata server| META[http://metadata.\ngoogle.internal/]
    META --> TOKEN[SA access token\nno key file]

    style ALB fill:#4285f4,color:#fff
    style META fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The runaway autoscaler:** A team configured CPU target autoscaling at 60% and deployed a background job that ran on all instances every hour. The batch job pegged CPU at 100% for 10 minutes, triggering the autoscaler to add instances. Those instances also ran the batch job, pegging them too. The cluster grew from 3 to 48 VMs before the billing alert fired. The fix: exclude the batch job's CPU contribution from the autoscaling signal by using a custom Pub/Sub metric instead of CPU utilisation.

**OS Login and the former employee:** A startup used SSH key metadata on all VMs. When a senior engineer left, they spent three days auditing 40+ VMs to remove the former employee's public key from each VM's metadata. With OS Login, removing the engineer's Google account from IAM would have revoked all their SSH access instantly.

**The metadata server SSRF:** A legacy PHP application running on a GCE VM had a URL-fetch vulnerability. An attacker used it to fetch `http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token` without the required header — but the server rejected the request. The `Metadata-Flavor: Google` header requirement is a deliberate SSRF protection: browsers and common HTTP libraries do not set custom headers on cross-origin requests.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1

# --- Create a startup script ---
cat > /tmp/brewbase-startup.sh <<'EOF'
#!/bin/bash
set -e
apt-get update -qq && apt-get install -y python3 curl

# Fetch instance name from metadata server
INSTANCE_NAME=$(curl -sf -H "Metadata-Flavor: Google" \
  "http://metadata.google.internal/computeMetadata/v1/instance/name")

cat > /opt/server.py <<PY
import http.server, socket
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        if self.path == "/readyz":
            self.wfile.write(b"ok")
        else:
            self.wfile.write(f"host={socket.gethostname()}".encode())
    def log_message(self, *a): pass
http.server.HTTPServer(("", 8080), H).serve_forever()
PY
python3 /opt/server.py &
EOF

# --- Instance template ---
gcloud compute instance-templates create brewbase-app-v1 \
  --machine-type=e2-small \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --boot-disk-size=20GB \
  --boot-disk-type=pd-balanced \
  --network=brewbase-vpc \
  --subnet=app-subnet \
  --region="$REGION" \
  --no-address \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --scopes=cloud-platform \
  --metadata-from-file=startup-script=/tmp/brewbase-startup.sh \
  --project="$PROJECT"

# --- Regional MIG ---
gcloud compute instance-groups managed create brewbase-app-mig \
  --template=brewbase-app-v1 \
  --size=2 \
  --region="$REGION" \
  --project="$PROJECT"

# --- Autohealing ---
gcloud compute health-checks create http brewbase-app-hc \
  --port=8080 \
  --request-path=/readyz \
  --check-interval=10s \
  --unhealthy-threshold=3 \
  --project="$PROJECT"

gcloud compute instance-groups managed update brewbase-app-mig \
  --health-check=brewbase-app-hc \
  --initial-delay=120 \
  --region="$REGION" \
  --project="$PROJECT"

# --- Autoscaling ---
gcloud compute instance-groups managed set-autoscaling brewbase-app-mig \
  --max-num-replicas=8 \
  --min-num-replicas=2 \
  --target-cpu-utilization=0.7 \
  --cool-down-period=120 \
  --region="$REGION" \
  --project="$PROJECT"

# --- Rolling update: deploy v2 template ---
gcloud compute instance-templates create brewbase-app-v2 \
  --machine-type=e2-medium \
  --image-family=debian-12 \
  --image-project=debian-cloud \
  --boot-disk-size=20GB \
  --boot-disk-type=pd-balanced \
  --network=brewbase-vpc \
  --subnet=app-subnet \
  --region="$REGION" \
  --no-address \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --scopes=cloud-platform \
  --metadata-from-file=startup-script=/tmp/brewbase-startup.sh \
  --project="$PROJECT"

gcloud compute instance-groups managed rolling-action start-update brewbase-app-mig \
  --version="template=brewbase-app-v2" \
  --max-surge=1 \
  --max-unavailable=0 \
  --region="$REGION" \
  --project="$PROJECT"

# Monitor the rollout
gcloud compute instance-groups managed describe brewbase-app-mig \
  --region="$REGION" \
  --format="value(status.versionTarget.isReached)" \
  --project="$PROJECT"

# --- OS Login: enable on project ---
gcloud compute project-info add-metadata \
  --metadata=enable-oslogin=TRUE \
  --project="$PROJECT"

# Grant a user OS Login access (non-admin)
# gcloud projects add-iam-policy-binding "$PROJECT" \
#   --member="user:engineer@example.com" \
#   --role="roles/compute.osLogin"

# --- Cleanup ---
# gcloud compute instance-groups managed delete brewbase-app-mig --region="$REGION" --quiet
# gcloud compute instance-templates delete brewbase-app-v1 brewbase-app-v2 --quiet
# gcloud compute health-checks delete brewbase-app-hc --quiet
```

## 8. Hands-on lab

See [labs/LAB08_Brewbase_app_tier_on_a_regional_MIG/README.md](../labs/LAB08_Brewbase_app_tier_on_a_regional_MIG/README.md).

**Goal:** Create an instance template, a regional MIG of two VMs, autohealing with the health check, autoscaling at 70% CPU, and deploy a template v2 via rolling update with zero downtime. Configure OS Login and test SSH access via IAP.

**Success criteria:**
- MIG shows 2 VMs `RUNNING` in at least 2 zones; autohealing shows the health check attached
- Rolling update to v2 completes with `versionTarget.isReached: true` and no downtime observed in a `watch curl` loop
- `gcloud compute ssh --tunnel-through-iap` connects using OS Login credentials
- MIG, templates, and health check deleted at lab end

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Startup script not marked executable | VM boots but app does not start | The metadata startup-script runner executes as bash regardless of permissions, but syntax errors silently fail — test the script locally first |
| Autohealing `--initial-delay` too short | MIG deletes VMs during startup | Set initial-delay ≥ startup script duration + app warm-up time |
| Rolling update with `--max-unavailable=0` and `--max-surge=0` | Update hangs | At least one of surge or unavailable must be > 0 |
| OS Login and project-wide SSH keys conflict | Mixed access behaviour | Remove project-level SSH keys if OS Login is enabled |
| Metadata server header missing | `403 Forbidden` from metadata server | Always include `-H "Metadata-Flavor: Google"` |

## 10. Best practices

1. **Use regional MIGs (not zonal) for all production workloads** — regional MIGs spread VMs across zones, surviving single-zone outages.
2. **Always set a health check on the MIG** — without autohealing, unhealthy VMs keep receiving traffic until manually replaced.
3. **Set `--max-unavailable=0` for zero-downtime rolling updates** — combined with `--max-surge=1`, the MIG adds a new VM before removing an old one.
4. **Keep startup scripts idempotent** — a VM may restart after a live migration; the startup script runs again and must succeed without errors on a second execution.
5. **Never store secrets in instance metadata or startup scripts** — read from Secret Manager inside the startup script using the metadata server token.
6. **Enable OS Login at the project level** — it centralises SSH access control in IAM and produces audit logs for every session.

## 11. Knowledge check

1. An instance template:
   a) Can be modified in place after creation
   b) Is an immutable specification referenced by managed instance groups
   c) Is specific to a single zone
   d) Contains the actual VM disk image, not a reference to one

2. What does autohealing in a MIG do?
   a) Scales the MIG based on CPU utilisation
   b) Distributes VMs evenly across zones
   c) Recreates VMs that fail health checks
   d) Rolls back to the previous instance template on failure

3. The metadata server header `Metadata-Flavor: Google` is required to:
   a) Enable OS Login on the VM
   b) Prevent cross-site request forgery (CSRF) and SSRF attacks against the metadata endpoint
   c) Authenticate the caller to Cloud IAM
   d) Enable the metadata server on the VM

4. OS Login replaces SSH key management by:
   a) Storing SSH keys in Secret Manager
   b) Using Cloud KMS to sign SSH certificates
   c) Linking SSH access to Google identities and IAM roles, with keys stored in the user's Google Account
   d) Disabling SSH entirely in favour of RDP

**Answers:** 1-b, 2-c, 3-b, 4-c

## 12. Practical assignment

1. Configure the autoscaler to scale on a custom Pub/Sub metric instead of CPU utilisation. Create a Pub/Sub subscription and configure the autoscaler to target 100 unacknowledged messages per VM.
2. Use `gcloud compute instances list --filter="status!=RUNNING"` to simulate MIG autohealing: stop one VM manually and observe the MIG recreate it. Time how long autohealing takes.
3. Add a preemptible (Spot) VM configuration to the instance template using `--provisioning-model=SPOT`. Measure the cost difference in the Console and document which Brewbase components are suitable for Spot VMs.

## 13. Lesson summary

Compute Engine VM selection starts with the machine family: E2 for cost-sensitive dev workloads, N2 for general production, C3 for compute-intensive, M3 for memory-intensive. Instance templates are immutable; create a new version to roll out changes via a MIG rolling update. Regional MIGs spread VMs across zones, autohealing recreates unhealthy instances, and autoscaling adjusts capacity to demand. OS Login replaces per-VM SSH key management with IAM-controlled access. The metadata server provides credentials to running VMs without key files; always include `Metadata-Flavor: Google` to prevent SSRF.

## 14. Further learning

- [Machine families](https://cloud.google.com/compute/docs/machine-resource) — full family and machine type reference
- [Instance templates](https://cloud.google.com/compute/docs/instance-templates) — creation, versioning, and MIG updates
- [MIG autohealing](https://cloud.google.com/compute/docs/instance-groups/autohealing-instances-in-migs) — health check configuration and initial delay
- [OS Login](https://cloud.google.com/compute/docs/oslogin) — setup, IAM roles, and 2-step verification
- [Metadata server](https://cloud.google.com/compute/docs/metadata/overview) — available endpoints and SSRF protection
