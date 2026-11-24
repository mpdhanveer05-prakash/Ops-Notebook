---
id: C20-L08
title: "A real cross-cloud VPN with Terraform (optional cloud lesson)"
course: C20
module: C20-M3
lesson_number: 8
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
optional: true
---

## 1. Lesson introduction

The containerlab topology from L06 and L07 simulated hybrid networking with software routers. This optional lesson does it for real: a highly available VPN between AWS and Google Cloud, provisioned and torn down entirely with Terraform. The lesson introduces practical considerations that simulations hide — provider-specific VPN gateway resources, BGP sessions on managed routers that you configure but do not access directly, pre-shared key management in Terraform, and the billing clock that starts the moment a VPN connection is created. It ends with `terraform destroy` and a resource-list check in both accounts.

**This lab costs approximately USD 2–4 for a same-day run.** Set a budget alert in both accounts before starting. The lesson is optional; L06 teaches the same conceptual skills locally at no cost.

## 2. Prerequisites

- C20-L07: Hybrid DNS and service discovery
- C13-L11: Terraform remote state and workspaces
- An AWS account and a Google Cloud project with billing enabled

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Provision an HA VPN between two cloud providers with Terraform, including BGP route exchange
2. Verify connectivity and route propagation between workloads in each cloud
3. Estimate and control the cost of cross-cloud connectivity
4. Tear down the environment completely and confirm no resources remain

## 4. Conceptual explanation

### Provider VPN gateway resources and their differences

| Component | AWS | Google Cloud |
|---|---|---|
| **Customer gateway** | Represents the remote side (GCP) | N/A — peer is defined on the tunnel |
| **VPN gateway** | Virtual Private Gateway or Transit Gateway attachment | HA VPN gateway (always 2 redundant interfaces) |
| **VPN connection** | Per-tunnel; HA requires 2 connections | Per peer VPN gateway; single resource with multiple tunnels |
| **BGP config** | Configured on the VGW/TGW side; peer ASN on the customer gateway | Configured on the Cloud Router; peer ASN on the tunnel |
| **HA requirement** | 2 customer gateway objects + 2 VPN connections | 1 peer VPN gateway with 2 tunnels; 1 Cloud Router with 2 BGP sessions |

### Pre-shared keys and secret handling in Terraform

Pre-shared keys (PSK) are shared secrets configured on both VPN endpoints. In Terraform:

- **Never hardcode PSKs in `.tf` files** — they will appear in `terraform.tfstate` and in git history
- Use `random_password` resource or Vault to generate PSKs
- Store state in a remote backend with encryption (S3 + KMS, or GCS with CMEK)
- Mark PSK outputs as `sensitive = true`

```hcl
resource "random_password" "tunnel1_psk" {
  length  = 32
  special = false
}

resource "aws_vpn_connection" "to_gcp" {
  # ...
  tunnel1_preshared_key = random_password.tunnel1_psk.result
}
```

### Hourly and data-transfer charges

The VPN charges that accumulate during this lab:

| Resource | AWS charge | GCP charge |
|---|---|---|
| VPN connection hour | ~$0.05/hour per connection (2 connections = $0.10/hr) | ~$0.05/hour per tunnel (2 tunnels = $0.10/hr) |
| Public IPv4 address | ~$0.005/hr per unused address | ~$0.004/hr per reserved address |
| Data transfer | $0.09/GB out of AWS; GCP egress rates apply | GCP → AWS: $0.08–0.15/GB depending on zone |
| Test instances | t3.micro free tier (if available); if not, ~$0.0104/hr | e2-micro: 1 month free per account; after: ~$0.007/hr |

For a 2-hour lab run with minimal data transfer, total cost is typically $0.30–0.60 per cloud = $0.60–$1.20 total. Destroy immediately after completing the lab.

### Complete teardown protocol

