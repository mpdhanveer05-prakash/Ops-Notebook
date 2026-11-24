---
id: C19-L01
title: "The resource hierarchy, billing and a safe first project"
course: C19
module: C19-M1
lesson_number: 1
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Google Cloud organises every resource inside a four-level hierarchy: organisation → folder → project → resource. Understanding this hierarchy — and anchoring every lab action inside a dedicated project — is what keeps costs predictable and cleanup reliable. This lesson walks through the hierarchy, compares the Free Trial and Always Free tiers, shows how to set cost alerts, and establishes the gcloud conventions Brewbase will use throughout the course.

## 2. Prerequisites

- A Google account (personal or Workspace)
- A Google Cloud billing account (free trial or active)
- Google Cloud CLI (`gcloud version` returns output) or access to Cloud Shell
- Basic command-line familiarity (covered in C02 or C06)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the four levels of the Google Cloud resource hierarchy and why the project is the unit of cleanup
2. Describe the difference between the Free Trial credit and the Always Free tier
3. Create a budget with threshold alerts and explain why budgets do not cap spending automatically
4. Configure a named gcloud configuration, enable selected APIs, and delete a project safely
5. Apply resource labels for cost attribution to every Brewbase lab resource

## 4. Conceptual explanation

### The Google Cloud resource hierarchy

Google Cloud's hierarchy has four levels:

```
Organisation  (requires Cloud Identity or Google Workspace domain)
  └── Folders  (optional grouping — environments, teams, business units)
        └── Projects  (billing and access boundary; every resource belongs to one)
              └── Resources  (VMs, buckets, databases, Cloud Run services …)
```

The **organisation** is the root node. It is created automatically when you associate a Cloud Identity or Google Workspace domain with Google Cloud. Personal accounts without a domain have no organisation; in that case, the project is the highest level you manage.

A **project** is the most important unit to understand:

- It is the **billing boundary** — every resource charge rolls up to the project's linked billing account.
- It is the **API-enablement boundary** — you explicitly enable each service API per project.
- It is the **cleanup unit** — deleting a project deletes every resource inside it and stops all charges within minutes (the project enters a 30-day recovery window, then is permanently deleted).

### Free Trial vs Always Free

| Feature | Free Trial | Always Free |
|---|---|---|
| Credit | USD 300 (verify current terms) | None — specific usage quotas |
| Duration | 90 days from first activation | Permanent |
| Scope | Most services | Selected services and regions |
| What happens after | Resources stop unless you upgrade | Always Free quotas continue |
| GPU, Windows VMs | Not available on trial | Not included |

Always Free limits relevant to this course (verify current terms at cloud.google.com/free):
- **Compute Engine** e2-micro in `us-central1`, `us-west1`, `us-east1` (one VM per month)
- **Cloud Run** — 2 million requests, 360,000 vCPU-seconds, 180,000 GB-seconds per month
- **Cloud Build** — 120 build-minutes per day
- **BigQuery** — 1 TiB queries and 10 GiB active storage per month
- **Cloud Storage** — 5 GB Standard storage in US regions

### Budgets and alerts

A **budget** in Google Cloud Billing sets a spending threshold and sends notifications when actual or forecast spend crosses it. Budgets do **not** automatically stop resources or disable billing. The only automatic action is a Pub/Sub message, which a Cloud Run function or Cloud Monitoring alert policy can consume — but you must write that logic yourself.

Disabling billing on a project does stop charges but also shuts down running resources. Use budgets for early warning, not as an automatic kill switch.

### gcloud configurations

The `gcloud` CLI supports named **configurations** so you can quickly switch between projects, accounts, and regions:

```
Active configuration = set of default values for account, project, and region
```

Each lab in this course uses a dedicated project. Using a named configuration per project avoids accidentally running commands against the wrong project.

### Labels for cost attribution

Applying labels to every resource enables cost breakdowns by label in Cloud Billing reports. Use these four labels on every Brewbase resource:

| Label key | Example value | Purpose |
|---|---|---|
| `project` | `brewbase` | Identifies the application |
| `env` | `lab` | Separates lab spend from production |
| `owner` | `c19-l01` | Traces spend to the specific lab |
| `expiry` | `2026-12-31` | Flags resources for cleanup |

