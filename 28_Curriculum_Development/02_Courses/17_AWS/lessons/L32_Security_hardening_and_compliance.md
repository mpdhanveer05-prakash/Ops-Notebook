---
id: C17-L32
title: "Capstone game day: three faults in production"
course: C17
module: C17-M7
lesson_number: 32
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Deploying Brewbase is not the end — it must stay secure over time. This final lesson covers the AWS security services that detect, alert on, and remediate configuration drift: AWS Config (continuous compliance evaluation), Amazon GuardDuty (threat detection), AWS Security Hub (aggregated findings), and IAM Access Analyzer (overly permissive policies). Together these form Brewbase's continuous security posture.

The lesson also covers IMDSv2 enforcement (preventing SSRF attacks against EC2 metadata), VPC Flow Logs (network traffic audit), and S3 Block Public Access at the account level.

## 2. Prerequisites

- Completed C17-L08 (IAM)
- Completed C17-L31 (full Brewbase stack deployed)

## 3. Learning objectives

- Enable GuardDuty and interpret its finding severity levels
- Write AWS Config rules that check Brewbase's compliance (encrypted RDS, no public S3)
- Aggregate findings across services using Security Hub
- Use IAM Access Analyzer to find overly permissive policies

## 4. Conceptual explanation

### AWS Config

AWS Config continuously records the configuration of AWS resources and evaluates them against **Config rules**. When a resource violates a rule, it enters `NON_COMPLIANT` state. Config can trigger auto-remediation via SSM Automation documents.

Useful managed rules for Brewbase:

| Rule | What it checks |
|---|---|
| `rds-storage-encrypted` | RDS instances have storage encryption enabled |
| `s3-bucket-public-read-prohibited` | No S3 bucket has public read ACL |
| `ec2-imdsv2-check` | EC2 instances require IMDSv2 (HttpTokens=required) |
| `encrypted-volumes` | EBS volumes are encrypted |
| `iam-no-inline-policy` | IAM entities use managed policies, not inline policies |
| `mfa-enabled-for-iam-console-access` | Console-access IAM users have MFA enabled |

### Amazon GuardDuty

GuardDuty is a threat-detection service that analyses CloudTrail events, VPC Flow Logs, and DNS logs to identify malicious behaviour. It does not block anything — it generates findings that you act on. Finding severity: Low (0.1–3.9), Medium (4.0–6.9), High (7.0–8.9), Critical (9.0–10.0).

Important finding types for Brewbase:
- `UnauthorizedAccess:IAMUser/ConsoleLoginSuccess.B` — console login from unusual geography
- `Recon:IAMUser/UserPermissions` — API calls to enumerate IAM policies
- `CryptoCurrency:EC2/BitcoinTool.B` — EC2 instance mining cryptocurrency
- `CredentialAccess:Kubernetes/AnomalousBehavior` — anomalous EKS RBAC behavior
- `Exfiltration:S3/MaliciousIPCaller` — S3 GetObject calls from known malicious IPs

### IMDSv2

The EC2 Instance Metadata Service (IMDS) provides temporary credentials to the instance. IMDSv1 is vulnerable to SSRF (Server-Side Request Forgery) attacks: a malicious redirect on the app server can cause it to request `http://169.254.169.254/latest/meta-data/iam/security-credentials/` and return AWS credentials to an attacker. IMDSv2 requires a session token obtained via a PUT request, preventing SSRF exploitation.

```bash
# Enforce IMDSv2 on existing EC2 instances
aws ec2 modify-instance-metadata-options \
  --instance-id $INSTANCE_ID \
  --http-tokens required \
  --http-put-response-hop-limit 1 \
  --profile brewbase-lab
```

For ECS Fargate: IMDSv2 is enforced by default on Fargate 1.4.0+.

### VPC Flow Logs

VPC Flow Logs capture metadata about IP traffic at the VPC, subnet, or ENI level (not packet content). Enable them to audit which sources are connecting to Brewbase's private subnets. Send logs to CloudWatch Logs (queryable with Logs Insights) or S3 (queryable with Athena).

```bash
aws ec2 create-flow-logs \
  --resource-type VPC \
  --resource-ids $VPC_ID \
  --traffic-type ALL \
  --log-destination-type cloud-watch-logs \
  --log-group-name /aws/vpc/flowlogs/brewbase \
  --deliver-logs-permission-arn $FLOW_LOG_ROLE_ARN \
  --profile brewbase-lab
```

### AWS Security Hub

Security Hub aggregates findings from GuardDuty, Config, IAM Access Analyzer, Macie, Inspector, and Firewall Manager into one dashboard. It scores the account against the AWS Foundational Security Best Practices standard and the CIS AWS Foundations Benchmark. Brewbase targets a score > 90% on the AWS FSBPs standard.

