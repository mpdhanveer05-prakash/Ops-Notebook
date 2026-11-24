---
id: C19-L04
title: "Troubleshooting: PERMISSION_DENIED"
course: C19
module: C19-M1
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

`PERMISSION_DENIED` is the most common error a Google Cloud engineer encounters, and it appears in five distinct forms — each with a different root cause and fix. This lesson teaches a systematic diagnosis process: read the error details, identify the principal and permission, check the resource level, and verify deny policies and conditions. By the end you will be able to fix access failures without resorting to `roles/owner` or `roles/editor` as a workaround.

## 2. Prerequisites

- C19-L02 completed: IAM principals, roles, and service accounts
- C19-L01 completed: a working project and gcloud configuration

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Extract the principal, permission, and resource from a `PERMISSION_DENIED` error message
2. Distinguish `PERMISSION_DENIED` from `SERVICE_DISABLED` and fix each
3. Diagnose grants on the wrong project or resource level
4. Identify when a deny policy is overriding an allow policy
5. Diagnose an expired IAM Condition and an impersonation failure caused by a missing role
6. Fix each failure with the narrowest possible grant and verify with Policy Troubleshooter

## 4. Conceptual explanation

### Reading the error

A `PERMISSION_DENIED` error from the Google Cloud API always contains structured details. Parse them in this order:

```json
{
  "error": {
    "code": 403,
    "message": "PERMISSION_DENIED: Permission 'storage.objects.get' denied on resource '//storage.googleapis.com/projects/_/buckets/brewbase-images/objects/logo.png' (or it may not exist).",
    "status": "PERMISSION_DENIED",
    "details": [
      {
        "@type": "type.googleapis.com/google.rpc.ErrorInfo",
        "reason": "IAM_PERMISSION_DENIED",
        "domain": "iam.googleapis.com",
        "metadata": {
          "permission": "storage.objects.get",
          "resource": "//storage.googleapis.com/..."
        }
      }
    ]
  }
}
```

**Three questions to answer:**
1. Which **principal** made the request? (Check the authenticated identity — could be your user account, a service account acting as the caller, or an impersonated SA)
2. Which **permission** was denied? (The exact permission string)
3. On which **resource**? (The full resource name including project and hierarchy level)

### Five PERMISSION_DENIED causes

| Cause | Diagnostic signal | Fix |
|---|---|---|
| **Wrong project grant** | Grant exists in project A, request is to project B | Grant the role in the correct project |
| **Missing resource-level grant** | Project-level grant absent; bucket or secret requires resource-level grant | Add the grant directly on the resource |
| **Deny policy override** | Allow grant exists but Policy Troubleshooter shows "DENY" | Remove or scope the deny policy, or add an exception |
| **Expired IAM Condition** | Grant exists but condition timestamp is in the past | Re-grant with updated condition, or use a permanent binding |
| **Missing impersonation role** | `Error 403: Permission 'iam.serviceAccounts.getAccessToken' denied` | Grant `roles/iam.serviceAccountTokenCreator` on the target SA |

### SERVICE_DISABLED vs PERMISSION_DENIED

```
PERMISSION_DENIED: ... (or it may not exist)
```
vs
```
PERMISSION_DENIED: Access Not Configured. Cloud Storage JSON API has not been used in project ... before or it is disabled.
```

A `SERVICE_DISABLED` error appears as a `PERMISSION_DENIED` with the phrase "Access Not Configured" or "it is disabled." The fix is different: `gcloud services enable SERVICE.googleapis.com` — no IAM change is needed.

### Access scopes on Compute Engine VMs

An older mechanism that predates IAM: **access scopes** on a VM restrict what the attached service account can do, even if the SA has IAM permissions. A SA with `roles/storage.objectAdmin` on a VM with `--scopes=cloud-platform` works fine; the same SA on a VM with `--scopes=compute-ro` will fail on Storage calls. Access scopes are a VM-level ceiling — they cannot grant more than the SA's IAM permissions, but they can grant less.

Prefer `--scopes=cloud-platform` and rely on IAM for access control. Access scopes are a legacy mechanism.

## 5. Architecture and working principles