## 5. Architecture and working principles

```mermaid
%% C19-D01 — Google Cloud resource hierarchy and billing
graph TD
    BA[Billing Account] --> P1[Project: brewbase-lab]
    P1 --> Budget[Budget: USD 5 alert]
    P1 --> APIS[Enabled APIs: Compute Engine]
    P1 --> Resources[Resources: VMs, buckets, Cloud Run...]
    P1 --> Labels[Labels: project=brewbase env=lab]

    style BA fill:#4285f4,color:#fff
    style Budget fill:#ea4335,color:#fff
    style Resources fill:#34a853,color:#fff
```

The billing account is linked to the project. The project is the cleanup boundary. Every resource inherits the project's labels and billing link.

## 6. Real-world engineering examples

**Accident prevention:** A cloud engineer at a logistics company accidentally deployed 20 VMs into a customer-facing project instead of a lab project. Because the lab project existed as a separate entity with a USD 10 budget alert, the error was caught within an hour. The lab project was deleted, taking all 20 VMs with it.

**Free Trial trap:** Many learners enable services during the trial, forget to delete them, and get charged when the trial credit expires. In this course every lab ends with a cleanup step and project deletion is the final success criterion for cloud-paid labs.

**Always Free e2-micro:** The always-free e2-micro is only available in three specific US regions. Using `us-central1` by default is the safest choice — it qualifies in all recent terms. Using `europe-west1` does not qualify and will consume trial credit.

## 7. Technical demonstration

```bash
# 1. Authenticate
gcloud auth login

# 2. Create a named configuration for the Brewbase lab project
gcloud config configurations create brewbase-c19

# 3. Set account, project and region
PROJECT_ID="brewbase-lab-$(date +%s)"   # unique project ID
gcloud config set account you@example.com
gcloud config set project "$PROJECT_ID"
gcloud config set compute/region us-central1
gcloud config set compute/zone   us-central1-a

# 4. Create the project (must be globally unique)
gcloud projects create "$PROJECT_ID" \
  --name="Brewbase C19 Lab" \
  --labels="project=brewbase,env=lab"

# 5. Link to your billing account
BILLING=$(gcloud billing accounts list --format="value(name)" | head -1)
gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING"

# 6. Enable only the APIs this lesson needs
gcloud services enable compute.googleapis.com \
  --project="$PROJECT_ID"

# 7. Create a USD 5 budget with alerts at 50%, 90% and 100%
gcloud billing budgets create \
  --billing-account="$BILLING" \
  --display-name="brewbase-c19-5usd" \
  --budget-amount=5USD \
  --threshold-rule=percent=0.5 \
  --threshold-rule=percent=0.9 \
  --threshold-rule=percent=1.0

# 8. Verify configuration
gcloud config configurations describe brewbase-c19

# 9. List projects to confirm creation
gcloud projects list --filter="labels.project=brewbase"

# --- Cleanup: how to delete the project cleanly ---
# gcloud projects delete "$PROJECT_ID"
# Check status: gcloud projects describe "$PROJECT_ID" --format="value(lifecycleState)"
# Expect: DELETE_REQUESTED (30-day recovery window begins)
```

> **Cloud Shell shortcut:** Navigate to console.cloud.google.com and open Cloud Shell (the `>_` icon) — gcloud is pre-authenticated and no local install is needed. The free Cloud Shell VM is a Debian instance in `us-central1`.

## 8. Hands-on lab

See [labs/LAB01_A_budgeted_lab_project_and_a_working_gcloud/README.md](../labs/LAB01_A_budgeted_lab_project_and_a_working_gcloud/README.md).

**Goal:** Create `brewbase-lab`, link it to your billing account, set a USD 5 budget with alerts at 50 %, 90 % and 100 %, create a named gcloud configuration, enable the Compute Engine API, then create and delete a scratch project.

