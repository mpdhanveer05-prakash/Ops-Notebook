---
id: C17-L08
title: "Route 53 and DNS for Brewbase"
course: C17
module: C17-M2
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

Security groups are the primary access control mechanism for every resource in a VPC. They are stateful firewalls applied at the network interface level, and understanding how to design them properly — using security group references instead of IP ranges, applying least-privilege rules, and chaining them across tiers — is a core production skill. VPC Flow Logs complement security groups by giving you a network traffic record: they show accepted and rejected connections, source and destination IPs, bytes transferred, and the action taken. Together, security groups and Flow Logs form the operational foundation of Brewbase network security.

## 2. Prerequisites

- Completed C17-L06 (VPC fundamentals — subnets, route tables)
- The Brewbase VPC with at least a private subnet

## 3. Learning objectives

- Design a security group chain for a three-tier application (ALB → app → database)
- Explain stateful vs stateless behaviour and its implication for inbound and outbound rules
- Enable VPC Flow Logs and use them to diagnose a denied connection
- Use `aws ec2 describe-security-groups` to audit existing rules

## 4. Conceptual explanation

### Security group design for Brewbase

Brewbase has three tiers: internet-facing ALB, private application layer (ECS/EC2), and data layer (RDS, Valkey). Each tier gets its own security group. Rules use security group references (not IP ranges) so that the allowed source automatically tracks which instances have that group attached, regardless of IP.

**Brewbase security group chain:**

| Security Group | Inbound | Outbound |
|---|---|---|
| `SG-ALB` | 443 from `0.0.0.0/0`, 80 from `0.0.0.0/0` | 8080 to `SG-APP` |
| `SG-APP` | 8080 from `SG-ALB`, 443 from `SG-APP` (inter-app) | 5432 to `SG-DB`, 6379 to `SG-DB`, 443 to `SG-EP` (endpoints) |
| `SG-DB` | 5432 from `SG-APP`, 6379 from `SG-APP` | — (default deny all) |
| `SG-EP` | 443 from `SG-APP` | — |

Security groups are stateful: if inbound traffic on port 8080 is allowed from `SG-ALB`, the response (from the app to the ALB on ephemeral ports) is automatically allowed without an explicit outbound rule.

### Chaining security groups

When you specify a security group ID as the source of an inbound rule, AWS evaluates whether the ENI making the connection has that security group attached. The source IP address is irrelevant — only the group membership matters. This makes security groups resilient to IP changes (autoscaling, container restarts) and much easier to audit.

### VPC Flow Logs

Flow Logs capture metadata about network flows at the VPC, subnet, or ENI level. Each log record includes:

```
version account-id interface-id srcaddr dstaddr srcport dstport protocol packets bytes start end action log-status
```

**Key fields:**
- `action`: ACCEPT (allowed by security group or NACL) or REJECT (denied)
- `srcaddr` / `dstaddr`: IP addresses (private or public)
- `srcport` / `dstport`: TCP/UDP ports
- `log-status`: OK, NODATA (no traffic in the interval), or SKIPDATA (dropped records)

Flow Logs can be sent to CloudWatch Logs, an S3 bucket, or Kinesis Data Firehose. The standard format records one flow record every 10 minutes (the capture window).

### Key terms

| Term | Definition |
|---|---|
| Security group | A stateful virtual firewall applied to an ENI; allows traffic by default deny-all inbound, allow-all outbound |
| Security group chaining | Using a security group ID (not an IP range) as the source of an inbound rule, so the rule tracks group membership, not IP addresses |
| Stateful | A firewall property where response traffic is automatically allowed without a matching outbound rule, because the firewall tracks connection state |
| VPC Flow Logs | Network flow metadata captured at the VPC, subnet, or ENI level; includes source, destination, port, protocol, bytes, and ACCEPT/REJECT action |
| Flow log capture window | The 10-minute interval at which Flow Logs aggregate records; individual connections appear in the log within ~15 minutes |
| NACL | A stateless subnet-level firewall; must have explicit inbound AND outbound rules for each direction |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology (reference — see L06)
flowchart LR
    Internet["Internet"] --> ALB["ALB\nSG-ALB\n443,80 inbound"]
    ALB -->|"8080 → SG-APP"| App["ECS Tasks\nSG-APP"]
    App -->|"5432 → SG-DB"| DB["RDS PostgreSQL\nSG-DB"]
    App -->|"6379 → SG-DB"| Valkey["Valkey\nSG-DB"]
    App -->|"443 → SG-EP"| EP["Interface Endpoints\nSG-EP"]
