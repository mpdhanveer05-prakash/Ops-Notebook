---
id: C17-L06
title: "Building a multi-AZ VPC"
course: C17
module: C17-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A Virtual Private Cloud (VPC) is a logically isolated network inside AWS. Every resource in your account lives inside a VPC — either the default VPC that AWS creates automatically, or a custom one you design. The Brewbase production environment runs inside a custom VPC with a three-tier subnet design: public subnets for internet-facing load balancers, private subnets for application workloads, and data subnets for databases. Understanding how packets flow through this network — which route tables, gateways and security groups control the traffic — is a prerequisite for every networking lesson in Module 2.

This lesson covers VPC CIDR design, subnet types, route tables, the Internet Gateway, the NAT Gateway, and security groups versus NACLs.

## 2. Prerequisites

- Completed C17-L01 (AWS account and CLI configured)
- Basic IP networking knowledge (CIDR notation, subnets, routing)

## 3. Learning objectives

- Design a three-tier VPC with correctly sized CIDR blocks across two AZs
- Explain how route tables direct traffic to the Internet Gateway and NAT Gateway
- Distinguish security groups (stateful, instance-level) from NACLs (stateless, subnet-level)
- Create a VPC with public and private subnets using the CLI

## 4. Conceptual explanation

### VPC CIDR design

A VPC is assigned a primary CIDR block (e.g. `10.0.0.0/16`). Subnets are smaller, non-overlapping blocks carved from that CIDR. AWS reserves five IP addresses per subnet (first four and last). The `/24` subnet (256 − 5 = 251 usable) is the standard Brewbase subnet size.

**Three-tier layout across two AZs:**

| Subnet | CIDR | Purpose |
|---|---|---|
| Public AZ-a | 10.0.1.0/24 | Internet-facing ALB, NAT Gateway |
| Public AZ-b | 10.0.2.0/24 | Internet-facing ALB (second AZ) |
| Private AZ-a | 10.0.11.0/24 | ECS tasks, EC2 instances |
| Private AZ-b | 10.0.12.0/24 | ECS tasks, EC2 instances |
| Data AZ-a | 10.0.21.0/24 | RDS primary, Valkey |
| Data AZ-b | 10.0.22.0/24 | RDS standby |

### Internet Gateway (IGW)

An IGW is a horizontally scaled, highly available VPC component that allows bidirectional internet traffic. Attaching an IGW to a VPC and adding a route `0.0.0.0/0 → igw-xxx` to a subnet's route table makes that subnet public. Resources in a public subnet must also have a public IP or Elastic IP to receive inbound internet traffic.

### NAT Gateway

A NAT Gateway (managed, highly available within one AZ) allows resources in private subnets to initiate outbound internet connections while blocking inbound connections from the internet. It lives in a public subnet and is referenced by the private subnet's route table: `0.0.0.0/0 → nat-xxx`. NAT Gateways incur an hourly charge plus a data processing charge — this is one of the most common unexpected AWS costs.

### Security groups vs NACLs

| Feature | Security Group | NACL |
|---|---|---|
| Scope | Instance / ENI | Subnet |
| State | Stateful (return traffic automatic) | Stateless (must allow both directions) |
| Rules | Allow only | Allow and Deny |
| Evaluation | All rules evaluated | Rules evaluated in order (lowest number first) |
| Default | Deny all inbound, allow all outbound | Allow all inbound and outbound |

**Brewbase strategy**: use security groups as the primary control (stateful, easier to manage), and NACLs only for explicit subnet-level denies (e.g. blocking a known malicious IP range).

### Key terms

