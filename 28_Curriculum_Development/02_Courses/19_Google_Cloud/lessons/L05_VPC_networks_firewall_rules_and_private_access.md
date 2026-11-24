---
id: C19-L05
title: "VPC networks, firewall rules and private access"
course: C19
module: C19-M2
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Google Cloud VPCs are **global by default** — a single VPC spans all regions, unlike AWS VPCs or Azure VNets which are regional. This design simplifies cross-region connectivity but changes how you think about subnet placement, firewall rules, and private access patterns. This lesson builds the Brewbase VPC with regional subnets, service-account-targeted firewall rules, Cloud NAT for egress, Private Google Access for internal service calls, and Identity-Aware Proxy TCP forwarding for administrative SSH without exposing a public IP.

## 2. Prerequisites

- C19-L02 completed: IAM and service accounts
- C16-L09 or equivalent: understanding of VPC concepts, subnets, NAT, and firewall rules
- C04 or equivalent: IP addressing and network fundamentals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain why Google Cloud VPCs are global and how regional subnets fit within them
2. Create a custom-mode VPC with separate subnets for web, app, and data tiers
3. Write firewall rules targeted by service account and explain implied rules and priorities
4. Give VMs without external IPs egress access with Cloud NAT and Google API access with Private Google Access
5. Access a private VM through IAP TCP forwarding without opening SSH to the internet

## 4. Conceptual explanation

### Global VPCs and regional subnets

A Google Cloud VPC is a **global resource**. It has no IP address range of its own — only its subnets have CIDR ranges. Subnets are **regional**: you choose which region each subnet lives in, and VMs in that region connect to the subnet.

A VM in `us-central1` and a VM in `europe-west1` can be in the same VPC and communicate with each other's private IPs without VPC peering — provided firewall rules allow it.

**Auto mode** vs **custom mode:**

| Feature | Auto mode | Custom mode |
|---|---|---|
| Subnets created | Automatically in every region | None — you create each one |
| CIDR ranges | Fixed `/20` from `10.128.0.0/9` | You choose |
| Production use | Avoid — cannot control ranges or regions | Recommended |

Always use **custom mode** in production. Auto-mode VPCs use overlapping CIDR ranges across regions, making VPC peering and hybrid connectivity difficult.

### Firewall rules

Google Cloud firewall rules control traffic entering (ingress) or leaving (egress) VMs. Key concepts:

- **Targets:** Which VMs the rule applies to — by service account (preferred) or network tag.
- **Priority:** 0 (highest) to 65534 (lowest). Two implied rules always exist: `65534 — deny all ingress` and `65535 — allow all egress`.
- **Direction:** Ingress (traffic arriving at the VM) or egress (traffic leaving the VM).
- **Protocol/port:** Restrict to specific protocols and ports.

**Service account targets are preferred over tags** because network tags are manually applied and can be accidentally added or removed. Service account membership is controlled by IAM.

### Cloud NAT

A VM without an external IP address cannot reach the internet for outbound traffic (package installs, API calls to external services, etc.) by default. **Cloud NAT** provides outbound-only internet access for VMs without external IPs.

Cloud NAT is a managed service — there is no NAT VM to maintain. It is attached to a **Cloud Router** in a specific region.

**Pricing:** Cloud NAT charges per VM-hour and per GB processed (verify current rates). Delete Cloud NAT gateways at the end of labs to avoid charges.

### Private Google Access

**Private Google Access** (PGA) allows VMs without external IPs to reach Google APIs (Cloud Storage, Pub/Sub, BigQuery, etc.) using internal IP addresses. Without PGA, a VM without an external IP cannot reach `storage.googleapis.com`.

PGA is a subnet-level setting — enable it on the subnet, not on individual VMs.

**Private Service Connect** (PSC) is the more advanced version that allows private endpoints for published services and third-party services. PSC is covered conceptually; the implementation depth is in C20.

### IAP TCP forwarding