```

## 6. Real-world engineering examples

**Security group IP drift**: Brewbase initially used IP-based rules: "allow port 5432 from 10.0.11.5" (the app server IP). After an autoscaling event, the new app server gets IP 10.0.11.23, but the database security group still allows only 10.0.11.5. The connection fails. Switching to security group chaining (allow port 5432 from `SG-APP`) means any instance with `SG-APP` attached can reach the database, regardless of IP — and no rule update is needed after scaling.

**Flow Logs diagnose a silent deny**: A health check on port 8080 from the ALB to the app layer starts failing. `SG-APP` allows port 8080 from `SG-ALB`. After enabling Flow Logs, the team finds REJECT records with `dstport 8080` from the ALB's IP, with `srcport` in the range 1024–65535. The NACL on the private subnet has a deny rule for all TCP from the public subnet CIDR, overriding the security group allow. The Flow Log REJECT leads them to the NACL.

## 7. Technical demonstration

```bash
# Create the three Brewbase security groups
SG_ALB=$(aws ec2 create-security-group \
  --group-name SG-ALB \
  --description "Internet-facing ALB security group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)

SG_APP=$(aws ec2 create-security-group \
  --group-name SG-APP \
  --description "Application layer security group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)

SG_DB=$(aws ec2 create-security-group \
  --group-name SG-DB \
  --description "Database layer security group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)

# ALB inbound: 443 and 80 from internet
aws ec2 authorize-security-group-ingress --group-id $SG_ALB \
  --ip-permissions '[
    {"IpProtocol":"tcp","FromPort":443,"ToPort":443,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]},
    {"IpProtocol":"tcp","FromPort":80,"ToPort":80,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]}
  ]' --profile brewbase-lab

# ALB outbound: 8080 to SG-APP (replace default allow-all outbound)
aws ec2 revoke-security-group-egress --group-id $SG_ALB \
  --ip-permissions '[{"IpProtocol":"-1","IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]' \
  --profile brewbase-lab
aws ec2 authorize-security-group-egress --group-id $SG_ALB \
  --ip-permissions "[{\"IpProtocol\":\"tcp\",\"FromPort\":8080,\"ToPort\":8080,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\"}]}]" \
  --profile brewbase-lab

# App inbound: 8080 from SG-ALB
aws ec2 authorize-security-group-ingress --group-id $SG_APP \
  --ip-permissions "[{\"IpProtocol\":\"tcp\",\"FromPort\":8080,\"ToPort\":8080,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_ALB\"}]}]" \
  --profile brewbase-lab

# DB inbound: 5432 and 6379 from SG-APP
aws ec2 authorize-security-group-ingress --group-id $SG_DB \
  --ip-permissions "[{\"IpProtocol\":\"tcp\",\"FromPort\":5432,\"ToPort\":5432,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\"}]},{\"IpProtocol\":\"tcp\",\"FromPort\":6379,\"ToPort\":6379,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\"}]}]" \
  --profile brewbase-lab

# Enable VPC Flow Logs to CloudWatch Logs
aws ec2 create-flow-logs \
  --resource-type VPC \
  --resource-ids $VPC_ID \
  --traffic-type ALL \
  --log-destination-type cloud-watch-logs \
  --log-group-name /aws/vpc/brewbase-flow-logs \
  --deliver-logs-permission-arn arn:aws:iam::123456789012:role/flow-logs-delivery-role \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB08 — Secure Brewbase tiers with chained security groups and diagnose with Flow Logs](../labs/LAB08_Secure_Brewbase_tiers_with_chained_security_groups/README.md) for the full instructions.

Lab summary:
- Create the three-tier security group chain (ALB, app, database)
- Enable VPC Flow Logs to S3
- Intentionally trigger a denied connection and find the REJECT record in Flow Logs
- Fix the security group, verify the ACCEPT record appears

