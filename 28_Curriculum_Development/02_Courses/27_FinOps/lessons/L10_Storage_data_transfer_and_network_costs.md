---
id: C27-L10
title: "Storage, data-transfer and network costs"
course: C27
module: C27-M4
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 100
---

## 1. Lesson introduction

Storage and network are the second and third largest cost categories in most cloud-native architectures after compute. They are also the most opaque — a developer who creates an EC2 instance intuitively understands the cost (hourly rate × hours), but the same developer may not realise that an S3 `GET` request on an Intelligent-Tiering object in a different AZ processed through a NAT gateway incurs four separate charges. This lesson dissects the storage and network pricing models across AWS, identifies the most common cost traps, and shows how to minimise them through architecture choices.

## 2. Prerequisites

- C27-L08: Anomaly detection and cost-spike investigation (NAT gateway patterns)
- C27-L09: Rightsizing and removing waste

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the S3 storage class cost model and choose the right class for each access pattern
2. Identify the five most common data transfer cost traps and their mitigations
3. Calculate the cost of NAT gateway vs. VPC endpoint vs. PrivateLink for a given traffic pattern
4. Design a Brewbase storage architecture that minimises storage and transfer cost without sacrificing performance

## 4. Conceptual explanation

### S3 storage class comparison

| Storage class | Use case | Storage cost (ap-south-1) | Retrieval cost | Min storage duration |
|---|---|---|---|---|
| **S3 Standard** | Frequently accessed | $0.023/GB-month | None | None |
| **S3 Standard-IA** | Infrequently accessed (< once/month) | $0.0125/GB-month | $0.01/GB | 30 days |
| **S3 One Zone-IA** | Infrequently accessed, single AZ (non-critical data) | $0.01/GB-month | $0.01/GB | 30 days |
| **S3 Glacier Instant Retrieval** | Archives accessed once per quarter | $0.004/GB-month | $0.03/GB | 90 days |
| **S3 Glacier Flexible Retrieval** | Long-term archive, hours to retrieve | $0.0036/GB-month | $0.0025-$0.03/GB | 90 days |
| **S3 Glacier Deep Archive** | Compliance data, 12-hour retrieval | $0.00099/GB-month | $0.0025/GB | 180 days |
| **S3 Intelligent-Tiering** | Unknown or changing access patterns | $0.023/GB (Standard tier) | None | None; monitoring fee $0.0025/1,000 objects |

**Key rule:** S3 Standard-IA charges a minimum 30-day storage fee — if you delete an IA object on day 15, you pay for 30 days. This matters for objects with short lifetimes (logs rotated weekly). Keep them in Standard.

**S3 Intelligent-Tiering:** Automatically moves objects between Standard and IA tiers based on access patterns. For archives > 90 days, moves to Glacier tiers. Monitoring fee: $0.0025 per 1,000 objects per month. Break-even: an object in Standard-IA costs less than Standard only if it is NOT accessed for 30+ days AND is not deleted within 30 days. For unpredictable patterns, Intelligent-Tiering is safer.

**S3 request pricing (often forgotten):**

| Operation | Cost (per 1,000 requests) |
|---|---|
| GET, SELECT | $0.00044 |
| PUT, COPY, POST, LIST | $0.0055 |
| DELETE | Free |
| Lifecycle transitions | $0.01 per 1,000 |

At 100M GET requests/month: $44. Small — but a service making 1 million requests/minute (1.44 billion/day) pays $633/day in S3 GET fees alone. Cache S3 responses when access is frequent.

### EBS storage class comparison

| Volume type | Use case | Cost (ap-south-1) |
|---|---|---|
| gp3 | General purpose SSD (default) | $0.08/GB-month + $0.005/provisioned IOPS above 3,000 |
| gp2 | General purpose SSD (older) | $0.10/GB-month |
| io2 | High-performance, low-latency | $0.131/GB-month + $0.065/IOPS |
| sc1 | Cold HDD, infrequent access | $0.015/GB-month |
| st1 | Throughput-optimised HDD | $0.045/GB-month |

**Key action:** Migrate all gp2 volumes to gp3 — 20% cheaper, equal or better performance. No downtime required. AWS provides a one-line CLI command to convert.

```bash
# Migrate gp2 to gp3 (not executed — reference)
# aws ec2 modify-volume --volume-id vol-0abc123 --volume-type gp3 --iops 3000 --throughput 125
```

### The five data transfer cost traps

