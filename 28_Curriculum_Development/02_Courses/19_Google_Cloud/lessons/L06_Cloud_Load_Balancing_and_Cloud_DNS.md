---
id: C19-L06
title: "Cloud Load Balancing and Cloud DNS"
course: C19
module: C19-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Google Cloud Load Balancing is a **fully managed, software-defined** service with no VM to maintain, no appliance to size, and near-instant scale-out. The load balancer family spans global and regional tiers, external and internal, application (HTTP/HTTPS) and network (TCP/UDP) types. This lesson builds a global external Application Load Balancer — the most common choice for internet-facing services — in front of a managed instance group running Brewbase, adds autohealing, and pairs it with Cloud DNS for name resolution.

## 2. Prerequisites

- C19-L05 completed: custom VPC with subnets and firewall rules
- C16-L21 or equivalent: understanding of load balancer concepts (health checks, backends, frontends)
- C04-L12 and C04-L18: DNS and load balancing fundamentals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Navigate the Cloud Load Balancing family and select the appropriate type for a given scenario
2. Build a global external Application Load Balancer with a managed instance group backend, health check, and Google-managed certificate
3. Explain how health checks create firewall rule requirements and add the correct source ranges
4. Use serverless NEGs to put a Cloud Run service behind the same load balancer
5. Create public and private Cloud DNS zones with A, CNAME, and MX records for Brewbase

## 4. Conceptual explanation

### The load balancer family

Google Cloud offers multiple load balancers. The key dimensions are:

| Dimension | Options |
|---|---|
| Scope | Global (Anycast VIP, served from PoPs worldwide) vs Regional (single-region VIP) |
| Exposure | External (internet-facing) vs Internal (VPC-internal) |
| Layer | Application (Layer 7, HTTP/HTTPS) vs Network (Layer 4, TCP/UDP) |
| Mode | Proxy (terminates connections) vs Passthrough (preserves client IP) |

**Choosing a load balancer:**

- **Global external Application LB** — internet-facing HTTP/HTTPS with URL routing, SSL termination, and Cloud CDN/Armor support. Use for Brewbase's web tier.
- **Regional external Application LB** — single-region HTTP/HTTPS; lower cost than global but no Anycast or CDN.
- **Internal Application LB (Envoy)** — service mesh within VPC; Layer 7 routing between microservices.
- **External passthrough Network LB** — TCP/UDP; preserves client IP; used for gaming, SMTP.
- **Internal passthrough Network LB** — TCP/UDP inside VPC; used for internal stateful services.

### Global Application LB components

```
Forwarding rule (IP:port) → Target HTTP(S) proxy → URL map → Backend service → Instance group or NEG
```

| Component | Purpose |
|---|---|
| **Forwarding rule** | The external IP address and port(s) that clients connect to |
| **Target proxy** | Terminates SSL (HTTPS proxy), inspects HTTP headers |
| **URL map** | Routes requests to different backends by host name or path |
| **Backend service** | Health check configuration, session affinity, balancing mode |
| **Instance group / NEG** | The actual servers receiving traffic |

### Health checks and their firewall requirements

Health check probes originate from Google's health-checking infrastructure, **not** from other load balancer nodes. The source ranges are:
- `35.191.0.0/16` and `130.211.0.0/22` for most LB health checks

Your firewall rules must allow ingress from these ranges to the backend VMs on the health check port. Without this rule, backends appear unhealthy and no traffic is served.

### Serverless network endpoint groups (NEGs)

A **serverless NEG** points to a Cloud Run service, Cloud Functions function, or App Engine service. It allows you to put a serverless backend behind the same global Application Load Balancer as your VM backends — sharing a single Anycast IP and URL map.

```
Global ALB → URL map
  /api/*   → Serverless NEG (Cloud Run: orders-api)
  /*       → Instance group (Compute Engine: web-vm)
```

### Cloud DNS

Cloud DNS is Google Cloud's managed DNS service. It supports:

