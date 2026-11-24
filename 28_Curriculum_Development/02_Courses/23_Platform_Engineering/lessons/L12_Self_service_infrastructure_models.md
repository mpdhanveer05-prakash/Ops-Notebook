---
id: C23-L12
title: "Self-service infrastructure models"
course: C23
module: C23-M4
lesson_number: 12
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

Self-service infrastructure is the difference between a platform that eliminates ticket queues and one that merely renames them. This lesson compares four models — ticket-based, module-based, pipeline-based, and control-plane-based — and explains why the Kubernetes API is the right control plane for the Brewbase platform.

## 2. Prerequisites

- C23-L08: Designing golden paths
- C13-L09: Infrastructure as Code fundamentals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare ticket-based, module-based, pipeline-based, and control-plane-based self-service infrastructure
2. Explain the Kubernetes API as a platform API and its strengths and costs
3. Choose a self-service model for a given organisation and justify the choice
4. Understand state ownership, approvals, and drift in each model

## 4. Conceptual explanation

### Model 1: Ticket-based provisioning

The baseline: developer opens a ticket, ops team provisions, closes ticket.

| Property | Value |
|---|---|
| Self-service | None — requires human approval |
| Lead time | 1–5 days (queue-dependent) |
| Consistency | Low — each ops engineer makes different decisions |
| Auditability | High — ticket history |
| Cost | High — human time per request |

This is the model the platform replaces. It is appropriate only for high-risk, infrequent, or policy-required approvals (e.g., production database provisioning for GDPR-sensitive data).

### Model 2: Module-based (Terraform/OpenTofu modules as a product)

Teams call a versioned Terraform module (e.g., `brewbase-postgresql-v2`) and run `terraform apply`. The module encapsulates the provisioning logic.

```hcl
# Using a Brewbase platform Terraform module
module "orders_db" {
  source  = "git::http://localhost:3001/brewbase/platform-modules//postgresql?ref=v2.0.0"
  name    = "orders-db"
  size    = "small"
  environment = "production"
}
```

| Property | Value |
|---|---|
| Self-service | Medium — teams run Terraform themselves |
| Lead time | Minutes (if automation works) |
| Consistency | Medium — module enforces defaults |
| State ownership | Teams own their Terraform state; platform owns the module |
| Drift | High — teams can drift from module by writing custom resources |

Appropriate for: mature infrastructure teams comfortable with Terraform. The main cost: state management (who owns the state file, how is it stored, how are drift and locks managed).

### Model 3: Pipeline-based (pull-request automation for IaC)

Teams open a pull request against a central IaC repository. A CI pipeline (Atlantis-style) runs the plan and applies on merge.

```
Team opens PR:
  infra/orders-db.tf (new PostgreSQL request)
CI bot comments:
  "Plan: +1 to add, 0 to change, 0 to destroy"
PR merged → CI applies
```

| Property | Value |
|---|---|
| Self-service | High — the PR is the self-service workflow |
| Lead time | Minutes to hours (PR review required?) |
| Consistency | High — only platform-approved resources are merged |
| Auditability | Excellent — Git history is the audit log |
| Approvals | Configurable — platform team review for large resources |

Appropriate for: organisations that want Git as the source of truth for all infrastructure. The main cost: a large central IaC repository becomes a bottleneck for all teams.

### Model 4: Control-plane-based (Kubernetes-native, Crossplane)

Teams declare infrastructure as Kubernetes resources. A controller reconciles the desired state.

```yaml
# Team creates one Kubernetes resource
apiVersion: platform.brewbase.io/v1
kind: BrewbaseDatabase
metadata:
  name: orders-db
  namespace: orders-team
spec:
  size: small
  engine: postgresql
  environment: production
```

A Crossplane controller reads this resource and provisions the actual database (in-cluster PostgreSQL or managed cloud database), creating connection details as a Kubernetes Secret.

| Property | Value |
|---|---|
| Self-service | High — one YAML resource, no Terraform knowledge required |
| Lead time | Seconds to minutes (controller reconciliation) |
| Consistency | High — composition enforces platform conventions |
| Drift | Low — controller continuously reconciles desired state |
| Kubernetes knowledge | Required — teams must understand Kubernetes resources |

**Why Kubernetes as a platform API?**
- Teams already use `kubectl`; no new tool to learn
- The API is declarative, versioned, and schema-validated
- Status conditions show provisioning state
- Deletion cascades (delete the resource → delete the infrastructure)
- RBAC controls who can create what resources
- Integrates with GitOps (Argo CD watches the Kubernetes API)

**Cost of the Kubernetes-native model:**
- Requires a Crossplane installation (C23-L13)
- Teams must understand YAML and Kubernetes concepts
- More complex to debug than a Terraform module (C23-L15)

### Approvals, quotas, and cost guardrails

Regardless of the model, some requests need approval:

