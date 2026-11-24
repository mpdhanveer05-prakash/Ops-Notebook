---
id: C19-L03
title: "Organisation policies, audit logs and governance"
course: C19
module: C19-M1
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 105
---

## 1. Lesson introduction

IAM controls *who* can act. Organisation policies control *what* can be done at all — independent of who is asking. Cloud Audit Logs record *what actually happened*. Together they form the governance layer that separates a secure cloud environment from an ungoverned one. This lesson covers the folder and project structure for Brewbase environments, the organisation policy constraints that prevent common misconfigurations, and the four Cloud Audit Log types that form the evidence trail.

## 2. Prerequisites

- C19-L02 completed: IAM principals, roles, and service accounts
- Access to a Google Cloud organisation (requires a Cloud Identity or Workspace domain) for organisation policy enforcement; if unavailable, the lab provides a constraint simulation exercise
- Familiarity with the concept of policy inheritance (C19-L01)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a folder and project structure for Brewbase's development, staging, and production environments
2. Explain how organisation policy constraints work and identify five guardrails relevant to Brewbase
3. Distinguish Admin Activity, Data Access, System Event, and Policy Denied audit log types and explain their cost implications
4. Enable Data Access logs for Cloud Storage and find them in Logs Explorer
5. Explain the difference between Resource Manager tags (policy) and labels (billing) and when to use each

## 4. Conceptual explanation

### Folder and project structure for Brewbase

In an organisation, **folders** group projects by environment or team. A common Brewbase structure:

```
Organisation: example.com
  └── Folder: Brewbase
        ├── Folder: dev
        │     └── Project: brewbase-dev-network
        │     └── Project: brewbase-dev-app
        ├── Folder: staging
        │     └── Project: brewbase-staging
        └── Folder: prod
              └── Project: brewbase-prod
```

One project per module in this course simulates the same isolation principle — each lab project is a production-equivalent unit of isolation, not a catch-all workspace.

### Organisation policy constraints

An **organisation policy constraint** restricts what actions principals can take regardless of their IAM permissions. Constraints can be:

- **Boolean** — enabled or disabled (e.g. `constraints/iam.disableServiceAccountKeyCreation`)
- **List** — allowed or denied values (e.g. `constraints/compute.restrictCloudArmor`)
- **Custom** — authored in Common Expression Language (CEL)

Policies inherit downward. A constraint enforced at the organisation level applies to all folders, projects, and resources below it. A project-level policy can only be more restrictive than its parent — it cannot remove a constraint enforced above.

**Five guardrails relevant to Brewbase:**

| Constraint | What it prevents |
|---|---|
| `constraints/compute.vmExternalIpAccess` | VMs with external (public) IP addresses |
| `constraints/iam.disableServiceAccountKeyCreation` | Downloaded SA JSON keys |
| `constraints/storage.uniformBucketLevelAccess` | ACL-based bucket access (forces IAM-only) |
| `constraints/storage.publicAccessPrevention` | Public bucket access |
| `constraints/gcp.resourceLocations` | Resources created outside allowed regions |

### Cloud Audit Log types

Google Cloud records four types of audit events:

| Log type | What it records | Enabled by default? | Cost |
|---|---|---|---|
| **Admin Activity** | Resource configuration changes (create, modify, delete, IAM policy changes) | Yes, always | Free |
| **Data Access** | Resource data reads and writes (reading a Cloud Storage object, querying BigQuery) | No — must be enabled per service | Chargeable (logging ingestion rates; verify current pricing) |
| **System Event** | Automated system actions (live migrations, autoscaling) | Yes, always | Free |
| **Policy Denied** | Access denials from VPC Service Controls | Yes, when VPC-SC is active | Free |

Data Access logs can generate enormous volume on busy services. Enable them only for the services that require audit evidence, and consider log exclusions or reduced sampling for high-volume services.

### Resource Manager tags vs labels

| Feature | Tags | Labels |
|---|---|---|
| Managed by | Resource Manager (key-value taxonomy) | Each resource directly |
| Used for | IAM Conditions and organisation policies | Cloud Billing cost attribution |
| Inheritance | Yes — tags on a folder propagate to resources | No |
| Format | Namespaced: `tagKeys/NNNN` / `tagValues/NNNN` | Free-form: `key=value` |
| API | Resource Manager Tags API | Resource-specific metadata API |

Use **labels** for cost attribution (`project=brewbase`, `env=lab`). Use **tags** when you want to enforce org-level policies based on resource attributes.

### Cloud Asset Inventory

Cloud Asset Inventory (CAI) is a snapshot service that lets you search, list, and monitor all resources and their IAM policies across an organisation. Useful for auditing: "which buckets have public access?" or "which VMs have external IPs?"