- **Public zones** — internet-facing DNS; records returned to any querying resolver
- **Private zones** — VPC-internal DNS; records returned only to VMs in the same VPC
- **DNS peering** — share a private zone's records with another VPC
- **DNS forwarding** — forward queries to on-premises DNS servers

Records: A, AAAA, CNAME, MX, TXT, NS, SOA, and others. Cloud DNS charges per zone per month and per million queries (verify current pricing).

## 5. Architecture and working principles

```mermaid
%% C19-D04 — Global Application Load Balancer components
graph TD
    Client([Internet clients]) --> FR[Forwarding rule\n34.x.x.x:443]
    FR --> PROXY[Target HTTPS proxy\nSSL cert: brewbase.example.com]
    PROXY --> URLMAP[URL map]
    URLMAP -->|/api/*| SNEG[Serverless NEG\nCloud Run: orders-api]
    URLMAP -->|/*| BS[Backend service]
    BS --> HC[Health check\nGET /readyz]
    BS --> MIG[Managed instance group\nbrewbase-web-mig]
    MIG --> VM1[VM: zone a]
    MIG --> VM2[VM: zone b]
    HC -. probe from\n35.191.0.0/16 .-> VM1
    HC -. probe from\n35.191.0.0/16 .-> VM2

    style Client fill:#fbbc04
    style FR fill:#4285f4,color:#fff
    style PROXY fill:#4285f4,color:#fff
```

## 6. Real-world engineering examples

**The 502 Bad Gateway mystery:** A team deployed a new backend for their application and immediately saw 502 errors from the load balancer. The health check was returning `UNHEALTHY` for all backends. The root cause: the firewall rule allowed ingress from `0.0.0.0/0` on port 443 (HTTPS) but the health check was on port 80 (HTTP), and the health-check source IP ranges were not in any firewall rule. Adding the health-check firewall rule resolved the 502s within minutes.

**The regional failover with global LB:** A platform team at a fintech company needed zero-downtime during a regional outage. By using a global Application Load Balancer with backends in two regions, the LB automatically stopped sending traffic to the degraded region when health checks failed. Regional LBs would have required DNS failover, which involves TTL delays.

**Google-managed certificate renewal:** A previous platform used certificates from an internal CA. When the certificate expired, engineers scrambled to rotate it across dozens of load balancers in a maintenance window. Google-managed certificates auto-renew 30 days before expiry without any action from the team.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
ZONE=us-central1-a

# --- Instance template for web tier ---
gcloud compute instance-templates create brewbase-web-template \
  --machine-type=e2-micro \
  --network=brewbase-vpc \
  --subnet=web-subnet \
  --region="$REGION" \
  --no-address \
  --service-account="brewbase-web@$PROJECT.iam.gserviceaccount.com" \
  --scopes=cloud-platform \
  --metadata=startup-script='#!/bin/bash
    apt-get update -qq && apt-get install -y python3
    cat > /opt/app.py <<'"'"'PY'"'"'
import http.server, os, socket
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/readyz":
            self.send_response(200); self.end_headers(); self.wfile.write(b"ok")
        else:
            self.send_response(200); self.end_headers()
            self.wfile.write(f"Brewbase: {socket.gethostname()}".encode())
    def log_message(self, *a): pass
http.server.HTTPServer(("", 80), H).serve_forever()
PY
    python3 /opt/app.py &
  ' \
  --project="$PROJECT"

# --- Managed instance group ---
gcloud compute instance-groups managed create brewbase-web-mig \
  --template=brewbase-web-template \
  --size=2 \
  --zones="$ZONE,us-central1-b" \
  --project="$PROJECT"

# Wait for VMs to be ready
gcloud compute instance-groups managed wait-until stable \
  brewbase-web-mig --zone="$ZONE" --project="$PROJECT" 2>/dev/null || true

# --- Health check ---
gcloud compute health-checks create http brewbase-web-hc \
  --port=80 \
  --request-path=/readyz \
  --check-interval=10s \
  --timeout=5s \
  --healthy-threshold=2 \
  --unhealthy-threshold=3 \
  --project="$PROJECT"

