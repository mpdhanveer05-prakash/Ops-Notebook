---
id: C19-L02
title: "IAM: principals, roles, service accounts and deny policies"
course: C19
module: C19-M1
lesson_number: 2
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Google Cloud Identity and Access Management (IAM) answers one question: *who can do what on which resource?* The answer involves four concepts — principals, permissions, roles, and policies — plus two mechanisms that most cloud platforms lack: **deny policies** (which block access before allow policies are evaluated) and **IAM Conditions** (time-bound or resource-scoped grants). This lesson builds a least-privilege IAM setup for the Brewbase team, replaces downloaded service account keys with impersonation, and shows how to predict access decisions with the Policy Troubleshooter.

## 2. Prerequisites

- C19-L01 completed: a billing-linked project and working gcloud
- Familiarity with the concept of access control (C16-L16 recommended)
- A second Google account for testing grants (a free Gmail account works)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify all principal types and choose the correct one for a given scenario
2. Grant predefined roles at the narrowest resource level and explain how IAM policies inherit through the hierarchy
3. Explain the difference between basic, predefined, and custom roles and state why basic roles are avoided in production
4. Create a service account, grant impersonation, and explain why downloaded keys are a last resort
5. Write an IAM deny policy and an IAM Condition and predict their combined effect using Policy Troubleshooter

## 4. Conceptual explanation

### Principals

A **principal** is an identity that can be granted or denied access. Google Cloud supports:

| Principal type | Example | Typical use |
|---|---|---|
| Google Account | `alice@gmail.com` | Individual developer |
| Google Group | `brewbase-devs@example.com` | Team-level grants |
| Service Account | `brewbase-orders@project.iam.gserviceaccount.com` | Workload identity |
| Workload Identity Pool | `principalSet://iam.googleapis.com/projects/…/workloadIdentityPools/…` | CI/CD pipelines, non-Google workloads |
| Allauthenicated users | `allAuthenticatedUsers` | Avoid — grants to all authenticated Google users globally |
| All users | `allUsers` | Avoid — grants to the public internet |
| Domain | `domain:example.com` | All users in a Workspace domain |

### Roles

A **role** is a named collection of **permissions**. Permissions are always of the form `service.resource.verb`, e.g. `storage.objects.get`.

| Role type | Example | Notes |
|---|---|---|
| Basic (primitive) | `roles/owner`, `roles/editor`, `roles/viewer` | Hundreds of permissions; too broad; avoided in production |
| Predefined | `roles/storage.objectAdmin`, `roles/run.developer` | Google-managed, service-specific; prefer these |
| Custom | `projects/my-project/roles/brewbaseOrdersWorker` | Only the exact permissions you define; highest control |

### Allow policies and inheritance

An **allow policy** (also called an IAM policy) is attached to a resource and lists bindings of the form `{role, [principals]}`. Policies stack through the hierarchy:

```
Organisation policy  +  Folder policy  +  Project policy  +  Resource policy  =  Effective permissions
```

A grant at the organisation level is inherited by every folder, project, and resource below it. A grant at the bucket level applies only to that bucket.

### IAM Conditions

An **IAM Condition** restricts when a binding applies. Common condition types:

```python
# Time-limited access (expires 2026-12-31)
request.time < timestamp("2027-01-01T00:00:00Z")

# Resource name prefix (only objects in the images/ path)
resource.name.startsWith("projects/_/buckets/brewbase-images/objects/images/")
```

Conditions are evaluated per-request. If the condition is false, the binding is not applied and the principal must have another binding to gain access.

### Deny policies

**Deny policies** (introduced in 2022) are evaluated **before** allow policies. A deny policy lists `{permission, [denied_principals]}` with an optional exception list. Use cases:

- Prevent project deletion regardless of editor-level grants
- Block service account key creation across all projects
- Restrict who can modify IAM policies themselves

Deny policies do not support role names — they require permission names directly (e.g. `iam.serviceAccounts.delete`).

### Service accounts

A **service account** is a special principal used by workloads (VMs, Cloud Run services, Cloud Build jobs) rather than humans.

**Key management options (least to most privileged):**

1. **Impersonation** (`roles/iam.serviceAccountTokenCreator`) — a human or workload generates short-lived tokens for a SA without ever receiving a key file. Preferred.
2. **Attached SA** — the VM or Cloud Run service runs as the SA and receives credentials automatically from the metadata server. No key management needed.
3. **Downloaded JSON key** — a long-lived credential file. Lost keys are a major security risk. Avoid; use organisation policy `constraints/iam.disableServiceAccountKeyCreation` to enforce this.

## 5. Architecture and working principles

