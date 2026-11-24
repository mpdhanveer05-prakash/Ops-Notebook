---
id: C17-L09
title: "Connecting VPCs and on-premises networks"
course: C17
module: C17-M2
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 105
---

## 1. Lesson introduction

As Brewbase grows from a single VPC to a multi-account architecture (dev, staging, production, shared services), teams need to connect VPCs privately. Two AWS options exist: VPC Peering (direct, non-transitive, free) and Transit Gateway (hub-and-spoke, transitive, paid). Choosing between them is a fundamental multi-account architecture decision. This lesson covers both options, their cost and scalability trade-offs, and when to use each for the Brewbase organization.

## 2. Prerequisites

- Completed C17-L06 (VPC fundamentals)
- Understand what VPC CIDRs and route tables are

## 3. Learning objectives

- Create a VPC peering connection and explain why it is non-transitive
- Compare VPC Peering and Transit Gateway on cost, scalability, and use case
- Decide which connectivity option to use for a given multi-VPC scenario
- Explain how Transit Gateway route tables enable hub-and-spoke routing

## 4. Conceptual explanation

### VPC Peering

A VPC Peering connection is a direct private network link between two VPCs (in the same or different accounts and regions). After creating the peering connection and accepting it, you add routes to both VPCs' route tables pointing to the other VPC's CIDR via the peering connection.

**Key properties:**
- **Non-transitive**: Traffic from VPC-A through VPC-B does not reach VPC-C, even if VPC-B peers with both. Each pair needs its own peering connection.
- **No overlapping CIDRs**: The two VPCs must have non-overlapping IP ranges.
- **Free data transfer** (same region, same AZ): cross-AZ or cross-region peering incurs data transfer charges.
- **Scales poorly**: N VPCs need N×(N-1)/2 peering connections. 10 VPCs = 45 connections.

### Transit Gateway (TGW)

A Transit Gateway is a regional network hub. VPCs and VPN/Direct Connect connections attach to it. The TGW has route tables that control which attachments can communicate.

**Key properties:**
- **Transitive**: Traffic from VPC-A can reach VPC-C via the TGW without a direct VPC-A↔VPC-C peering.
- **Hub-and-spoke**: One TGW serves all VPCs; adding a new VPC only requires one attachment and one route.
- **Supports VPN and Direct Connect**: On-premises networks connect to the TGW once and reach all attached VPCs.
- **Cost**: $0.05/hr per attachment + $0.02/GB processed. At five attachments that is $0.25/hr ($180/month) before data charges.
- **TGW route tables**: Multiple route tables allow isolation (e.g. staging cannot reach production despite both being attached).

### Peering vs TGW decision

| Factor | VPC Peering | Transit Gateway |
|---|---|---|
| Number of VPCs | ≤4 | ≥5 |
| Transitive routing needed | No | Yes |
| VPN/Direct Connect | No | Yes |
| Cross-account | Yes | Yes (Resource Access Manager) |
| Cross-region | Yes (inter-region peering) | Yes (TGW peering) |
| Cost | Free (same-AZ same-region) | $0.05/hr/attachment + $0.02/GB |
| Operational complexity | Low | Medium |

**Brewbase rule**: Use VPC peering for ≤4 VPCs with no transit routing needed; use Transit Gateway when you have shared services VPCs, VPN/on-premises connectivity, or ≥5 VPCs.

### Key terms

| Term | Definition |
|---|---|
| VPC Peering | A direct private connection between two VPCs; non-transitive and free for same-region, same-AZ traffic |
| Transit Gateway | A regional hub that connects many VPCs and VPN/Direct Connect attachments; supports transitive routing |
| Non-transitive | Property of VPC peering: VPC-A↔VPC-B and VPC-B↔VPC-C does NOT allow VPC-A↔VPC-C traffic through VPC-B |
| TGW attachment | A connection from a VPC (or VPN/DX) to a Transit Gateway; each attachment has an hourly charge |
| TGW route table | A routing table on the Transit Gateway that controls which attachments can communicate; enables isolation between attachment groups |
| Resource Access Manager (RAM) | An AWS service that shares resources (Transit Gateways, subnets) across accounts in an Organization |