**Identity-Aware Proxy (IAP) TCP forwarding** creates an encrypted tunnel from your workstation through Google's infrastructure to the target VM, without requiring the VM to have an external IP or a firewall rule open to the internet.

The IAP service uses the IP range `35.235.240.0/20`. Your firewall rules must allow ingress from this range on port 22 (SSH) to the target VMs.

Authorisation: the user must have `roles/iap.tunnelResourceAccessor` on the resource or project.

## 5. Architecture and working principles

```mermaid
%% C19-D03 — Brewbase VPC with Cloud NAT, IAP, and Private Google Access
graph TD
    subgraph VPC: brewbase-vpc
        subgraph us-central1
            WebSubnet[web-subnet\n10.0.1.0/24]
            AppSubnet[app-subnet\n10.0.2.0/24]
            DataSubnet[data-subnet\n10.0.3.0/24]
        end
    end

    CloudNAT[Cloud NAT\nus-central1] --> Internet([Internet])
    AppSubnet -->|egress via NAT| CloudNAT
    AppSubnet -->|Private Google Access| GoogleAPIs([Google APIs\nstorage/pubsub/bigquery])

    Admin([Admin laptop]) -->|IAP TCP tunnel\n35.235.240.0/20| AppSubnet

    style CloudNAT fill:#4285f4,color:#fff
    style GoogleAPIs fill:#34a853,color:#fff
    style Admin fill:#fbbc04
```

## 6. Real-world engineering examples

**The network tag drift:** A platform team at a media company used network tags to target firewall rules: the `brewbase-web` tag opened port 80/443. When a new team member deployed a VM and added the `brewbase-web` tag for a test, that VM unexpectedly had internet-facing HTTP access. Switching to service-account-targeted rules eliminated this drift — only VMs running as the `brewbase-web` service account received the firewall rule.

**Cloud NAT vs a bastion VM:** Before Cloud NAT and IAP were available, the common pattern was a bastion (jump) VM with a public IP. The bastion needed patching, monitoring, and SSH key management. Cloud NAT + IAP eliminates the bastion entirely: no public IP on any VM, no VM to patch, and SSH access controlled by IAM.

**The Private Google Access gap:** A team deployed Cloud Run workers on Compute Engine VMs without external IPs and without Private Google Access enabled on the subnet. The workers could not reach Cloud Storage to read their configuration files. The fix was enabling PGA on the app subnet — no VM changes required.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
ZONE=us-central1-a

# --- Create custom-mode VPC ---
gcloud compute networks create brewbase-vpc \
  --subnet-mode=custom \
  --mtu=1460 \
  --project="$PROJECT"

# --- Create regional subnets ---
gcloud compute networks subnets create web-subnet \
  --network=brewbase-vpc \
  --region="$REGION" \
  --range=10.0.1.0/24 \
  --enable-private-ip-google-access \
  --project="$PROJECT"

gcloud compute networks subnets create app-subnet \
  --network=brewbase-vpc \
  --region="$REGION" \
  --range=10.0.2.0/24 \
  --enable-private-ip-google-access \
  --project="$PROJECT"

gcloud compute networks subnets create data-subnet \
  --network=brewbase-vpc \
  --region="$REGION" \
  --range=10.0.3.0/24 \
  --project="$PROJECT"

# --- Create service accounts for each tier ---
gcloud iam service-accounts create brewbase-web \
  --display-name="Brewbase Web SA"
gcloud iam service-accounts create brewbase-app \
  --display-name="Brewbase App SA"

# --- Firewall rules targeted by service account ---
# Allow IAP SSH to all VMs (from Google's IAP IP range)
gcloud compute firewall-rules create allow-iap-ssh \
  --network=brewbase-vpc \
  --direction=INGRESS \
  --priority=1000 \
  --action=ALLOW \
  --rules=tcp:22 \
  --source-ranges=35.235.240.0/20 \
  --project="$PROJECT"

