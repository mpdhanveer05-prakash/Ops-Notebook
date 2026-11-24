---
id: C23-L21
title: "Operating and upgrading the platform"
course: C23
module: C23-M5
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

A platform is not built once and left running. This lesson covers the operational discipline of running the Brewbase IDP: Backstage upgrades, Kubernetes minor version upgrades, Crossplane provider updates, certificate rotation, and the platform team's on-call responsibilities.

## 2. Prerequisites

- C23-L04: Backstage architecture and a local portal
- C23-L13: Crossplane providers, managed resources and compositions
- C22-L01: What SRE is and what SREs do

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Plan and execute a Backstage minor version upgrade safely
2. Upgrade Kubernetes minor versions on a kind cluster without breaking platform services
3. Manage Crossplane provider and function version updates
4. Define the platform team's on-call responsibilities and escalation policy

## 4. Conceptual explanation

### Backstage upgrade procedure

Backstage releases a new minor version approximately every 2 weeks. Each release has a one-line upgrade guide at `backstage.github.io/upgrade-helper/`.

**Brewbase Backstage upgrade SOP:**

1. **Check the upgrade-helper** — diffs between the current and target version; lists breaking changes in app configuration, package APIs, and plugin interfaces.

2. **Run in a test environment first** — the kind cluster is the test environment; upgrade there before the production portal.

3. **Update packages:**
   ```bash
   npx @backstage/cli versions:bump --pattern 'minor'
   npm install
   npm run build:all  # catch TypeScript compilation errors
   ```

4. **Run template dry-runs** — run all registered templates with test values:
   ```bash
   for template in templates/*/template.yaml; do
     npx @backstage/cli template:preview --template "$template" \
       --values '{"serviceName":"test","owner":"group:platform-team"}' \
       || { echo "FAILED: $template"; exit 1; }
   done
   ```

5. **Test the full portal** — click through all major portal features: catalog search, TechDocs, Kubernetes tab, scaffolder templates.

6. **Deploy to production** — build the production image, load into kind (or push to registry), roll out the new Backstage deployment.

7. **Monitor for 24 hours** — watch Backstage pod logs and error rate; revert if error rate spikes.

**Revert procedure:** `helm rollback backstage` or `kubectl rollout undo deployment/backstage -n backstage`.

### Kubernetes minor version upgrades

Brewbase runs on kind. For a real GCC, this is a managed Kubernetes service (EKS, GKE, AKS). The upgrade procedure is similar.

**Kubernetes minor version upgrade risks:**
- API deprecations: APIs removed in a new Kubernetes version that platform components use
- CRD changes: Crossplane, Kyverno, Argo CD may need a new version for compatibility
- Node drain and pod eviction

**Brewbase kind upgrade SOP:**
```bash
# Check current version
kubectl version --short

# Check API deprecations (pluto tool)
docker run -it --rm \
  -v ~/.kube:/root/.kube \
  us-docker.pkg.dev/fairwinds-ops/oss/pluto:latest detect-all-in-cluster

# Check compatibility matrix
# - Crossplane: https://docs.crossplane.io/latest/install/#supported-kubernetes-versions
# - Kyverno: https://kyverno.io/docs/installation/#compatibility-matrix
# - Argo CD: https://argo-cd.readthedocs.io/en/stable/operator-manual/installation/

# Upgrade kind cluster (delete and recreate for kind)
kind delete cluster --name brewbase-platform
kind create cluster --config kind-config.yaml --image kindest/node:v1.32.0

# Reinstall platform components
kubectl apply -f platform/argocd/
kubectl apply -f platform/crossplane/
kubectl apply -f platform/kyverno/
kubectl apply -f platform/backstage/
```

For production: use a managed Kubernetes service's upgrade path (EKS `aws eks update-cluster-version`, GKE console/gcloud) with a maintenance window.

### Crossplane provider and function version updates

Crossplane providers are OCI packages. Version updates should be tested before applying to production:

```bash
# Check current provider version
kubectl get provider provider-helm -o jsonpath='{.spec.package}'

# Check latest available version (Upbound marketplace)
# Update provider-helm.yaml: v0.19.0 → v0.20.0
kubectl apply -f crossplane/providers/provider-helm.yaml

# Watch the update
kubectl get provider provider-helm -w
# Expected: Installed=True, Healthy=True within 2-3 minutes

# Test: create a test claim and verify the Release is created
kubectl apply -f tests/provider-helm-smoke-test.yaml
kubectl wait brewbasedatabaseclaim/provider-test --for=condition=Ready --timeout=120s -n platform-test
kubectl delete -f tests/provider-helm-smoke-test.yaml
```

### Platform team on-call responsibilities

The platform team is on-call for the platform itself — Backstage portal, Crossplane, Kyverno, Argo CD. They are **not** on-call for services built on the platform.

**Platform on-call scope:**
- Backstage portal unavailable or degraded
- Crossplane controller not reconciling (all claims stuck)
- Kyverno webhook degraded (blocking all deployments or failing open)
- Argo CD not syncing (all applications stuck)

