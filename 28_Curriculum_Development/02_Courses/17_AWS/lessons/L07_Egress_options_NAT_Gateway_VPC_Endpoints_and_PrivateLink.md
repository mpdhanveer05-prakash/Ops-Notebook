---
id: C17-L07
title: "Security groups, network ACLs, endpoints and egress"
course: C17
module: C17-M2
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

After building a VPC, every private subnet resource needs a way to reach AWS services, the internet, or internal services without exposing itself to inbound internet traffic. The default path — NAT Gateway — works for everything but is the single largest AWS cost surprise for most teams. This lesson teaches you three cheaper, faster alternatives: Gateway VPC Endpoints (free for S3 and DynamoDB), Interface VPC Endpoints (private ENIs for 150+ AWS services), and PrivateLink (for sharing your own services privately across VPCs or accounts). You will learn when to use each, how to configure them, and how to audit whether Brewbase traffic is using the cheap private path or the expensive NAT Gateway path.

## 2. Prerequisites

- Completed C17-L06 (VPC fundamentals — subnets, route tables, NAT Gateway)
- The Brewbase VPC from LAB06 (or equivalent VPC with private subnets)

## 3. Learning objectives

- Explain the cost difference between NAT Gateway, Gateway Endpoints, and Interface Endpoints
- Create a Gateway VPC Endpoint for S3 and add its route to private subnet route tables
- Create Interface VPC Endpoints for SSM and ECR and explain the DNS resolution mechanism
- Decide which endpoint type to use for a given AWS service

## 4. Conceptual explanation

### Three egress paths compared

| Path | Cost | Throughput | Use for |
|---|---|---|---|
| NAT Gateway | $0.045/hr + $0.045/GB processed | Scales automatically | Internet-bound traffic, any public endpoint |
| Gateway VPC Endpoint | Free | Scales automatically | S3 and DynamoDB only |
| Interface VPC Endpoint | $0.01/hr per AZ + $0.01/GB | Per-ENI limits | Most other AWS services (SSM, ECR, Secrets Manager, etc.) |
| PrivateLink (consumer side) | Same as Interface Endpoint | Per-ENI limits | Your own services shared across VPCs or accounts; SaaS providers that support it |

### Gateway VPC Endpoints

Gateway endpoints add an entry to the route table: traffic to S3 or DynamoDB prefix lists is routed via the AWS backbone instead of the internet. No ENI is created, no DNS change occurs, and there is no charge. The only cost saving is on NAT Gateway data processing — S3 and DynamoDB traffic bypasses the NAT Gateway entirely.

```bash
# Create S3 gateway endpoint and add route to private route tables
aws ec2 create-vpc-endpoint \
  --vpc-id $VPC_ID \
  --service-name com.amazonaws.ap-south-1.s3 \
  --route-table-ids $PRIV_RT $DATA_RT \
  --vpc-endpoint-type Gateway
```

### Interface VPC Endpoints

Interface endpoints create private ENIs in your subnet with private IP addresses. AWS creates a private DNS entry that resolves the service's public hostname to the private ENI IP. Applications need no code changes — they call the same hostname, DNS resolution changes transparently.

For SSM Session Manager (allowing private subnet instances to be managed without a public IP or bastion host), you need three interface endpoints:
- `com.amazonaws.ap-south-1.ssm`
- `com.amazonaws.ap-south-1.ec2messages`
- `com.amazonaws.ap-south-1.ssmmessages`

For ECR (pulling container images without NAT Gateway):
- `com.amazonaws.ap-south-1.ecr.dkr`
- `com.amazonaws.ap-south-1.ecr.api`
- `com.amazonaws.ap-south-1.s3` (Gateway type, also needed for ECR layer pulls)

### PrivateLink

AWS PrivateLink allows service providers to expose a service (a Network Load Balancer) to consumers via an endpoint service. The consumer creates an Interface VPC Endpoint pointing to the service's endpoint service name. Traffic stays on the AWS backbone. This is how AWS services themselves are exposed (interface endpoints point to AWS PrivateLink services internally).

Use PrivateLink for sharing the Brewbase orders-api with an internal team's VPC, or for consuming a SaaS provider's private endpoint.

### Key terms