```bash
# 1. Terraform destroy in the correct order
terraform destroy -target=aws_vpn_connection.to_gcp -target=aws_vpn_connection.to_gcp_2
terraform destroy

# 2. Verify in AWS console and CLI
aws ec2 describe-vpn-connections --filters "Name=state,Values=available,pending"
aws ec2 describe-vpn-gateways --filters "Name=state,Values=available"
aws ec2 describe-customer-gateways --filters "Name=state,Values=available"

# 3. Verify in Google Cloud CLI
gcloud compute vpn-tunnels list --filter="status:ESTABLISHED OR status:ALLOCATING"
gcloud compute vpn-gateways list
gcloud compute external-vpn-gateways list
gcloud compute routers list
```

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "AWS VPC\n10.20.0.0/16"
        AWS_VGW[Virtual Private Gateway\nor Transit Gateway]
        AWS_GW[Customer Gateway\n= GCP interface 0+1]
        AWS_EC2[Test instance\n10.20.1.10]
        AWS_CONN1[VPN Connection 1\nTunnel to GCP interface 0]
        AWS_CONN2[VPN Connection 2\nTunnel to GCP interface 1]
    end

    subgraph "Google Cloud VPC\n10.30.0.0/16"
        GCP_GW[HA VPN Gateway\n2 redundant interfaces]
        GCP_EXT[External VPN Gateway\n= AWS endpoints]
        GCP_ROUTER[Cloud Router\nASN 65002]
        GCP_VM[Test VM\n10.30.1.10]
    end

    AWS_VGW --- AWS_CONN1
    AWS_VGW --- AWS_CONN2
    AWS_CONN1 ---|"IPsec + BGP\ntunnel 0"| GCP_GW
    AWS_CONN2 ---|"IPsec + BGP\ntunnel 1"| GCP_GW
    GCP_GW --- GCP_ROUTER
    GCP_ROUTER ---|"BGP\nlearns 10.20.0.0/16"| GCP_VM

    style AWS_VGW fill:#ff9900,color:#000
    style GCP_GW fill:#4285f4,color:#fff
    style GCP_ROUTER fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The PSK that ended up in git:** A startup provisioned a cross-cloud VPN with Terraform. The engineer hardcoded the PSK in `terraform.tfvars` and committed it. The file was later removed, but the PSK was visible in git history. A security scanner flagged it 6 months later. The fix required rotating both VPN endpoints' PSKs (a brief connectivity disruption) and rewriting git history. Lesson: use `random_password` or a secrets manager from the start, mark PSK outputs `sensitive = true`, and never commit a file that contains a PSK even if it will be deleted.

**The VPN that cost $400:** A team left two VPN connections running over a weekend while debugging an unrelated issue. AWS VPN connections at $0.05/hour × 2 connections × 48 hours = $4.80 from VPN alone. The test instances (not free tier) added $12. The public IP reservations added $4. The inter-provider data-transfer tests they ran added $380 because they forgot that testing with large transfers was unnecessary. Total: $400 for a weekend. Lesson: set a budget alert at $5; use the smallest test payload that proves connectivity.

**The route that wasn't learned:** After provisioning an AWS-to-GCP VPN with Terraform, the engineer verified that both tunnels showed `UP/ACTIVE` in the AWS console. But pings from the GCP VM to the AWS instance failed. Investigation with `gcloud compute routers get-status` showed that the BGP session was established but the Cloud Router had not learned the AWS route. The cause: the AWS route table for the subnet had not been updated with a route via the VGW — the VGW was attached to the VPC, but the route table still had no entry pointing to it. Adding a route in Terraform resolved it.

## 7. Technical demonstration