# Firewall rule for health checks
gcloud compute firewall-rules create allow-health-checks \
  --network=brewbase-vpc \
  --direction=INGRESS \
  --priority=1000 \
  --action=ALLOW \
  --rules=tcp:80 \
  --source-ranges=35.191.0.0/16,130.211.0.0/22 \
  --target-service-accounts="brewbase-web@$PROJECT.iam.gserviceaccount.com" \
  --project="$PROJECT"

# --- Backend service ---
gcloud compute backend-services create brewbase-web-bs \
  --protocol=HTTP \
  --port-name=http \
  --health-checks=brewbase-web-hc \
  --global \
  --project="$PROJECT"

gcloud compute backend-services add-backend brewbase-web-bs \
  --instance-group=brewbase-web-mig \
  --instance-group-zone="$ZONE" \
  --global \
  --project="$PROJECT"

# --- URL map, proxy, and forwarding rule ---
gcloud compute url-maps create brewbase-url-map \
  --default-service=brewbase-web-bs \
  --project="$PROJECT"

gcloud compute target-http-proxies create brewbase-http-proxy \
  --url-map=brewbase-url-map \
  --project="$PROJECT"

gcloud compute forwarding-rules create brewbase-http-rule \
  --load-balancing-scheme=EXTERNAL_MANAGED \
  --network-tier=PREMIUM \
  --global \
  --target-http-proxy=brewbase-http-proxy \
  --ports=80 \
  --project="$PROJECT"

# Get the external IP
LB_IP=$(gcloud compute forwarding-rules describe brewbase-http-rule \
  --global --format="value(IPAddress)" --project="$PROJECT")
echo "Load balancer IP: $LB_IP"
# Wait ~2 minutes for health checks to pass, then:
# curl -s "http://$LB_IP/"

# --- Cloud DNS: private zone ---
gcloud dns managed-zones create brewbase-internal \
  --dns-name=brewbase.internal. \
  --description="Brewbase internal DNS" \
  --visibility=private \
  --networks=brewbase-vpc \
  --project="$PROJECT"

gcloud dns record-sets create web.brewbase.internal. \
  --zone=brewbase-internal \
  --type=A \
  --ttl=300 \
  --rrdatas="10.0.1.100" \
  --project="$PROJECT"

