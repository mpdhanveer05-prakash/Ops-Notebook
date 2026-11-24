---
id: C23-L17
title: "Tenant onboarding automation"
course: C23
module: C23-M5
lesson_number: 17
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Onboarding a new engineering team manually — creating namespaces, RBAC, quotas, catalog entries, and Forgejo organisations — takes hours and introduces inconsistency. This lesson automates Brewbase team onboarding through a Backstage template that provisions all platform resources in one operation.

## 2. Prerequisites

- C23-L16: Multi-tenancy models and namespace design
- C23-L09: Software templates with the Backstage scaffolder

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify all resources that must be created when a new team joins the platform
2. Implement a team onboarding Backstage template
3. Write an idempotent onboarding script that can safely re-run
4. Test that an onboarded team can use the platform immediately after onboarding

## 4. Conceptual explanation

### What onboarding provisions

For a new Brewbase team, onboarding creates:

| Resource | Type | Purpose |
|---|---|---|
| `{team}-dev` namespace | Kubernetes | Team workloads (dev environment) |
| `{team}-prod` namespace | Kubernetes | Team workloads (production) |
| RBAC Role + RoleBinding | Kubernetes | Developer and read-only access |
| ResourceQuota | Kubernetes | Noisy-neighbour protection |
| LimitRange | Kubernetes | Default resource requests |
| NetworkPolicy | Kubernetes | Default-deny inter-team isolation |
| Forgejo organisation | Forgejo | Team's Git namespace |
| Backstage Group entity | Catalog | Team ownership in the catalog |
| Team Slack channel | Slack | (Optional) communication channel |

### The onboarding Backstage template

```yaml
# templates/onboard-team/template.yaml
apiVersion: scaffolder.backstage.io/v1beta3
kind: Template
metadata:
  name: onboard-brewbase-team
  title: Onboard a new Brewbase engineering team
  description: Creates namespaces, RBAC, quotas, and Forgejo org for a new team
  tags: [platform, onboarding, admin]
spec:
  owner: group:platform-team
  type: team-onboarding

  parameters:
    - title: Team details
      required: [teamName, teamSlug, primaryContact, devQuota, prodQuota]
      properties:
        teamName:
          title: Team display name
          type: string
          description: e.g. "Orders Engineering"
        teamSlug:
          title: Team slug (lowercase, hyphenated)
          type: string
          pattern: '^[a-z][a-z0-9-]*$'
          description: e.g. "orders-team" — used for namespace names
        primaryContact:
          title: Primary contact
          type: string
          ui:field: EntityPicker
          ui:options:
            catalogFilter:
              kind: User
        devQuota:
          title: Dev environment quota
          type: string
          default: standard
          enum: [small, standard, large]
          description: "small=2CPU/4Gi, standard=4CPU/8Gi, large=8CPU/16Gi"
        prodQuota:
          title: Production environment quota
          type: string
          default: standard
          enum: [standard, large, xlarge]

  steps:
    - id: provision-namespaces
      name: Provision Kubernetes namespaces
      action: brewbase:provision-team-namespaces
      input:
        teamSlug: ${{ parameters.teamSlug }}
        devQuota: ${{ parameters.devQuota }}
        prodQuota: ${{ parameters.prodQuota }}

    - id: create-forgejo-org
      name: Create Forgejo organisation
      action: brewbase:create-forgejo-org
      input:
        orgName: ${{ parameters.teamSlug }}
        description: ${{ parameters.teamName }} code repositories

    - id: register-catalog-group
      name: Register team in Backstage catalog
      action: catalog:register
      input:
        repoContentsUrl: ${{ steps.create-forgejo-org.output.repoContentsUrl }}
        catalogInfoPath: '/catalog-info.yaml'

  output:
    links:
      - title: Team namespace (dev)
        url: https://backstage.brewbase.internal/catalog/default/group/${{ parameters.teamSlug }}
      - title: Forgejo organisation
        url: http://localhost:3001/${{ parameters.teamSlug }}
```