| Term | Definition |
|---|---|
| VPC | A logically isolated virtual network in AWS with its own CIDR block, route tables, and gateways |
| Subnet | A smaller IP range within a VPC, associated with one AZ and one route table |
| Route table | A set of rules (routes) that determine where network traffic from a subnet is directed |
| Internet Gateway | A VPC component that enables internet traffic; a subnet is public when its route table has a route to an IGW |
| NAT Gateway | A managed AWS service in a public subnet that allows private subnet resources to initiate outbound internet connections |
| Security group | A stateful virtual firewall applied to an instance's ENI; allows traffic, never denies |
| NACL | A stateless firewall applied at the subnet level; supports both allow and deny rules |
| ENI | Elastic Network Interface — a virtual network card attached to an EC2 instance or other AWS resource |
| Elastic IP | A static public IPv4 address that you allocate to your account and associate with an ENI |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology: public, private and data subnets across two AZs
graph TB
    subgraph VPC["VPC 10.0.0.0/16 — ap-south-1"]
        subgraph AZ_A["Availability Zone ap-south-1a"]
            PubA["Public Subnet\n10.0.1.0/24"]
            PrivA["Private Subnet\n10.0.11.0/24"]
            DataA["Data Subnet\n10.0.21.0/24"]
        end
        subgraph AZ_B["Availability Zone ap-south-1b"]
            PubB["Public Subnet\n10.0.2.0/24"]
            PrivB["Private Subnet\n10.0.12.0/24"]
            DataB["Data Subnet\n10.0.22.0/24"]
        end
        IGW["Internet Gateway"]
        NATGW["NAT Gateway"]
    end
    Internet["Internet"] --> IGW --> PubA & PubB
    PubA --> NATGW --> PrivA & PrivB
    PrivA --> DataA
    PrivB --> DataB
```

## 6. Real-world engineering examples

**NAT Gateway cost surprise**: A startup runs all application logic in private subnets and pulls Docker images from Docker Hub on every container start. Each pull goes through the NAT Gateway. At $0.045/GB data processing charge, pulling a 1 GB image across 100 container starts costs $4.50 — per day, that is $135/month. Switching to ECR (same-region traffic bypasses the NAT Gateway) eliminates this cost entirely.

**Security group vs NACL confusion**: A developer adds a security group rule to allow SSH from their IP. Access still fails. The subnet's NACL has a deny rule at priority 90 (lower number = higher priority) for all TCP traffic on port 22. NACLs are evaluated before security groups for inbound traffic in the sense that they are stateless and checked in order — the NACL deny overrides the security group allow.

## 7. Technical demonstration

```bash
# Create VPC
VPC_ID=$(aws ec2 create-vpc \
  --cidr-block 10.0.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=brewbase-vpc},{Key=Project,Value=brewbase}]' \
  --query 'Vpc.VpcId' --output text \
  --profile brewbase-lab)
echo "VPC: $VPC_ID"

# Enable DNS hostnames (required for Route 53 private hosted zones and RDS)
aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-hostnames --profile brewbase-lab
aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-support --profile brewbase-lab

# Create Internet Gateway and attach
IGW_ID=$(aws ec2 create-internet-gateway \
  --tag-specifications 'ResourceType=internet-gateway,Tags=[{Key=Name,Value=brewbase-igw}]' \
  --query 'InternetGateway.InternetGatewayId' --output text \
  --profile brewbase-lab)
aws ec2 attach-internet-gateway --internet-gateway-id $IGW_ID --vpc-id $VPC_ID --profile brewbase-lab

# Create public subnets
PUB_A=$(aws ec2 create-subnet \
  --vpc-id $VPC_ID --cidr-block 10.0.1.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-public-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)

PUB_B=$(aws ec2 create-subnet \
  --vpc-id $VPC_ID --cidr-block 10.0.2.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-public-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)

# Create private subnets
PRIV_A=$(aws ec2 create-subnet \
  --vpc-id $VPC_ID --cidr-block 10.0.11.0/24 --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-private-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
PRIV_B=$(aws ec2 create-subnet \
  --vpc-id $VPC_ID --cidr-block 10.0.12.0/24 --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-private-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)

# Create public route table and add internet route
PUB_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-public-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 create-route --route-table-id $PUB_RT \
  --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW_ID --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PUB_RT --subnet-id $PUB_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PUB_RT --subnet-id $PUB_B --profile brewbase-lab

# Allocate Elastic IP and create NAT Gateway in AZ-a public subnet
EIP_ALLOC=$(aws ec2 allocate-address --domain vpc \
  --query 'AllocationId' --output text --profile brewbase-lab)
NAT_ID=$(aws ec2 create-nat-gateway \
  --subnet-id $PUB_A --allocation-id $EIP_ALLOC \
  --tag-specifications 'ResourceType=natgateway,Tags=[{Key=Name,Value=brewbase-nat}]' \
  --query 'NatGateway.NatGatewayId' --output text --profile brewbase-lab)
echo "NAT Gateway: $NAT_ID (allow ~60s to become available)"

# Create private route table pointing to NAT Gateway
PRIV_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-private-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 create-route --route-table-id $PRIV_RT \
  --destination-cidr-block 0.0.0.0/0 --nat-gateway-id $NAT_ID --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PRIV_RT --subnet-id $PRIV_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PRIV_RT --subnet-id $PRIV_B --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB06 — Build the Brewbase VPC from scratch](../labs/LAB06_Build_the_Brewbase_VPC_from_scratch/README.md) for the full instructions.