```mermaid
%% PERMISSION_DENIED diagnosis flowchart
flowchart TD
    ERR[403 PERMISSION_DENIED] --> PARSE[Parse: principal, permission, resource]
    PARSE --> SVCCHECK{Does error say\n'Access Not Configured'?}
    SVCCHECK -- Yes --> ENABLE[Enable the API:\ngcloud services enable]
    SVCCHECK -- No --> GRANT{Does a grant exist\nat any level?}
    GRANT -- No --> ADDGRANT[Grant the role at\nthe correct resource level]
    GRANT -- Yes --> DENY{Does Policy Troubleshooter\nshow DENY?}
    DENY -- Yes --> DENYPOL[Check deny policies;\nadd exception or remove]
    DENY -- No --> COND{Is there a Condition\non the grant?}
    COND -- Yes --> EXPIRED{Is the condition\nexpired or false?}
    EXPIRED -- Yes --> RECOND[Re-grant with updated\ncondition or remove it]
    EXPIRED -- No --> SCOPE{Calling from a VM?\nCheck access scopes}
    COND -- No --> SCOPE
    SCOPE --> MISMATCH[Scope mismatch:\nscopes restrict below IAM]

    style ERR fill:#ea4335,color:#fff
    style ENABLE fill:#34a853,color:#fff
    style ADDGRANT fill:#34a853,color:#fff
    style RECOND fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The staging/production confusion:** A DevOps engineer granted `roles/cloudsql.client` to the deployment service account in the `staging` project. The production Cloud SQL instance lived in a different project (`prod`). The deployment to production failed with `PERMISSION_DENIED`. The fix was to grant the role in `prod`, not `staging`. The Policy Troubleshooter immediately showed that no binding existed in the production project for that SA.

**The deny policy trap:** A platform team applied a deny policy at the organisation level to block `iam.serviceAccounts.delete`. An operator tried to delete an accidental service account using their own account and was blocked despite having `roles/iam.serviceAccountAdmin`. The deny policy did not include an exception for the break-glass security admin group. The fix was to add that group to the deny policy's `exceptionPrincipals`.

**The expired condition disaster:** A contractor was granted `roles/bigquery.dataViewer` with a time condition expiring at midnight on the last day of a sprint. A deployment pipeline that also used the contractor's credentials (a mistake in itself — shared credentials) started failing at midnight. The pattern detection: Policy Troubleshooter showed the grant existed but the access decision was `NOT_GRANTED` because the condition was false.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)

# --- Setup: plant five faults ---
# (In the lab these are planted by a setup script; this demonstrates the diagnosis)

# Fault 1: Grant in wrong project
# Symptom: service account has storage.objects.get in PROJECT_A but calls PROJECT_B bucket
gcloud storage buckets create gs://brewbase-fault1-$(date +%s) --project="$PROJECT"
# SA granted in a different project → no access here

# Fault 2: Deny policy on bucket deletion
gcloud iam policies create deny-bucket-delete \
  --attachment-point="cloudresourcemanager.googleapis.com/projects/$PROJECT" \
  --policy-file=<(echo '{
    "rules": [{
      "denyRule": {
        "deniedPrincipals": ["principalSet://goog/public:all"],
        "deniedPermissions": ["storage.googleapis.com/buckets.delete"]
      }
    }]
  }')

# Fault 3: Expired time condition (diagnose only)
# Check conditions on a binding:
gcloud projects get-iam-policy "$PROJECT" --format=json | \
  python3 -c "
import sys, json
p = json.load(sys.stdin)
for b in p.get('bindings', []):
    if b.get('condition'):
        print(b['role'], b['condition'])
"

# Fault 4: Disabled API
gcloud services disable secretmanager.googleapis.com --project="$PROJECT" --quiet
# Now any call to Secret Manager returns PERMISSION_DENIED with 'Access Not Configured'
# Fix:
gcloud services enable secretmanager.googleapis.com --project="$PROJECT"

# Fault 5: Missing token creator role for impersonation
SA="brewbase-orders@$PROJECT.iam.gserviceaccount.com"
# Attempt impersonation without the role (will fail):
gcloud storage ls gs://brewbase-images \
  --impersonate-service-account="$SA" 2>&1 | head -3
# Error: Permission 'iam.serviceAccounts.getAccessToken' denied
# Fix:
gcloud iam service-accounts add-iam-policy-binding "$SA" \
  --member="user:$(gcloud config get-value account)" \
  --role="roles/iam.serviceAccountTokenCreator"

# --- Policy Troubleshooter via CLI ---
gcloud policy-intelligence troubleshoot-policy resource \
  --resource="//storage.googleapis.com/projects/_/buckets/brewbase-images" \
  --permission="storage.objects.get" \
  --principal-email="$(gcloud config get-value account)"

# --- Validation script pattern ---
# A real validation script checks each expected allowed/denied pair:
check_allowed() {
  gcloud storage ls "gs://$1" --impersonate-service-account="$SA" >/dev/null 2>&1 \
    && echo "PASS: $SA can list $1" \
    || echo "FAIL: $SA cannot list $1"
}
check_denied() {
  gcloud storage rm "gs://$1/**" --impersonate-service-account="$SA" >/dev/null 2>&1 \
    && echo "FAIL: $SA should not delete from $1" \
    || echo "PASS: $SA correctly denied deletion from $1"
}
```

## 8. Hands-on lab

See [labs/LAB04_Five_Brewbase_operations_that_are_denied/README.md](../labs/LAB04_Five_Brewbase_operations_that_are_denied/README.md).

