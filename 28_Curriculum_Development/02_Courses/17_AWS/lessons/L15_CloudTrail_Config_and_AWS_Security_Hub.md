---
id: C17-L15
title: "Troubleshooting: the instance that will not start or connect"
course: C17
module: C17-M3
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

CloudTrail, AWS Config, and Security Hub form the audit and compliance backbone for Brewbase. CloudTrail records every API call made in the account. AWS Config continuously evaluates resource configurations against compliance rules. Security Hub aggregates findings from multiple security services and provides a compliance dashboard.

Together these three services answer: *who did what, when, to which resource* (CloudTrail); *are resources configured correctly right now* (Config); and *how is my overall security posture* (Security Hub).

## 2. Prerequisites

- Completed C17-L04 (CloudTrail multi-region trail and S3 bucket for logs)
- Completed C17-L03 (IAM for understanding who/what triggered API calls)

## 3. Learning objectives

- Create a multi-region CloudTrail trail with S3 and CloudWatch Logs integration
- Identify the five types of CloudTrail events and when to enable each
- Create AWS Config rules to enforce bucket public access and EC2 IMDSv2
- Use Security Hub to view aggregated findings from GuardDuty, IAM Access Analyzer, and Config
- Investigate a CloudTrail event to find the principal, timestamp, source IP, and resource affected

## 4. Conceptual explanation

### CloudTrail event types

| Event type | What it records | Default? | Cost |
|---|---|---|---|
| Management events | API calls that create, modify, delete AWS resources | YES (free, 1 trail) | Free for one trail |
| Data events (S3) | GetObject, PutObject on specific S3 buckets | No | $0.10/100K events |
| Data events (Lambda) | Invoke on specific functions | No | $0.10/100K events |
| Insights events | Unusual API call volume patterns (ML-based) | No | $0.35/100K events |
| Network activity events | VPC-level flow data via CloudTrail Lake | No | CloudTrail Lake pricing |

**Management events** cover almost every resource-level API: `ec2:RunInstances`, `s3:CreateBucket`, `iam:CreateRole`, etc. For compliance, Brewbase enables management events on all regions in a multi-region trail.

**Data events** are needed for S3 object-level audit (which user downloaded a file), Lambda invocation audit, and DynamoDB item-level operations. Enable only for high-sensitivity resources; they generate high volumes and cost.

### CloudTrail log structure

Each CloudTrail record is a JSON object with:
- `eventTime`: ISO-8601 timestamp
- `eventName`: the API action (e.g., `StopInstances`)
- `eventSource`: which AWS service (e.g., `ec2.amazonaws.com`)
- `userIdentity`: who made the call (IAM user, role, service, root)
- `sourceIPAddress`: IP or AWS service name
- `requestParameters`: parameters passed to the API
- `responseElements`: the API response (resource IDs created, etc.)
- `awsRegion`: which region the API was called in

### AWS Config

AWS Config continuously records the configuration of AWS resources and evaluates them against **rules**. A rule is a check that returns COMPLIANT, NON_COMPLIANT, or NOT_APPLICABLE for each resource.

**Config rule types**:
- **Managed rules**: pre-built checks by AWS (270+). Examples: `s3-bucket-public-access-prohibited`, `ec2-imdsv2-check`, `iam-root-access-key-check`
- **Custom rules**: Lambda-backed rules you write for organization-specific requirements

**Config Conformance Packs**: a collection of Config rules deployed as a unit. AWS provides packs for PCI DSS, CIS AWS Foundations, NIST, and others.

**Remediation actions**: associate a Systems Manager Automation document with a rule to auto-remediate non-compliant resources (e.g., auto-enable Block Public Access when a bucket is found non-compliant).

### Security Hub

Security Hub aggregates findings from: GuardDuty (threat detection), Macie (S3 sensitive data), IAM Access Analyzer, Inspector (vulnerability scanning), Firewall Manager, and Config. It applies to them the **AWS Foundational Security Best Practices (FSBP)** standard and displays a compliance score out of 100.

Findings follow the **ASFF (Amazon Security Finding Format)**, which allows cross-service and third-party correlation.

### Key terms