**Trap 1: Internet egress (most expensive)**

AWS charges $0.09/GB (first 10 TB/month, `ap-south-1`) for data transferred from AWS to the internet. A streaming service serving 1 TB/day pays $2,700/month in egress fees.

**Mitigation:** CloudFront CDN ($0.0085/GB to internet, 90% cheaper than direct EC2 egress, plus caches responses). For large volumes: CloudFront + S3 Transfer Acceleration or CloudFront + Origin Shield.

**Trap 2: Cross-AZ data transfer**

$0.01/GB each way between AZs within the same region. Often invisible because developers don't think about which AZ their pods land in.

**Common trigger:** A database cluster with the primary in `ap-south-1a` and application pods spread across `ap-south-1a`, `ap-south-1b`, `ap-south-1c`. Two-thirds of database traffic crosses AZ boundaries. At 10 GB/hour: $72/day.

**Mitigation:**
- Istio/Linkerd locality-aware routing: prefer same-AZ endpoints
- Read replicas in each AZ for read-heavy workloads
- Topology spreading to co-locate dependent services in the same AZ (may trade some HA for cost)
- For RDS: use `ap-south-1a` AZ preference for the primary if most app pods land there

**Trap 3: NAT gateway processing charges**

$0.045/GB processed through NAT gateway (in addition to $0.045/hour NAT gateway charge).

**Mitigation:** VPC endpoints for AWS services:
- **Gateway endpoints** (S3, DynamoDB): free
- **Interface endpoints** (Secrets Manager, SSM, ECR, SQS, etc.): $0.01/hour + $0.01/GB — still cheaper than NAT for high-volume services

```hcl
# Free S3 and DynamoDB VPC endpoints
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.ap-south-1.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
}

# Interface endpoint for Secrets Manager (avoid NAT for secret fetches)
resource "aws_vpc_endpoint" "secrets_manager" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.ap-south-1.secretsmanager"
  vpc_endpoint_type   = "Interface"
  security_group_ids  = [aws_security_group.vpc_endpoint_sg.id]
  subnet_ids          = aws_subnet.private[*].id
  private_dns_enabled = true
}
```

**Trap 4: Cross-region data transfer**

$0.02/GB from `ap-south-1` to `us-east-1`. Cross-region replication, multi-region active-active setups, and global load balancing all generate cross-region transfer costs.

**Mitigation:**
- Design for single-region operation where SLA allows
- For cross-region backups: schedule during off-peak hours; compress data before transfer
- For multi-region active-active: quantify the transfer cost and include in the architecture decision

**Trap 5: Fargate and EKS data transfer**

Fargate tasks incur data transfer charges for all traffic — even within the same VPC. Unlike EC2 (where traffic between instances in the same VPC is free), Fargate is charged at VPC endpoint rates.

**Mitigation:** For high-throughput internal services (e.g., Kafka consumers), EC2 node groups may be more cost-effective than Fargate. Run the calculation: Fargate transfer cost vs. EC2 node cost at equivalent request volume.

### S3 Lifecycle policies

```json
{
  "Rules": [
    {
      "ID": "BrewbaseLogs",
      "Status": "Enabled",
      "Filter": {
        "Prefix": "logs/"
      },
      "Transitions": [
        {
          "Days": 30,
          "StorageClass": "STANDARD_IA"
        },
        {
          "Days": 90,
          "StorageClass": "GLACIER_IR"
        },
        {
          "Days": 365,
          "StorageClass": "GLACIER"
        }
      ],
      "Expiration": {
        "Days": 2555
      }
    },
    {
      "ID": "BrewbaseTempUploads",
      "Status": "Enabled",
      "Filter": {
        "Prefix": "tmp/"
      },
      "Expiration": {
        "Days": 7
      }
    }
  ]
}
```

### Storage cost modelling for Brewbase

