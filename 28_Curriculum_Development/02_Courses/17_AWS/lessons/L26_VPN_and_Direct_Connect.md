---
id: C17-L26
title: "CloudTrail, AWS Config and auditing changes"
course: C17
module: C17-M6
lesson_number: 26
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

Brewbase's on-premises data centre in Chennai hosts legacy inventory systems and financial databases that cannot immediately move to AWS. The engineering team needs secure, reliable connectivity between the on-premises network (`10.0.0.0/8`) and the Brewbase VPC (`172.16.0.0/16`) in ap-south-1.

AWS offers two connectivity options: AWS Site-to-Site VPN (encrypted over the internet, quick to set up, variable latency) and AWS Direct Connect (dedicated physical connection, predictable latency, higher cost, 2–12 weeks to provision).

## 2. Prerequisites

- Completed C17-L06 (VPC — the VGW is attached to the VPC)
- Completed C17-L04 (AWS accounts and regions — Direct Connect is provisioned at a DX location)
- Basic networking: BGP, CIDR, IPSec

## 3. Learning objectives

- Explain the difference between AWS Site-to-Site VPN and AWS Direct Connect for hybrid connectivity
- Configure a Virtual Private Gateway (VGW) and Customer Gateway (CGW) for a Site-to-Site VPN
- Describe the Direct Connect components: DX location, hosted connection, virtual interface (VIF), DX Gateway
- Choose between VPN and Direct Connect for a given workload requirement

## 4. Conceptual explanation

### Site-to-Site VPN

A Site-to-Site VPN creates an IPSec tunnel between the on-premises router (Customer Gateway device) and an AWS Virtual Private Gateway (VGW) attached to the VPC. Each VPN connection has two tunnels (for redundancy); each tunnel terminates on a different AWS VPN endpoint in different AZs.

**Components**:
- **Customer Gateway (CGW)**: represents the on-premises VPN device (router/firewall). You provide the public IP address of the device.
- **Virtual Private Gateway (VGW)**: the AWS-side VPN concentrator, attached to the VPC. Can be shared across multiple VPN connections.
- **VPN connection**: the IPSec tunnel between CGW and VGW. Supports static routes or BGP (dynamic routing).

**Throughput**: up to 1.25 Gbps per tunnel (AWS limit). Actual throughput depends on the CGW device and internet path quality.

**Latency**: variable (internet path). Not suitable for latency-sensitive workloads.

**Cost**: $0.05/hour per VPN connection + data transfer out charges.

### AWS Direct Connect

Direct Connect provides a dedicated physical network connection between an on-premises data centre and an AWS DX location (a third-party colocation facility). The connection bypasses the public internet entirely.

**Components**:
- **DX location**: a physical colocation facility where AWS has routers. The Chennai DX location is Equinix Chennai (`ap-south-1-dx-1`).
- **Dedicated connection**: 1 Gbps or 10 Gbps port at the DX location; you or a colocation partner cross-connects your router to the AWS DX router.
- **Hosted connection**: a sub-1G connection (50 Mbps – 500 Mbps) provided by an AWS DX partner; faster to provision than a dedicated connection.
- **Virtual interface (VIF)**: a logical connection over the physical port. Private VIF connects to a VGW (private IP space in the VPC). Public VIF connects to AWS public IP ranges (S3, DynamoDB, etc. without going through the VPC).
- **DX Gateway**: routes a single DX connection to multiple VPCs across regions or accounts.

**Throughput**: 50 Mbps to 100 Gbps (1 or 10 Gbps dedicated, multiple ports for more).
**Latency**: predictable, typically 1–5 ms between Mumbai and Chennai (vs. 5–30 ms over internet VPN).
**Cost**: port hour ($0.30/hr for 1G) + DX data transfer out ($0.02–$0.03/GB vs. $0.09/GB for internet egress).

### VPN vs. Direct Connect decision matrix

| Requirement | Site-to-Site VPN | Direct Connect |
|---|---|---|
| Time to provision | Hours | 2–12 weeks |
| Cost | Low | High (port + cross-connect) |
| Latency | Variable (internet) | Predictable (dedicated circuit) |
| Bandwidth | Up to 1.25 Gbps | Up to 100 Gbps |
| Reliability | Internet-dependent | SLA-backed, redundant |
| Encryption | IPSec (always) | Not encrypted by default; MACsec for dedicated |
| Use case | Dev/test, low-budget, backup to DX | Production, latency-sensitive, bulk data transfer |