| Term | Definition |
|---|---|
| CloudTrail trail | A configuration that delivers CloudTrail events to an S3 bucket and optionally CloudWatch Logs |
| Management event | A CloudTrail event recording a control-plane API call (create/modify/delete resources) |
| Data event | A CloudTrail event recording data-plane operations (S3 GetObject, Lambda Invoke) |
| Config rule | An AWS Config check that evaluates resource configurations for compliance |
| Config recorder | The AWS Config component that records resource configuration changes |
| Conformance pack | A collection of Config rules and remediation actions deployed as a unit |
| Security Hub | A service that aggregates security findings from multiple AWS services into a unified view |
| ASFF | Amazon Security Finding Format — the JSON schema used by Security Hub for all findings |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology (reference — see L06)
flowchart LR
    APICall["API Call\n(any AWS SDK/console)"]
    CloudTrail["CloudTrail\n(multi-region trail)"]
    S3Trail["S3 Bucket\nbrewbase-cloudtrail-logs"]
    CWLogs["CloudWatch Logs\n/aws/cloudtrail/brewbase"]
    Config["AWS Config\nConfig recorder + rules"]
    GuardDuty["GuardDuty\nThreat detection"]
    SecurityHub["Security Hub\nAggregated findings\nFSBP score"]

    APICall --> CloudTrail
    CloudTrail --> S3Trail
    CloudTrail --> CWLogs
    Config -->|"compliance findings"| SecurityHub
    GuardDuty -->|"threat findings"| SecurityHub
```

## 6. Real-world engineering examples

**Who deleted the IAM role?**: The Brewbase deployment pipeline fails because a Lambda execution role was deleted. The on-call engineer runs a CloudTrail Athena query on the S3 log bucket: `WHERE eventName='DeleteRole' AND requestParameters LIKE '%orders-api-role%'`. The result shows a junior developer's IAM user deleted the role at 14:32 UTC via the console from IP 192.168.1.5. The event is escalated; the role is restored from the IaC repo.

**Config catches IMDSv2 not enforced**: A developer creates a new EC2 instance using the console without selecting a launch template, leaving `HttpTokens: optional` (IMDSv1 allowed). The AWS Config rule `ec2-imdsv2-check` marks the instance NON_COMPLIANT within 15 minutes. Security Hub shows the finding, and the remediation action automatically sends a notification to the team's Slack channel.

## 7. Technical demonstration

```bash
# 1. Create the CloudTrail S3 bucket (from C17-L04, shown for reference)
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
TRAIL_BUCKET="brewbase-cloudtrail-${ACCOUNT_ID}"

# (Bucket creation + policy from L04 — not repeated here)

# 2. Create a multi-region trail
aws cloudtrail create-trail \
  --name brewbase-trail \
  --s3-bucket-name $TRAIL_BUCKET \
  --is-multi-region-trail \
  --enable-log-file-validation \
  --cloud-watch-logs-log-group-arn \
    "arn:aws:logs:ap-south-1:${ACCOUNT_ID}:log-group:/aws/cloudtrail/brewbase:*" \
  --cloud-watch-logs-role-arn \
    "arn:aws:iam::${ACCOUNT_ID}:role/CloudTrail-CloudWatchLogs-Role" \
  --profile brewbase-lab

aws cloudtrail start-logging --name brewbase-trail --profile brewbase-lab
echo "CloudTrail trail active"

# 3. Enable AWS Config recorder
aws configservice put-configuration-recorder \
  --configuration-recorder '{
    "name": "default",
    "roleARN": "arn:aws:iam::'"${ACCOUNT_ID}"':role/aws-service-role/config.amazonaws.com/AWSServiceRoleForConfig",
    "recordingGroup": {"allSupported": true, "includeGlobalResourceTypes": true}
  }' \
  --profile brewbase-lab

aws configservice put-delivery-channel \
  --delivery-channel '{
    "name": "default",
    "s3BucketName": "'"${TRAIL_BUCKET}"'",
    "configSnapshotDeliveryProperties": {"deliveryFrequency": "TwentyFour_Hours"}
  }' \
  --profile brewbase-lab

aws configservice start-configuration-recorder --configuration-recorder-name default \
  --profile brewbase-lab

# 4. Create a Config rule: S3 buckets must block public access
aws configservice put-config-rule \
  --config-rule '{
    "ConfigRuleName": "s3-bucket-public-access-prohibited",
    "Source": {
      "Owner": "AWS",
      "SourceIdentifier": "S3_BUCKET_PUBLIC_ACCESS_PROHIBITED"
    }
  }' \
  --profile brewbase-lab

# 5. Create a Config rule: EC2 instances must use IMDSv2
aws configservice put-config-rule \
  --config-rule '{
    "ConfigRuleName": "ec2-imdsv2-check",
    "Source": {
      "Owner": "AWS",
      "SourceIdentifier": "EC2_IMDSV2_CHECK"
    }
  }' \
  --profile brewbase-lab