**Platform on-call scope NOT included:**
- A specific service's database claim is stuck (team on-call handles; platform on-call escalation path exists)
- A team's CI pipeline is failing
- A team's golden path template run failed (platform on-call handles if the template itself is broken)

**On-call rotation:** 1 week rotations; minimum 4 engineers in the rotation (C22-L22). Platform on-call uses the same tooling as the SRE on-call (PagerDuty or similar).

**Platform availability SLO:** 99.9% (43 minutes/month downtime budget). Backstage portal is the primary measure.

```yaml
# platform-slo.yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: platform-availability-slo
  namespace: backstage
spec:
  groups:
    - name: platform.slo
      rules:
        - record: backstage_availability_ratio
          expr: |
            sum(rate(http_requests_total{job="backstage", status!~"5.."}[5m]))
            / sum(rate(http_requests_total{job="backstage"}[5m]))
        - alert: BackstageAvailabilityBelowSLO
          expr: backstage_availability_ratio < 0.999
          for: 5m
          labels:
            severity: page
            team: platform
          annotations:
            summary: "Backstage availability below 99.9% SLO"
```

### Certificate rotation

Backstage, Kyverno, and Argo CD use TLS certificates. In a production cluster, certificates are managed by cert-manager.

```yaml
# platform/cert-manager/backstage-certificate.yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: backstage-tls
  namespace: backstage
spec:
  secretName: backstage-tls-secret
  dnsNames:
    - backstage.brewbase.internal
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  duration: 2160h    # 90 days
  renewBefore: 720h  # Renew 30 days before expiry (automated)
```

cert-manager renews certificates automatically 30 days before expiry. Alert on `certmanager_certificate_expiry_seconds < 604800` (7 days) for any certificate that cert-manager missed.

## 5. Architecture and working principles

```mermaid
graph TD
    CHANGE["Platform change\n(Backstage upgrade, K8s upgrade, provider update)"]
    TEST["Test environment\n(kind cluster, template dry-runs)"]
    REVIEW["Change review\n(PR + platform team approval)"]
    DEPLOY["Canary / staged deploy\n(one node or one component at a time)"]
    MONITOR["Monitor 24h\n(error rate, claim reconciliation, portal availability)"]
    ROLLBACK["Rollback plan\n(helm rollback / kubectl rollout undo)"]

    CHANGE --> TEST --> REVIEW --> DEPLOY --> MONITOR
    MONITOR -- "if error spike" --> ROLLBACK

    style CHANGE fill:#1565c0,color:#fff
    style MONITOR fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The Backstage upgrade that broke 3 plugins:** A platform team upgraded Backstage by 4 minor versions without reading the upgrade-helper. Three community plugins had breaking API changes. The platform portal was unavailable for 4 hours while the team debugged and downgraded the plugins. Post-incident: Backstage upgrades limited to 1 minor version at a time; upgrade-helper reviewed before every upgrade; template dry-runs added to the CI for every Backstage package update.

**The Kyverno webhook that failed closed:** A platform team upgraded Kyverno from 1.11 to 1.12. The new Kyverno pods had a startup issue. The webhook was configured `failurePolicy: Fail` (fail closed). For 8 minutes, every deployment across the entire cluster was blocked (admission webhook timeout). Teams were paged across all teams. Fix: change to `failurePolicy: Ignore` during the upgrade maintenance window; revert to `Fail` after Kyverno is healthy. Lesson: plan for the admission webhook's availability during component upgrades.

**The cert-manager alert that prevented expiry:** A platform team's cert-manager missed a renewal for the Backstage certificate (the ACME challenge was blocked by a network policy that had been updated). The cert-manager `CertificateExpiry < 7d` alert fired 6 days before expiry. The platform team investigated, found the blocked ACME challenge, added a NetworkPolicy exception, and renewed the certificate with 5 days to spare. Without the alert, the Backstage portal would have gone offline.

## 7. Technical demonstration

```bash
# Backstage upgrade: bump all packages by one minor version
npx @backstage/cli versions:bump --pattern 'minor'

# Check for breaking changes
cat node_modules/@backstage/core-components/CHANGELOG.md | head -100