**Goal:** A setup script creates five faults: a role granted on another project, a deny policy on bucket deletion, an expired time condition, a disabled Secret Manager API, and an impersonation attempt without the token creator role. From five failing gcloud commands the learner diagnoses and fixes each fault.

**Success criteria:**
- Validation script passes all five `check_allowed` assertions
- Deny-policy `check_denied` assertions still pass (the deny policy protecting SA deletion must remain)
- Incident note documents symptom, evidence, cause, and fix for each fault
- Lab project deleted and in `DELETE_REQUESTED` state

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Granting `roles/owner` to fix PERMISSION_DENIED | Error goes away but security is compromised | Identify the specific permission needed; use the minimum predefined or custom role |
| Fixing API enablement with an IAM grant | Error persists | `SERVICE_DISABLED` requires `gcloud services enable`, not an IAM change |
| Removing deny policy entirely | Other protected operations become unprotected | Add an exception principal instead of removing the entire deny policy |
| Wrong principal identified | Fixing the wrong account's grants | Check the authenticated principal: `gcloud auth list` for users, `gcloud auth print-identity-token` for SAs |
| gcloud cached stale credentials | Grants applied but error persists | `gcloud auth revoke --all; gcloud auth login` to force token refresh |

## 10. Best practices

1. **Never grant `roles/owner` to fix an access error** — it trades one problem for a larger one. Use the Policy Troubleshooter to find the specific missing permission.
2. **Use Policy Troubleshooter before granting** — it shows the exact evaluation path and identifies whether a deny or missing allow is the cause.
3. **Write an incident note for every access fix** — document symptom, evidence, root cause, fix, and prevention. This builds institutional knowledge and satisfies audit requirements.
4. **Re-enable disabled APIs sparingly** — if an API was disabled for a reason (cost control, attack surface reduction), enabling it should require approval.
5. **Test the fix before closing** — run the original failing command after the fix and confirm it succeeds; run the must-deny cases and confirm they still fail.

## 11. Knowledge check

1. A `PERMISSION_DENIED` error containing the phrase "Access Not Configured" indicates:
   a) The IAM role is missing
   b) The API for that service is not enabled in the project
   c) A deny policy is blocking access
   d) The IAM Condition has expired

2. Access scopes on a Compute Engine VM:
   a) Can grant permissions that the attached service account does not have
   b) Are irrelevant if IAM permissions are correctly set
   c) Can restrict what the attached service account can do, even if IAM allows more
   d) Have been deprecated and removed in newer VM types

3. When a deny policy and an allow policy both apply to the same principal and permission, the result is:
   a) The allow policy wins
   b) The deny policy wins unless the principal is in the exception list
   c) The most specific (narrowest resource level) policy wins
   d) The most recently created policy wins

4. Policy Troubleshooter evaluates:
   a) Only allow policies
   b) Allow policies and organisation policy constraints
   c) Allow policies, deny policies, and IAM Conditions
   d) Only deny policies

**Answers:** 1-b, 2-c, 3-b, 4-c

## 12. Practical assignment

1. Use `gcloud logging read` to find all `PERMISSION_DENIED` events in your project in the last hour. Write a one-liner that extracts the principal email and the denied permission from each log entry.
2. Write a shell function `check_access` that takes a principal email, permission, and resource name and uses the Policy Troubleshooter to output `GRANTED` or `DENIED` with the reason.
3. Document a runbook for the five `PERMISSION_DENIED` causes in this lesson: for each, write one diagnostic step, one fix step, and one verification step.

## 13. Lesson summary

`PERMISSION_DENIED` has five distinct causes: grant on the wrong project or resource, deny policy override, expired IAM Condition, missing impersonation role, or a disabled API (which presents as `PERMISSION_DENIED` with an "Access Not Configured" message). The diagnosis process is: read the error details, identify principal and permission, check for deny policies first, then verify allow grants at the correct resource level and check Condition validity. The Policy Troubleshooter evaluates the full policy stack and shows the precise decision path. Never fix access errors with `roles/owner` — find the minimum grant required and document every change with an incident note.

## 14. Further learning

- [Policy Troubleshooter documentation](https://cloud.google.com/policy-intelligence/docs/troubleshoot-access) — interactive and CLI-based access debugging
- [Troubleshooting IAM access](https://cloud.google.com/iam/docs/troubleshoot-access) — systematic approach to diagnosing access failures
- [IAM deny policies](https://cloud.google.com/iam/docs/deny-access) — evaluation order and exception principals
- [Understanding access scopes](https://cloud.google.com/compute/docs/access/service-accounts#accesscopesiam) — legacy mechanism on Compute Engine VMs
- [gcloud services list](https://cloud.google.com/sdk/gcloud/reference/services/list) — checking which APIs are enabled
