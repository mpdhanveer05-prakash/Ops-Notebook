---
id: C21-L13
title: "Troubleshooting: the misconfiguration nobody saw"
course: C21
module: C21-M4
lesson_number: 13
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

A privileged workload and an open security rule reached the cluster despite passing Checkov and Trivy scans. This lesson traces the gap between scanned artefacts and deployed artefacts — four injected faults that explain how "scanned clean" and "deployed dangerous" coexist. Finding and closing these gaps teaches the limits of pre-deployment scanning and the need for admission control as a later layer.

## 2. Prerequisites

- C21-L12: IaC security with Checkov and Trivy

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose why a privileged workload reached a cluster despite passing IaC scans
2. Trace the gap between scanned artefacts and deployed artefacts for each fault type
3. Close each gap with a scanning change or a later control
4. Explain why admission control is needed as defence in depth

## 4. Conceptual explanation

### The four IaC scanning gaps

| Gap | How it appears | Root cause |
|---|---|---|
| **Production values file** | Base chart scanned; prod values not | Helm rendered with `values.yaml`; `values.prod.yaml` overrides `privileged: false` → `true` |
| **Blanket skip comment** | Finding suppressed with no reason | `#checkov:skip=CKV_K8S_6:` without justification — passes review, hides issue |
| **Unfetched remote module** | Terraform references a remote module not downloaded | `terraform init` not run before scan; remote module code not evaluated |
| **Stale policy bundle** | Scanner uses outdated rules | Policy bundle pinned to 6-month-old version; new check for `hostPID: true` not present |

### Gap 1: Production values file

```yaml
# charts/brewbase/values.yaml (base — what CI scans)
securityContext:
  privileged: false
  runAsNonRoot: true

# charts/brewbase/values.prod.yaml (production — what deploys)
# This overrides the base values:
securityContext:
  privileged: true  # required by legacy monitoring agent
```

**Fix:** Render and scan with all values files in CI:
```bash
helm template brewbase charts/brewbase/ -f charts/brewbase/values.prod.yaml > rendered-prod.yaml
checkov -f rendered-prod.yaml
```

### Gap 2: Blanket skip comment

```hcl
# BEFORE — suppresses finding silently
resource "aws_security_group_rule" "debug_access" {
  #checkov:skip=CKV_AWS_25: 
  type        = "ingress"
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = ["0.0.0.0/0"]
}

# AFTER — requires a reason and sets an expectation
resource "aws_security_group_rule" "debug_access" {
  #checkov:skip=CKV_AWS_25: "Temporary debug access; remove before 2026-12-31. Ticket: BREW-9876"
  type        = "ingress"
  from_port   = 22
  to_port     = 22
  protocol    = "tcp"
  cidr_blocks = ["10.0.0.0/8"]  # restrict to internal CIDR at minimum
}
```

**Fix:** A code review lint rule (Semgrep) that flags `checkov:skip` without a non-empty reason:

```yaml
# semgrep: flag empty checkov skip comments
rules:
  - id: checkov-skip-without-reason
    pattern: |
      #checkov:skip=$RULE:
    message: "Checkov skip must include a reason: #checkov:skip=$RULE: reason"
    languages: [hcl, terraform]
    severity: WARNING
```

### Gap 3: Unfetched remote module

```hcl
# Terraform references a remote module
module "db" {
  source  = "terraform-aws-modules/rds/aws"
  version = "5.0.0"
  # module code lives in .terraform/modules/db/
  # NOT downloaded when checkov runs without terraform init
  
  storage_encrypted = false  # would be caught IF module was available
}
```

**Fix:** Run `terraform init` before Checkov in CI:

```bash
terraform init -backend=false  # -backend=false avoids needing backend credentials
checkov -d . -f tfplan.json
```

Alternatively, use `--download-external-modules true` in Checkov:
```bash
checkov -d infra/ --download-external-modules true
```

### Gap 4: Stale policy bundle

```bash
# Check the installed Checkov version and rule count
checkov --version
checkov --list | wc -l  # number of active checks

# Policy bundles pinned in CI — if pinned to old version, new checks are missing
pip install checkov==3.0.0  # 6-month-old version
# vs
pip install checkov  # latest, with new checks

# Fix: pin to a recent version; audit pin every sprint
pip install checkov==3.2.xxx  # pin recent version; update regularly
```

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant DEV as Developer
    participant CI as CI pipeline
    participant SCAN as Checkov/Trivy
    participant DEPLOY as kubectl apply
    participant CLUSTER as Cluster

    DEV->>CI: Push Helm chart change
    CI->>SCAN: Scan charts/brewbase/ with values.yaml
    SCAN->>CI: Pass (base values: privileged=false)
    CI->>DEPLOY: helm upgrade --values values.prod.yaml
    DEPLOY->>CLUSTER: rendered with values.prod.yaml: privileged=true
    
    Note over CLUSTER: Privileged pod running despite scan passing
    Note over CI: Gap: CI scanned base values; deploy used prod values