# Run template dry-runs (all templates)
for template in templates/*/template.yaml; do
  echo "Testing: $template"
  npx @backstage/cli template:preview --template "$template" \
    --values '{"serviceName":"smoke-test","owner":"group:platform-team","description":"smoke test"}' \
    && echo "PASS" || { echo "FAIL: $template"; FAILED=1; }
done
[ -z "$FAILED" ] && echo "All templates pass" || exit 1

# Kubernetes: check for deprecated APIs before upgrade
docker run --rm \
  -v ~/.kube:/root/.kube:ro \
  us-docker.pkg.dev/fairwinds-ops/oss/pluto:latest detect-all-in-cluster \
  --target-versions k8s=v1.32.0
```

## 8. Hands-on lab

There is no technical lab for this lesson. The upgrade procedures are documented as runbooks and tested in C23-L25.

**Design exercise:** Write the Brewbase platform upgrade runbook for a Backstage minor version upgrade. It should cover: pre-checks, the upgrade command sequence, the template dry-run verification, the rollback procedure, and the post-upgrade monitoring period.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Skipping upgrade-helper | Breaking changes missed; portal unavailable | Always check the upgrade-helper before Backstage upgrades |
| Kyverno `failurePolicy: Fail` during upgrade | Cluster-wide deployment block | Set to `Ignore` during maintenance windows; alert on health during the window |
| No rollback plan | Prolonged outage on failed upgrade | Define and test `helm rollback` / `kubectl rollout undo` before every upgrade |

## 10. Best practices

1. **One minor version at a time** — Backstage and Kubernetes upgrades are safer one step at a time; skipping multiple versions compounds risk.
2. **Test in kind before production** — the local kind cluster is the test environment for all platform upgrades.
3. **Plan for admission webhook availability** — Kyverno, OPA, and cert-manager webhooks can block deployments if they go unhealthy during upgrades; plan maintenance windows.
4. **Alert on certificate expiry 7 days out** — cert-manager automates renewal but can fail; a 7-day alert gives time to fix without an outage.
5. **Define the rollback plan before every upgrade** — not after the upgrade fails; for Helm releases, `helm rollback`; for Kubernetes manifests, `kubectl rollout undo`.

## 11. Knowledge check

1. The Backstage upgrade-helper is used to:
   a) Automatically upgrade Backstage packages
   b) Show the diff between two Backstage versions — highlighting breaking changes in app configuration, plugin APIs, and dependency versions — so the platform team can prepare for and test the changes before upgrading
   c) Validate Backstage templates
   d) Monitor Backstage portal availability

2. Setting Kyverno `failurePolicy: Fail` (fail closed) is dangerous during a Kyverno upgrade because:
   a) Kyverno cannot be upgraded while admitting resources
   b) If the new Kyverno pods are unhealthy during startup, the admission webhook times out and all resource admissions across the cluster fail — blocking every deployment for the duration of the unhealthy period
   c) `failurePolicy: Fail` requires Kubernetes 1.32+
   d) Kyverno webhooks cannot be `Fail` and `Ignore` at the same time

3. The platform team's on-call scope (Backstage, Crossplane, Kyverno, Argo CD) intentionally excludes individual teams' service issues because:
   a) Teams are responsible for their own on-call
   b) The platform team is responsible for the shared infrastructure layer; individual service issues (a specific database claim stuck, a team's CI failure) are the service team's responsibility — the platform team is the escalation path when the service team determines the root cause is in the platform itself
   c) The platform team does not have access to service namespaces
   d) Service issues are handled by the SRE team (C22)

4. cert-manager `failurePolicy` and `renewBefore` settings work together to prevent certificate expiry because:
   a) They are unrelated settings
   b) `renewBefore` triggers automated renewal N hours before expiry (allowing time for ACME retries if the first attempt fails); the `CertificateExpiry < 7d` alert catches renewals that cert-manager missed (network policy blocking ACME, DNS misconfiguration), giving the platform team time to intervene before the certificate expires
   c) cert-manager requires both settings to be set
   d) `renewBefore` is only needed for self-signed certificates

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete Backstage upgrade runbook for the Brewbase platform. Format it as a TechDocs page. Include: pre-upgrade checks (upgrade-helper, plugin changelog review), the upgrade commands, template dry-run verification steps, rollback procedure, post-upgrade monitoring checklist (what to check and for how long).
2. Write the platform team's on-call runbook for "Backstage portal unavailable." The runbook should cover: (a) first actions (check pod status, check ingress, check PostgreSQL), (b) escalation triggers (what escalates to the platform engineer's manager), (c) rollback trigger (what threshold triggers an immediate rollback), (d) post-incident actions (write an incident note; add a regression test).
3. Research how to use `pluto` (Fairwinds OSS tool) to detect deprecated Kubernetes APIs before an upgrade. What is the command to scan all deployed resources in a cluster? What does `pluto` check? How does it compare to the official `kubectl deprecations` approach? Write a Forgejo Actions workflow step that runs `pluto` on every PR that modifies Kubernetes manifests.

## 13. Lesson summary

Platform operations requires the same engineering discipline as operating production services: a tested upgrade procedure, a rollback plan, monitoring for 24 hours after upgrades, and an on-call policy. Backstage upgrades: one minor version at a time, upgrade-helper reviewed, template dry-runs before every version bump. Kubernetes upgrades: check API deprecations with `pluto`, verify compatibility matrix for all platform components, test in kind first. Admission webhooks (Kyverno) must be fail-open during their own upgrades. Certificates are automated by cert-manager with a 7-day expiry alert for missed renewals. The platform team is on-call for the shared infrastructure layer, not for individual service issues.

## 14. Further learning

- [Backstage upgrade-helper](https://backstage.github.io/upgrade-helper/) — version-to-version diff
- [Pluto deprecated API detector](https://github.com/FairwindsOps/pluto) — Kubernetes API deprecation detection
- [Kyverno webhook availability](https://kyverno.io/docs/installation/platform-notes/) — platform notes for admission webhook stability
- [cert-manager ACME troubleshooting](https://cert-manager.io/docs/troubleshooting/) — certificate renewal failure diagnosis