### IAM Access Analyzer

IAM Access Analyzer identifies resources (S3 buckets, IAM roles, KMS keys, Lambda functions, SQS queues) that are shared with external principals (outside the account or organization). It generates findings for each cross-account or public access. For Brewbase: all resources should be internal to the organization; any external sharing is a misconfiguration.

### Key terms

| Term | Definition |
|---|---|
| Config rule | An evaluator that checks a resource's configuration against a compliance rule |
| NON_COMPLIANT | A Config rule state meaning the resource violates the rule |
| GuardDuty finding | A detected threat or anomaly, with severity 0.1–10.0 |
| IMDSv2 | EC2 metadata service v2 — requires a session token, preventing SSRF |
| Security Hub | Aggregates findings from multiple security services; scores against compliance standards |
| Access Analyzer | Identifies cross-account or public resource access |

## 5. Architecture and working principles

```mermaid
%% C17-D15 — reference: Brewbase full production architecture showing security services overlaid: Config, GuardDuty, Security Hub, Access Analyzer
flowchart TD
    CloudTrail["CloudTrail\nAll API events"]
    VPCFlowLogs["VPC Flow Logs\nNetwork traffic"]
    Config["AWS Config\ncontinuous compliance\nrules + remediation"]
    GuardDuty["Amazon GuardDuty\nthreat detection\nML-based findings"]
    SecHub["AWS Security Hub\naggregated findings\nFSBP score"]
    AccessAnalyzer["IAM Access Analyzer\ncross-account sharing"]
    SNS_Alert["SNS\nsecurity alerts"]
    EventBridge["EventBridge\nGuardDuty findings rule"]

    CloudTrail --> GuardDuty
    CloudTrail --> Config
    VPCFlowLogs --> GuardDuty
    Config -->|"NON_COMPLIANT findings"| SecHub
    GuardDuty -->|"threat findings"| SecHub
    AccessAnalyzer -->|"sharing findings"| SecHub
    SecHub --> SNS_Alert
    GuardDuty --> EventBridge
    EventBridge -->|"High/Critical findings"| SNS_Alert
```

## 6. Real-world engineering examples

**GuardDuty catches a compromised access key**: an IAM access key created for a CI pipeline is accidentally committed to a public GitHub repository. Within minutes, an attacker discovers it via GitLeaks scanners and starts calling EC2 API endpoints from an IP address in Russia. GuardDuty generates a `Recon:IAMUser/UserPermissions` finding (Medium severity) followed by `UnauthorizedAccess:IAMUser/MaliciousIPCaller` (High severity). An EventBridge rule routes High/Critical findings to SNS → PagerDuty. The on-call engineer disables the key within 10 minutes. The total exposure time is under 15 minutes — far better than discovering it via cost anomalies days later.

**Config rule catches unencrypted RDS**: a developer creates an RDS instance in the development account without `--storage-encrypted` (forgot the flag). AWS Config's `rds-storage-encrypted` rule evaluates the new instance within 15 minutes and marks it `NON_COMPLIANT`. Config triggers an auto-remediation SSM Automation document that snapshots the unencrypted instance, creates an encrypted copy, and sends an SNS notification. The developer receives the alert and updates their deployment script to include `--storage-encrypted`.

## 7. Technical demonstration