```mermaid
%% C19-D02 — IAM evaluation with deny and allow policies
flowchart TD
    REQ[API Request] --> DENY{Deny policy match?}
    DENY -- Yes --> DENIED[Access DENIED]
    DENY -- No --> ALLOW{Allow policy match\nincluding inherited?}
    ALLOW -- Yes --> COND{IAM Condition\npresent?}
    COND -- Condition true --> GRANTED[Access GRANTED]
    COND -- Condition false --> DENIED
    ALLOW -- No --> DENIED

    style DENIED fill:#ea4335,color:#fff
    style GRANTED fill:#34a853,color:#fff
```

The evaluation order is: **deny policies first**, then **allow policies** (closest resource level first, then inherited). Conditions are evaluated last.

## 6. Real-world engineering examples

**The key-leak incident:** A developer committed a service account JSON key to a public GitHub repository. The key had `roles/owner` on a production project. Within six hours, an attacker had exfiltrated data and run up USD 4,000 in Compute Engine charges. The fix was to delete the key, rotate all secrets, and enforce key-disabling via organisation policy — switching all workloads to attached service accounts or Workload Identity Federation.

**The overly broad grant:** A team granted `roles/editor` to an external contractor's Google account on the production project because "it was easier than figuring out the right roles." The editor role includes `resourcemanager.projects.delete`. The contractor accidentally deleted the project. The 30-day recovery window allowed restoration, but the incident drove adoption of custom roles with explicit, minimal permissions.

**The expired condition:** A contractor was granted `roles/storage.objectViewer` with a time condition expiring at the end of a sprint. After the condition expired, their access was automatically revoked without any manual action — the goal of IAM Conditions.

## 7. Technical demonstration

```bash
# --- Setup ---
PROJECT=$(gcloud config get-value project)
TEST_ACCOUNT="test-user@gmail.com"   # replace with a real second account
BUCKET="brewbase-images-$(date +%s)"

# Create the test bucket
gcloud storage buckets create "gs://$BUCKET" \
  --location=us-central1 \
  --labels="project=brewbase,env=lab,owner=c19-l02"

# --- Grant predefined role at the PROJECT level ---
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="user:$TEST_ACCOUNT" \
  --role="roles/viewer"

# --- Grant narrower role at the BUCKET level only ---
gcloud storage buckets add-iam-policy-binding "gs://$BUCKET" \
  --member="user:$TEST_ACCOUNT" \
  --role="roles/storage.objectAdmin"

# --- Create a service account for the orders workload ---
gcloud iam service-accounts create brewbase-orders \
  --display-name="Brewbase Orders Service" \
  --description="Runs the orders-api workload"

SA_EMAIL="brewbase-orders@$PROJECT.iam.gserviceaccount.com"

# Grant the SA object access on the bucket
gcloud storage buckets add-iam-policy-binding "gs://$BUCKET" \
  --member="serviceAccount:$SA_EMAIL" \
  --role="roles/storage.objectViewer"

# --- Impersonation: let your account generate tokens for the SA ---
gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --member="user:$(gcloud config get-value account)" \
  --role="roles/iam.serviceAccountTokenCreator"

# Test impersonation
gcloud storage ls "gs://$BUCKET" \
  --impersonate-service-account="$SA_EMAIL"

# --- Deny policy: block SA deletion ---
# Deny policies require the Resource Manager API
gcloud services enable cloudresourcemanager.googleapis.com

cat > /tmp/deny-policy.json <<'EOF'
{
  "rules": [
    {
      "denyRule": {
        "deniedPrincipals": ["principalSet://goog/public:all"],
        "deniedPermissions": ["iam.googleapis.com/serviceAccounts.delete"],
        "exceptionPrincipals": [
          "principal://goog/subject/admin@example.com"
        ]
      }
    }
  ]
}
EOF

gcloud iam policies create deny-sa-delete \
  --attachment-point="cloudresourcemanager.googleapis.com/projects/$PROJECT" \
  --policy-file=/tmp/deny-policy.json

# --- IAM Condition: time-limited viewer grant ---
EXPIRY="2027-01-01T00:00:00Z"
gcloud projects add-iam-policy-binding "$PROJECT" \
  --member="user:$TEST_ACCOUNT" \
  --role="roles/storage.objectViewer" \
  --condition="expression=request.time < timestamp('$EXPIRY'),title=expires-2026,description=Temporary access"

# --- Policy Troubleshooter (Console) ---
# Navigate to: IAM & Admin → Policy Troubleshooter
# Principal: test-user@gmail.com
# Resource: gs://brewbase-images-XXXXX
# Permission: storage.objects.get
# Expected: GRANTED (from storage.objectAdmin on bucket)

# --- List current bindings ---
gcloud projects get-iam-policy "$PROJECT" --format=json | \
  python3 -c "import sys,json; p=json.load(sys.stdin); [print(b['role'], b['members']) for b in p['bindings']]"
```

## 8. Hands-on lab

See [labs/LAB02_Least_privilege_for_the_Brewbase_team_and_workloads/README.md](../labs/LAB02_Least_privilege_for_the_Brewbase_team_and_workloads/README.md).

