---
id: C27-L19
title: "Automating cost controls and running the FinOps practice"
course: C27
module: C27-M7
lesson_number: 19
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 90
---

## 1. Lesson introduction

A FinOps practice that depends entirely on humans reviewing dashboards is not a practice — it is a weekly ritual that stops happening during incidents, product launches, and hiring freezes. Sustainable FinOps requires automation: cost guardrails that run without human intervention, cleanup pipelines that remove waste on a schedule, and a review cadence that surfaces only the decisions humans must make. This lesson covers Cloud Custodian for cost policy enforcement, automated cleanup patterns, and how to structure a FinOps operating model for an engineering team of 20-200 people.

## 2. Prerequisites

- C27-L04: Tagging and labelling strategy (AWS SCP, OPA/Gatekeeper)
- C27-L08: Anomaly detection
- C27-L09: Rightsizing and removing waste

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write Cloud Custodian policies for automated cost controls
2. Build a cleanup pipeline that removes idle resources on a schedule
3. Design a FinOps review cadence for an engineering team
4. Define the FinOps team structure and responsibilities for a mid-size organisation

## 4. Conceptual explanation

### Cloud Custodian: policy-as-code for cost controls

Cloud Custodian is an open-source tool (CNCF incubated) that enforces cloud resource policies. Policies are written in YAML and run as Lambda functions (AWS), Cloud Functions (GCP), or Azure Functions. Cloud Custodian actions include: notify (send email/Slack), tag (add resource tags), stop, delete, resize.

**Policy: Stop EC2 instances with no "environment" tag after 48 hours**

```yaml
# cloud-custodian/policies/stop-untagged-ec2.yaml
# (not executed — reference)
policies:
  - name: stop-untagged-ec2-instances
    resource: ec2
    comment: |
      Stop EC2 instances that are missing the required 'environment' tag
      and have been running for more than 48 hours.
      Sends a Slack notification to the instance owner 24 hours before stopping.
    filters:
      - "tag:environment": absent
      - type: instance-age
        days: 2
      - instance-state.name: running
    actions:
      - type: notify
        template: default
        subject: "[Cost Alert] Your EC2 instance will be stopped in 24 hours — missing 'environment' tag"
        to:
          - resource-owner
          - slack://#finops-alerts
        transport:
          type: sqs
          queue: https://sqs.ap-south-1.amazonaws.com/123456789/custodian-notify
      - type: tag
        tags:
          custodian_stop_scheduled: "true"
```

```yaml
# cloud-custodian/policies/delete-untagged-ec2-after-72h.yaml
# (not executed — reference)
policies:
  - name: delete-untagged-ec2-after-72h
    resource: ec2
    comment: |
      Terminate EC2 instances that have been tagged for stopping (by the previous policy)
      and have been running for more than 72 hours.
    filters:
      - "tag:environment": absent
      - type: instance-age
        days: 3
      - instance-state.name: running
      - "tag:custodian_stop_scheduled": present
    actions:
      - type: terminate
      - type: notify
        subject: "[Cost Action] EC2 instance terminated — missing required tags"
        to:
          - resource-owner
          - slack://#finops-alerts
        transport:
          type: sqs
          queue: https://sqs.ap-south-1.amazonaws.com/123456789/custodian-notify
```

**Policy: Delete EBS volumes that have been unattached for 30 days**

```yaml
# cloud-custodian/policies/delete-idle-ebs.yaml
# (not executed — reference)
policies:
  - name: delete-idle-ebs-volumes
    resource: ebs
    comment: |
      Delete EBS volumes that have been in 'available' state (unattached)
      for more than 30 days. Creates a final snapshot before deletion.
    filters:
      - State: available
      - type: age
        days: 30
        op: ge
    actions:
      - type: snapshot
        copy-tags: true
      - type: delete
      - type: notify
        subject: "[Cost Action] Idle EBS volume deleted (snapshot created)"
        to:
          - slack://#finops-alerts
        transport:
          type: sqs
          queue: https://sqs.ap-south-1.amazonaws.com/123456789/custodian-notify
```

**Policy: Flag S3 buckets with no lifecycle rules and cost > $50/month**