```python
def model_storage_cost(
    order_records_per_day: int = 50_000,
    record_size_bytes: int = 2_048,       # 2 KB per order record
    log_volume_gb_per_day: float = 50.0,
    image_assets_gb_per_month: float = 500.0,
    retention_years: int = 7,
) -> dict:
    """Calculate monthly storage cost for Brewbase."""

    months = 12 * retention_years
    total_order_records = order_records_per_day * 30 * months  # 7 years
    total_order_gb = total_order_records * record_size_bytes / 1e9

    # Order records: Standard for 30 days, IA for 90 days, Glacier for rest
    standard_gb = order_records_per_day * 30 * record_size_bytes / 1e9
    ia_gb = order_records_per_day * 90 * record_size_bytes / 1e9
    glacier_gb = total_order_gb - standard_gb - ia_gb

    # Logs: Standard for 30 days, IA for 60 days, Glacier for rest, delete at 1 year
    log_standard = log_volume_gb_per_day * 30
    log_ia = log_volume_gb_per_day * 60
    log_glacier = log_volume_gb_per_day * 275  # 365 - 90

    monthly_cost = {
        "order_records_standard": standard_gb * 0.023,
        "order_records_ia": ia_gb * 0.0125,
        "order_records_glacier": glacier_gb * 0.004,
        "logs_standard": log_standard * 0.023,
        "logs_ia": log_ia * 0.0125,
        "logs_glacier": log_glacier * 0.004,
        "image_assets": image_assets_gb_per_month * 0.023,
    }
    monthly_cost["total"] = sum(monthly_cost.values())
    return monthly_cost

cost = model_storage_cost()
for category, amount in cost.items():
    print(f"{category:40s}: ${amount:,.2f}")
```

## 5. Architecture and working principles