Lab summary:
- Create a VPC with the Brewbase CIDR design (public, private, data subnets across two AZs)
- Attach an Internet Gateway and configure route tables
- Create a NAT Gateway and test outbound internet access from a private subnet instance
- Verify that inbound connections from the internet are rejected in private subnets

## 9. Common mistakes and troubleshooting
- **Forgetting to enable DNS hostnames**: Without `EnableDnsHostnames`, resources in the VPC cannot resolve Route 53 private hosted zone records, and RDS endpoints return only IP addresses rather than DNS names. Enable it on every custom VPC.
- **Putting the NAT Gateway in a private subnet**: The NAT Gateway needs internet access itself, so it must be in a public subnet (one with a route to the IGW). Placing it in a private subnet makes it unreachable and all private-to-internet traffic fails.
- **One NAT Gateway for the whole VPC**: A single NAT Gateway creates an AZ dependency — if its AZ fails, all private subnets in other AZs lose internet access. The best practice is one NAT Gateway per AZ, with each AZ's private route table pointing to the NAT Gateway in that AZ.
- **Associating the same route table with public and private subnets**: Each subnet should have its own route table (or one shared per tier). Associating the main (default) route table with all subnets means adding a route to the main table affects every subnet including data subnets.
- **Forgetting to allow return traffic in NACLs**: Unlike security groups, NACLs are stateless. If you allow inbound TCP on port 80, you must also allow outbound TCP on ephemeral ports (1024-65535) for the return traffic. Forgetting this causes intermittent connection failures.

## 10. Best practices

- **Follow the three-tier design**: public (ALB, NAT), private (compute), data (database). Data subnets should have no route to `0.0.0.0/0` — they communicate only with private subnets.
- **Size subnets generously**: Use at least `/24` (251 usable IPs) per subnet. AWS reserves 5 IPs and some services (EKS, ECS with awsvpc) consume one IP per pod/task. Running out of subnet IPs is difficult to fix without downtime.
- **Tag all VPC resources**: Tag VPC, subnets, route tables, NACLs, IGW, NAT Gateways, and security groups with `Name=`, `Project=`, and `Environment=`. This makes the console usable and cost allocation reports accurate.
- **One NAT Gateway per AZ for production**: The cost (~$32/month each) is negligible compared to the AZ resilience it provides. Use a single NAT Gateway only in dev/test environments.
- **Prefer security groups over NACLs**: NACLs are stateless and rule-ordered, making them harder to maintain correctly. Use security groups for all application access control. Add NACLs only when you need an explicit subnet-level deny that security groups cannot express.

## 11. Knowledge check

1. **A subnet has a route to `0.0.0.0/0 → nat-0abc123`. Is it a public or private subnet? How can you tell?**

<details><summary>Answer</summary>
It is a private subnet. A public subnet routes `0.0.0.0/0` to an Internet Gateway (`igw-xxx`). A route to a NAT Gateway (`nat-xxx`) means the subnet is private — traffic can go out through the NAT Gateway, but the internet cannot initiate connections inbound.
</details>

2. **You create a VPC with CIDR `10.0.0.0/16` and a subnet with CIDR `10.0.1.0/24`. How many IPs are usable in the subnet?**

<details><summary>Answer</summary>
251 usable IPs. A `/24` subnet contains 256 addresses. AWS reserves 5: the network address (10.0.1.0), the VPC router (10.0.1.1), the DNS server (10.0.1.2), reserved for future use (10.0.1.3), and the broadcast address (10.0.1.255). 256 − 5 = 251.
</details>