```yaml
# Example: Crossplane quota policy (Kyverno)
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: limit-database-size
spec:
  rules:
    - name: max-large-dbs-per-namespace
      match:
        resources:
          kinds: [BrewbaseDatabase]
          namespaces: [brewbase-production]
      preconditions:
        all:
          - key: "{{ request.object.spec.size }}"
            operator: Equals
            value: large
      validate:
        message: "Large databases require platform team approval. Contact #platform-help."
        deny: {}
```

This policy denies `large` database requests directly in Kubernetes; teams must escalate to the platform team, which creates the resource manually after approval.

### Choosing the right model

| Organisation | Recommended model |
|---|---|
| Small team (<10 eng), comfortable with Terraform | Module-based |
| Medium team (10–50 eng), wants Git as audit log | Pipeline-based |
| Large team (50+ eng), already on Kubernetes | Control-plane-based (Crossplane) |
| Any team, infrequent high-risk provisioning | Ticket-based (retained for specific cases) |

For Brewbase (small but growing, already on Kubernetes): **control-plane-based** (Crossplane) for databases, caches, namespaces. Pipeline-based retained for cloud account provisioning (infrequent, high-risk).

**DEP-09 note:** HashiCorp products (Terraform, Vault, Consul) changed to Business Source License (BSL) in 2023 and were acquired by IBM in 2024. OpenTofu is the CNCF fork of Terraform under the Mozilla Public License. For new platform work, prefer OpenTofu over Terraform. For the Brewbase platform: Crossplane is used in place of Terraform for Kubernetes-native infrastructure; OpenTofu is used for cloud account provisioning.

## 5. Architecture and working principles

```mermaid
graph TD
    TICKET["Ticket-based\n(0 self-service)"]
    MODULE["Module-based\n(Terraform/OpenTofu)"]
    PIPELINE["Pipeline-based\n(PR automation)"]
    CONTROL["Control-plane-based\n(Crossplane / Kubernetes API)"]

    TICKET -- "eliminate" --> MODULE
    MODULE -- "evolve" --> PIPELINE
    PIPELINE -- "cloud-native" --> CONTROL

    style TICKET fill:#c62828,color:#fff
    style CONTROL fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The ticket that took 3 days:** Brewbase's orders team needed a Redis cache. They opened a ticket. It was triaged on day 1, assigned on day 2, and provisioned on day 3. During those 3 days, the feature requiring the cache was blocked. After the platform added a Crossplane `BrewbaseCache` API: the orders team created a YAML resource, the cache was available in 2 minutes, the feature shipped the same day.

**The Terraform state conflict:** A GCC's platform team built a module-based self-service system. Within 3 months, two teams ran `terraform apply` simultaneously against the same state file. The state was locked for 45 minutes; neither team could provision. Fix: each team gets a separate Terraform workspace. The lesson: state ownership in module-based systems requires explicit design.

**The OpenTofu migration:** A platform team at a Bengaluru GCC had 40,000 lines of Terraform. After HashiCorp's BSL change, the legal team reviewed and determined BSL was acceptable for internal tooling. However, all new IaC was written in OpenTofu, and existing Terraform code is migrated during refactors. The strategic goal: 100% OpenTofu within 2 years.

## 7. Technical demonstration

```python
# infrastructure_model_comparison.py
from dataclasses import dataclass
from typing import List

@dataclass
class InfraModel:
    name: str
    self_service_score: int    # 1-5
    lead_time_minutes: float   # median
    drift_risk: str            # low/medium/high
    team_skill_required: str   # none/terraform/kubernetes
    best_for: str

MODELS = [
    InfraModel("Ticket-based", 1, 2*24*60, "low", "none",
               "High-risk, infrequent, policy-required"),
    InfraModel("Module-based (OpenTofu)", 3, 15, "medium", "terraform",
               "Teams comfortable with IaC; medium-sized orgs"),
    InfraModel("Pipeline-based (Atlantis-style)", 4, 30, "low", "terraform",
               "Git-centric orgs; full audit trail required"),
    InfraModel("Control-plane-based (Crossplane)", 5, 2, "low", "kubernetes",
               "Kubernetes-native orgs; large scale"),
]

for m in MODELS:
    print(f"\n{m.name}:")
    print(f"  Self-service: {'★' * m.self_service_score}")
    print(f"  Lead time: {m.lead_time_minutes:.0f} min ({m.lead_time_minutes/60:.1f} hours)")
    print(f"  Drift risk: {m.drift_risk}")
    print(f"  Skill required: {m.team_skill_required}")
    print(f"  Best for: {m.best_for}")