## 9. Common mistakes and troubleshooting
- **Using `0.0.0.0/0` for internal service rules**: Adding `0.0.0.0/0` to database security groups because "it's already private" is a common shortcut that eliminates lateral movement protection. Use security group references for all internal rules.
- **Not removing the default all-outbound rule**: New security groups allow all outbound traffic. For security-sensitive roles (database instances, production containers), restrict outbound to only what is needed. A compromised database instance with unrestricted outbound can exfiltrate data.
- **Forgetting Flow Logs have a ~10–15 minute delay**: Flow Logs are not real-time. When diagnosing a live issue, don't wait for Flow Logs alone — use the console's security group simulator or the policy simulator simultaneously. Flow Logs are for retrospective analysis.
- **Enabling Flow Logs on every ENI without a retention policy**: Flow Logs generate significant data volume. Without a CloudWatch Log Group retention policy (or S3 lifecycle policy), log data accumulates indefinitely, increasing costs. Set 30-day retention for most environments, 90 days for security-sensitive ones.
- **Confusing security group source (inbound) and destination (outbound) with IP-based firewalls**: In a traditional firewall, you specify source IP and destination IP for each rule. Security groups only specify the source (for inbound rules). The outbound rules control where the resource can connect to, not where inbound traffic comes from.

## 10. Best practices

- **Always use security group references for internal rules**: Never use IP CIDRs for inbound rules between application tiers. Security group references track group membership, not IP addresses, and do not break on autoscaling.
- **Remove the default all-outbound rule from sensitive groups**: Database security groups should have restricted outbound (or no outbound rules at all, since they typically do not initiate connections). Remove the default `0.0.0.0/0` outbound rule and add only what is explicitly needed.
- **Enable VPC Flow Logs at VPC level for all production VPCs**: Send to S3 with a 30-day lifecycle policy for cost efficiency. CloudWatch Logs gives better querying capability (CloudWatch Insights) but costs more for storage.
- **Document security group purpose with descriptions**: The description field is searchable in the console. Use it: "Allows inbound 8080 from ALB for Brewbase orders-api" is far more useful than the default "launch-wizard-1".
- **Review security groups quarterly**: Security groups accumulate over time. Use AWS Security Hub or IAM Access Analyzer to find unused rules and groups. Remove any rule that cannot be explained by current architecture.

## 11. Knowledge check

1. **A security group allows inbound port 8080 from `SG-ALB`. A new ALB is deployed and assigned `SG-ALB`. Does the existing app security group rule need to be updated?**

<details><summary>Answer</summary>
No. The rule references the security group ID `SG-ALB`, not an IP address. Any ENI with `SG-ALB` attached can connect on port 8080, regardless of the IP address assigned to that ALB. This is the key advantage of security group chaining — the rule automatically applies to all current and future resources that have `SG-ALB` attached.
</details>

2. **You enable VPC Flow Logs at the VPC level with traffic type ALL. A connection is blocked by a security group. Will it appear as REJECT or ACCEPT in the logs?**

<details><summary>Answer</summary>
REJECT. Flow Logs record the action taken for each flow: ACCEPT when the connection was allowed by the security group (or NACL), and REJECT when it was denied. A security group deny and a NACL deny both show as REJECT. The `dstport` field tells you which service was being accessed when the rejection occurred.
</details>

3. **Why do security groups not need outbound rules for responses to inbound connections?**

<details><summary>Answer</summary>
Security groups are stateful. They track the state of TCP connections. When an inbound connection is allowed (e.g. port 8080 from the ALB), the security group automatically allows the response traffic in the other direction (from the app server back to the ALB on ephemeral ports). No explicit outbound rule is needed. This is fundamentally different from NACLs, which are stateless and require explicit rules for both directions.
</details>

4. **What is the minimum wait time before you can expect to see a Flow Log record for a connection made now?**

<details><summary>Answer</summary>
~10–15 minutes. Flow Logs use a capture window (typically 10 minutes) during which records are aggregated. After the capture window closes, the logs are delivered to the destination (CloudWatch or S3) within another few minutes. For real-time traffic analysis, use VPC Traffic Mirroring or a third-party tool. Flow Logs are suitable for retrospective analysis, not live debugging.
</details>