```hcl
# main.tf - Cross-cloud HA VPN between AWS and Google Cloud
# WARNING: This creates billable resources. Destroy when done.

terraform {
  required_providers {
    aws    = { source = "hashicorp/aws",    version = "~> 5.80" }
    google = { source = "hashicorp/google", version = "~> 6.14" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}

provider "aws" {
  region = var.aws_region
}

provider "google" {
  project = var.gcp_project
  region  = var.gcp_region
}

# --- Generate pre-shared keys ---
resource "random_password" "psk_tunnel1" {
  length  = 32
  special = false
}

resource "random_password" "psk_tunnel2" {
  length  = 32
  special = false
}

# --- AWS side ---
resource "aws_vpc" "main" {
  cidr_block = "10.20.0.0/16"
  tags       = { Name = "brewbase-aws" }
}

resource "aws_subnet" "main" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.20.1.0/24"
  availability_zone = "${var.aws_region}a"
}

resource "aws_vpn_gateway" "main" {
  vpc_id          = aws_vpc.main.id
  amazon_side_asn = 65001
  tags            = { Name = "brewbase-vgw" }
}

resource "aws_vpn_gateway_route_propagation" "main" {
  vpn_gateway_id = aws_vpn_gateway.main.id
  route_table_id = aws_vpc.main.default_route_table_id
}

# Customer gateways point to GCP HA VPN gateway interfaces
resource "aws_customer_gateway" "gcp_if0" {
  bgp_asn    = 65002
  ip_address = google_compute_ha_vpn_gateway.main.vpn_interfaces[0].ip_address
  type       = "ipsec.1"
  tags       = { Name = "gcp-interface-0" }
}

resource "aws_customer_gateway" "gcp_if1" {
  bgp_asn    = 65002
  ip_address = google_compute_ha_vpn_gateway.main.vpn_interfaces[1].ip_address
  type       = "ipsec.1"
  tags       = { Name = "gcp-interface-1" }
}

resource "aws_vpn_connection" "to_gcp_0" {
  vpn_gateway_id      = aws_vpn_gateway.main.id
  customer_gateway_id = aws_customer_gateway.gcp_if0.id
  type                = "ipsec.1"
  static_routes_only  = false

  tunnel1_preshared_key = random_password.psk_tunnel1.result
  tunnel2_preshared_key = random_password.psk_tunnel2.result
}

# --- Google Cloud side ---
resource "google_compute_network" "main" {
  name                    = "brewbase-gcp"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "main" {
  name          = "brewbase-gcp-subnet"
  ip_cidr_range = "10.30.1.0/24"
  region        = var.gcp_region
  network       = google_compute_network.main.id
}

resource "google_compute_ha_vpn_gateway" "main" {
  name    = "brewbase-ha-vpn"
  network = google_compute_network.main.id
  region  = var.gcp_region
}

resource "google_compute_external_vpn_gateway" "aws" {
  name            = "aws-external-gw"
  redundancy_type = "FOUR_IPS_REDUNDANCY"

  interface {
    id         = 0
    ip_address = aws_vpn_connection.to_gcp_0.tunnel1_address
  }
  interface {
    id         = 1
    ip_address = aws_vpn_connection.to_gcp_0.tunnel2_address
  }
  # Tunnel 2 would add interfaces 2 and 3 for full 4-interface HA
}

resource "google_compute_router" "main" {
  name    = "brewbase-router"
  network = google_compute_network.main.id
  region  = var.gcp_region

  bgp {
    asn = 65002
  }
}

# VPN tunnels on GCP side
resource "google_compute_vpn_tunnel" "tunnel1" {
  name                            = "brewbase-tunnel1"
  region                          = var.gcp_region
  vpn_gateway                     = google_compute_ha_vpn_gateway.main.id
  vpn_gateway_interface           = 0
  peer_external_gateway           = google_compute_external_vpn_gateway.aws.id
  peer_external_gateway_interface = 0
  shared_secret                   = random_password.psk_tunnel1.result
  router                          = google_compute_router.main.id
}

resource "google_compute_router_interface" "tunnel1" {
  name       = "tunnel1-iface"
  router     = google_compute_router.main.name
  region     = var.gcp_region
  ip_range   = "${aws_vpn_connection.to_gcp_0.tunnel1_cgw_inside_address}/30"
  vpn_tunnel = google_compute_vpn_tunnel.tunnel1.name
}

resource "google_compute_router_peer" "tunnel1" {
  name                      = "tunnel1-peer"
  router                    = google_compute_router.main.name
  region                    = var.gcp_region
  peer_ip_address           = aws_vpn_connection.to_gcp_0.tunnel1_vgw_inside_address
  peer_asn                  = 65001
  advertised_route_priority = 100
  interface                 = google_compute_router_interface.tunnel1.name
}

# --- Outputs ---
output "aws_tunnel1_status" {
  value = aws_vpn_connection.to_gcp_0.tunnel1_state
}

output "gcp_router_status_command" {
  value = "gcloud compute routers get-status ${google_compute_router.main.name} --region=${var.gcp_region}"
}
```

```bash
# After provisioning, verify BGP route exchange:

# On AWS: check routes learned from GCP
aws ec2 describe-route-tables \
  --filters "Name=vpc-id,Values=$(terraform output -raw aws_vpc_id)"

# On GCP: check BGP status and learned routes
gcloud compute routers get-status brewbase-router \
  --region=REGION \
  --format="json(result.bgpPeerStatus)"

# Test connectivity
aws ec2 run-instances \
  --image-id ami-... --instance-type t3.micro \
  --subnet-id $(terraform output -raw aws_subnet_id) \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=test}]'

# From GCP VM:
gcloud compute ssh test-vm \
  --command="ping -c 4 10.20.1.10"

# ALWAYS DESTROY WHEN DONE:
terraform destroy -auto-approve
# Then verify both resource lists are empty
```

## 8. Hands-on lab

See [labs/LAB08_cross_cloud_vpn/README.md](../labs/LAB08_cross_cloud_vpn/README.md).

**Goal:** Using the Terraform code above (adapted for your accounts), provision an HA VPN between AWS and Google Cloud with BGP, verify bi-directional ping and HTTP across the tunnel, then destroy all resources and confirm zero remaining billable resources.