**Brewbase recommendation**: use a Site-to-Site VPN immediately (provision in hours) for the initial integration. Commission Direct Connect in parallel (2–4 weeks for a hosted connection) and migrate latency-sensitive workloads once DX is live. Keep the VPN as a failover path.

### Key terms

| Term | Definition |
|---|---|
| VGW | Virtual Private Gateway — the AWS-side VPN/DX endpoint attached to a VPC |
| CGW | Customer Gateway — represents the on-premises VPN device |
| DX location | A colocation facility where AWS has Direct Connect routers |
| VIF | Virtual Interface — a BGP session over a DX connection (private or public) |
| DX Gateway | Routes one DX connection to multiple VPCs across regions/accounts |
| BGP | Border Gateway Protocol — dynamic routing between on-premises and AWS |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — reference: Brewbase VPC topology showing the VPN connection to on-premises
flowchart LR
    OnPrem["On-premises\nChennai data centre\n10.0.0.0/8"]
    CGW["Customer Gateway\npublic IP: 203.0.113.10"]
    VPN["Site-to-Site VPN\n2 IPSec tunnels\n(redundant)"]
    VGW["Virtual Private Gateway\nattached to VPC"]
    VPC["Brewbase VPC\n172.16.0.0/16"]
    DX["Direct Connect\n(future)\nEquinix Chennai"]

    OnPrem --> CGW
    CGW -->|"IPSec tunnel 1"| VPN
    CGW -->|"IPSec tunnel 2"| VPN
    VPN --> VGW
    VGW --> VPC
    OnPrem -.->|"dedicated circuit\n(planned)"| DX
    DX -.->|"private VIF"| VGW
```

## 6. Real-world engineering examples

**VPN as Direct Connect backup**: a large e-commerce company in India uses Direct Connect (1 Gbps) between their Mumbai data centre and AWS ap-south-1. To prevent a DX circuit failure from causing an outage, they also maintain a Site-to-Site VPN over the internet as a backup path. BGP metrics are configured so VPN is preferred only when the DX path is down. When DX fails, BGP reconverges and traffic switches to the VPN within 30 seconds.

**Cost comparison for Brewbase**: the Brewbase team transfers 500 GB/day from the legacy inventory system (on-premises) to S3 for analytics. Over the internet (VPN): 500 GB × $0.09/GB egress = $45/day = $1,350/month. Over Direct Connect: 500 GB × $0.02/GB DX data transfer out = $10/day = $300/month, plus DX port $0.30/hr × 720 = $216/month. Total DX: $516/month. Break-even: DX pays for itself after 1 month of heavy data transfer.

## 7. Technical demonstration

```bash
# 1. Create the Customer Gateway (represents the on-premises router)
CGW_ID=$(aws ec2 create-customer-gateway \
  --type ipsec.1 \
  --bgp-asn 65000 \
  --public-ip 203.0.113.10 \
  --query 'CustomerGateway.CustomerGatewayId' --output text \
  --profile brewbase-lab)
echo "CGW: $CGW_ID"

# 2. Create the Virtual Private Gateway
VGW_ID=$(aws ec2 create-vpn-gateway \
  --type ipsec.1 \
  --query 'VpnGateway.VpnGatewayId' --output text \
  --profile brewbase-lab)

# 3. Attach VGW to VPC
aws ec2 attach-vpn-gateway \
  --vpn-gateway-id $VGW_ID \
  --vpc-id $VPC_ID \
  --profile brewbase-lab

# 4. Create the VPN connection
VPN_ID=$(aws ec2 create-vpn-connection \
  --type ipsec.1 \
  --customer-gateway-id $CGW_ID \
  --vpn-gateway-id $VGW_ID \
  --options '{"StaticRoutesOnly": false}' \
  --query 'VpnConnection.VpnConnectionId' --output text \
  --profile brewbase-lab)
echo "VPN: $VPN_ID"

# 5. Download the configuration for the CGW device
aws ec2 describe-vpn-connections \
  --vpn-connection-ids $VPN_ID \
  --query 'VpnConnections[0].CustomerGatewayConfiguration' \
  --output text \
  --profile brewbase-lab
# This XML contains the two tunnel pre-shared keys and endpoint IPs to configure on the on-premises router