**Goal:** Grant `roles/viewer` on the project and `roles/storage.objectAdmin` on one bucket only to a test account; create the `brewbase-orders` service account and configure impersonation; add a deny policy that blocks deleting the project's service accounts; verify with Policy Troubleshooter.

**Success criteria:**
- Policy Troubleshooter confirms the test account can read bucket objects but cannot delete the project
- `gcloud iam service-accounts keys list --iam-account="$SA_EMAIL"` returns no keys
- `gcloud storage ls gs://$BUCKET --impersonate-service-account="$SA_EMAIL"` succeeds
- Deny policy is listed by `gcloud iam policies list --attachment-point=...`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Granting `roles/owner` for convenience | Unlimited permissions including project delete | Identify the minimum predefined role; use custom roles for further restriction |
| Downloaded SA key committed to git | Credential exposure in version history | Delete the key immediately: `gcloud iam service-accounts keys delete KEY_ID` |
| Deny policy principal using email not principalSet | Policy creation error | Use `principalSet://goog/public:all` or `principal://goog/subject/email@example.com` |
| Condition expression syntax error | `INVALID_ARGUMENT` from API | Test expressions in the IAM Conditions editor in Console before CLI |
| Token Creator role missing for impersonation | `Error 403: Permission 'iam.serviceAccounts.getAccessToken' denied` | `gcloud iam service-accounts add-iam-policy-binding SA --member=user:YOU --role=roles/iam.serviceAccountTokenCreator` |
| Wrong resource level for grant | Grant exists but permission not effective | Check the resource hierarchy — a grant on project A is not visible in project B |

## 10. Best practices

1. **Grant at the narrowest resource level** — a bucket-level grant is preferable to a project-level grant whenever the workload only accesses that bucket.
2. **Never use `allUsers` or `allAuthenticatedUsers` on production resources** — both expose data to the internet.
3. **No downloaded service account keys** — use Workload Identity Federation for CI/CD and attached service accounts for GCE/Cloud Run workloads.
4. **Use groups, not individual accounts** — granting roles to a group allows team members to be added and removed without touching IAM policies.
5. **Rotate or expire conditional grants** — temporary access via IAM Conditions expires automatically; unconditional grants require manual cleanup.
6. **Use the IAM Recommender** — it surfaces roles that have not been used in 90 days and suggests narrower replacements.

## 11. Knowledge check

1. IAM deny policies are evaluated:
   a) After allow policies
   b) Before allow policies
   c) At the same time as allow policies; the most specific wins
   d) Only when explicitly enabled on the resource

2. Which service account usage pattern is most secure?
   a) Downloaded JSON key stored in a secrets manager
   b) Downloaded JSON key committed to the deployment repository
   c) Attached service account on the workload (VM or Cloud Run service)
   d) Single shared service account with `roles/editor` for all workloads

3. What is the effect of an IAM Condition whose expression evaluates to `false`?
   a) The binding is applied anyway
   b) The binding is not applied and the principal needs another binding to gain access
   c) Access is explicitly denied
   d) The condition is ignored and default permissions apply

4. Which statement about predefined roles is correct?
   a) They cannot be used alongside custom roles
   b) They are managed by Google and updated when new services and features launch
   c) They contain all permissions for all services
   d) They are equivalent to basic roles but with a different name

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Create a custom role `brewbaseOrdersWorker` that contains only `storage.objects.get`, `storage.objects.list`, `cloudsql.instances.connect`, and `secretmanager.versions.access`. Grant it to `brewbase-orders` at the project level and verify it replaces the broader predefined roles.
2. Use `gcloud iam policies list --attachment-point=...` to list all deny policies on your project. Write a one-liner that counts the total number of denied permissions.
3. Use the IAM Recommender in the Console (IAM & Admin → IAM Recommender) to find any principals with unused permissions. Document what you find.

## 13. Lesson summary

IAM principals can be individual accounts, groups, service accounts, or Workload Identity pools. Roles bundle permissions; predefined roles are the right default choice. Allow policies stack through the hierarchy from organisation to resource; a grant at a higher level is inherited below. Deny policies are evaluated first, before any allow, and block access regardless of downstream grants. IAM Conditions restrict bindings to time windows or resource names. Service accounts should use impersonation or attachment — never downloaded key files.

## 14. Further learning

- [IAM overview](https://cloud.google.com/iam/docs/overview) — principal types, binding structure, and evaluation logic
- [Understanding roles](https://cloud.google.com/iam/docs/understanding-roles) — predefined role reference by service
- [IAM deny policies](https://cloud.google.com/iam/docs/deny-overview) — evaluation order and policy structure
- [Best practices for service accounts](https://cloud.google.com/iam/docs/best-practices-service-accounts) — when to use each credential type
- [Policy Troubleshooter](https://cloud.google.com/policy-intelligence/docs/troubleshoot-access) — diagnosing access decisions