**Cost control:** Set a budget alert at USD 5 in both accounts before starting. Run `terraform destroy` within 2 hours of provisioning. Paste the output of the empty-resource checks in your lab notes.

**Success criteria:**
- Both BGP sessions show `UP`
- Routes for 10.20.0.0/16 visible in GCP router status
- Ping from GCP VM to AWS test instance succeeds
- `terraform destroy` completes without errors
- Empty resource-list check confirms no VPN connections, gateways or test instances remain

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| PSK in tfvars committed | PSK in git history | Use `random_password`; rotate PSK on both endpoints; remove from history |
| Forgot route table update | Tunnel UP but ping fails | Add `aws_vpn_gateway_route_propagation` for each route table in the VPC |
| Wrong inside addresses for BGP | BGP session never establishes | Inside addresses (the /30 addresses) must match between AWS tunnel output and GCP router interface |
| Left resources running | Unexpected bill | Set a budget alert; always run destroy; verify with resource-list check |

## 10. Best practices

1. **Set a budget alert before the first `terraform apply`** — not after; a misconfiguration can create multiple VPN connections.
2. **Use `random_password` for PSKs from day one** — retrofitting is a disruption; starting correctly costs nothing.
3. **Store state in a remote backend with encryption** — PSKs end up in `terraform.tfstate`; local state files are plaintext.
4. **Run the empty-resource check after `terraform destroy`** — Terraform does not always catch failed destroys; a manual check ensures no billable resources remain.
5. **Prefer the local containerlab lab (L06) for practice** — use the cloud lab only when you need to demonstrate an actual cross-cloud connection; skill-building is cheaper locally.

## 11. Knowledge check

1. In an AWS-to-GCP HA VPN, the number of VPN tunnels required for full high availability is:
   a) 1
   b) 2
   c) 4
   d) 8

2. The correct way to handle VPN pre-shared keys in Terraform is:
   a) Hardcode them in `terraform.tfvars` and add the file to `.gitignore`
   b) Generate them with `random_password`, store state remotely with encryption, and mark PSK outputs `sensitive = true`
   c) Pass them as environment variables only during the `terraform apply` run
   d) Store them in a `.env` file in the project root

3. After running `terraform destroy` for the VPN lab, the next step should be:
   a) Confirm the billing console shows $0 for the billing period
   b) Run provider CLI commands to verify no VPN connections, gateways or test instances remain
   c) Wait 24 hours for resources to fully terminate
   d) Check only the Terraform state file for remaining resources

4. Routes are not appearing in the GCP route table after VPN establishment. The most likely cause is:
   a) The BGP ASN numbers are incorrect
   b) The Cloud Router BGP session is not established, or the VPC subnet route table lacks the VGW route entry
   c) The pre-shared keys are too long
   d) The GCP project does not have the VPN API enabled

**Answers:** 1-b (2 tunnels; 4 tunnels with two VPN connections for maximum HA), 2-b, 3-b, 4-b

## 12. Practical assignment

1. Adapt the Terraform code to include a second AWS VPN connection to the second GCP HA VPN interface. Explain what the two-connection, four-tunnel configuration protects against compared to the two-tunnel version.
2. Research the data-transfer cost for this architecture. For 100 GB/month of data flowing AWS → GCP, calculate the total monthly egress charge from both sides. How would this change the break-even calculation for a Brewbase deployment in two clouds?
3. Write a teardown runbook: the ordered steps to destroy the cross-cloud VPN environment and verify that no billable resources remain on either side. Test your runbook against the lab environment.

## 13. Lesson summary

Cross-cloud VPN with BGP requires provider-specific resources on each side — VPN gateways, customer gateways (AWS), HA VPN gateways (GCP), Cloud Routers — that must be provisioned in the right dependency order. Pre-shared keys must be generated programmatically and stored securely, not hardcoded in Terraform files. BGP route exchange requires not just tunnel establishment but also correct route table associations and BGP session configuration. The VPN charges start immediately upon resource creation; set a budget alert before `terraform apply` and run `terraform destroy` immediately after the lab. Verify with CLI that no resources remain. The containerlab lab (L06) provides equivalent skill-building at zero cost.

## 14. Further learning

- [AWS VPN + BGP with Google Cloud](https://docs.aws.amazon.com/vpn/latest/s2svpn/VPNTunnel.html)
- [GCP HA VPN interoperability guides](https://cloud.google.com/network-connectivity/docs/vpn/how-to/creating-ha-vpn)
- [Terraform AWS VPN connection resource](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpn_connection)
- [Terraform GCP HA VPN resources](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_ha_vpn_gateway)
- [random provider for PSK generation](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password)