```

## 6. Real-world engineering examples

**The prod values file that bypassed 6 months of scanning:** A platform team scanned their Helm chart base values in CI for 6 months. The chart had two values files: `values.yaml` (CI scanned this) and `values.prod.yaml` (production only, not in CI scan scope). The production values enabled `hostNetwork: true` and `privileged: true` for a legacy network monitoring agent. The cluster ran with these settings for 6 months. Discovery came via a Kubernetes admission policy audit, not the CI scan. Post-incident: CI renders the chart with every `values.*.yaml` variant and scans each.

**The skip comment from a "temporary" workaround:** A developer added `#checkov:skip=CKV_AWS_25:` (empty reason) to bypass a failing check for an open security group rule. The check was for port 22 open to `0.0.0.0/0` — a debug rule added "just for today." The skip had no reason, no ticket, no expiry. 11 months later, the debug rule was still open and the skip was still there. Discovery came from an external penetration test. Post-incident: Semgrep rule added to CI that fails any `#checkov:skip` without a non-empty reason.

**The remote module that was never scanned:** A team's Terraform `main.tf` used a remote PostgreSQL RDS module from the Terraform Registry. CI ran Checkov without `terraform init`. The remote module defined its own security group rules — with an open inbound rule. Checkov could not scan what it had not downloaded. Post-incident: `terraform init -backend=false` added before Checkov in CI; `--download-external-modules true` added to Checkov invocation.

## 7. Technical demonstration

```bash
# Setup the broken lab environment
bash labs/LAB13_misconfiguration/setup_broken_state.sh

# This introduces 4 gaps:
# 1. CI scans only values.yaml; values.prod.yaml sets privileged: true
# 2. A security group rule has an empty checkov:skip comment
# 3. Terraform module uses a remote module; terraform init not run before scan
# 4. Checkov pinned to an old version missing the hostPID check

# --- Diagnose Gap 1: Production values file ---
# Check what values files exist
ls charts/brewbase/values*.yaml
# → values.yaml values.prod.yaml

# Check what CI scans
grep -n "helm template\|checkov" .github/workflows/iac-scan.yml
# → helm template brewbase charts/brewbase/ (no -f flag!)

# Verify prod values has privileged: true
grep -n "privileged" charts/brewbase/values.prod.yaml
# → privileged: true

# Fix: render with prod values
helm template brewbase charts/brewbase/ -f charts/brewbase/values.prod.yaml > /tmp/rendered-prod.yaml
checkov -f /tmp/rendered-prod.yaml
# → CKV_K8S_16: container is privileged [FAILED]

# --- Diagnose Gap 2: Empty skip comment ---
grep -rn "checkov:skip.*:" infra/terraform/ | grep -v "[a-zA-Z]$"
# → infra/terraform/security_groups.tf:12: #checkov:skip=CKV_AWS_25:

# Fix: add Semgrep lint
semgrep --config=policies/checkov-skip-without-reason.yml infra/

# --- Diagnose Gap 3: Unfetched remote module ---
checkov -d infra/terraform/ 2>&1 | grep "module"
# → Warning: Module not downloaded, skipping: module.db

ls infra/terraform/.terraform/ 2>/dev/null
# → (empty or missing — terraform init not run)

# Fix: run terraform init first
cd infra/terraform
terraform init -backend=false
cd -
checkov -d infra/terraform/
# → CKV_AWS_161: module.db.aws_db_instance: storage_encrypted is false [FAILED]

# --- Diagnose Gap 4: Stale policy bundle ---
checkov --version
# → checkov 3.0.xxx (old version)

checkov --check CKV_K8S_17  # hostPID check — not present in old version
# → No checks found with id CKV_K8S_17

# Fix: update Checkov
pip install --upgrade checkov
checkov --check CKV_K8S_17 -f /tmp/rendered-prod.yaml
# → CKV_K8S_17: pod spec hostPID [FAILED]

# --- Write incident note ---
cat > INCIDENT_NOTE_L13.md << 'EOF'
# Incident Note: Misconfiguration that IaC scans missed

## Date
2026-11-24

## Summary
Four gaps allowed a privileged workload and an open security group rule
to reach the cluster despite passing Checkov and Trivy scans.

## Root causes
1. CI scanned base Helm values, not production values
2. Empty checkov:skip comment suppressed security group finding
3. terraform init not run; remote module not downloaded before scan
4. Checkov pinned to old version missing hostPID check

## Fixes applied
1. CI renders chart with every values.*.yaml variant
2. Semgrep rule flags empty skip comments
3. terraform init -backend=false added before Checkov in CI
4. Checkov version updated to latest; version review added to quarterly sprint

## Later control that would have caught this
Admission control (Gatekeeper/Kyverno) would have rejected the privileged pod
at deploy time regardless of scanning gaps. This is taught in C21-L19 and C21-L20.
EOF
```