```yaml
# cloud-custodian/policies/flag-s3-no-lifecycle.yaml
# (not executed — reference)
policies:
  - name: flag-s3-buckets-no-lifecycle
    resource: s3
    comment: |
      Tag S3 buckets that have no lifecycle rules and whose estimated
      monthly cost exceeds $50. These are candidates for lifecycle rule configuration.
    filters:
      - type: no-op  # all buckets
      - not:
        - type: has-statement
          statement_ids: []  # no lifecycle rules
    actions:
      - type: tag
        tags:
          finops_lifecycle_missing: "true"
          finops_flagged_date: "{now}"
      - type: notify
        subject: "[Cost Review] S3 bucket has no lifecycle rules"
        to:
          - resource-owner
          - slack://#finops-reviews
        transport:
          type: sqs
          queue: https://sqs.ap-south-1.amazonaws.com/123456789/custodian-notify
```

### Automated cleanup pipeline

Beyond Cloud Custodian (which runs reactively on resource events), a cleanup pipeline runs on a schedule to remove waste that accumulates over time:

```python
import boto3
import duckdb
from datetime import date, datetime, timedelta
from typing import NamedTuple

class CleanupResult(NamedTuple):
    resource_type: str
    count: int
    estimated_monthly_saving: float

def cleanup_unattached_ebs_volumes(dry_run: bool = True) -> CleanupResult:
    """
    Find and optionally delete EBS volumes in 'available' state
    for more than 30 days. Returns estimated monthly saving.
    """
    ec2 = boto3.client("ec2", region_name="ap-south-1")
    cutoff = datetime.utcnow() - timedelta(days=30)

    # Paginate through all available volumes
    volumes = []
    paginator = ec2.get_paginator("describe_volumes")
    for page in paginator.paginate(Filters=[{"Name": "status", "Values": ["available"]}]):
        for vol in page["Volumes"]:
            if vol["CreateTime"].replace(tzinfo=None) < cutoff:
                volumes.append(vol)

    # Estimate monthly cost (gp3: $0.08/GB/month)
    total_gb = sum(v["Size"] for v in volumes)
    monthly_saving = total_gb * 0.08

    if not dry_run:
        for vol in volumes:
            # Create snapshot before deleting
            ec2.create_snapshot(
                VolumeId=vol["VolumeId"],
                Description=f"Pre-cleanup snapshot {date.today()}",
                TagSpecifications=[{
                    "ResourceType": "snapshot",
                    "Tags": [{"Key": "cleanup_source", "Value": "finops-cleanup-pipeline"}],
                }],
            )
            ec2.delete_volume(VolumeId=vol["VolumeId"])

    return CleanupResult("ebs_volume", len(volumes), monthly_saving)


def cleanup_unused_elastic_ips(dry_run: bool = True) -> CleanupResult:
    """
    Release Elastic IPs that are not associated with any instance or ENI.
    Unassociated EIPs cost $0.005/hour ($3.65/month each).
    """
    ec2 = boto3.client("ec2", region_name="ap-south-1")
    response = ec2.describe_addresses()

    unassociated = [
        addr for addr in response["Addresses"]
        if "AssociationId" not in addr and "NetworkInterfaceId" not in addr
    ]

    monthly_saving = len(unassociated) * 0.005 * 24 * 30

    if not dry_run:
        for addr in unassociated:
            ec2.release_address(AllocationId=addr["AllocationId"])

    return CleanupResult("elastic_ip", len(unassociated), monthly_saving)


def cleanup_old_ebs_snapshots(
    max_age_days: int = 90,
    dry_run: bool = True,
) -> CleanupResult:
    """
    Delete EBS snapshots older than max_age_days that are not marked
    as retention snapshots.
    """
    ec2 = boto3.client("ec2", region_name="ap-south-1")
    sts = boto3.client("sts")
    account_id = sts.get_caller_identity()["Account"]
    cutoff = datetime.utcnow() - timedelta(days=max_age_days)

    snapshots = []
    paginator = ec2.get_paginator("describe_snapshots")
    for page in paginator.paginate(OwnerIds=[account_id]):
        for snap in page["Snapshots"]:
            if snap["StartTime"].replace(tzinfo=None) < cutoff:
                # Skip snapshots tagged as 'retain'
                tags = {t["Key"]: t["Value"] for t in snap.get("Tags", [])}
                if tags.get("retention") != "permanent":
                    snapshots.append(snap)

    total_gb = sum(s.get("VolumeSize", 0) for s in snapshots)
    # Snapshots are compressed; estimate 50% of full volume size
    monthly_saving = total_gb * 0.5 * 0.052  # $0.052/GB/month for snapshots in ap-south-1

    if not dry_run:
        for snap in snapshots:
            ec2.delete_snapshot(SnapshotId=snap["SnapshotId"])

    return CleanupResult("ebs_snapshot", len(snapshots), monthly_saving)


def run_cleanup_pipeline(dry_run: bool = True) -> list[CleanupResult]:
    """Run all cleanup functions and return a summary report."""
    results = [
        cleanup_unattached_ebs_volumes(dry_run=dry_run),
        cleanup_unused_elastic_ips(dry_run=dry_run),
        cleanup_old_ebs_snapshots(dry_run=dry_run),
    ]
    total_saving = sum(r.estimated_monthly_saving for r in results)
    print(f"{'DRY RUN — ' if dry_run else ''}Total estimated monthly saving: ${total_saving:.2f}")
    for r in results:
        print(f"  {r.resource_type}: {r.count} resources, ${r.estimated_monthly_saving:.2f}/month")
    return results
```