```bash
# 1. Enable GuardDuty
DETECTOR_ID=$(aws guardduty create-detector \
  --enable \
  --finding-publishing-frequency FIFTEEN_MINUTES \
  --query 'DetectorId' --output text \
  --profile brewbase-lab)
echo "GuardDuty detector: $DETECTOR_ID"

# 2. Enable AWS Config (requires Config recorder and delivery channel)
aws configservice put-configuration-recorder \
  --configuration-recorder name=default,roleARN=arn:aws:iam::$ACCOUNT_ID:role/AWSConfigRole \
  --recording-group allSupported=true,includeGlobalResourceTypes=true \
  --profile brewbase-lab

aws configservice put-delivery-channel \
  --delivery-channel name=default,s3BucketName=brewbase-config-$ACCOUNT_ID \
  --profile brewbase-lab

aws configservice start-configuration-recorder \
  --configuration-recorder-name default \
  --profile brewbase-lab

# 3. Add a Config rule for RDS encryption
aws configservice put-config-rule \
  --config-rule '{"ConfigRuleName":"rds-storage-encrypted","Source":{"Owner":"AWS","SourceIdentifier":"RDS_STORAGE_ENCRYPTED"}}' \
  --profile brewbase-lab

# 4. Create IAM Access Analyzer
aws accessanalyzer create-analyzer \
  --analyzer-name brewbase-org-analyzer \
  --type ORGANIZATION \
  --profile brewbase-lab

# 5. Enable Security Hub
aws securityhub enable-security-hub \
  --enable-default-standards \
  --profile brewbase-lab

# 6. EventBridge rule: page on GuardDuty High/Critical findings
aws events put-rule \
  --name brewbase-guardduty-high \
  --event-pattern '{"source":["aws.guardduty"],"detail-type":["GuardDuty Finding"],"detail":{"severity":[{"numeric":[">=",7.0]}]}}' \
  --state ENABLED \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB32 — Enable GuardDuty, Config, and Security Hub](../labs/LAB32_Security_hardening/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Not enabling GuardDuty in every region**: GuardDuty is region-scoped. If you only enable it in `ap-south-1`, API calls and threats in `us-east-1` (global services) go undetected. Enable GuardDuty in every region you operate in, or use AWS Organizations to auto-enable it for new accounts.
- **Confusing AWS Config with CloudTrail**: CloudTrail records *what* API calls were made (who called `ec2:RunInstances` at what time). AWS Config records the *state* of resources over time (what the EC2 instance's configuration was at each point). Config uses CloudTrail as one input but provides compliance evaluation, not API auditing.
- **Treating GuardDuty findings as alerts requiring immediate action**: Low and Medium severity findings often represent benign but unusual activity. High and Critical findings require immediate response. Build an EventBridge rule that only pages on-call for severity ≥ 7.0 and routes lower findings to a Slack channel or ticketing system.
- **Enabling Security Hub without resolving findings first**: Security Hub calculates a compliance score immediately on enablement. If you enable it before fixing obvious issues (public S3 buckets, unencrypted EBS), you start with a low score. Run Config rules and fix issues first, then enable Security Hub to track your progress from a higher baseline.

## 10. Best practices

- **Enforce IMDSv2 on all EC2 instances via SCP**: add an SCP that denies `ec2:RunInstances` unless `ec2:MetadataHttpTokens = required`. This prevents new instances from being created without IMDSv2, regardless of who creates them.
- **Archive GuardDuty findings that are confirmed false positives**: do not leave acknowledged false positives as open findings. Archive them with a suppression rule (e.g., suppress `UnauthorizedAccess:IAMUser/ConsoleLoginSuccess.B` for known admin IPs). This keeps the findings dashboard actionable.
- **Enable S3 Block Public Access at the account level**: `aws s3control put-public-access-block --account-id $ACCOUNT_ID --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true`. This overrides any bucket-level setting and prevents any bucket in the account from becoming public.
- **Use Config conformance packs**: a conformance pack is a collection of Config rules deployed as a single template. The `Operational-Best-Practices-for-AWS-Well-Architected-Reliability-Pillar` conformance pack includes 15 rules covering Multi-AZ, backups, and health checks.

## 11. Knowledge check

1. **What is the difference between AWS Config and CloudTrail?**

<details><summary>Answer</summary>
CloudTrail records API call history — who called what API at what time, with what parameters and from which IP. It answers "what happened?" Config records the configuration state of AWS resources over time — what the resource's settings are now and were in the past. It answers "what is the current state of my resources, and do they comply with my rules?" Config uses CloudTrail as input (to know when resources change) but provides compliance evaluation against rules, not API auditing.
</details>

2. **What does a GuardDuty finding of `CryptoCurrency:EC2/BitcoinTool.B` indicate, and what is the appropriate response?**

<details><summary>Answer</summary>
It indicates that an EC2 instance is communicating with known cryptocurrency mining pool infrastructure — a strong signal that the instance has been compromised and is running malware. Appropriate response: (1) isolate the instance immediately — apply a "quarantine" security group that denies all inbound and outbound traffic except to your forensics bucket; (2) snapshot the instance for forensic analysis; (3) determine how the instance was compromised (inspect SSM Session Manager logs, CloudTrail for unusual API calls, instance logs); (4) terminate the instance and provision a clean replacement from a known-good AMI.
</details>

3. **How does IMDSv2 prevent SSRF attacks against EC2 metadata?**

<details><summary>Answer</summary>
IMDSv1 serves metadata over `http://169.254.169.254/` to any HTTP GET request from the instance. An SSRF vulnerability in a web application can be used to redirect the application server to fetch this URL and return the IAM role credentials. IMDSv2 requires a session token, obtained by making a PUT request to `http://169.254.169.254/latest/api/token` with a custom header (`X-aws-ec2-metadata-token-ttl-seconds`). An SSRF vulnerability typically only allows GET requests (not PUT), so it cannot obtain the token and cannot access the metadata service. Additionally, the hop limit of 1 blocks the token from being obtained via proxies or containers.
</details>

4. **What AWS service and resource type would you use to get alerted when a GuardDuty finding of severity ≥ 7.0 is generated?**

