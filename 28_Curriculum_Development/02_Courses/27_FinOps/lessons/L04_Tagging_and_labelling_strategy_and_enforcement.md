---
id: C27-L04
title: "Tagging and labelling strategy and enforcement"
course: C27
module: C27-M2
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 110
---

## 1. Lesson introduction

Tags are the backbone of cloud cost allocation. Without them, billing data cannot be linked to teams, services, or environments. With consistent tags, every cost question becomes answerable: Which team owns this instance? Which service caused this cost spike? How much does running the production orders-api cost per month? This lesson defines a tag taxonomy, implements it in Terraform, and enforces it through policy-as-code.

## 2. Prerequisites

- C27-L03: A FOCUS cost data pipeline and dashboard
- Familiarity with Terraform HCL
- Basic understanding of cloud IAM policies

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a tag taxonomy that supports cost allocation, operational queries, and automation
2. Implement mandatory tags as Terraform default tags and module variables
3. Enforce tag compliance using AWS Service Control Policies (SCPs) or Azure Policy
4. Measure and report tag coverage using billing data

## 4. Conceptual explanation

### Why tagging fails without a strategy

The common failure mode:
- Engineers tag resources inconsistently: `Team`, `team`, `TEAM`, `Owner`, `owner`
- Some resources are tagged; others are not
- Tags are applied at creation but not maintained (team dissolved, service renamed)
- Billing data has 50+ distinct values for `team` because there was no agreed taxonomy

Tags must be:
1. **Mandatory** — cannot create a resource without required tags
2. **Standardised** — agreed key names, lowercase, no spaces
3. **Maintained** — updated when teams or services change

### The Brewbase tag taxonomy

Minimal required tags (all resources must have these):

| Tag key | Required | Values | Example |
|---|---|---|---|
| `team` | Yes | Known team names | `platform`, `orders`, `payments`, `analytics` |
| `environment` | Yes | `production`, `staging`, `development`, `shared` | `production` |
| `service` | Yes | Known service names | `orders-api`, `payment-service`, `menu-db` |
| `cost-centre` | Yes | Finance codes | `CC-ENG-001`, `CC-ENG-002` |

Optional recommended tags:

| Tag key | Purpose | Values |
|---|---|---|
| `created-by` | Audit / accountability | `terraform`, `engineer-email` |
| `expires-on` | Automated cleanup | ISO date: `2026-12-31` |
| `backup-schedule` | Operations | `daily`, `weekly`, `none` |
| `criticality` | Incident priority | `critical`, `high`, `medium`, `low` |

**Tag naming conventions:**
- Always lowercase
- Hyphenated, not underscored or CamelCase (`cost-centre` not `CostCentre`)
- No spaces
- Maximum 63 characters (AWS/Azure/GCP all support this)

### Implementing mandatory tags in Terraform

**Default provider tags (AWS):**

```hcl
# provider.tf
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# Default tags applied to every resource created by this provider block
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      team        = var.team
      environment = var.environment
      service     = var.service
      cost-centre = var.cost_centre
      created-by  = "terraform"
    }
  }
}
```

```hcl
# variables.tf
variable "team" {
  description = "Team that owns this resource"
  type        = string

  validation {
    condition     = contains(["platform", "orders", "payments", "analytics", "shared"], var.team)
    error_message = "team must be one of: platform, orders, payments, analytics, shared"
  }
}

variable "environment" {
  description = "Deployment environment"
  type        = string

  validation {
    condition     = contains(["production", "staging", "development", "shared"], var.environment)
    error_message = "environment must be one of: production, staging, development, shared"
  }
}

variable "service" {
  description = "Service name that owns this resource"
  type        = string
}

variable "cost_centre" {
  description = "Finance cost centre code"
  type        = string

  validation {
    condition     = can(regex("^CC-[A-Z]+-[0-9]{3}$", var.cost_centre))
    error_message = "cost-centre must match CC-DEPT-NNN format (e.g., CC-ENG-001)"
  }
}
```