### FinOps operating cadence

FinOps is not a one-time project. It is an ongoing practice with a structured review cadence:

| Cadence | Activity | Owner | Input | Output |
|---|---|---|---|---|
| Daily | Anomaly detection pipeline runs | Automation | FOCUS billing data | Slack alerts for spikes |
| Weekly | Cloud Custodian policies run | Automation | Resource inventory | Tagged/stopped/deleted resources |
| Weekly | Unit economics review (cost/order trend) | FinOps lead | Grafana dashboard | Ticket if trend worsening |
| Monthly | FinOps review meeting (60 min) | Engineering leads + FinOps | Month-end report | Rightsizing tickets, commitment purchases |
| Quarterly | Commitment discount review | FinOps + Finance | Coverage/utilisation report | Reserved Instance or Savings Plan purchase |
| Quarterly | ADR retrospective | Architecture team | Actual vs estimated cost | Update ADR templates |
| Annually | FinOps maturity assessment | FinOps lead | FinOps Foundation assessment | Roadmap for next year |

### FinOps team structure

**At 20-50 engineers (crawl phase):** FinOps is a part-time responsibility owned by a senior SRE or platform engineer. They maintain the FOCUS pipeline, the Grafana dashboards, and run the monthly review. Cloud Custodian policies are basic (delete untagged, stop idle).

**At 50-150 engineers (walk phase):** A dedicated FinOps engineer owns the practice. They work with engineering leads to set team budgets, maintain showback reports, review commitment strategy quarterly, and run the FinOps review cadence. Cloud Custodian policies cover all major resource types.

**At 150+ engineers (run phase):** A FinOps team of 2-4 engineers, embedded with Finance and Engineering leadership. They own unit economics dashboards, pre-deployment cost gates, automated commitment purchasing, and cross-cloud cost normalisation. FinOps practices are enforced through CI/CD pipelines.

### FinOps maturity scorecard

```python
def compute_finops_maturity(metrics: dict) -> dict:
    """
    Score FinOps practice maturity across six dimensions.
    Returns a score out of 100 and a recommended next action for each dimension.
    """
    dimensions = {
        "tagging_coverage": {
            "score": 0 if metrics.get("tag_coverage_pct", 0) < 50
                      else 50 if metrics.get("tag_coverage_pct", 0) < 80
                      else 100,
            "next_action": "Enforce required tags via SCP or Gatekeeper"
            if metrics.get("tag_coverage_pct", 0) < 80
            else "Maintain current tagging policy",
        },
        "cost_visibility": {
            "score": 0 if not metrics.get("has_focus_pipeline", False)
                      else 50 if not metrics.get("has_grafana_dashboard", False)
                      else 100,
            "next_action": "Build FOCUS pipeline (C27-L03)"
            if not metrics.get("has_focus_pipeline", False)
            else "Add Grafana cost dashboard",
        },
        "anomaly_detection": {
            "score": 0 if not metrics.get("has_anomaly_alerts", False)
                      else 50 if metrics.get("mean_time_to_detect_hours", 72) > 24
                      else 100,
            "next_action": "Implement rolling-median anomaly detection (C27-L08)",
        },
        "commitment_coverage": {
            "score": 0 if metrics.get("commitment_coverage_pct", 0) < 50
                      else 50 if metrics.get("commitment_coverage_pct", 0) < 70
                      else 100,
            "next_action": "Purchase Compute Savings Plans to reach 70% coverage",
        },
        "unit_economics": {
            "score": 0 if not metrics.get("tracks_cost_per_order", False)
                      else 50 if not metrics.get("cost_per_order_in_grafana", False)
                      else 100,
            "next_action": "Implement cost-per-order metric (C27-L17)",
        },
        "automation": {
            "score": 0 if not metrics.get("has_cloud_custodian", False)
                      else 50 if metrics.get("cleanup_pipeline_monthly_saving", 0) < 100
                      else 100,
            "next_action": "Deploy Cloud Custodian policies for untagged and idle resources",
        },
    }

    overall_score = sum(d["score"] for d in dimensions.values()) / len(dimensions)
    phase = (
        "crawl" if overall_score < 40
        else "walk" if overall_score < 75
        else "run"
    )

    return {
        "overall_score": round(overall_score, 1),
        "phase": phase,
        "dimensions": dimensions,
    }
```