## 5. Architecture and working principles

```mermaid
%% C17-D06 — VPC peering vs Transit Gateway: when to use each for Brewbase multi-account networking
graph LR
    subgraph "VPC Peering (3 VPCs)"
        A["Prod VPC"] <-->|peering| B["Staging VPC"]
        B <-->|peering| C["Shared Svcs"]
        A <-->|peering| C
    end
    subgraph "Transit Gateway (3+ VPCs)"
        TGW["Transit Gateway"]
        D["Prod VPC"] -->|attach| TGW
        E["Staging VPC"] -->|attach| TGW
        F["Shared Svcs"] -->|attach| TGW
        G["On-prem VPN"] -->|attach| TGW
    end
```

## 6. Real-world engineering examples

**Peering hits the mesh limit**: Brewbase starts with three VPCs (dev, staging, prod) connected by VPC peering. The team adds a shared services VPC (ECR, Secrets Manager endpoint, DNS). Now every VPC needs to peer with shared services, and staging/prod peer with each other. That is 6 connections. When they add a data warehouse VPC, it's 10 connections. Managing 10 peering connections, each with its own route table entries in both VPCs, becomes impractical. The team migrates to Transit Gateway.

**TGW isolation between staging and production**: After migrating to TGW, the team creates two TGW route tables: `rt-prod` (allows prod VPC and shared services) and `rt-non-prod` (allows staging, dev, and shared services). This prevents staging from accessing any production resource, even though both are attached to the same TGW.

## 7. Technical demonstration

```bash
# Create a second VPC for peering demo
VPC_B=$(aws ec2 create-vpc --cidr-block 10.1.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=brewbase-staging-vpc}]' \
  --query 'Vpc.VpcId' --output text --profile brewbase-lab)

# Create a peering connection from VPC-A to VPC-B (same account, same region)
PEERING_ID=$(aws ec2 create-vpc-peering-connection \
  --vpc-id $VPC_ID \
  --peer-vpc-id $VPC_B \
  --tag-specifications 'ResourceType=vpc-peering-connection,Tags=[{Key=Name,Value=prod-to-staging}]' \
  --query 'VpcPeeringConnection.VpcPeeringConnectionId' --output text \
  --profile brewbase-lab)

# Accept the peering connection (requester auto-accepts if same account)
aws ec2 accept-vpc-peering-connection \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab

# Add routes in both VPCs' route tables to reach each other
aws ec2 create-route --route-table-id $PRIV_RT \
  --destination-cidr-block 10.1.0.0/16 \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab

# (Add matching route in VPC-B's route table for 10.0.0.0/16 via $PEERING_ID)

# To create a Transit Gateway (Paid plan only)
TGW_ID=$(aws ec2 create-transit-gateway \
  --description "Brewbase Transit Gateway" \
  --options AmazonSideAsn=65000,AutoAcceptSharedAttachments=enable,DefaultRouteTableAssociation=enable \
  --tag-specifications 'ResourceType=transit-gateway,Tags=[{Key=Name,Value=brewbase-tgw}]' \
  --query 'TransitGateway.TransitGatewayId' --output text \
  --profile brewbase-lab)
echo "Transit Gateway: $TGW_ID"
```

## 8. Hands-on lab

See [LAB09 — Connect dev and staging VPCs with peering and add shared services](../labs/LAB09_Connect_dev_and_staging_VPCs_with_peering/README.md) for the full instructions.

Lab summary:
- Create a second VPC (staging) with a non-overlapping CIDR
- Establish a VPC Peering connection between prod and staging VPCs
- Add routes in both VPCs to route cross-VPC traffic via the peering
- Verify connectivity from a private subnet instance in one VPC to an instance in the other
- Demonstrate that peering is non-transitive (traffic between the third VPC and the first does not flow through the second)