## 8. Hands-on lab

See [labs/LAB13_misconfiguration/README.md](../labs/LAB13_misconfiguration/README.md).

**Goal:** A kind cluster runs a Brewbase release that is privileged and exposes Valkey without authentication, yet every IaC scan passed. Find each of the four injected faults, fix the scans, and write an incident note naming which later control (admission policy) would have stopped it.

**Success criteria:**
- All four faults identified, documented and fixed
- After fix: Checkov and Trivy detect the privileged container and open access rule
- Incident note with root cause for each gap
- One paragraph on how admission control (C21-L19/L20) prevents this class of gap

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Fixing only the scan; not the underlying resource | Scan passes but vulnerability not removed | Fix the IaC resource AND the scan configuration |
| Rendering with one values file only | Other values files still not scanned | Script must loop over all `values.*.yaml` files |
| Running `terraform init` with real backend | Requires cloud credentials in CI | Use `-backend=false` or `TF_CLI_ARGS="-backend=false"` |

## 10. Best practices

1. **Scan every values file variant** — base chart values are often the safest; production values override them.
2. **Never allow empty `checkov:skip` reasons** — a Semgrep rule in pre-commit enforces this.
3. **Run `terraform init -backend=false` before scanning** — downloads remote modules without touching backend state.
4. **Update scanner versions on a schedule** — pin to a recent version; review pins every sprint.
5. **Treat admission control as a mandatory second layer** — IaC scanning has gaps; admission policies at the API server have fewer.

## 11. Knowledge check

1. A Helm chart base values file passes Checkov. Why might the deployed workload still have a misconfiguration?
   a) Checkov does not support Helm charts
   b) A production values override file sets `privileged: true`, overriding the `privileged: false` in the base
   c) Checkov scans the chart source, not the rendered templates
   d) Helm values files use a different syntax that Checkov cannot read

2. A `#checkov:skip=CKV_AWS_25:` comment with no reason after the colon:
   a) Causes Checkov to report the skip but still flag the finding
   b) Silently suppresses the finding; a reviewer cannot determine the justification
   c) Is treated as a syntax error by Checkov
   d) Only suppresses the finding if a corresponding entry exists in a central allowlist

3. Checkov reports "Module not downloaded, skipping" for a Terraform remote module because:
   a) The module is from a private registry that requires authentication
   b) `terraform init` was not run before the scan, so the module code was not downloaded
   c) Checkov does not support Terraform modules from the registry
   d) The module uses a Terraform version incompatible with Checkov

4. The key lesson from "scanned clean, deployed dangerous" is that:
   a) IaC scanners are unreliable and should not be used
   b) Build-time scanning has gaps — admission control at deploy time provides a second check that cannot be bypassed by scan configuration
   c) Production values files should be excluded from scanning
   d) Remote modules should always be pinned to a local copy

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Semgrep rule that detects `#checkov:skip=` comments with an empty reason in Terraform HCL files. The rule should match `#checkov:skip=CKV_xxx:` with nothing after the colon, or only whitespace.
2. Research how Kyverno's `verifyImages` policy (taught in C21-L20) would have caught the privileged workload at admission time, even if the IaC scan missed it. Write a one-paragraph comparison of the two layers (IaC scan vs admission policy) for this specific misconfiguration.
3. Design a CI pipeline that scans a Helm chart's security posture with all values file variants. The pipeline should: (a) discover all `values.*.yaml` files automatically, (b) render the chart with each, (c) run Checkov and Trivy on each rendered output, and (d) fail if any variant produces a HIGH or CRITICAL finding.

## 13. Lesson summary

Four gaps explain how "scanned clean, deployed dangerous" happens: CI scans base values while production uses override values; empty skip comments suppress findings without justification; remote Terraform modules are not downloaded before scanning; stale policy bundles miss new checks. Each gap has a targeted fix: render all values variants; lint skip comments; `terraform init -backend=false`; keep scanners updated. These fixes reduce but cannot eliminate scanning gaps — admission control (C21-L19, C21-L20) provides a mandatory second layer at the Kubernetes API server.

## 14. Further learning

- [Helm values inheritance](https://helm.sh/docs/chart_template_guide/values_files/) — how values files override each other
- [Checkov skip comments](https://www.checkov.io/2.Basics/Suppressing%20and%20Skipping%20Policies.html) — suppression syntax
- [Terraform init `-backend=false`](https://developer.hashicorp.com/terraform/cli/commands/init#backend-false) — initialising without backend
- [OPA Gatekeeper](https://open-policy-agent.github.io/gatekeeper/) — admission control as the second layer