| Term | Definition |
|---|---|
| Gateway VPC Endpoint | A free VPC component that routes S3 or DynamoDB traffic through the AWS backbone without leaving the VPC |
| Interface VPC Endpoint | An ENI with a private IP in your subnet; routes traffic to a specific AWS service using private DNS |
| Prefix list | An AWS-managed list of IP ranges for a service (e.g. S3 in ap-south-1); used in route tables by Gateway endpoints |
| Private DNS | The option on Interface Endpoints that creates a Route 53 private hosted zone entry resolving the service's public hostname to the ENI's private IP |
| PrivateLink | AWS technology for private connectivity between VPCs or to SaaS services via a producer-side NLB and consumer-side Interface Endpoint |
| Endpoint policy | A resource policy attached to a VPC endpoint that controls which principals and actions it allows; like a bucket policy but for the endpoint |

## 5. Architecture and working principles

```mermaid
%% C17-D05 — Brewbase egress options: NAT Gateway vs VPC Endpoints vs PrivateLink
graph LR
    subgraph VPC["Brewbase VPC"]
        App["App - ECS/EC2\nprivate subnet"]
        NATGW["NAT Gateway\n$0.045/hr + $0.045/GB"]
        GWE["Gateway Endpoint\nS3 / DynamoDB\nfree"]
        IFCE["Interface Endpoint\nSSM / ECR\n$0.01/hr/AZ"]
    end
    Internet["Internet"]
    S3["S3 / DynamoDB"]
    SSM["SSM / ECR"]

    App -->|"Default route"| NATGW --> Internet
    App -->|"Prefix list route"| GWE --> S3
    App -->|"Private DNS"| IFCE --> SSM
```

## 6. Real-world engineering examples

**ECR pull cost on NAT Gateway**: Brewbase's CI/CD pipeline pulls 2 GB Docker images from ECR on every deploy. With 10 deploys per day, that is 20 GB/day × $0.045/GB = $0.90/day = $27/month on NAT Gateway data processing charges. Creating ECR interface endpoints ($0.01/hr × 2 AZs × 2 endpoints = $0.02/hr = $14.40/month) eliminates the $27/month NAT charge, saving $12.60/month. At higher deploy volumes the savings multiply quickly.

**SSM without a bastion**: Without SSM interface endpoints, private subnet instances can reach SSM only via the NAT Gateway. Adding the three SSM interface endpoints (ssm, ec2messages, ssmmessages) allows SSM Session Manager to work in a VPC with no NAT Gateway at all — useful for isolated environments where even NAT Gateway internet access is undesirable.

## 7. Technical demonstration

```bash
# Create Gateway Endpoint for S3 (adds routes to specified route tables)
GW_EP=$(aws ec2 create-vpc-endpoint \
  --vpc-id $VPC_ID \
  --service-name com.amazonaws.ap-south-1.s3 \
  --route-table-ids $PRIV_RT $DATA_RT \
  --vpc-endpoint-type Gateway \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":"*","Action":"s3:*","Resource":"*"}]}' \
  --query 'VpcEndpoint.VpcEndpointId' --output text \
  --profile brewbase-lab)
echo "S3 Gateway Endpoint: $GW_EP"

# Create security group for interface endpoints
SG_EP=$(aws ec2 create-security-group \
  --group-name brewbase-endpoints-sg \
  --description "Allow HTTPS from VPC for interface endpoints" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress \
  --group-id $SG_EP \
  --protocol tcp --port 443 \
  --cidr 10.0.0.0/16 \
  --profile brewbase-lab

# Create SSM interface endpoints (required for SSM Session Manager in private subnets)
for SVC in ssm ec2messages ssmmessages; do
  aws ec2 create-vpc-endpoint \
    --vpc-id $VPC_ID \
    --service-name com.amazonaws.ap-south-1.$SVC \
    --vpc-endpoint-type Interface \
    --subnet-ids $PRIV_A $PRIV_B \
    --security-group-ids $SG_EP \
    --private-dns-enabled \
    --profile brewbase-lab
  echo "Created interface endpoint: $SVC"
done

# Verify: from a private subnet instance, check that SSM traffic uses the endpoint
# (curl output shows private IP resolving for ssm endpoint)
# nslookup ssm.ap-south-1.amazonaws.com  # should return 10.0.x.x (private IP)
```

## 8. Hands-on lab