# --- Cleanup ---
# gcloud compute forwarding-rules delete brewbase-http-rule --global --quiet
# gcloud compute target-http-proxies delete brewbase-http-proxy --quiet
# gcloud compute url-maps delete brewbase-url-map --quiet
# gcloud compute backend-services delete brewbase-web-bs --global --quiet
# gcloud compute instance-groups managed delete brewbase-web-mig --zone="$ZONE" --quiet
# gcloud compute instance-templates delete brewbase-web-template --quiet
# gcloud compute health-checks delete brewbase-web-hc --quiet
# gcloud dns managed-zones delete brewbase-internal --quiet
```

## 8. Hands-on lab

See [labs/LAB06_Brewbase_web_behind_a_global_Application_Load_Balancer/README.md](../labs/LAB06_Brewbase_web_behind_a_global_Application_Load_Balancer/README.md).

**Goal:** Create an instance template with a simple health-check endpoint, a regional MIG of two VMs, a health check with the correct firewall rule, and a global Application Load Balancer; then delete one VM and watch autohealing.

**Success criteria:**
- `curl` loop through the load balancer IP shows no failures during the autohealing test
- Backend health check shows `HEALTHY` for both backends in the Console
- After deleting one instance, the MIG recreates it and both backends return `HEALTHY`
- Load balancer, MIG, and template deleted with `gcloud ... delete` and verified empty

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Health-check firewall rule missing | Backend status: `UNHEALTHY`; 502 from LB | Add ingress rule for `35.191.0.0/16,130.211.0.0/22` on the health check port |
| Health check path not implemented | LB returns 404 to health check probes | Implement `/readyz` returning 200 on the backend |
| Forwarding rule not global | Load balancer not reachable | Use `--global` flag; regional LBs require `--region` |
| Backend service protocol mismatch | Backends appear `UNKNOWN` | Backend service `--protocol` must match the health check protocol |
| Waiting too long for LB provisioning | Curl returns `connection refused` | Global LBs take 2–10 minutes to propagate; use `watch curl` with patience |
| Forwarding rule not deleted | Ongoing charges | `gcloud compute forwarding-rules list` and delete any unused rules |

## 10. Best practices

1. **Implement `/readyz` or `/healthz` on all services** — a dedicated health endpoint that returns 200 only when the service is ready allows the LB to drain traffic from unhealthy backends cleanly.
2. **Use Google-managed certificates** — they auto-renew and require no certificate management pipeline.
3. **Enable Cloud CDN on the backend service** — static assets served through Cloud CDN reduce origin load and latency for end users.
4. **Separate the URL map into path matchers** — this allows different backends (Compute Engine for static, Cloud Run for API) to be served from the same IP without changing client URLs.
5. **Set Cloud Armor policies on the backend service** — WAF rules protect against OWASP Top 10 at the edge before traffic reaches your VMs.
6. **Monitor `loadbalancing.googleapis.com/https/backend_latencies`** — backend latency spikes often precede error rate increases.

## 11. Knowledge check

1. Which source IP ranges must be allowed in firewall rules for health checks to reach load balancer backends?
   a) `10.0.0.0/8` and `172.16.0.0/12`
   b) `35.235.240.0/20`
   c) `35.191.0.0/16` and `130.211.0.0/22`
   d) `0.0.0.0/0`

2. A serverless NEG:
   a) Provides autoscaling for Compute Engine VMs
   b) Points a Cloud Load Balancer backend to a Cloud Run, Cloud Functions, or App Engine service
   c) Enables private connectivity between VPCs
   d) Replaces the need for a managed instance group

3. Which statement about Google-managed certificates is correct?
   a) They require a manual renewal process every 90 days
   b) They are only available for self-managed domains
   c) They auto-renew approximately 30 days before expiry without manual action
   d) They support wildcard certificates for internal (private) zones only

4. The URL map in a global Application Load Balancer:
   a) Provides SSL termination
   b) Maps incoming requests to backend services based on host name or path
   c) Assigns an external IP address to the load balancer
   d) Performs health checks on backends

**Answers:** 1-c, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Add a path matcher to the URL map that routes requests to `/api/*` to a separate backend service. Create a second backend service pointing to a Cloud Run hello-world service using a serverless NEG.
2. Enable Cloud CDN on `brewbase-web-bs` and verify that a subsequent request includes the `age` header indicating a cache hit.
3. Create a public Cloud DNS zone for a test domain and add an A record pointing to the load balancer IP. Verify resolution with `dig @8.8.8.8 yourdomain.example`.

## 13. Lesson summary

The Cloud Load Balancing family spans global/regional, external/internal, and application/network tiers. The global external Application Load Balancer is the standard choice for internet-facing HTTP/HTTPS services. It is built from: a forwarding rule (IP), a target proxy (SSL termination), a URL map (routing), a backend service (health check and balancing mode), and an instance group or NEG (compute). Health checks originate from `35.191.0.0/16` and `130.211.0.0/22` — firewall rules must allow these ranges or all backends will appear unhealthy. Serverless NEGs put Cloud Run and Cloud Functions behind the same LB. Cloud DNS provides public and private zones with standard record types.

## 14. Further learning

- [Cloud Load Balancing overview](https://cloud.google.com/load-balancing/docs/load-balancing-overview) — full family comparison matrix
- [Setting up a global external Application Load Balancer](https://cloud.google.com/load-balancing/docs/https) — component walkthrough
- [Health check concepts](https://cloud.google.com/load-balancing/docs/health-check-concepts) — firewall requirements and check intervals
- [Serverless NEGs](https://cloud.google.com/load-balancing/docs/negs/serverless-neg-concepts) — connecting Cloud Run to the ALB
- [Cloud DNS overview](https://cloud.google.com/dns/docs/overview) — public and private zones, pricing