**Taggable resource module with tag inheritance:**

```hcl
# modules/tagged-ec2/main.tf
variable "additional_tags" {
  description = "Additional tags to merge with default tags"
  type        = map(string)
  default     = {}
}

variable "expires_on" {
  description = "ISO date when this resource should be cleaned up. Required for non-production resources."
  type        = string
  default     = null
}

resource "aws_instance" "this" {
  ami           = var.ami_id
  instance_type = var.instance_type

  tags = merge(
    var.additional_tags,
    var.expires_on != null ? { "expires-on" = var.expires_on } : {}
  )
  # Provider default_tags are automatically applied on top of these
}
```

### AWS Service Control Policy: deny untagged resource creation

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DenyEC2WithoutRequiredTags",
      "Effect": "Deny",
      "Action": [
        "ec2:RunInstances"
      ],
      "Resource": [
        "arn:aws:ec2:*:*:instance/*"
      ],
      "Condition": {
        "Null": {
          "aws:RequestTag/team": "true"
        }
      }
    },
    {
      "Sid": "DenyS3WithoutRequiredTags",
      "Effect": "Deny",
      "Action": [
        "s3:CreateBucket"
      ],
      "Resource": "*",
      "Condition": {
        "Null": {
          "aws:RequestTag/team": "true"
        }
      }
    },
    {
      "Sid": "DenyRDSWithoutRequiredTags",
      "Effect": "Deny",
      "Action": [
        "rds:CreateDBInstance",
        "rds:CreateDBCluster"
      ],
      "Resource": "*",
      "Condition": {
        "StringNotEquals": {
          "aws:RequestTag/environment": [
            "production",
            "staging",
            "development",
            "shared"
          ]
        }
      }
    }
  ]
}
```

### Azure Policy: require tags on resource groups

```json
{
  "mode": "All",
  "policyRule": {
    "if": {
      "allOf": [
        {
          "field": "type",
          "equals": "Microsoft.Resources/resourceGroups"
        },
        {
          "anyOf": [
            {
              "field": "tags['team']",
              "exists": false
            },
            {
              "field": "tags['environment']",
              "exists": false
            }
          ]
        }
      ]
    },
    "then": {
      "effect": "deny"
    }
  }
}
```

### Kubernetes: label strategy

Kubernetes uses labels (not tags) for cost allocation. OpenCost and other tools read these labels.

```yaml
# Required labels for all Deployments, StatefulSets, DaemonSets
metadata:
  labels:
    app.kubernetes.io/name: "orders-api"
    app.kubernetes.io/part-of: "orders"       # service name
    app.kubernetes.io/managed-by: "terraform"
    team: "orders"
    environment: "production"
    cost-centre: "CC-ENG-001"
```

Enforce with an OPA/Gatekeeper ConstraintTemplate:

```yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: requirelabels
spec:
  crd:
    spec:
      names:
        kind: RequireLabels
      validation:
        openAPIV3Schema:
          type: object
          properties:
            labels:
              type: array
              items: {type: string}
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package requirelabels
        violation[{"msg": msg}] {
          provided := {label | input.review.object.metadata.labels[label]}
          required := {label | label := input.parameters.labels[_]}
          missing := required - provided
          count(missing) > 0
          msg := sprintf("Missing required labels: %v", [missing])
        }
---
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: RequireLabels
metadata:
  name: require-brewbase-labels
spec:
  match:
    kinds:
      - apiGroups: ["apps"]
        kinds: ["Deployment", "StatefulSet", "DaemonSet"]
  parameters:
    labels: ["team", "environment", "cost-centre"]
```

### Measuring tag coverage

```python
import duckdb

conn = duckdb.connect()