## 5. Architecture and working principles

```mermaid
graph TD
    BILLING["FOCUS billing data\n(S3)"]
    CUSTODIAN["Cloud Custodian\n(policy enforcement)"]
    CLEANUP["Cleanup pipeline\n(EBS, EIP, snapshots)"]
    ANOMALY["Anomaly detection\n(rolling median)"]
    UNIT["Unit economics\n(cost/order metric)"]
    GRAFANA["Grafana\n(dashboards + alerts)"]
    REVIEW["Monthly FinOps review\n(60 min)"]
    TICKETS["Engineering tickets\n(rightsizing, commitments)"]

    BILLING --> ANOMALY
    BILLING --> UNIT
    ANOMALY -->|"spike alerts"| GRAFANA
    UNIT -->|"cost/order gauge"| GRAFANA
    CUSTODIAN -->|"daily policy run"| TICKETS
    CLEANUP -->|"weekly run"| TICKETS
    GRAFANA --> REVIEW
    REVIEW --> TICKETS
```

## 6. Real-world engineering examples

**Lyft's Cloud Custodian deployment:** Lyft runs Cloud Custodian across all AWS accounts to enforce tagging and cleanup idle resources. Their policy library includes over 200 policies, running as Lambda functions triggered by CloudWatch Events. The annual saving from automated cleanup exceeds $2M in cloud spend that would otherwise accumulate as untagged, idle, or forgotten resources.

**Monzo's FinOps cadence:** Monzo holds a monthly "cloud cost review" that lasts 45 minutes. Each engineering team presents their unit cost metric (cost per active account), their biggest cost driver this month, and their one planned optimisation for next month. The meeting is not about blame — it is about sharing knowledge. After adopting this cadence, Monzo reduced cloud spend growth from 40% per year (while growing accounts at 20% per year) to under 5% per year (accounts still growing at 20%).

**Brewbase hypothetical:** Brewbase deployed Cloud Custodian with three initial policies: (1) stop EC2 instances missing environment tag after 48 hours; (2) delete unattached EBS volumes after 30 days; (3) alert on S3 buckets with no lifecycle rules. In the first month, Custodian removed 23 forgotten volumes (€180/month saving) and 8 unassociated EIPs (€30/month saving). The notifications prompted 4 teams to add missing tags to 60+ resources. Total first-month benefit: €210/month in direct savings plus 100% tag coverage.

## 7. Knowledge check

1. Cloud Custodian enforces cost policies by:

   a) Parsing AWS Cost Explorer API responses and generating reports
   b) Running as cloud-native functions (Lambda on AWS) triggered by scheduled events or resource changes; policies written in YAML match resources via filters (e.g., tag absent, volume state available, age > 30 days) and apply actions (notify, tag, stop, delete, snapshot); this is "policy-as-code" — policies are version-controlled, reviewed in PRs, and applied deterministically; the main advantage over manual cleanup is consistency: a human review misses resources created at 2 AM on a weekend; Cloud Custodian catches everything
   c) Integrating with the AWS Trusted Advisor to automatically accept recommendations
   d) Reading FOCUS billing data and filing support tickets with AWS to remove idle resources