### The namespace provisioning action

```python
# provision_team_namespaces.py — custom scaffolder action backend

import subprocess
import yaml

QUOTA_SIZES = {
    "small":    {"cpu_requests": "2",  "cpu_limits": "4",  "memory_requests": "4Gi", "memory_limits": "8Gi",  "pods": "15"},
    "standard": {"cpu_requests": "4",  "cpu_limits": "8",  "memory_requests": "8Gi", "memory_limits": "16Gi", "pods": "20"},
    "large":    {"cpu_requests": "8",  "cpu_limits": "16", "memory_requests": "16Gi","memory_limits": "32Gi", "pods": "40"},
    "xlarge":   {"cpu_requests": "16", "cpu_limits": "32", "memory_requests": "32Gi","memory_limits": "64Gi", "pods": "80"},
}

def generate_namespace_manifest(team_slug: str, environment: str, quota: str) -> dict:
    ns_name = f"{team_slug}-{environment}"
    q = QUOTA_SIZES[quota]
    return {
        "resources": [
            {
                "apiVersion": "v1",
                "kind": "Namespace",
                "metadata": {
                    "name": ns_name,
                    "labels": {"team": team_slug, "environment": environment}
                }
            },
            {
                "apiVersion": "v1",
                "kind": "ResourceQuota",
                "metadata": {"name": f"{ns_name}-quota", "namespace": ns_name},
                "spec": {"hard": {
                    "requests.cpu": q["cpu_requests"],
                    "requests.memory": q["memory_requests"],
                    "limits.cpu": q["cpu_limits"],
                    "limits.memory": q["memory_limits"],
                    "pods": q["pods"],
                }}
            },
            {
                "apiVersion": "v1",
                "kind": "LimitRange",
                "metadata": {"name": f"{ns_name}-limits", "namespace": ns_name},
                "spec": {"limits": [{
                    "type": "Container",
                    "default": {"cpu": "200m", "memory": "256Mi"},
                    "defaultRequest": {"cpu": "50m", "memory": "128Mi"},
                }]}
            },
        ]
    }

def provision_team(team_slug: str, dev_quota: str, prod_quota: str):
    for env, quota in [("dev", dev_quota), ("prod", prod_quota)]:
        manifest = generate_namespace_manifest(team_slug, env, quota)
        for resource in manifest["resources"]:
            # kubectl apply --server-side (idempotent)
            proc = subprocess.run(
                ["kubectl", "apply", "--server-side", "-f", "-"],
                input=yaml.dump(resource),
                capture_output=True, text=True
            )
            if proc.returncode != 0:
                raise RuntimeError(f"kubectl apply failed: {proc.stderr}")
            print(f"Applied: {resource['kind']}/{resource['metadata']['name']}")
```

### Idempotency: safe to re-run

The onboarding script uses `kubectl apply --server-side` throughout. If a team is onboarded twice (e.g., the platform team re-runs onboarding after an error), the second run is a no-op for all existing resources. This prevents "already exists" errors that break re-runs.

**Server-side apply vs. client-side apply:**
- `kubectl apply -f` (client-side): may conflict with server-managed fields
- `kubectl apply --server-side -f` (server-side): server resolves conflicts; always idempotent for objects with the same field manager

## 5. Architecture and working principles