# Tag coverage report: % of cost with each required tag
result = conn.execute("""
    SELECT
        COUNT(*) AS total_line_items,
        SUM(EffectiveCost) AS total_cost,

        -- team tag coverage
        ROUND(
            SUM(CASE WHEN Tags_team IS NOT NULL THEN EffectiveCost ELSE 0 END) /
            SUM(EffectiveCost) * 100, 1
        ) AS team_tagged_pct,

        -- environment tag coverage
        ROUND(
            SUM(CASE WHEN Tags_environment IS NOT NULL THEN EffectiveCost ELSE 0 END) /
            SUM(EffectiveCost) * 100, 1
        ) AS env_tagged_pct,

        -- service tag coverage
        ROUND(
            SUM(CASE WHEN Tags_service IS NOT NULL THEN EffectiveCost ELSE 0 END) /
            SUM(EffectiveCost) * 100, 1
        ) AS service_tagged_pct,

        -- fully tagged (all three required tags present)
        ROUND(
            SUM(CASE
                WHEN Tags_team IS NOT NULL
                 AND Tags_environment IS NOT NULL
                 AND Tags_service IS NOT NULL
                THEN EffectiveCost ELSE 0
            END) / SUM(EffectiveCost) * 100, 1
        ) AS fully_tagged_pct

    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
""").df()

print(result)
```

## 5. Architecture and working principles

```mermaid
graph TD
    TF["Terraform\n(default_tags)"]
    SCP["AWS SCP /\nAzure Policy"]
    K8S_GATE["OPA Gatekeeper\n(Kubernetes labels)"]
    FOCUS_EXPORT["FOCUS billing export"]
    COVERAGE["Tag coverage report\n(DuckDB query)"]
    REVIEW["Weekly FinOps review\n(tag debt backlog)"]

    TF -->|"applies default tags"| RESOURCES["Cloud Resources"]
    SCP -->|"denies untagged creates"| RESOURCES
    K8S_GATE -->|"denies unlabelled workloads"| RESOURCES
    RESOURCES -->|"tags appear in billing"| FOCUS_EXPORT
    FOCUS_EXPORT --> COVERAGE
    COVERAGE -->|"reports < 95%"| REVIEW

    style SCP fill:#c62828,color:#fff
    style COVERAGE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Shopify's tag automation:** Shopify's FinOps team mandates 100% tag coverage. For legacy resources created before tagging was enforced, they run a weekly tagging bot that infers tags from resource names, IAM roles, and VPC associations. Any resource the bot cannot tag with high confidence generates a Jira ticket assigned to the owner team. Untagged resources older than 30 days are automatically stopped (not deleted) with a notification to the inferred owner.

**Brewbase's tag debt reduction:** When Brewbase first ran the tag coverage query, 34% of cost was untagged (see L02). The engineering leads created a "tag debt" Jira epic. Each team received a list of their untagged resources (inferred by VPC, security group membership, and resource names). Over 8 weeks, tag coverage reached 94%. The remaining 6% — legacy EBS snapshots and orphaned AMIs from before Terraform adoption — required manual investigation. A preventive SCP was added to block future untagged resource creation.

## 7. Knowledge check

1. AWS Service Control Policies are used for tag enforcement because:

   a) SCPs are the only IAM mechanism that supports tag conditions
   b) SCPs apply at the AWS Organizations level and affect all accounts in the organisation simultaneously — a single SCP that denies `ec2:RunInstances` without the `team` tag prevents all engineers across all accounts from creating untagged instances; IAM policies at the account or user level can be circumvented (an IAM admin can modify their own policy); SCPs cannot be overridden by any IAM entity inside the account, including the account root; this makes them the correct enforcement layer for organisation-wide tag requirements
   c) IAM policies cannot reference tag conditions; only SCPs support them
   d) SCPs are required by the AWS Billing console to show per-team cost breakdowns