See [LAB07 — Replace NAT Gateway with VPC Endpoints for S3 and SSM](../labs/LAB07_Replace_NAT_Gateway_with_VPC_Endpoints_for_S3_and_SSM/README.md) for the full instructions.

Lab summary:
- Starting from the Brewbase VPC (LAB06), add a Gateway Endpoint for S3 and Interface Endpoints for SSM
- Delete the NAT Gateway and confirm that S3 access and SSM Session Manager still work from a private subnet instance
- Measure the route taken by an S3 upload before and after (prefix list vs NAT Gateway)
- Confirm that an internet curl command now fails (no NAT Gateway) while S3 and SSM work

## 9. Common mistakes and troubleshooting
- **Forgetting to enable private DNS on interface endpoints**: Without private DNS enabled, the service's public hostname still resolves to a public IP. Applications must either use the endpoint-specific hostname or private DNS must be enabled (requires VPC DNS support and DNS hostnames to be on).
- **Not adding the endpoint to both route tables**: A Gateway Endpoint adds a route entry per route table. If you have private and data route tables, add the endpoint to both — otherwise data subnet traffic to S3 still goes via NAT Gateway.
- **Creating interface endpoints but not allowing port 443 from the VPC**: Interface endpoints are ENIs in your subnet. The security group must allow HTTPS (443) inbound from the VPC CIDR (or the app security group). Without this, the endpoint ENI drops the connection.
- **Assuming endpoint policies are permissive by default**: The default endpoint policy allows all actions from all principals. For production, scope the endpoint policy to specific S3 bucket ARNs or specific IAM role ARNs. An overly permissive endpoint policy allows any principal with network access to perform S3 actions through your endpoint.
- **Using PrivateLink for internet-bound traffic**: PrivateLink is for private connectivity between VPCs or to SaaS services. It does not provide internet access. Any traffic that needs to reach the public internet still needs a NAT Gateway or public subnet instance.

## 10. Best practices

- **Create Gateway Endpoints for S3 and DynamoDB on every VPC**: They are free and immediately save NAT Gateway data processing costs for two of the most common AWS service calls.
- **Replace NAT Gateway with interface endpoints for AWS API calls in regulated environments**: An isolated VPC with only interface endpoints has no route to the public internet, reducing the attack surface. All AWS service calls stay on the private backbone.
- **Write restrictive endpoint policies for S3**: Restrict to `arn:aws:s3:::brewbase-*` and your account ID. This prevents an application bug from uploading data to a competitor's S3 bucket via your endpoint.
- **Monitor NAT Gateway data processing costs**: Set up a Cost Explorer filter for the `NatGateway` charge type. Any spike in NAT Gateway data processing is an opportunity to add an interface endpoint.
- **Tag all VPC endpoints**: Include `Name`, `Project`, and `Purpose` tags. Endpoint proliferation is common — without tags, it becomes impossible to understand which endpoints are used by which workloads.

## 11. Knowledge check

1. **You want to route S3 traffic from private subnets through the AWS backbone without paying NAT Gateway data processing charges. What do you create and where?**

<details><summary>Answer</summary>
Create a Gateway VPC Endpoint for S3 (`com.amazonaws.ap-south-1.s3`). When creating it, specify the private route table IDs — the endpoint automatically adds a route entry for the S3 prefix list to each route table. Traffic from private subnet instances to S3 then uses the prefix list route (AWS backbone) instead of the `0.0.0.0/0` route (NAT Gateway). Gateway endpoints are free.
</details>

2. **An interface endpoint for SSM is created in private subnets. An EC2 instance still uses the public SSM endpoint. What is the most likely cause?**

<details><summary>Answer</summary>
Private DNS is not enabled on the interface endpoint, or the VPC's DNS support/hostnames attributes are not enabled. With private DNS disabled, the hostname `ssm.ap-south-1.amazonaws.com` still resolves to a public IP. The endpoint also needs a security group that allows port 443 from the VPC CIDR. Check all three: `PrivateDnsEnabled: true`, VPC DNS support enabled, and endpoint security group allows 443 inbound.
</details>

3. **What three Interface VPC Endpoints are required for SSM Session Manager to work in a private subnet with no NAT Gateway?**

<details><summary>Answer</summary>
`com.amazonaws.ap-south-1.ssm`, `com.amazonaws.ap-south-1.ec2messages`, and `com.amazonaws.ap-south-1.ssmmessages`. All three must be in the same subnets as the instances, with private DNS enabled, and a security group allowing port 443 from the VPC CIDR.
</details>