```mermaid
graph TD
    PORTAL["Platform engineer fills onboarding form\n(teamSlug, quota)"]
    TEMPLATE["Backstage onboarding template\n(scaffolder steps)"]
    NS_ACTION["brewbase:provision-team-namespaces\n(kubectl apply --server-side)"]
    FORGEJO_ACTION["brewbase:create-forgejo-org\n(Forgejo API)"]
    CATALOG["catalog:register\n(Group entity in Backstage)"]
    READY["Team ready to use platform\n(< 5 minutes from form submission)"]

    PORTAL --> TEMPLATE --> NS_ACTION & FORGEJO_ACTION & CATALOG --> READY

    style PORTAL fill:#1565c0,color:#fff
    style READY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 3-day onboarding that became 5 minutes:** A Hyderabad GCC's platform team onboarded new engineering teams manually. The process involved tickets to: IT (create SSO account), Kubernetes admin (create namespace), Git admin (create org), platform admin (add to Backstage). Average time: 3 days. After the Backstage onboarding template: 5 minutes (platform engineer fills form, all provisioning automated, SSO still manual via IT). The 3-day wait was eliminated except for SSO, which required a separate IT process.

**The non-idempotent script that caused a quota incident:** A platform team's onboarding script used `kubectl create` instead of `kubectl apply`. When the platform team re-ran onboarding for a team (after fixing an error mid-way through), `kubectl create` failed with "already exists" on the namespace. The error was unhandled; the script exited without applying the remaining resources (RBAC, quota). The team was onboarded without ResourceQuota — their workloads ran unconstrained for 2 weeks until the quota was manually added. Fix: replace `kubectl create` with `kubectl apply --server-side` throughout.

**The SSO gap:** A platform team automated everything except SSO (Active Directory group creation + Kubernetes OIDC group mapping). New teams could not log in to `kubectl` for 2 days after onboarding because IT had a separate queue for AD groups. Fix: the onboarding template creates a Jira ticket in the IT queue at the same time as it provisions Kubernetes resources. Teams receive both the Kubernetes resources and the IT ticket in <5 minutes; the SSO provisioning time was unchanged but it no longer blocked the Kubernetes setup.

## 7. Technical demonstration

```bash
# Test the onboarding script manually for a new team
python3 provision_team_namespaces.py

# Verify namespace creation
kubectl get namespaces -l team=loyalty-team

# Verify RBAC
kubectl get rolebinding -n loyalty-team-dev

# Verify quota
kubectl describe resourcequota -n loyalty-team-dev

# Test idempotency: run again
python3 provision_team_namespaces.py  # should output "configured" not "created"

# Test that an RBAC-scoped user can create a database claim
kubectl auth can-i create brewbasedatabaseclaims \
  --namespace=loyalty-team-dev \
  --as-group=loyalty-team \
  --as=test-user