# Allow HTTP/HTTPS to web-tier VMs (by service account)
gcloud compute firewall-rules create allow-web-http \
  --network=brewbase-vpc \
  --direction=INGRESS \
  --priority=1000 \
  --action=ALLOW \
  --rules=tcp:80,tcp:443 \
  --source-ranges=0.0.0.0/0 \
  --target-service-accounts="brewbase-web@$PROJECT.iam.gserviceaccount.com" \
  --project="$PROJECT"

# Allow app tier to reach data tier on port 5432 (PostgreSQL)
gcloud compute firewall-rules create allow-app-to-data-pg \
  --network=brewbase-vpc \
  --direction=INGRESS \
  --priority=1000 \
  --action=ALLOW \
  --rules=tcp:5432 \
  --source-service-accounts="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --target-service-accounts="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --project="$PROJECT"

# --- Cloud Router and Cloud NAT ---
gcloud compute routers create brewbase-router \
  --network=brewbase-vpc \
  --region="$REGION" \
  --project="$PROJECT"

gcloud compute routers nats create brewbase-nat \
  --router=brewbase-router \
  --region="$REGION" \
  --nat-all-subnet-ip-ranges \
  --auto-allocate-nat-external-ips \
  --project="$PROJECT"

# --- Launch a VM with no external IP ---
gcloud compute instances create brewbase-app-vm \
  --zone="$ZONE" \
  --machine-type=e2-micro \
  --network=brewbase-vpc \
  --subnet=app-subnet \
  --no-address \
  --service-account="brewbase-app@$PROJECT.iam.gserviceaccount.com" \
  --scopes=cloud-platform \
  --metadata=startup-script='#!/bin/bash
    apt-get update -qq && apt-get install -y curl
    # Verify Google API access via Private Google Access
    curl -s -o /dev/null -w "%{http_code}" https://storage.googleapis.com/
  ' \
  --project="$PROJECT"

# --- Connect via IAP ---
gcloud compute ssh brewbase-app-vm \
  --zone="$ZONE" \
  --tunnel-through-iap \
  --project="$PROJECT" \
  -- "curl -s https://storage.googleapis.com/ && echo 'PGA OK'"

# --- Cleanup ---
# gcloud compute instances delete brewbase-app-vm --zone="$ZONE" --quiet
# gcloud compute routers nats delete brewbase-nat --router=brewbase-router --region="$REGION" --quiet
# gcloud compute routers delete brewbase-router --region="$REGION" --quiet
```

## 8. Hands-on lab

See [labs/LAB05_A_private_Brewbase_VPC_with_IAP_access/README.md](../labs/LAB05_A_private_Brewbase_VPC_with_IAP_access/README.md).

**Goal:** Create `brewbase-vpc` with web, app, and data subnets; write service-account-targeted firewall rules; launch an e2-micro with no external IP; connect through IAP; enable Private Google Access to reach Cloud Storage; add Cloud NAT for outbound internet access.

**Success criteria:**
- `gcloud compute ssh --tunnel-through-iap` connects without error
- `curl https://storage.googleapis.com/` returns HTTP 200 from inside the VM (PGA working)
- `apt-get update` works inside the VM (Cloud NAT working)
- Cloud NAT gateway and VM deleted and verified at lesson end

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| IAP firewall rule missing | `Error 403: Permission denied on 'tunnel.cloudproxy.googleapis.com'` or timeout | Add `allow-iap-ssh` rule for `35.235.240.0/20` on port 22 |
| `--target-service-accounts` vs `--source-service-accounts` | Firewall rule not matching | Ingress rules: source = where traffic comes from; target = which VMs it applies to |
| Private Google Access not enabled on subnet | `curl https://storage.googleapis.com` fails | `gcloud compute networks subnets update SUBNET --enable-private-ip-google-access` |
| Cloud NAT not configured but egress expected | `apt-get update` hangs or fails | Create Cloud Router and Cloud NAT gateway; check that the VM's subnet is included |
| VM in wrong zone | gcloud ssh cannot find the VM | Match `--zone` to the zone shown in `gcloud compute instances list` |
| External IP address charges | Unexpected charges | Use `--no-address` on VMs; delete unused external IPs with `gcloud compute addresses delete` |