echo "Config rules created"

# 6. Query CloudTrail to find who stopped an instance
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=StopInstances \
  --max-results 5 \
  --query 'Events[*].{Time:EventTime,User:Username,Source:EventSource}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB15 — Investigate a CloudTrail incident and fix a Config violation](../labs/LAB15_Investigate_a_CloudTrail_incident_and_fix_Config/README.md) for the full instructions.

Lab summary: the lab starts in a broken state — an EC2 instance was launched without IMDSv2 enforcement. Students must find the CloudTrail event that shows who launched it, identify the Config NON_COMPLIANT finding, and remediate by modifying the instance's metadata options.

## 9. Common mistakes and troubleshooting
- **Not enabling multi-region trail**: a single-region trail misses global events (IAM, STS, CloudFront) and events in other regions. Always use `--is-multi-region-trail` for the main account trail.
- **Not enabling log file validation**: without `--enable-log-file-validation`, there is no integrity verification for CloudTrail logs. An attacker who gains S3 write access could tamper with logs undetected.
- **Confusing Config rules with real-time enforcement**: Config rules evaluate configurations after the fact. A NON_COMPLIANT result means the resource is already deployed incorrectly — Config detected it, but did not prevent it. Use SCPs or permission boundaries to prevent misconfigurations; use Config to detect and alert.
- **Starting the Config recorder without a delivery channel**: the Config recorder will fail to save snapshots without a delivery channel pointing to an S3 bucket. Always create the delivery channel before starting the recorder.
- **Forgetting to enable Security Hub before GuardDuty or Config**: Security Hub must be enabled first; it will then automatically pull findings from other security services that are already enabled.

## 10. Best practices