# Expected: yes
```

## 8. Hands-on lab

**Lab C23-LAB17: Onboard the loyalty team**

Implement and run the full onboarding template for a new `loyalty-team`, provisioning all Kubernetes resources, a Forgejo organisation, and a Backstage catalog Group entity.

**Success criteria:**
- `loyalty-team-dev` and `loyalty-team-prod` namespaces created with correct labels
- ResourceQuota applied to both namespaces
- LimitRange applied with default requests
- NetworkPolicy default-deny applied
- Forgejo organisation `loyalty-team` created
- Backstage catalog shows `loyalty-team` Group entity
- Idempotency test: running onboarding twice produces no errors
- RBAC test: a mock loyalty-team user can create a `BrewbaseDatabaseClaim` in `loyalty-team-dev`

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Non-idempotent onboarding script | Re-runs fail or partially apply | Use `kubectl apply --server-side` throughout |
| Missing NetworkPolicy in onboarded namespace | New team bypasses inter-team isolation | Include NetworkPolicy in the onboarding manifest; test with `kubectl exec` cross-namespace |
| Onboarding template visible to all users | Any developer can onboard a new team | Restrict template access with Backstage permissions: only `platform-team` group can run onboarding templates |

## 10. Best practices

1. **Onboarding is code** — the onboarding manifest (namespaces, RBAC, quotas, NetworkPolicies) is a Kubernetes manifest in the platform repository; changes go through PR review.
2. **Test idempotency** — run the onboarding script twice as part of its CI test; the second run must produce zero "already exists" errors.
3. **Separate provisioning from access** — provisioning Kubernetes resources is fast (seconds); SSO/OIDC group creation may require a separate IT process; don't block the Kubernetes setup waiting for IT.
4. **Off-boarding is as important as onboarding** — the platform must clean up all team resources on team dissolution (namespaces, RBAC, Forgejo org, catalog entities); orphaned namespaces with active workloads are a security risk.
5. **Publish an onboarding SLA** — commit to a time (e.g., "platform resources ready in <10 minutes of form submission"); measure and report on it.

## 11. Knowledge check

1. `kubectl apply --server-side` is preferred over `kubectl create` for onboarding automation because:
   a) Server-side apply is faster than client-side apply
   b) Server-side apply is idempotent — it creates the resource on first run and updates it on subsequent runs without error; `kubectl create` fails with "already exists" on re-runs, which breaks automation that re-runs after errors
   c) Server-side apply does not require RBAC permissions
   d) Server-side apply validates schemas automatically

2. The key benefit of automating team onboarding through a Backstage template is:
   a) It eliminates the need for RBAC
   b) It reduces onboarding time from days (manual tickets across multiple teams) to minutes, ensures consistency (every team gets the same RBAC, quotas, and NetworkPolicies), and creates an audit trail (the template run is logged in Backstage)
   c) It allows teams to self-onboard without platform team involvement
   d) It automatically creates SSO accounts

3. A team offboarding procedure must include namespace deletion because:
   a) Kubernetes has a maximum namespace limit
   b) Orphaned namespaces contain workloads, secrets, and infrastructure claims that continue to run and consume resources after the team is dissolved — without deletion, they also represent a security risk (secrets accessible to no one who is authorised)
   c) Namespace deletion releases IP addresses
   d) Backstage requires namespace deletion for group entity cleanup

4. The SSO gap in team onboarding (IT manages AD groups separately from the platform team) is handled by:
   a) Eliminating SSO and using service accounts instead
   b) The onboarding template creates a ticket in the IT queue at the same time as it provisions Kubernetes resources — the two workflows run in parallel, and teams receive their Kubernetes resources immediately while the SSO ticket is in the IT queue
   c) The platform team takes over AD group management
   d) Teams use bearer tokens instead of OIDC groups

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete off-boarding template for a Brewbase team. The template should: list all resources owned by the team (from the Backstage catalog), confirm with the platform engineer, then delete all Kubernetes resources (namespaces, RBAC, quotas) and archive the Forgejo organisation. What safeguards prevent accidental off-boarding? Write the template YAML.
2. Research how other platforms handle team onboarding at scale. The Backstage.io repository itself uses an internal service called "New Team Request" that provisions GitHub teams, Slack channels, and permissions. What pattern do they use? Is it a template, a workflow, or a separate service? How do they handle the SSO gap?
3. Measure the current Brewbase onboarding time (if the platform is in place): from "platform engineer submits the form" to "new team can create a service with the golden path template." What is the longest step? What would it take to get to <5 minutes end-to-end?

## 13. Lesson summary

Team onboarding automation transforms a multi-day manual process into a 5-minute self-service operation. The Backstage template orchestrates namespace creation (with RBAC, ResourceQuota, LimitRange, NetworkPolicy), Forgejo organisation creation, and catalog Group entity registration in one template run. All provisioning uses `kubectl apply --server-side` for idempotency — the script can be safely re-run after errors. The SSO gap (IT-managed AD groups) is handled by opening a parallel ticket. Off-boarding is as important as onboarding: the platform must clean up all team resources to prevent orphaned workloads and security risks.

## 14. Further learning

- [Backstage permissions framework](https://backstage.io/docs/permissions/overview) — restricting who can run which templates
- [Kubernetes server-side apply](https://kubernetes.io/docs/reference/using-api/server-side-apply/) — idempotent apply reference
- [CNCF platform engineering: team onboarding](https://tag-app-delivery.cncf.io/whitepapers/platforms/#onboarding) — white paper reference