## 10. Best practices

1. **Always use custom-mode VPCs** — auto-mode VPCs use fixed, overlapping CIDR ranges that prevent VPC peering and hybrid connectivity.
2. **Target firewall rules by service account, not network tag** — service account membership is IAM-controlled; tags can be accidentally misapplied.
3. **No external IPs on application and data-tier VMs** — use IAP for administration and Cloud NAT for egress. External IPs are justified only for public-facing load balancer frontends.
4. **Enable Private Google Access on all subnets by default** — it allows VMs to reach Google APIs without egress through NAT, reducing NAT processing charges.
5. **Audit firewall rules regularly** — `gcloud compute firewall-rules list --filter="network=brewbase-vpc" --format=table` shows all rules; remove any `source-ranges=0.0.0.0/0` on non-HTTP ports.
6. **Delete Cloud NAT when not in use** — NAT charges per VM-hour and per GB; deleting the gateway at the end of labs saves money.

## 11. Knowledge check

1. A Google Cloud custom-mode VPC:
   a) Creates subnets automatically in every region
   b) Has an IP address range assigned at the VPC level
   c) Has no subnets until you create them, and you choose the CIDR for each
   d) Is limited to one region

2. Cloud NAT provides:
   a) Inbound internet access to VMs without external IPs
   b) Outbound-only internet access for VMs without external IPs
   c) A VPN tunnel to on-premises networks
   d) Private access to Google APIs

3. Private Google Access enables:
   a) VMs to reach Google APIs using internal IP addresses without external IPs or NAT
   b) VMs to have private DNS resolution
   c) Google services to initiate connections to your VMs
   d) VPN connectivity between VPCs

4. IAP TCP forwarding uses the source IP range:
   a) `35.191.0.0/16`
   b) `130.211.0.0/22`
   c) `35.235.240.0/20`
   d) `10.0.0.0/8`

**Answers:** 1-c, 2-b, 3-a, 4-c

## 12. Practical assignment

1. Add a secondary range to `app-subnet` named `brewbase-pods` with `10.1.0.0/16`. Explain when secondary ranges are used (hint: GKE pod and service CIDRs).
2. Write a firewall rule that allows the health-check source ranges (`35.191.0.0/16` and `130.211.0.0/22`) to reach port 80 on the web tier. Explain why this is required for load balancers.
3. Use `gcloud compute routers get-nat-mapping-info` to verify that the Cloud NAT gateway has mapped your VM's internal IP to an ephemeral external IP, and document the output format.

## 13. Lesson summary

Google Cloud VPCs are global; subnets are regional. Custom-mode VPCs give full control over CIDR ranges and regions — always use custom mode in production. Firewall rules are best targeted by service account to prevent tag drift. Cloud NAT provides outbound internet access for VMs without external IPs; Private Google Access provides access to Google APIs on internal paths. IAP TCP forwarding provides SSH administration without exposing port 22 to the internet. Cloud NAT charges per VM-hour and per GB — always delete NAT gateways after labs.

## 14. Further learning

- [VPC overview](https://cloud.google.com/vpc/docs/vpc) — global VPC concepts, subnets, and routing
- [Firewall rules](https://cloud.google.com/vpc/docs/firewalls) — priority, direction, targets, and implied rules
- [Cloud NAT pricing](https://cloud.google.com/nat/pricing) — verify current per-VM-hour and per-GB rates
- [Private Google Access](https://cloud.google.com/vpc/docs/private-google-access) — subnet-level and VPC-level configuration
- [IAP for TCP resources](https://cloud.google.com/iap/docs/using-tcp-forwarding) — TCP forwarding setup and IAM requirements