**Success criteria:**
- `gcloud config configurations describe brewbase-c19` shows the correct account, project, and region
- `gcloud billing budgets list --billing-account="$BILLING"` shows the budget
- `gcloud projects describe brewbase-scratch --format="value(lifecycleState)"` returns `DELETE_REQUESTED`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Project ID not globally unique | `HttpError 409: Requested entity already exists` | Append a random suffix: `brewbase-lab-$(date +%s)` |
| Billing account not linked | Services fail to enable | `gcloud billing projects link PROJECT --billing-account=BILLING_ID` |
| Wrong configuration active | Commands run in wrong project | `gcloud config configurations activate brewbase-c19` |
| e2-micro in wrong region | Always Free quota not applied | Use `us-central1`, `us-west1`, or `us-east1` only |
| Budget alert not received | No email | Check Billing → Budgets and verify the email address in the notification channel |
| API not enabled | `API has not been used in project … before` | `gcloud services enable SERVICE.googleapis.com` |

## 10. Best practices

1. **One project per lab module** — a project per module means cleanup is always a single `gcloud projects delete` command.
2. **Label every resource immediately** — apply `project`, `env`, `owner`, and `expiry` labels at creation; retroactive labelling is unreliable.
3. **Budget before first deploy** — create the budget and verify alert delivery before provisioning any paid resources.
4. **Name configurations clearly** — `brewbase-c19` is unambiguous; `default` is not.
5. **Enable only needed APIs** — a minimal API surface reduces the attack surface and prevents accidental charges from unused services.
6. **Use project numbers internally** — project IDs can be changed; project numbers are permanent. Scripts that call the API should prefer the number.

## 11. Knowledge check

1. Which statement about Google Cloud budgets is correct?
   a) A budget automatically stops resources when the threshold is reached
   b) A budget sends notifications but does not stop resources by default
   c) A budget disables the billing account when the amount is exceeded
   d) Budgets apply only to Compute Engine charges

2. The Always Free e2-micro Compute Engine instance is available in:
   a) Any region worldwide
   b) Only `us-central1`, `us-west1`, and `us-east1`
   c) Any US region
   d) Any EU region

3. Deleting a Google Cloud project:
   a) Immediately deletes all resources and stops charges
   b) Puts the project in a 30-day DELETE_REQUESTED state before permanent deletion
   c) Requires you to delete every resource manually first
   d) Unlinking billing is enough to stop charges

4. What is the purpose of a gcloud named configuration?
   a) To create a new Google account
   b) To store default values for account, project, and region, allowing quick context switching
   c) To enable APIs in the project
   d) To set billing alerts

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Create a second named configuration called `brewbase-c19-scratch`, point it to a new scratch project, and verify it is isolated from `brewbase-c19` by running `gcloud projects list` in each configuration.
2. Write a shell script that creates a project, links billing, enables three APIs, and applies four labels — usable as a lab-setup template for the rest of the course.
3. Set a Pub/Sub topic as the budget notification channel instead of email, and verify that a test message arrives when you adjust the threshold to 1 %.

## 13. Lesson summary

The Google Cloud hierarchy — organisation, folder, project, resource — makes the project the fundamental unit of billing, API enablement, and cleanup. The Free Trial gives USD 300 for 90 days; the Always Free tier provides permanent low-quota usage of selected services including one e2-micro in three US regions. Budgets send alerts but do not stop resources automatically. Named gcloud configurations eliminate project-confusion errors. Labelling every resource at creation is the only reliable way to attribute costs in Cloud Billing reports.

## 14. Further learning

- [Google Cloud free tier overview](https://cloud.google.com/free/docs/free-cloud-features) — verify current Always Free limits before each lab
- [Understanding budgets](https://cloud.google.com/billing/docs/how-to/budgets) — programmatic notifications via Pub/Sub
- [gcloud configurations](https://cloud.google.com/sdk/docs/configurations) — managing multiple projects from one workstation
- [Resource hierarchy documentation](https://cloud.google.com/resource-manager/docs/cloud-platform-resource-hierarchy) — organisations, folders, and projects in depth
- [Labelling best practices](https://cloud.google.com/resource-manager/docs/creating-managing-labels) — effective cost attribution strategies