```

## 8. Hands-on lab

There is no technical lab for this lesson. The lab work is in C23-L13 (Crossplane).

**Design exercise:** For each of these Brewbase infrastructure requests, choose the appropriate self-service model and justify:
1. Developer needs a Redis cache for feature development (5 mins, low risk)
2. Team needs a production PostgreSQL database (1 hour, medium risk, requires encryption-at-rest)
3. Platform team needs to provision a new AWS account for a new GCC project (1 week lead time, high risk)
4. Team needs to rotate the connection credentials for an existing database (immediate, automated)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using control-plane-based model without Kubernetes expertise | Teams cannot debug stuck Crossplane resources | Provide runbooks for common errors (C23-L15); run training before launch |
| Module-based without state ownership design | State conflicts when multiple teams apply simultaneously | Each team or service gets its own Terraform workspace |
| No quota policy on Crossplane APIs | Teams provision large/expensive resources without approval | Add Kyverno policy to enforce size limits and require approval for large instances |

## 10. Best practices

1. **Start with the simplest model that eliminates the ticket** — a Terraform module that teams run themselves is better than a ticket, even if it is not Kubernetes-native.
2. **Design state ownership before the first module** — in module-based models, state management is the most common source of operational problems.
3. **Add cost visibility** — whatever model you choose, teams should see the estimated cost before provisioning; a platform that makes it easy to spend money accidentally creates financial risk.
4. **Retain tickets for genuinely high-risk requests** — not every infrastructure request should be self-service; production database provisioning for sensitive data may legitimately require approval.
5. **Plan the migration path between models** — organisations evolve; build the module-based model today, with an interface that can be preserved when the team migrates to Crossplane.

## 11. Knowledge check

1. The key advantage of the control-plane-based model (Crossplane) over module-based (Terraform) is:
   a) Terraform requires a license; Crossplane is open source
   b) The controller continuously reconciles desired state, eliminating drift — if someone manually modifies the provisioned resource, the controller detects the drift and corrects it; Terraform only reconciles when `apply` is run
   c) Crossplane is faster to provision resources
   d) Terraform modules cannot be versioned

2. State ownership is a critical design decision in module-based IaC because:
   a) Terraform state files are encrypted
   b) If two teams run `terraform apply` against the same state file simultaneously, the state is locked and one team's apply fails; each team or service must have its own state backend workspace to avoid conflicts
   c) Terraform state files are stored in the team's repository by default
   d) State ownership determines who pays for the provisioned resources

3. The OpenTofu preference over Terraform for new platform work is driven by:
   a) OpenTofu is faster than Terraform
   b) HashiCorp changed Terraform's license to BSL (Business Source License) in 2023 and was acquired by IBM; OpenTofu is the CNCF fork under the Mozilla Public License — preferred for new work to maintain licence flexibility
   c) OpenTofu has more community modules
   d) Terraform does not support Kubernetes providers

4. A Kyverno policy that denies `BrewbaseDatabase` resources with `size: large` is an example of:
   a) Infrastructure drift detection
   b) An approval gate implemented as a Kubernetes admission webhook — high-cost or high-risk infrastructure requests are blocked at the API server level, requiring the platform team to manually create the resource after review
   c) A quota on database storage
   d) A Crossplane composition policy

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the self-service infrastructure model for Brewbase. For each infrastructure type (database, cache, namespace, secrets, cloud account), choose a model and justify. What is the approval policy for each type? What is the quota policy?
2. Research the Atlantis project (GitHub: runatlantis/atlantis). How does Atlantis implement pipeline-based IaC self-service? What is the difference between `plan` and `apply` in Atlantis workflow? How does it handle state locking? Under what circumstances would Atlantis be a better choice than Crossplane for a Brewbase platform?
3. The IBM acquisition of HashiCorp was completed in 2024. Research the current licensing status of Terraform, Vault, and Consul. What is BSL? Can it be used freely for internal tooling? What are the conditions under which BSL prevents use? For a GCC that builds internal tooling (not a competing HashiCorp product), is BSL a problem?

## 13. Lesson summary

Self-service infrastructure models range from ticket-based (no self-service) through module-based and pipeline-based to control-plane-based (Crossplane). Each model offers different trade-offs in lead time, consistency, state ownership, and drift risk. The Kubernetes control-plane model eliminates drift through continuous reconciliation and integrates natively with GitOps. For Brewbase (Kubernetes-native), Crossplane is the right model for databases, caches, and namespaces. Approval gates for high-risk requests are implemented as Kyverno admission policies. Use OpenTofu (CNCF fork, Mozilla Public License) for new IaC work; retain tickets for genuinely high-risk, infrequent provisioning.

## 14. Further learning

- [Crossplane documentation](https://docs.crossplane.io/) — official reference
- [OpenTofu project](https://opentofu.org/) — CNCF fork of Terraform
- [Atlantis](https://www.runatlantis.io/) — pipeline-based IaC automation
- [Platform engineering self-service (CNCF)](https://tag-app-delivery.cncf.io/whitepapers/platforms/#provisioning) — white paper provisioning section