<details><summary>Answer</summary>
Amazon EventBridge. Create an EventBridge rule with an event pattern matching GuardDuty findings with severity ≥ 7.0: `{"source":["aws.guardduty"],"detail-type":["GuardDuty Finding"],"detail":{"severity":[{"numeric":[">=",7.0]}]}}`. Set the target to an SNS topic that sends to PagerDuty, Slack, or email. EventBridge receives the finding within seconds of GuardDuty generating it (much faster than the GuardDuty 15-minute publishing frequency for aggregated findings).
</details>

5. **What is IAM Access Analyzer, and what finding would it generate for a Brewbase S3 bucket policy that grants `s3:GetObject` to `*`?**

<details><summary>Answer</summary>
IAM Access Analyzer continuously scans resource policies (S3, IAM roles, KMS keys, Lambda, SQS, Secrets Manager) and generates findings for access that is granted to principals outside the zone of trust (the account or organization). For a bucket policy granting `s3:GetObject` to `*` (the public internet), Access Analyzer generates a finding of type `S3Bucket` with status `ACTIVE` and access level `Public`, showing that the bucket is publicly accessible. The finding includes a remediation recommendation to remove the public access or restrict it to specific principals.
</details>

6. **What does the AWS Foundational Security Best Practices (FSBP) standard in Security Hub check?**

<details><summary>Answer</summary>
FSBP is a set of automated Config-based checks covering core AWS security controls: IAM (MFA, password policy, root account usage), EC2 (IMDSv2, security group rules, public AMIs), S3 (block public access, versioning, logging, server-side encryption), RDS (Multi-AZ, storage encryption, no public access), CloudTrail (multi-region trail, log file validation), CloudWatch (alarms for root login, unauthorized API calls), and others. Each check maps to a CIS or AWS Security Best Practice. Security Hub scores the account as a percentage of passing controls out of total applicable controls.
</details>

7. **How do you enforce account-wide S3 public access blocking?**

<details><summary>Answer</summary>
Use `aws s3control put-public-access-block --account-id $ACCOUNT_ID --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true`. This sets four flags at the account level that override any bucket-level public access settings. `BlockPublicAcls` prevents new public ACLs from being applied. `IgnorePublicAcls` ignores existing public ACLs. `BlockPublicPolicy` prevents bucket policies that grant public access. `RestrictPublicBuckets` blocks public and cross-account access on any bucket that already has a public policy.
</details>

8. **What is the difference between a GuardDuty finding and a Config rule NON_COMPLIANT finding?**

<details><summary>Answer</summary>
A GuardDuty finding indicates detected malicious or anomalous behaviour — an active threat or suspicious activity (unauthorized API calls, known malicious IPs, cryptomining). It requires incident response (investigate and remediate a potential breach). A Config NON_COMPLIANT finding indicates a resource configuration that violates a compliance rule — a misconfiguration (unencrypted RDS, public S3 bucket). It requires a configuration fix. GuardDuty findings are threat-driven and time-sensitive; Config findings are compliance-driven and may be remediated during normal operations.
</details>

## 12. Practical assignment

1. Enable GuardDuty in `ap-south-1` and generate a sample finding using GuardDuty's sample finding feature
2. Enable AWS Config with the `rds-storage-encrypted` and `ec2-imdsv2-check` managed rules
3. Enable Security Hub and check the AWS FSBP compliance score
4. Create an IAM Access Analyzer for the organization and check for any external sharing findings
5. Enable account-level S3 Block Public Access and verify with `aws s3control get-public-access-block`

## 13. Lesson summary

- GuardDuty analyses CloudTrail, VPC Flow Logs, and DNS to detect threats; use EventBridge to alert on severity ≥ 7.0
- AWS Config evaluates resource configuration compliance; NON_COMPLIANT findings can trigger SSM Automation remediation
- IMDSv2 (HttpTokens=required) prevents SSRF attacks against EC2 metadata credentials
- Security Hub aggregates findings from GuardDuty, Config, Access Analyzer, and others; score against FSBP > 90%
- IAM Access Analyzer finds unintended cross-account or public resource sharing; account-level S3 Block Public Access prevents all public buckets

## 14. Further learning

- [Amazon GuardDuty User Guide](https://docs.aws.amazon.com/guardduty/latest/ug/)
- [AWS Config Developer Guide](https://docs.aws.amazon.com/config/latest/developerguide/)
- [AWS Security Hub User Guide](https://docs.aws.amazon.com/securityhub/latest/userguide/)
- [IAM Access Analyzer](https://docs.aws.amazon.com/IAM/latest/UserGuide/what-is-access-analyzer.html)
- [EC2 IMDSv2](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-instance-metadata-service.html)