4. **What is the cost of a Gateway VPC Endpoint for S3 in ap-south-1?**

<details><summary>Answer</summary>
Free. Gateway VPC Endpoints for S3 and DynamoDB have no hourly charge and no per-GB charge. The savings come from the NAT Gateway traffic they replace: S3 and DynamoDB traffic that previously went through the NAT Gateway (at $0.045/GB) now goes directly via the AWS backbone at no charge.
</details>

5. **A PrivateLink service consumer creates an Interface Endpoint pointing to your NLB service. Does traffic between the consumer VPC and your VPC cross the public internet?**

<details><summary>Answer</summary>
No. PrivateLink traffic stays on the AWS private backbone. The consumer's interface endpoint has a private IP in their VPC subnet. Packets flow from the consumer's ENI to the producer's NLB via the AWS backbone — no internet gateway or NAT Gateway is involved on either side. The VPCs do not need to have non-overlapping CIDRs (unlike VPC peering), because traffic goes through the PrivateLink service, not IP routing.
</details>

6. **You restrict a Gateway S3 Endpoint policy to `arn:aws:s3:::brewbase-*`. What does this prevent?**

<details><summary>Answer</summary>
It prevents any principal accessing S3 through that endpoint from accessing buckets that do not start with `brewbase-`. Even if an application bug or compromised credential tries to exfiltrate data to `arn:aws:s3:::attacker-bucket`, the endpoint policy blocks the request at the network level. This is a defence-in-depth layer: IAM policies control identity-level access, endpoint policies control which S3 resources are reachable via this VPC at all.
</details>

7. **What is the difference between a Gateway Endpoint and an Interface Endpoint at the networking layer?**

<details><summary>Answer</summary>
A Gateway Endpoint modifies route tables — it adds a route for the S3/DynamoDB prefix list to the AWS backbone. No ENI is created; there is no IP address for the endpoint itself. An Interface Endpoint creates one or more ENIs in your subnet with private IP addresses. DNS resolves the service hostname to these private IPs. Interface endpoints consume subnet IP addresses, appear as ENIs in your VPC, and have associated security groups.
</details>

8. **When would you use PrivateLink instead of VPC peering to share a service between two VPCs?**

<details><summary>Answer</summary>
Use PrivateLink when: (1) the VPCs have overlapping CIDR blocks (PrivateLink does not require non-overlapping CIDRs, peering does); (2) you want to share a specific service rather than full VPC connectivity; (3) you are sharing across accounts or organizations; (4) you want to limit what the consumer can reach (they can only connect to the specific service, not any resource in the producer VPC). Use VPC peering when you need full IP-level connectivity between two VPCs with non-overlapping CIDRs.
</details>

## 12. Practical assignment

1. Using the Brewbase VPC from LAB06, create a Gateway Endpoint for S3 and add its route to the private route table
2. Create the three SSM interface endpoints (ssm, ec2messages, ssmmessages) in the private subnets
3. Test that SSM Session Manager works from the private subnet instance
4. Upload a file to an S3 bucket from the private subnet instance and verify it uses the Gateway Endpoint (the NAT Gateway data processed bytes should not increase)

## 13. Lesson summary

- Gateway VPC Endpoints (S3, DynamoDB) are free and add a route to private route tables — always create them on every VPC
- Interface VPC Endpoints create private ENIs; require private DNS enabled, port 443 allowed in the endpoint security group, and VPC DNS enabled
- Three interface endpoints are required for SSM Session Manager in private subnets without internet access
- PrivateLink provides private connectivity between VPCs or to SaaS services without internet exposure or CIDR overlap requirements
- Monitor NAT Gateway data processing costs in Cost Explorer; every high-volume AWS service API call is a candidate for an interface endpoint

## 14. Further learning

- [AWS VPC Endpoint Documentation](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints.html) — Gateway, Interface, and PrivateLink types with setup instructions
- [VPC Endpoints for ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/vpc-endpoints.html) — Required endpoints and security group configuration for ECR without internet
- [Endpoint Policies for S3](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html) — Restricting which S3 buckets are accessible through an endpoint
- [AWS PrivateLink Guide](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-share-your-services.html) — Setting up an endpoint service (producer side) and consumer interface endpoint