5. **A database security group has no outbound rules (all outbound removed). The database successfully replies to queries from the app server. Why?**

<details><summary>Answer</summary>
Because security groups are stateful. The database did not initiate the connection — the app server did. The inbound rule allows the app's connection on port 5432. Once the inbound connection is established, the response traffic from the database back to the app is automatically allowed by stateful tracking, even with no outbound rules. Outbound rules only matter for connections that the database itself initiates — which it should not need to do.
</details>

6. **You want to audit which security groups allow inbound access from `0.0.0.0/0` on any port. Write the CLI command.**

<details><summary>Answer</summary>
```bash
aws ec2 describe-security-groups \
  --filters Name=ip-permission.cidr,Values="0.0.0.0/0" \
  --query 'SecurityGroups[*].{GroupId:GroupId,Name:GroupName,Rules:IpPermissions}' \
  --profile brewbase-lab
```
This returns all security groups that have at least one inbound rule allowing traffic from `0.0.0.0/0`. For each result, review the `Rules` field to see which ports are open.
</details>

7. **Flow Logs show REJECT for `dstport 5432` from `10.0.11.5`. The security group allows port 5432 from `SG-APP`, and the app instance has `SG-APP` attached. What else could cause the REJECT?**

<details><summary>Answer</summary>
A NACL explicit deny. NACLs are evaluated before security groups for inbound traffic at the subnet boundary. If the data subnet's NACL has a deny rule for port 5432 (or for all traffic from the private subnet CIDR), the connection is rejected at the subnet level before the security group is even evaluated. Check the data subnet's inbound NACL rules for any deny entries that match port 5432.
</details>

8. **You need to allow an RDS instance to call an external payment API. The RDS instance is in the data subnet with `SG-DB` and no outbound rules. What is the minimum change needed?**

<details><summary>Answer</summary>
Add an outbound rule to `SG-DB`: allow TCP port 443 to `0.0.0.0/0` (or the specific CIDR of the payment API). The data subnet route table must also have a route to the internet (NAT Gateway) or a VPC endpoint for the payment API. However, allowing an RDS instance to initiate outbound internet connections is a security concern — consider using a Lambda function as a proxy to keep the database isolated and route outbound calls through the application tier instead.
</details>

## 12. Practical assignment

1. Using the Brewbase VPC from LAB06, create `SG-ALB`, `SG-APP`, and `SG-DB` with the security group chain described in Section 4
2. Enable VPC Flow Logs on the VPC, sending to an S3 bucket
3. Launch two test instances: one with `SG-ALB` and one with `SG-DB` in a data subnet
4. From the `SG-ALB` instance, attempt to connect to the `SG-DB` instance on port 5432 — it should be denied
5. Wait 15 minutes, then query the S3 Flow Logs bucket for a REJECT record on port 5432

## 13. Lesson summary

- Security group chaining uses group IDs (not IP ranges) as rule sources — rules automatically follow group membership, not IP addresses
- Security groups are stateful: response traffic is automatically allowed without explicit outbound rules
- Three-tier security group chain: `SG-ALB` (internet → 8080 → `SG-APP`) → `SG-DB` (5432, 6379 from `SG-APP`)
- VPC Flow Logs record ACCEPT/REJECT for every flow with source, destination, port, bytes; 10-minute capture window means ~15 min delay
- Flow Logs diagnose NACL denies (which appear as REJECT even when security groups allow) and confirm security group changes worked

## 14. Further learning

- [Security Groups — Comparison with NACLs](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html) — Stateful vs stateless, rule evaluation, and default rules
- [VPC Flow Logs — Log Record Format](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs.html#flow-log-records) — All available fields, custom formats, and destination options
- [CloudWatch Logs Insights for Flow Logs](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CWL_QuerySyntax.html) — Query syntax for filtering REJECT records by port and source
- [AWS Security Hub — Security Group Checks](https://docs.aws.amazon.com/securityhub/latest/userguide/ec2-controls.html) — Automated checks for overly permissive security groups (port 22, 3389, or any port from 0.0.0.0/0)