```bash
gcloud asset search-all-resources \
  --scope="projects/PROJECT_ID" \
  --asset-types="storage.googleapis.com/Bucket" \
  --query="labels.env:lab"
```

## 5. Architecture and working principles

```mermaid
%% Organisation policy and audit log flow
flowchart TD
    REQ[API Request] --> ORG_POLICY{Org policy\nconstraint blocks?}
    ORG_POLICY -- Blocked --> DENIED[Action denied\nPolicy Denied audit log]
    ORG_POLICY -- Allowed --> IAM{IAM: allow\nand deny?}
    IAM -- Denied --> DENIED2[Action denied\nAdmin Activity log if config change]
    IAM -- Allowed --> ACTION[Action taken]
    ACTION --> ADMIN_LOG[Admin Activity log\nif resource change]
    ACTION --> DATA_LOG[Data Access log\nif enabled for service]

    style DENIED fill:#ea4335,color:#fff
    style DENIED2 fill:#ea4335,color:#fff
    style ACTION fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The runaway SA key:** A startup's platform team discovered 42 service account JSON keys across their projects, some downloaded two years earlier by developers who had since left the company. Enabling `constraints/iam.disableServiceAccountKeyCreation` at the organisation level would have prevented this accumulation entirely.

**The compliance audit:** A regulated SaaS company's auditors asked for evidence of who had accessed customer data in Cloud Storage over the past 90 days. Because Data Access logs had not been enabled on the production project, there was no evidence. The company spent three weeks reconstructing partial evidence from application logs and the incident became a compliance finding.

**The region violation:** A developer created a Cloud SQL instance in `europe-west1` for testing, unaware that the company had a data-residency requirement for `us-central1` only. A `constraints/gcp.resourceLocations` policy on the production folder would have blocked the creation and produced a clear error message.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)

# --- Enable Data Access logging for Cloud Storage ---
# First, fetch the existing IAM policy
gcloud projects get-iam-policy "$PROJECT" --format=json > /tmp/policy.json

# Add Data Access audit config for Cloud Storage
# (This requires editing /tmp/policy.json to add the auditConfigs block,
#  or use the Console: IAM & Admin → Audit Logs → Cloud Storage → Data Read + Data Write)

cat > /tmp/audit-patch.json <<'EOF'
{
  "auditConfigs": [
    {
      "service": "storage.googleapis.com",
      "auditLogConfigs": [
        {"logType": "DATA_READ"},
        {"logType": "DATA_WRITE"}
      ]
    }
  ]
}
EOF

# Merge and apply (jq required)
jq -s '.[0] * .[1]' /tmp/policy.json /tmp/audit-patch.json > /tmp/merged-policy.json
gcloud projects set-iam-policy "$PROJECT" /tmp/merged-policy.json

# --- Perform Cloud Storage operations to generate logs ---
BUCKET="brewbase-audit-$(date +%s)"
gcloud storage buckets create "gs://$BUCKET" --location=us-central1
echo "test" | gcloud storage cp - "gs://$BUCKET/test.txt"
gcloud storage cat "gs://$BUCKET/test.txt"   # generates DATA_READ
gcloud storage rm "gs://$BUCKET/test.txt"    # generates DATA_WRITE

# --- Query Data Access logs in Logs Explorer ---
gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Fdata_access\"
   resource.type=\"gcs_bucket\"" \
  --freshness=5m \
  --format="table(timestamp, protoPayload.methodName, protoPayload.authenticationInfo.principalEmail)"

# --- Query Admin Activity logs ---
gcloud logging read \
  "logName=\"projects/$PROJECT/logs/cloudaudit.googleapis.com%2Factivity\"" \
  --freshness=1h \
  --format="table(timestamp, protoPayload.methodName, protoPayload.resourceName)"

# --- Cloud Asset Inventory: list all buckets ---
gcloud asset search-all-resources \
  --scope="projects/$PROJECT" \
  --asset-types="storage.googleapis.com/Bucket" \
  --format="table(name,labels)"

# --- Organisation policy constraints (requires org-level access) ---
# List all constraints available
gcloud resource-manager org-policies list-available-org-policy-constraints \
  --organization=ORG_ID 2>/dev/null | head -20

# Check policy on a project (what is inherited)
gcloud resource-manager org-policies list --project="$PROJECT"

# --- Cleanup ---
gcloud storage buckets delete "gs://$BUCKET"
```

## 8. Hands-on lab

See [labs/LAB03_Guardrails_and_audit_trails_for_Brewbase/README.md](../labs/LAB03_Guardrails_and_audit_trails_for_Brewbase/README.md).

**Goal:** Enable Data Access logs for Cloud Storage, perform reads and writes, find the resulting audit log entries in Logs Explorer, search resources with Cloud Asset Inventory, and document the Brewbase folder design. Learners with an organisation also apply location and SA-key-creation constraints.