- **Enable one multi-region CloudTrail trail as the account baseline**: the first trail in an account is free for management events. Configure it to deliver to a centralized security account's S3 bucket using an organization trail for multi-account environments.
- **Enable log file integrity validation**: use `--enable-log-file-validation` on every trail. This creates SHA-256 hash files every hour that allow you to verify no log files were modified or deleted.
- **Enable Config in all regions**: resource misconfigurations happen in all regions. Config must be enabled per-region (or use an AWS Organization's delegated administrator to enable it account-wide).
- **Use Conformance Packs for compliance frameworks**: the `Operational-Best-Practices-for-CIS-AWS-v1.4-Level1` pack deploys all CIS Level 1 controls as Config rules in one operation, with a compliance score.
- **Enable Security Hub in the management account and aggregate from member accounts**: this provides a single pane for the organization's security posture rather than logging into each member account separately.

## 11. Knowledge check

1. **What are management events in CloudTrail, and are they logged by default?**

<details><summary>Answer</summary>
Management events record API calls that operate on AWS resources at the control plane: creating, modifying, deleting, or listing resources (e.g., `ec2:RunInstances`, `s3:CreateBucket`, `iam:CreateRole`, `cloudformation:CreateStack`). Yes, management events are logged by default in every new CloudTrail trail. The first trail in an account is free for management events. Data events (S3 GetObject, Lambda Invoke) are not logged by default and cost $0.10/100K events.
</details>

2. **What does `--enable-log-file-validation` do in a CloudTrail trail?**

<details><summary>Answer</summary>
It enables digest files: every hour, CloudTrail writes a JSON digest file to S3 that contains SHA-256 hashes of all log files delivered in the previous hour, plus the hash of the previous digest. This creates a cryptographically verifiable chain. If a log file or digest is modified or deleted, the `aws cloudtrail validate-logs` command detects the tampering. Without this option, there is no way to prove log integrity if the S3 bucket is compromised.
</details>

3. **What is the difference between a CloudTrail data event and a management event? Give an example of each.**

<details><summary>Answer</summary>
A management event records control-plane API calls: operations that manage AWS resources themselves. Example: `s3:CreateBucket` (creates a new bucket — changes infrastructure). A data event records data-plane operations: actions on data inside a resource. Example: `s3:GetObject` (downloads an object from an existing bucket — accesses data). Data events are not logged by default because they can be extremely high-volume (billions of S3 requests per day for a busy application) and cost $0.10/100K events.
</details>

4. **An AWS Config rule marks an EC2 instance as NON_COMPLIANT. Does this mean the instance will be stopped or terminated?**

<details><summary>Answer</summary>
No. AWS Config rules are evaluative, not preventive. A NON_COMPLIANT result means Config detected that the resource does not meet the rule's criteria — it records this finding and can trigger an EventBridge event or Security Hub finding. Config does not automatically remediate, modify, stop, or terminate resources unless you explicitly configure a remediation action (an SSM Automation document) linked to the rule, and even then, remediations are either manually triggered or set to auto-remediate (not default). Config rules detect problems; SCPs and IAM permissions prevent them.
</details>

5. **What is the CloudTrail Insights feature and what does it detect?**

<details><summary>Answer</summary>
CloudTrail Insights uses machine learning to analyze the API call patterns in your CloudTrail logs and detect unusual activity — specifically, unusual volumes of API calls or error rates. For example, if `ec2:RunInstances` is normally called 10 times per hour and suddenly spikes to 500 calls, CloudTrail Insights generates an event. It is not enabled by default and costs $0.35/100K events analyzed. It is useful for detecting credential compromise (unusual API activity from a compromised IAM role) but slower than GuardDuty for real-time threat detection.
</details>

6. **What is Security Hub's FSBP standard, and how does the score work?**

<details><summary>Answer</summary>
FSBP (AWS Foundational Security Best Practices) is a set of security controls maintained by AWS that covers IAM, S3, EC2, CloudTrail, Config, and other services. Each control is a specific configuration check (similar to a Config rule). Security Hub calculates a score from 0–100: score = (number of passed controls / total applicable controls) × 100. A score of 100 means all applicable controls pass. Each control is weighted equally. The score is per-account and per-region; in an Organization, Security Hub can roll up scores to the management account.
</details>

7. **A CloudTrail log record has `userIdentity.type: "AssumedRole"` and `userIdentity.sessionContext.sessionIssuer.arn: "arn:aws:iam::123:role/orders-api-role"`. What does this tell you?**

<details><summary>Answer</summary>
The API call was made by temporary credentials obtained by assuming the IAM role `orders-api-role` in account 123. This is typically an EC2 instance or Lambda function that uses an instance profile or execution role. The `sessionIssuer.arn` is the role that was assumed; the `arn` in `userIdentity.arn` will be the specific role session ARN (e.g., `arn:aws:sts::123:assumed-role/orders-api-role/session-name`). Correlating the session name with application logs identifies the specific instance or function invocation.
</details>

8. **Why is enabling a multi-region CloudTrail trail important for IAM-related events?**

<details><summary>Answer</summary>
IAM is a global service, but its API calls are logged in us-east-1 (the region where IAM API calls are routed, even when you are working in another region). Similarly, STS, CloudFront, and AWS Organizations calls are logged in us-east-1. A single-region trail in ap-south-1 would miss all IAM API calls (CreateRole, AttachRolePolicy, etc.) because those events are recorded in us-east-1. A multi-region trail (`--is-multi-region-trail`) automatically captures events in all regions, including global services, ensuring no audit gaps.
</details>

## 12. Practical assignment

1. Verify that the CloudTrail multi-region trail from LAB04 is active and logging
2. Create two AWS Config rules: `s3-bucket-public-access-prohibited` and `ec2-imdsv2-check`
3. Wait 10 minutes for Config to evaluate all resources and report compliance
4. Identify any NON_COMPLIANT resources and explain how you would remediate them
5. Find the last five `StopInstances` events in CloudTrail and identify the principal who called them

## 13. Lesson summary

- CloudTrail logs every AWS API call; management events are free and enabled by default; data events (S3, Lambda) must be explicitly enabled
- Enable log file validation to detect log tampering; use multi-region trails to capture global service events (IAM, STS)
- AWS Config evaluates resource configurations against rules; NON_COMPLIANT is a detection, not a prevention — combine with SCPs for enforcement
- Security Hub aggregates findings from GuardDuty, Config, IAM Access Analyzer, Macie, and Inspector with a unified FSBP compliance score
- CloudTrail records who called what API, when, from where — essential for incident investigation and compliance audits

## 14. Further learning

- [CloudTrail User Guide](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/) — Event types, log file validation, Athena integration
- [AWS Config Managed Rules](https://docs.aws.amazon.com/config/latest/developerguide/managed-rules-by-aws-config.html) — Full list of 270+ pre-built rules
- [AWS Security Hub](https://docs.aws.amazon.com/securityhub/latest/userguide/) — FSBP standard, findings format (ASFF), cross-account aggregation
- [Querying CloudTrail with Athena](https://docs.aws.amazon.com/athena/latest/ug/cloudtrail-logs.html) — Creating the Athena table from the S3 bucket
- [AWS Config Conformance Packs](https://docs.aws.amazon.com/config/latest/developerguide/conformance-packs.html) — CIS, PCI DSS, NIST sample packs