## 9. Common mistakes and troubleshooting
- **Forgetting to add routes in both VPCs**: The peering connection is symmetric, but the route table entries are not automatic. If you add a route in VPC-A pointing to VPC-B via the peering, but not in VPC-B for VPC-A, traffic goes from A to B but responses cannot return.
- **Using overlapping CIDRs**: VPC Peering requires non-overlapping CIDR blocks. Planning VPC CIDRs in advance is critical — retrofitting a clash requires migrating all resources to a new CIDR.
- **Assuming peering is transitive**: VPC-A peers with VPC-B, and VPC-B peers with VPC-C. Traffic from VPC-A cannot flow through VPC-B to reach VPC-C. Each pair that needs to communicate must have its own peering connection. This is a common misunderstanding.
- **Not creating TGW route table isolation**: By default, Transit Gateway puts all attachments in the same route table, which allows all-to-all connectivity. For isolation (staging cannot reach production), create separate TGW route tables and associate each attachment with the appropriate table.
- **Not sharing the TGW across accounts via RAM**: A TGW is regional and account-specific by default. To allow other accounts to attach, share the TGW via AWS Resource Access Manager. Without this step, only the TGW's owner account can create attachments.

## 10. Best practices

- **Assign VPC CIDRs from a plan**: Before creating any VPC, assign CIDR blocks from a central plan (e.g. 10.0.0.0/16 for prod, 10.1.0.0/16 for staging, 10.2.0.0/16 for dev, 10.3.0.0/16 for shared). Conflicts cannot be resolved without migrating resources.
- **Use VPC Peering for simple, stable, low-VPC topologies**: 2–4 VPCs with no transit routing and no VPN connectivity. Free and simple to reason about.
- **Use Transit Gateway when you have shared services**: The shared services VPC (ECR, DNS, internal tooling) needs to be reachable from all other VPCs. A Transit Gateway hub connects all VPCs to the shared services VPC without N² peering connections.
- **Enable TGW route table isolation for staging/production**: Never allow staging to reach production VPCs at the network level. Use separate TGW route tables — it is the clearest isolation boundary below the account level.
- **Monitor TGW data processing costs**: Transit Gateway charges $0.02/GB processed. High-throughput services (data warehouse, media) can generate significant TGW costs if not anticipated.

## 11. Knowledge check

1. **VPC-A peers with VPC-B, and VPC-B peers with VPC-C. Can an instance in VPC-A reach an instance in VPC-C via VPC-B?**

<details><summary>Answer</summary>
No. VPC peering is non-transitive. Traffic from VPC-A to VPC-B via peering is allowed (if routes are in place), but VPC-B does not forward that traffic onward to VPC-C via its peering with VPC-C. For VPC-A to reach VPC-C, you must create a separate VPC-A↔VPC-C peering connection and add corresponding routes.
</details>

2. **You have 10 VPCs that all need to communicate with each other. How many VPC Peering connections are required?**

<details><summary>Answer</summary>
N×(N-1)/2 = 10×9/2 = 45 peering connections. Each peering connection requires route table entries in both VPCs, so this also means managing 90 route table entries (45 × 2). At this scale, Transit Gateway is significantly more manageable.
</details>

3. **What is the per-hour cost of a Transit Gateway with five VPC attachments (no data transfer)?**

<details><summary>Answer</summary>
$0.05/hr × 5 attachments = $0.25/hr = $6/day = ~$180/month. Data transfer charges ($0.02/GB) are additional. Compare this against the operational cost of maintaining 10 peering connections (45 connections for 10 VPCs), which is free but complex to manage.
</details>

4. **How do you share a Transit Gateway from account A with account B in the same AWS Organization?**

<details><summary>Answer</summary>
Share the Transit Gateway from account A using AWS Resource Access Manager (RAM): `aws ram create-resource-share --name tgw-share --resource-arns arn:aws:ec2:ap-south-1:ACCOUNT_A:transit-gateway/$TGW_ID --principals ACCOUNT_B_ID`. Account B then sees the shared TGW and can create attachments to it. Within an Organization, RAM sharing can be done without individual account invitations by using the organization ID as the principal.
</details>