2. Terraform `provider default_tags` is preferred over tagging each resource individually because:

   a) Some AWS resource types do not support the `tags` argument; only provider-level tags work for them
   b) Without provider default_tags, every Terraform resource block must include an explicit `tags` block; a module with 50 resources requires 50 separate tag definitions; engineers forget or inconsistently apply them; provider default_tags apply to every AWS resource created by that provider block automatically without any per-resource configuration; engineers can still add resource-specific tags (which merge with the defaults); the defaults are defined once in `provider.tf` and validated in `variables.tf`, ensuring consistency across the entire module
   c) Terraform provider default_tags override per-resource tags, ensuring consistency
   d) AWS requires provider-level tagging for the tags to appear in CUR exports

3. The "fully tagged percentage" metric (all required tags present) is more useful than per-tag coverage because:

   a) Cloud providers only export billing data for fully tagged resources
   b) A resource with `team` and `environment` tags but no `service` tag cannot be fully allocated; the allocation query must split the cost between known and unknown service owners; the "fully tagged" percentage measures how much cost can be unambiguously allocated to a team-environment-service combination — which is the only combination that makes showback and chargeback actionable; a resource with 2 out of 3 required tags is still unallocated; teams often achieve 95% per-tag coverage while only 80% of resources have all three required tags (the 15% gap is resources with partial tags)
   c) AWS billing reports only show costs for resources with all required tags
   d) Fully tagged resources receive a discount on AWS billing under the Enterprise Discount Program

4. The OPA/Gatekeeper ConstraintTemplate enforces Kubernetes labels because:

   a) Kubernetes RBAC cannot restrict which labels are applied to workloads
   b) Kubernetes admission control runs before every resource creation or update; Gatekeeper's OPA webhook intercepts the admission request and evaluates the Rego policy; if required labels are missing, the admission is denied with an error message listing the missing labels; this prevents unlabelled Deployments from being created even by engineers with cluster-admin privileges; without admission control, label requirements are advisory (documented but not enforced); with Gatekeeper, they are structural — the cluster refuses to create non-compliant workloads
   c) OPA Gatekeeper automatically applies missing labels to Deployments
   d) Kubernetes labels are required by OpenCost; without Gatekeeper, OpenCost cannot allocate costs

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Design a complete tag taxonomy for Brewbase with five required tags and three optional tags. For each tag, define: key name (lowercase, hyphenated), allowed values, who is responsible for setting it, and what automation breaks if it is missing.
2. Write a Terraform module that creates an EKS cluster with all required Brewbase tags enforced through `validation` blocks. Add a check that rejects `environment = "production"` if `var.disable_delete_protection` is true (a production cluster should never have delete protection disabled).
3. Write a Cloud Custodian policy (see L19 for Cloud Custodian) that: (a) finds all S3 buckets missing the `team` tag; (b) sends a notification to the `finops-alerts` Slack channel with the bucket ARN and creation date; (c) adds an `auto-delete-after` tag set to 30 days from now. Research the Cloud Custodian S3 resource actions to find the correct action names.

## 9. Lesson summary

Tags and labels are the foundation of cloud cost allocation — without them, billing data cannot be linked to teams, services, or environments. A tag taxonomy defines required keys (team, environment, service, cost-centre), allowed values, and naming conventions (lowercase, hyphenated). Terraform `provider default_tags` applies tags consistently to every resource in a module. AWS Service Control Policies and Azure Policy enforce tag requirements at resource creation time, preventing untagged resources from being created. OPA/Gatekeeper enforces Kubernetes label requirements at admission time. Tag coverage (% of cost with all required tags) is the primary health metric — target 95%+ and treat the gap as engineering debt.

## 10. Further learning

- [AWS SCP tag enforcement patterns](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps_examples_tagging.html)
- [Terraform AWS provider default_tags](https://registry.terraform.io/providers/hashicorp/aws/latest/docs#default_tags)
- [OPA Gatekeeper documentation](https://open-policy-agent.github.io/gatekeeper/)
- [Cloud Custodian documentation](https://cloudcustodian.io/docs/)