**Success criteria:**
- `gcloud logging read` returns at least one Data Access entry showing your principal and `storage.objects.get`
- Cloud Asset Inventory returns the test bucket with its labels
- Written Brewbase folder/project design reviewed against the provided checklist
- (With org) `constraints/iam.disableServiceAccountKeyCreation` enforced; test shows key creation blocked

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Data Access logs not enabled before the lab | No log entries in Logs Explorer | Enable via IAM & Admin → Audit Logs, wait 2-5 minutes, then repeat the operations |
| auditConfigs block incorrectly formatted | `gcloud projects set-iam-policy` fails | Use the Console UI for audit log enablement if JSON editing is error-prone |
| Wrong log filter timestamp | Logs Explorer shows no results | Adjust freshness: `--freshness=1h` or use a wide time range in Console |
| Org policy applied to wrong node | Constraint not effective on target project | Check the full hierarchy with `gcloud resource-manager org-policies list --project=PROJECT` |
| labels vs tags confused | Label applied but policy condition not matching | Tags require the Resource Manager Tags API; labels are only for billing attribution |

## 10. Best practices

1. **Enable Admin Activity logs permanently** — they are free and provide the evidence trail for security incidents and compliance audits.
2. **Enable Data Access logs selectively** — enable them on regulated services (storage of sensitive data) only; apply log exclusions for high-volume low-value events.
3. **Route logs to a separate project** — an aggregated log sink to a dedicated security project prevents the team from modifying or deleting audit evidence.
4. **Apply org policies at the folder level** — environment-specific constraints (e.g. stricter in `prod` than `dev`) belong on folders, not on the organisation root.
5. **Use Cloud Asset Inventory for drift detection** — scheduled exports to BigQuery or Pub/Sub notifications on asset changes detect configuration drift before it becomes an incident.
6. **Archive audit logs to Cloud Storage** — the default log retention is 400 days for Admin Activity; compliance requirements often mandate longer. Set a log sink to a bucket with an Object Lock retention policy.

## 11. Knowledge check

1. Admin Activity logs record:
   a) All reads and writes to Cloud Storage objects
   b) Resource configuration changes such as creating or modifying VMs and updating IAM policies
   c) System-initiated events such as live migrations
   d) BigQuery query results

2. Data Access logs are:
   a) Always enabled and free
   b) Disabled by default and chargeable when enabled
   c) Available only for Compute Engine
   d) Enabled by default and free

3. An organisation policy constraint on a folder:
   a) Applies only to that folder's direct projects, not sub-folders
   b) Can be overridden by any project below it
   c) Applies to all projects and resources within that folder and its descendants
   d) Has no effect unless also applied at the organisation root

4. Resource Manager tags differ from labels because:
   a) Tags cannot be used for cost attribution
   b) Tags support inheritance through the resource hierarchy and can be used in org policies and IAM Conditions
   c) Labels support inheritance through the resource hierarchy
   d) Tags are free-form; labels require a predefined taxonomy

**Answers:** 1-b, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Write a gcloud command that lists all Admin Activity log entries from the last 24 hours that contain `SetIamPolicy` as the method name, returning the timestamp, principal email, and resource name.
2. Create a log sink from the lab project to a Cloud Storage bucket in a second project (simulating a separate security project). Verify that a Storage Data Write event appears in the sink bucket within 10 minutes.
3. Design a tag taxonomy for Brewbase: define the keys and values for environment, data classification, and cost centre. Document which Google Cloud resource types support tags.

## 13. Lesson summary

Organisation policies restrict what can be done in a project independently of IAM permissions, applying constraints through the resource hierarchy from organisation to resource. The five highest-value guardrails for Brewbase prevent external IPs on VMs, block SA key creation, enforce uniform bucket access, prevent public storage access, and restrict resource locations. Cloud Audit Logs record Admin Activity (always, free), Data Access (opt-in, chargeable), System Events (always, free), and Policy Denied (when VPC-SC is active, free). Enable Data Access logs only for regulated services. Resource Manager tags support hierarchy inheritance and policy enforcement; labels support billing attribution. Cloud Asset Inventory provides snapshot search across the entire project.

## 14. Further learning

- [Organisation Policy overview](https://cloud.google.com/resource-manager/docs/organization-policy/overview) — constraint types and policy inheritance
- [Cloud Audit Logs overview](https://cloud.google.com/logging/docs/audit) — log types, retention, and pricing
- [Logging ingestion pricing](https://cloud.google.com/stackdriver/pricing) — verify current Data Access log costs before enabling at scale
- [Resource Manager tags](https://cloud.google.com/resource-manager/docs/tags/tags-overview) — tag bindings, inheritance, and policy conditions
- [Cloud Asset Inventory](https://cloud.google.com/asset-inventory/docs/overview) — scheduled exports and change monitoring