5. **Brewbase has a production VPC and a staging VPC connected to a Transit Gateway. How do you prevent staging from reaching the production RDS database?**

<details><summary>Answer</summary>
Create two TGW route tables: `rt-prod` (associated with the prod VPC attachment, routes to shared services only) and `rt-staging` (associated with the staging VPC attachment, routes to staging and shared services only). Do not add a route to the prod VPC in `rt-staging`. This prevents staging from routing to the production VPC at the Transit Gateway level, regardless of security group configuration.
</details>

6. **What must both VPCs have in order for VPC peering to work?**

<details><summary>Answer</summary>
(1) A VPC peering connection accepted by both sides (requester and accepter). (2) Non-overlapping CIDR blocks. (3) Route table entries in each VPC pointing to the other VPC's CIDR via the peering connection ID (`pcx-xxx`). All three are required. Missing any one of them means traffic cannot flow, even if the peering connection is in the "active" state.
</details>

7. **What is the data transfer cost for traffic between two EC2 instances in the same AZ using VPC peering?**

<details><summary>Answer</summary>
Free. VPC peering data transfer within the same AWS Region and same AZ is free. Cross-AZ peering within the same region costs $0.01/GB in each direction (the standard cross-AZ data transfer charge). Cross-region peering costs at the inter-region data transfer rate.
</details>

8. **Why does Transit Gateway support VPN and Direct Connect attachments, but VPC Peering does not?**

<details><summary>Answer</summary>
VPC Peering is a pure VPC-to-VPC networking construct — it only connects two VPC CIDRs. Transit Gateway is a network hub that supports multiple attachment types: VPC attachments, Site-to-Site VPN attachments, Direct Connect Gateway attachments, and even TGW peering attachments (connecting two TGWs). The TGW's route tables can then route between all attachment types, allowing an on-premises network connected via VPN to reach all VPCs attached to the TGW.
</details>

## 12. Practical assignment

1. Create a second VPC with CIDR `10.1.0.0/16` and a private subnet `10.1.11.0/24`
2. Create a VPC peering connection between your Brewbase VPC (`10.0.0.0/16`) and the second VPC
3. Add routes in both VPCs' private route tables to route cross-VPC traffic via the peering connection
4. Launch an instance in each VPC and verify they can reach each other using private IPs
5. Try to explain (without testing) why the connection would fail if the CIDRs were `10.0.0.0/16` and `10.0.1.0/24` (overlapping)

## 13. Lesson summary

- VPC peering is a free, direct, non-transitive connection between two VPCs; requires non-overlapping CIDRs and route table entries in both VPCs
- N VPCs need N×(N-1)/2 peering connections, making it impractical at scale; Transit Gateway solves this with a hub-and-spoke model
- Transit Gateway charges $0.05/hr per attachment plus $0.02/GB; enables transitive routing and VPN/Direct Connect connectivity
- TGW route tables enable isolation between attachment groups (staging cannot reach prod VPCs)
- Use VPC Peering for ≤4 VPCs with no transit routing; use Transit Gateway for shared services, VPN, or ≥5 VPCs

## 14. Further learning

- [VPC Peering — Limitations and Rules](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-basics.html) — Non-transitive routing, overlapping CIDRs, and cross-account peering
- [Transit Gateway Documentation](https://docs.aws.amazon.com/vpc/latest/tgw/what-is-transit-gateway.html) — Attachments, route tables, and multi-account sharing
- [AWS Resource Access Manager](https://docs.aws.amazon.com/ram/latest/userguide/what-is.html) — Sharing Transit Gateways across accounts and organizations
- [Choosing Between VPC Peering and TGW](https://aws.amazon.com/blogs/networking-and-content-delivery/vpc-peering-vs-transit-gateway-comparing-vpc-connectivity-options/) — AWS blog post comparing the two options with cost analysis