# 6. Enable route propagation so VPC route tables learn on-premises routes via BGP
aws ec2 enable-vgw-route-propagation \
  --route-table-id $PRIVATE_RT_ID \
  --gateway-id $VGW_ID \
  --profile brewbase-lab
echo "BGP route propagation enabled on private route table"
```

## 8. Hands-on lab

See [LAB26 — Configure a Site-to-Site VPN for Brewbase](../labs/LAB26_Site_to_Site_VPN/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Not configuring both VPN tunnels**: each VPN connection has two tunnels, each in a different AWS AZ. Configuring only one tunnel means the connection is not highly available — if the AWS endpoint in one AZ fails, the VPN goes down. Configure both tunnels on the CGW device.
- **Not enabling route propagation**: after attaching the VGW and creating the VPN connection, the VPC route tables do not automatically learn on-premises routes. Enable BGP route propagation on each route table that needs to route traffic on-premises (`aws ec2 enable-vgw-route-propagation`).
- **Choosing Direct Connect before testing requirements**: Direct Connect takes 2–12 weeks to provision and has minimum monthly costs regardless of usage. Start with a VPN to validate the connectivity requirements, then commission DX once the data transfer volumes and latency requirements are confirmed.
- **Not encrypting Direct Connect traffic**: Direct Connect is not encrypted by default (unlike VPN which uses IPSec). For Direct Connect, use MACsec (Layer 2 encryption) or run IPSec over the DX private VIF (site-to-site VPN over DX) for in-transit encryption.

## 10. Best practices

- **Run VPN over Direct Connect as a backup**: for critical workloads on DX, maintain a Site-to-Site VPN as a backup path. BGP metrics (local preference and AS path) automatically prefer DX and fall back to VPN.
- **Use BGP (dynamic routing) instead of static routes**: static VPN routes require manual updates when on-premises subnets change. BGP propagates route changes automatically and supports multiple paths.
- **Use DX Gateway for multi-VPC connectivity**: if you have multiple VPCs across regions, a single DX connection with a DX Gateway can reach all of them, avoiding the need for one DX connection per VPC.
- **Monitor VPN tunnel status**: set CloudWatch alarms on the `TunnelState` metric (0 = down, 1 = up) for each tunnel. Alert when any tunnel is down — even if the VPN connection is working (via the other tunnel), a down tunnel is a risk.

## 11. Knowledge check

1. **What are the two IPSec tunnels in a Site-to-Site VPN connection for?**

<details><summary>Answer</summary>
Each VPN connection has two tunnels, each terminating on a different AWS VPN endpoint in different Availability Zones. This provides redundancy: if one AZ's VPN endpoint fails, the other tunnel takes over. Without two tunnels configured on the Customer Gateway device, the VPN is not highly available. Both tunnels should be configured and active simultaneously, with BGP or routing metrics determining which is preferred.
</details>

2. **What is BGP route propagation, and why is it needed for a Site-to-Site VPN?**

<details><summary>Answer</summary>
BGP route propagation tells the VPC route tables to automatically learn routes advertised by the Virtual Private Gateway via BGP. When enabled on a route table, any routes the VGW learns from the on-premises BGP peer (the CGW) are automatically added to that route table. Without route propagation, traffic destined for on-premises subnets (e.g., `10.0.0.0/8`) has no route in the VPC route tables and is dropped. Enable route propagation on each route table that needs on-premises connectivity.
</details>

3. **What is a Direct Connect virtual interface (VIF), and what are the three types?**

<details><summary>Answer</summary>
A virtual interface (VIF) is a logical BGP session over a physical or hosted DX connection. Types: (1) Private VIF — connects to a Virtual Private Gateway, routing traffic to private IP addresses within a VPC. (2) Public VIF — connects to AWS public IP address ranges (S3, DynamoDB, SQS, etc.) without going through the internet. (3) Transit VIF — connects to a Transit Gateway, enabling connectivity to multiple VPCs and on-premises networks through a single VIF.
</details>

4. **When would you choose Direct Connect over Site-to-Site VPN for Brewbase?**

<details><summary>Answer</summary>
Choose Direct Connect when: (1) latency requirements are strict (predictable 1–5 ms vs. variable internet latency); (2) bulk data transfer is needed (DX data transfer costs $0.02/GB vs. $0.09/GB internet egress, making DX cheaper above ~250 GB/month); (3) regulatory requirements mandate a dedicated circuit (some compliance frameworks require no shared infrastructure); (4) bandwidth requirements exceed 1.25 Gbps (the VPN tunnel maximum). For Brewbase's 500 GB/day data transfer, DX pays for itself within 1 month vs. internet VPN.
</details>

5. **What is a DX Gateway, and what problem does it solve?**

<details><summary>Answer</summary>
A DX Gateway is an AWS resource that allows a single Direct Connect connection to reach multiple VPCs across multiple AWS regions and accounts. Without a DX Gateway, you would need a separate DX connection (or virtual interface) for each VPC in each region. With a DX Gateway, one physical DX connection with one Transit VIF attached to the DX Gateway can route to multiple VPCs through Transit Gateway associations. It simplifies large-scale hybrid connectivity.
</details>

6. **How does Direct Connect handle encryption, and what options are available?**

<details><summary>Answer</summary>
Direct Connect is not encrypted by default. The physical circuit bypasses the public internet (which reduces exposure), but traffic is not encrypted in transit on the DX circuit itself. Options for encryption over DX: (1) MACsec — Layer 2 encryption on dedicated 10G/100G connections, requiring MACsec-capable customer equipment; (2) IPSec over DX — run a Site-to-Site VPN tunnel over the DX private VIF (adds encryption but reduces usable bandwidth); (3) application-layer TLS — encrypt at the application level (HTTPS, TLS for database connections). For Brewbase's compliance requirements, running IPSec VPN over DX provides both dedicated connectivity and encryption.
</details>

7. **What is the VPN tunnel throughput limit, and how can you exceed it?**

<details><summary>Answer</summary>
Each IPSec VPN tunnel has a maximum throughput of 1.25 Gbps (AWS side). The Customer Gateway device and internet path may further limit it. To exceed 1.25 Gbps with VPN: use AWS Transit Gateway with ECMP (Equal Cost Multi-Path) routing — multiple VPN connections to the same Transit Gateway are load-balanced, effectively multiplying throughput. For example, 5 VPN connections with ECMP provide up to 6.25 Gbps aggregate throughput. Alternatively, use Direct Connect (up to 100 Gbps with multiple dedicated 10G ports).
</details>

8. **What are the two key cost components of a Direct Connect connection?**

<details><summary>Answer</summary>
(1) Port hour: the hourly charge for the DX port at the DX location ($0.30/hr for 1 Gbps dedicated, billed 24/7 regardless of usage = ~$216/month). (2) Data transfer out: the per-GB charge for data leaving AWS to the on-premises network over DX ($0.02–$0.03/GB in ap-south-1, vs. $0.09/GB for internet egress). There is no data transfer in charge (on-premises to AWS). The cross-connect fee (the physical cable from your equipment to the AWS DX router at the colo) is a one-time charge paid to the colo facility.
</details>

## 12. Practical assignment

1. Create a Customer Gateway, Virtual Private Gateway, and Site-to-Site VPN connection
2. Enable BGP route propagation on the VPC's private route table
3. Download the CGW configuration XML and identify the two tunnel endpoint IPs and pre-shared keys
4. Calculate the monthly cost of using VPN vs. Direct Connect for Brewbase's 500 GB/day data transfer

## 13. Lesson summary

- Site-to-Site VPN uses IPSec over the internet; provisions in hours; variable latency; up to 1.25 Gbps per tunnel
- Direct Connect uses a dedicated physical circuit; provisions in weeks; predictable latency; up to 100 Gbps
- Each VPN connection has two tunnels in different AZs; configure both on the CGW for high availability
- Enable BGP route propagation on VPC route tables to automatically learn on-premises routes
- Use Direct Connect for latency-sensitive workloads and bulk data transfer; keep VPN as a backup

## 14. Further learning

- [AWS Site-to-Site VPN](https://docs.aws.amazon.com/vpn/latest/s2svpn/)
- [AWS Direct Connect](https://docs.aws.amazon.com/directconnect/latest/UserGuide/)
- [Direct Connect Gateway](https://docs.aws.amazon.com/directconnect/latest/UserGuide/direct-connect-gateways.html)
- [VPN over Direct Connect](https://docs.aws.amazon.com/whitepapers/latest/aws-vpc-connectivity-options/aws-direct-connect-site-to-site-vpn.html)