```mermaid
graph TD
    APP["Brewbase application\n(EKS pods)"]
    CLOUDFRONT["CloudFront CDN\n($0.0085/GB)"]
    USERS["End users\n(internet)"]

    APP -->|"static assets"| S3["S3 bucket\n(Standard → IA → Glacier)"]
    APP -->|"private endpoint\n(free)"| S3
    APP -->|"private endpoint\n(free)"| DDB["DynamoDB\n(VPC Gateway endpoint)"]
    APP -->|"interface endpoint\n($0.01/hour)"| SECRETS["Secrets Manager"]
    APP <-->|"cross-AZ\n($0.01/GB)"| RDS["RDS primary\n(ap-south-1a)"]

    CLOUDFRONT <-->|"$0.0085/GB"| USERS
    S3 --> CLOUDFRONT

    style CLOUDFRONT fill:#2e7d32,color:#fff
    style S3 fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**Pinterest's S3 cost optimisation:** Pinterest stores billions of images in S3. After implementing S3 Intelligent-Tiering for user-uploaded photos (unpredictable access patterns after the first week), they reduced storage cost by 48% with no changes to the application. The monitoring fee ($0.0025 per 1,000 objects) was negligible compared to the storage savings. Key insight: for content that is heavily accessed in the first week but rarely accessed after, Intelligent-Tiering is more cost-effective than manually setting lifecycle policies because it adapts to actual access patterns per object.

**Brewbase's NAT gateway discovery:** Brewbase's orders-api was fetching menu images from S3 (to generate order confirmation thumbnails) through the NAT gateway. At 500 KB per image, 50,000 orders/day = 25 GB/day through NAT = $1.13/day = $33.75/month in NAT processing fees. After creating an S3 Gateway VPC endpoint ($0), the same 25 GB/day costs $0 for the NAT processing. The S3 GET requests still cost $0.44/million, but the transfer cost was eliminated.

## 7. Knowledge check

1. S3 Standard-IA should NOT be used for objects that will be deleted within 30 days because:

   a) S3 Standard-IA is unavailable for objects smaller than 128 KB
   b) S3 Standard-IA has a 30-day minimum storage billing period — if you store an object for 15 days and delete it, you are billed for 30 days at the IA rate; for objects with short lifetimes (logs rotated weekly, temporary processing files), Standard-IA is more expensive than S3 Standard because the retrieval fee plus the minimum storage period can exceed the Standard rate; use S3 Standard for any object expected to be deleted within 30 days, and S3 Standard-IA only for objects you intend to retain for at least 30 days with low access frequency
   c) S3 Standard-IA charges per-request fees that exceed Standard for objects accessed more than once
   d) AWS does not support lifecycle transitions to Standard-IA within 30 days of creation

2. VPC Gateway endpoints for S3 and DynamoDB are free because:

   a) AWS subsidises these endpoints to encourage VPC-only architectures
   b) Gateway endpoints route S3 and DynamoDB traffic through AWS's internal network at no charge — there is no data processing fee, no hourly fee, and no per-GB transfer fee; this is distinct from Interface endpoints (which are $0.01/hour + $0.01/GB) and from NAT gateway (which charges $0.045/GB for processed data); the rationale is that S3 and DynamoDB are core AWS services designed for heavy internal usage — charging for internal traffic to these services would create a disincentive for the architecture patterns AWS wants to encourage (separating compute from storage, using DynamoDB for fast key-value operations); interface endpoints for other services (Secrets Manager, SSM, ECR) do charge because they use ENIs in the VPC
   c) Gateway endpoints only handle DNS routing; actual data transfer uses the internet and is free
   d) Gateway endpoints compress traffic before routing, reducing effective data volume to zero

3. Cross-AZ data transfer costs $0.01/GB because:

   a) AZ-to-AZ traffic crosses a physical boundary that AWS charges to maintain
   b) AWS needs to route traffic between AZs through inter-AZ network links, which have metering; $0.01/GB both ways ($0.02/GB round-trip) adds up for high-throughput workloads — a PostgreSQL primary in `ap-south-1a` with 10 GB/hour of read traffic from pods in other AZs costs $72/day; the fix is not to eliminate AZ redundancy but to route traffic to same-AZ replicas using locality-aware load balancing in the service mesh; applications should not need to know which AZ they are in — the infrastructure routing should prefer same-AZ endpoints automatically
   c) AWS charges $0.01/GB because cross-AZ traffic uses the internet backbone
   d) Cross-AZ transfer is charged only for traffic that crosses a VPC peering connection

4. gp3 EBS should replace gp2 EBS because:

   a) gp2 volumes are being deprecated by AWS in 2026 and will no longer function
   b) gp3 is 20% cheaper than gp2 ($0.08/GB vs. $0.10/GB) while providing better baseline performance: gp3 has a consistent 3,000 IOPS and 125 MB/s throughput as the baseline (gp2 provides 100-3,000 IOPS based on volume size, which means small volumes get poor performance); for most workloads, gp3 is strictly better in both price and performance; the migration requires no downtime — `aws ec2 modify-volume` changes the volume type while it is in use; the only reason NOT to migrate is a workload that specifically requires gp2's burst I/O model (which is unusual)
   c) gp3 volumes support encryption while gp2 does not
   d) gp3 offers improved durability (5 nines) compared to gp2 (4 nines)

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Calculate the monthly cost of storing Brewbase's order data under three scenarios: (a) all data in S3 Standard; (b) lifecycle policy (Standard → Standard-IA at 30 days → Glacier IR at 90 days → Glacier at 365 days); (c) S3 Intelligent-Tiering. Assume 50,000 orders/day, 2 KB per record, 7-year retention, and 20% of records accessed after 90 days. Which scenario is cheapest? By how much?
2. Design a VPC endpoint strategy for Brewbase on AWS `ap-south-1`. Identify all AWS services Brewbase uses that traffic through the NAT gateway unnecessarily. For each, determine: Gateway endpoint (free), Interface endpoint ($0.01/hour + $0.01/GB), or no endpoint needed. Calculate the total monthly NAT gateway processing charge eliminated.
3. Research S3 Replication costs. Brewbase wants to replicate order records to `us-east-1` for disaster recovery. At 50,000 orders/day × 2 KB = 100 MB/day: (a) calculate monthly replication data transfer cost (source region to destination region); (b) calculate storage cost in the destination region; (c) compare the total DR cost of S3 cross-region replication to the cost of maintaining a full RDS Multi-Region read replica. Which approach is more cost-effective for read-only DR?

## 9. Lesson summary

Storage costs have three dimensions: storage rate ($/GB-month varies by class), request fees ($/million GET/PUT), and retrieval fees ($/GB for infrequent-access and Glacier classes). Use lifecycle policies to move data to cheaper tiers as it ages; use Intelligent-Tiering for unpredictable access patterns. The five data transfer cost traps — internet egress, cross-AZ, NAT gateway processing, cross-region, and Fargate internal traffic — each have specific mitigations: CloudFront, locality-aware routing, VPC endpoints, single-region design, and EC2 node groups respectively. The highest-return first actions: create free S3 and DynamoDB VPC Gateway endpoints, migrate gp2 to gp3, and add lifecycle policies to all S3 buckets.

## 10. Further learning

- [AWS S3 pricing page](https://aws.amazon.com/s3/pricing/)
- [AWS data transfer pricing](https://aws.amazon.com/ec2/pricing/on-demand/#Data_Transfer)
- [VPC endpoint types — AWS documentation](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints.html)
- [S3 Intelligent-Tiering documentation](https://aws.amazon.com/s3/storage-classes/intelligent-tiering/)