3. **You add an inbound allow rule for port 443 in a security group. Do you need an outbound rule for the return traffic?**

<details><summary>Answer</summary>
No. Security groups are stateful — return traffic for allowed inbound connections is automatically permitted without an explicit outbound rule. This is the key difference from NACLs, which are stateless and require explicit outbound rules for return traffic.
</details>

4. **Your NACL has these inbound rules: Rule 90: Deny all from 203.0.113.0/24; Rule 100: Allow all from 0.0.0.0/0. A packet arrives from 203.0.113.5. Is it allowed or denied?**

<details><summary>Answer</summary>
Denied. NACLs are evaluated in ascending rule number order. Rule 90 (Deny) is evaluated before Rule 100 (Allow). Since 203.0.113.5 matches Rule 90, the packet is denied before Rule 100 is reached.
</details>

5. **What is the minimum number of Elastic IPs needed for a highly available Brewbase VPC with two AZs, each with its own NAT Gateway?**

<details><summary>Answer</summary>
Two. Each NAT Gateway requires one Elastic IP. With one NAT Gateway per AZ (best practice for HA), you need two Elastic IPs. Elastic IPs are free when associated with a running NAT Gateway or EC2 instance; they cost $0.005/hour when unattached.
</details>

6. **What happens to internet connectivity for private subnet resources if the NAT Gateway's AZ becomes unavailable?**

<details><summary>Answer</summary>
All private subnet resources whose route table points to that NAT Gateway lose outbound internet access. If you have one NAT Gateway for the whole VPC, all private subnets lose internet. If you have one NAT Gateway per AZ (best practice), only the resources in that AZ's private subnets lose internet — the other AZ continues normally.
</details>

7. **A security group allows inbound port 5432 (PostgreSQL) from the application security group SG-APP. Is `0.0.0.0/0` referenced? Why not?**

<details><summary>Answer</summary>
No. Security group rules can reference other security groups (not just IP ranges) as the source. By specifying SG-APP as the source, only ENIs (EC2 instances, ECS tasks) with SG-APP attached can connect on port 5432 — regardless of their IP addresses. This is more secure than IP-range rules because it tracks identity (which security group), not just network location.
</details>

8. **Why should data subnets have no route to `0.0.0.0/0`?**

<details><summary>Answer</summary>
Data subnets host databases (RDS, Valkey) that should never initiate or accept internet connections. Having no `0.0.0.0/0` route means even if a database is misconfigured to listen on a public endpoint, it has no network path to reach the internet. This is a defence-in-depth measure: network isolation as a backstop to access control.
</details>

## 12. Practical assignment

1. Using the CLI commands from Section 7, create the full Brewbase VPC in your AWS account (public subnets, private subnets, data subnets, IGW, NAT Gateway, route tables)
2. Launch a t3.micro instance in a private subnet (no public IP) with the `brewbase-instance-role` profile
3. Connect via SSM Session Manager and confirm the instance can reach the internet via the NAT Gateway (`curl https://checkip.amazonaws.com`)
4. Confirm the instance has no public IP and cannot be reached directly from the internet

## 13. Lesson summary

- A VPC is a private network with a CIDR block; subnets carve it into smaller AZ-specific blocks; AWS reserves 5 IPs per subnet
- Public subnets route `0.0.0.0/0` to an Internet Gateway; private subnets route through a NAT Gateway; data subnets have no internet route
- Security groups are stateful (return traffic automatic) and instance-level; NACLs are stateless and subnet-level — prefer security groups, add NACLs only for explicit subnet-level denies
- One NAT Gateway per AZ is the production standard for high availability; a single NAT Gateway creates an AZ dependency
- DNS hostnames must be enabled on every custom VPC to support Route 53 private hosted zones and RDS endpoint resolution

## 14. Further learning

- [VPC User Guide — VPC and Subnet Sizing](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-and-subnet-sizing.html) — CIDR sizing rules and AWS-reserved addresses
- [NAT Gateways — Pricing and Data Transfer](https://aws.amazon.com/vpc/pricing/) — NAT Gateway hourly and per-GB pricing details
- [Security Groups vs NACLs](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html) — comparison table and use cases
- [VPC Flow Logs](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs.html) — capturing network traffic metadata for security and troubleshooting