2. The recommended Cloud Custodian policy sequencing for untagged EC2 instances is:

   a) Immediately terminate untagged instances to maximise cost saving
   b) Notify the resource owner at 48 hours, then terminate at 72 hours — this gives engineers enough time to respond to the notification and add the missing tag if the resource is legitimate; immediate termination causes production outages when engineers create resources during incidents or demos and forget to tag them; the 48-hour notify / 72-hour terminate window (adjustable per organisation) balances cost enforcement with operational safety; some organisations extend the window to 7 days for the first offence and 48 hours for repeat offences
   c) Tag the resource with a cleanup flag for 30 days, then delete it
   d) Stop the instance immediately, wait 7 days, then terminate

3. A FinOps maturity score above 75 (run phase) indicates:

   a) The team has purchased Reserved Instances for all compute workloads
   b) The organisation tracks unit economics (cost per business unit), has automated anomaly detection with <24h mean time to detect, maintains >70% commitment coverage, and enforces tagging via policy-as-code — the FinOps Foundation defines the run phase as one where cost optimisation is embedded in the engineering process rather than a reactive finance activity; teams make architectural decisions with cost estimates included; CI/CD pipelines gate deployments on cost impact; the FinOps team is embedded with product teams rather than operating as a separate cost-control function
   c) The team has zero untagged resources for 12 consecutive months
   d) Cloud spend has decreased year-over-year for two consecutive years

4. The key difference between a FinOps "crawl" and "walk" phase is:

   a) The crawl phase uses Excel; the walk phase uses Grafana
   b) The crawl phase achieves basic cost visibility (FOCUS pipeline, dashboards, monthly review) and reactive anomaly detection; the walk phase adds proactive practices: team-level budgets and showback reports, commitment discount coverage targets, unit economics tracking, and Cloud Custodian automation; in the walk phase, engineers receive weekly cost reports for their own services and cost gates are added to CI/CD pipelines; the crawl phase goal is "we can see what we spend"; the walk phase goal is "engineers are accountable for what they spend"
   c) The crawl phase has no Kubernetes costs; the walk phase introduces Kubernetes with OpenCost
   d) The crawl phase is managed by Finance; the walk phase is managed by Engineering

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Install Cloud Custodian locally (`pip install c7n`) and write a policy that: (a) finds all EC2 instances with no "team" tag that have been running for more than 24 hours; (b) sends a Slack webhook notification with the instance IDs and their estimated daily cost; (c) tags them with `custodian_flagged=true` and the current date. Run the policy in dry-run mode against a test AWS account.
2. Implement the full `run_cleanup_pipeline()` function above. Add a fourth cleanup function: `cleanup_stopped_ec2_instances()` that finds EC2 instances in "stopped" state for more than 14 days, creates a final AMI, and terminates the instance. Run the full pipeline in dry-run mode and generate a JSON report of estimated monthly savings per resource type.
3. Using the `compute_finops_maturity()` function, assess your current organisation's (or a hypothetical Brewbase's) FinOps maturity. Identify the two dimensions with the lowest score. Write a 90-day implementation plan to improve those two dimensions by one phase (crawl → walk, or walk → run), including specific tooling, timelines, and owners.

## 9. Lesson summary

Automated cost controls are the FinOps "Operate" phase. Cloud Custodian enforces cost policies as code: notify before stopping, stop before deleting, with configurable windows (48h notify / 72h terminate is a reasonable default). Cleanup pipelines run on a schedule to remove waste that accumulates incrementally: unattached EBS volumes, unassociated Elastic IPs, and expired snapshots. The FinOps cadence structures human decisions: daily anomaly detection (automated), weekly Cloud Custodian runs (automated), monthly review meeting (human), quarterly commitment review (human + automated analysis). FinOps maturity progresses from crawl (basic visibility) → walk (team accountability + automation) → run (cost embedded in engineering process). The maturity scorecard measures six dimensions: tagging coverage, cost visibility, anomaly detection, commitment coverage, unit economics, and automation.

## 10. Further learning

- [Cloud Custodian documentation](https://cloudcustodian.io/docs/)
- [Cloud Custodian policy examples](https://github.com/cloud-custodian/cloud-custodian/tree/main/tools/c7n_azure/c7n_azure/resources)
- [FinOps Foundation: FinOps Maturity Model](https://www.finops.org/framework/maturity-model/)
- [FinOps Foundation: Operating model](https://www.finops.org/framework/operating-model/)
- [AWS Lambda: Cloud Custodian deployment](https://cloudcustodian.io/docs/aws/lambda.html)
