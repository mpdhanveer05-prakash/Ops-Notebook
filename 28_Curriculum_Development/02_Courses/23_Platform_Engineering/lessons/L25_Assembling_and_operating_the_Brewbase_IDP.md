---
id: C23-L25
title: "Assembling and operating the Brewbase IDP"
course: C23
module: C23-M5
lesson_number: 25
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 240
---

## 1. Lesson introduction

This capstone lesson assembles the full Brewbase Internal Developer Platform from all previous C23 lessons: Backstage portal, Crossplane, Kyverno, Argo CD, External Secrets Operator, Golden Path templates, scorecard, and multi-tenant namespace design. After this lesson, the platform is running and a new team can go from "no account" to "first production deployment" in under 30 minutes.

## 2. Prerequisites

All C23 lessons (L01–L24).

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install and configure all Brewbase IDP components on a kind cluster in the correct dependency order
2. Run the full golden path end-to-end: team onboarding → service creation → production deployment
3. Verify the platform against the CNCF maturity model scorecard
4. Measure T0→T5 and all DORA metrics from day one

## 4. Conceptual explanation

### Brewbase IDP component inventory

| Component | Version | Purpose | Installed via |
|---|---|---|---|
| kind cluster | v1.31+ | Local Kubernetes platform | kind CLI |
| Argo CD | 2.14+ | GitOps deployment engine | Helm |
| Crossplane | 2.0+ | Infrastructure API (Kubernetes-native) | Helm |
| provider-helm | 0.19+ | In-cluster Helm release provisioning | Crossplane package |
| Kyverno | 1.12+ | Admission policy enforcement | Helm |
| External Secrets Operator | 0.10+ | Secret management | Helm |
| kube-prometheus-stack | 65+ | Prometheus, Alertmanager, Grafana | Helm |
| Backstage | latest stable | Developer portal | Docker + Helm |
| Forgejo | 1.21+ | Git server + CI (Forgejo Actions) | kind kind + Helm |
| OpenCost | 1.11+ | Kubernetes cost visibility | Helm |
| VPA | 1.0+ | Right-sizing recommendations | kubectl apply |
| cert-manager | 1.16+ | TLS certificate management | Helm |

### Installation order

Dependencies require this installation sequence:

```
1. kind cluster (base)
2. cert-manager (required by Kyverno, Argo CD)
3. kube-prometheus-stack (Prometheus for monitoring)
4. Argo CD (GitOps engine)
5. Crossplane + provider-helm + function-patch-and-transform
6. Kyverno (admission control — must be before workloads)
7. External Secrets Operator
8. Forgejo (Git server + CI)
9. Backstage (portal — depends on catalog from Forgejo)
10. OpenCost + VPA
11. Platform configuration:
    - Crossplane XRDs and compositions
    - Kyverno ClusterPolicies
    - Argo CD AppProject and ApplicationSets
    - Namespace templates for teams
    - Backstage templates
```

### Bootstrap script

```bash
#!/bin/bash
# bootstrap_brewbase_idp.sh — full platform bootstrap

set -euo pipefail

CLUSTER_NAME="brewbase-platform"
FORGEJO_PORT=3001
BACKSTAGE_PORT=7007

echo "=== Brewbase IDP Bootstrap ==="

# 1. Create kind cluster
cat > /tmp/kind-config.yaml << EOF
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: ${CLUSTER_NAME}
nodes:
  - role: control-plane
    extraPortMappings:
      - containerPort: 30080
        hostPort: ${FORGEJO_PORT}
      - containerPort: 30007
        hostPort: ${BACKSTAGE_PORT}
  - role: worker
  - role: worker
EOF
kind create cluster --config /tmp/kind-config.yaml
echo "✓ kind cluster created"

# 2. cert-manager
helm install cert-manager jetstack/cert-manager \
  --namespace cert-manager --create-namespace \
  --set installCRDs=true \
  --version v1.16.2 --wait
echo "✓ cert-manager installed"

# 3. kube-prometheus-stack
helm install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  --wait
echo "✓ Prometheus stack installed"

# 4. Argo CD
helm install argocd argo/argo-cd \
  --namespace argocd --create-namespace \
  --wait
echo "✓ Argo CD installed"

# 5. Crossplane
helm install crossplane crossplane-stable/crossplane \
  --namespace crossplane-system --create-namespace \
  --version 2.0.0 --wait
kubectl apply -f platform/crossplane/providers/provider-helm.yaml
kubectl apply -f platform/crossplane/functions/function-patch-and-transform.yaml
kubectl wait provider/provider-helm --for=condition=Healthy --timeout=180s
echo "✓ Crossplane installed"

# 6. Kyverno
helm install kyverno kyverno/kyverno \
  --namespace kyverno --create-namespace \
  --wait
kubectl apply -f platform/kyverno/security-baselines.yaml
echo "✓ Kyverno installed"

# 7. External Secrets Operator
helm install external-secrets external-secrets/external-secrets \
  --namespace external-secrets --create-namespace \
  --wait
echo "✓ ESO installed"

# 8. Forgejo
helm install forgejo forgejo-helm/forgejo \
  --namespace forgejo --create-namespace \
  --wait
echo "✓ Forgejo installed"

# 9. Backstage
kubectl apply -f platform/backstage/
echo "✓ Backstage installed"

# 10. Apply platform configuration
kubectl apply -f platform/crossplane/xrds/
kubectl apply -f platform/crossplane/compositions/
kubectl apply -f platform/argocd/
echo "✓ Platform configuration applied"

echo ""
echo "=== Brewbase IDP Bootstrap Complete ==="
echo "Backstage portal: http://localhost:${BACKSTAGE_PORT}"
echo "Forgejo:          http://localhost:${FORGEJO_PORT}"
echo ""
echo "Next: run the team onboarding template for each team."
```

### End-to-end golden path test

```bash
#!/bin/bash
# e2e_golden_path_test.sh — test the full platform end-to-end

START_TIME=$(date +%s)

# T0: Run golden path template (via Backstage API or manually)
echo "T0: Creating service via golden path template at $(date)"

# (In a real run: trigger via Backstage scaffolder API)
# For this test: apply the template output manually
kubectl apply -f tests/golden-path-output/

T1=$(date +%s)
echo "T1: Repository created — $((T1 - START_TIME))s elapsed"

# T2: Wait for CI to complete (Forgejo Actions)
echo "Waiting for CI pipeline..."
while true; do
  STATUS=$(curl -s http://localhost:3001/api/v1/repos/brewbase/test-service/actions/runs \
    -H "Authorization: token $FORGEJO_TOKEN" | \
    python3 -c "import json,sys; runs=json.load(sys.stdin)['workflow_runs']; print(runs[0]['conclusion'] if runs else 'pending')")
  [ "$STATUS" = "success" ] && break
  [ "$STATUS" = "failure" ] && { echo "CI FAILED"; exit 1; }
  sleep 15
done
T2=$(date +%s)
echo "T2: CI complete — $((T2 - START_TIME))s elapsed ($((T2 - T1))s for CI)"

# T3-T5: Wait for pod ready
echo "Waiting for pod ready..."
kubectl wait pods -n orders-team-dev -l app=test-service \
  --for=condition=Ready --timeout=300s
T5=$(date +%s)
echo "T5: Pod ready — $((T5 - START_TIME))s elapsed total"

# Report
echo ""
echo "=== Golden Path Timing ==="
echo "T0→T1 (template → repo):  $((T1 - START_TIME))s"
echo "T1→T2 (repo → image):     $((T2 - T1))s"
echo "T2→T5 (image → pod ready): $((T5 - T2))s"
echo "T0→T5 (total):             $((T5 - START_TIME))s (target: <900s)"
[ $((T5 - START_TIME)) -lt 900 ] && echo "PASS ✓" || echo "FAIL ✗ (exceeded 15min target)"
```

### CNCF platform maturity scorecard

| Maturity level | Brewbase status | Evidence |
|---|---|---|
| Level 1: Provisional | ✓ | Backstage portal running; basic catalog |
| Level 2: Operational | ✓ | Golden path templates; Argo CD GitOps; namespace RBAC |
| Level 3: Scalable | ✓ | Crossplane self-service infrastructure; multi-tenant namespaces; ResourceQuota |
| Level 4: Optimising | In progress | DORA metrics collected; VPA right-sizing campaigns; scorecard campaigns |
| Level 5: Leading | Not yet | Full SPACE surveys; platform roadmap driven by developer NPS; zero-toil platform operations |

## 5. Architecture and working principles

```mermaid
graph TD
    PORTAL["Backstage portal\n(catalog, TechDocs, templates, scorecard)"]
    GITOPS["Argo CD + GitOps repo\n(deployment engine)"]
    INFRA["Crossplane\n(self-service infrastructure API)"]
    POLICY["Kyverno\n(admission policies)"]
    SECRETS["ESO\n(secret delivery)"]
    OBSERVE["kube-prometheus-stack\n(metrics, alerts, dashboards)"]
    COST["OpenCost + VPA\n(cost visibility and right-sizing)"]
    GIT["Forgejo\n(Git server + CI)"]

    PORTAL --> GITOPS & INFRA & GIT
    POLICY --> INFRA & GITOPS
    SECRETS --> INFRA
    OBSERVE --> PORTAL & COST

    style PORTAL fill:#1565c0,color:#fff
    style OBSERVE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 4-week IDP that survived contact with reality:** A Hyderabad GCC platform team bootstrapped their IDP in 4 weeks (kind cluster, Backstage, Argo CD, 1 golden path template). They did a soft launch to 2 friendly teams. Week 5: 3 bugs found (template variable escape issue, Forgejo token scope, Kyverno blocking one team's legacy chart). Fixed in week 6. Week 7: full launch to 8 teams. Week 12: golden path adoption 65%. Week 24: 88%. The lesson: launch early with 2 friendly teams; fix real bugs before the full launch.

**The IDP that took 18 months and launched partially:** A European bank's platform team spent 18 months building a "perfect" IDP before launch. When they launched, teams had already built workarounds (custom CI pipelines, manual namespace requests). IDP adoption: 20% after 6 months. The workarounds had become the standard. The lesson: a working platform that's available is better than a perfect platform that isn't.

**The 30-minute onboarding:** After the full Brewbase IDP was operational, a new engineer joined the orders team on a Monday. By 10:30am: (a) SSO credentials created by IT (took 2 hours), (b) onboarding template run by platform engineer (5 minutes), (c) new engineer runs golden path template (8 minutes), (d) first deployment to dev environment (3 minutes CI + 2 minutes Argo CD). Total: 2 hours 20 minutes from first day to first production-ready service. The 2 hours was IT (SSO). Platform time: 20 minutes.

## 7. Technical demonstration

```bash
# Full platform health check
#!/bin/bash
# platform_health_check.sh

echo "=== Brewbase IDP Health Check ==="

check() {
  echo -n "$1: "
  eval "$2" && echo "✓" || echo "✗ FAIL"
}

check "Argo CD pods" "kubectl get pods -n argocd --no-headers | grep -v Running | wc -l | grep -q '^0$'"
check "Crossplane pods" "kubectl get pods -n crossplane-system --no-headers | grep -v Running | wc -l | grep -q '^0$'"
check "Kyverno pods" "kubectl get pods -n kyverno --no-headers | grep -v Running | wc -l | grep -q '^0$'"
check "ESO pods" "kubectl get pods -n external-secrets --no-headers | grep -v Running | wc -l | grep -q '^0$'"
check "Backstage pods" "kubectl get pods -n backstage --no-headers | grep -v Running | wc -l | grep -q '^0$'"
check "Prometheus pods" "kubectl get pods -n monitoring --no-headers | grep -v Running | wc -l | grep -q '^0$'"
check "provider-helm Healthy" "kubectl get provider provider-helm -o jsonpath='{.status.conditions[?(@.type==\"Healthy\")].status}' | grep -q True"
check "XRD registered" "kubectl get xrd brewbasedatabases.platform.brewbase.io 2>/dev/null | grep -q brewbasedatabases"
check "Backstage accessible" "curl -s -o /dev/null -w '%{http_code}' http://localhost:7007 | grep -q 200"
check "Forgejo accessible" "curl -s -o /dev/null -w '%{http_code}' http://localhost:3001 | grep -q 200"

echo ""
echo "Platform health check complete."
```

## 8. Hands-on lab

**Lab C23-LAB25: Full Brewbase IDP assembly**

Bootstrap the full Brewbase IDP from scratch on a kind cluster, run the team onboarding template for `loyalty-team`, create a service using the golden path, and verify T0→T5 < 15 minutes.

**Success criteria:**
- All platform health checks pass
- Loyalty team namespace: RBAC, quota, NetworkPolicy, LimitRange all applied
- Golden path template runs without errors from Backstage portal
- New service deployed to `loyalty-team-dev` within 15 minutes
- ServiceMonitor created; metrics visible in Prometheus
- Kyverno `require-non-root` policy enforced (test with a root container — should be blocked)
- T0→T5 time recorded with per-step breakdown
- DORA baseline measured: deployment frequency, lead time (manual estimate)
- CNCF maturity level assessed against the scorecard

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Installing in wrong order | Dependency failures (cert-manager not ready when Kyverno installs) | Follow the dependency order; use `--wait` on all Helm installs |
| Kyverno installed after workloads | Existing workloads are not evaluated by admission policies | Kyverno validates on admission only; existing pods are not re-validated; use `kubectl rollout restart deployment` to re-trigger admission |
| Forgejo token not set in Backstage secret | All Backstage catalog discovery fails silently | Check Backstage pod logs for auth errors; verify the Kubernetes Secret contains the correct token |

## 10. Best practices

1. **Bootstrap order matters** — cert-manager and Kyverno before workloads; Argo CD before Backstage; validate each component before installing the next.
2. **Day-one metrics** — instrument DORA and T0→T5 from the first golden path run; establishing a baseline before the platform is widely adopted is easier than retroactively measuring.
3. **Soft launch with 2 friendly teams** — fix real bugs before the full launch; teams that discover bugs before the full launch become advocates, not detractors.
4. **Document the bootstrap procedure** — the bootstrap script is the platform's disaster recovery plan; if the cluster is lost, the platform must be re-bootstrapped from scratch in <4 hours.
5. **Platform runbooks in TechDocs** — every diagnostic procedure from C23-L07, L11, L15, L22 must be in Backstage TechDocs before the platform launches; teams must be able to self-diagnose.

## 11. Knowledge check

1. The correct installation order for Brewbase IDP components is:
   a) Backstage → Argo CD → Crossplane → Kyverno
   b) cert-manager → kube-prometheus-stack → Argo CD → Crossplane → Kyverno → ESO → Forgejo → Backstage → OpenCost — each layer depends on the previous: cert-manager is a dependency for Kyverno; Prometheus must exist before components that expose metrics; Argo CD and Crossplane before Kyverno (which will evaluate their resources); Backstage last (depends on Forgejo for catalog)
   c) Kyverno → Crossplane → Argo CD → Backstage
   d) The installation order does not matter

2. `helm install ... --wait` is important during bootstrap because:
   a) It improves performance
   b) It waits for all pods in the Helm release to be Ready before returning — without `--wait`, the next installation step may start before the previous component is functional, causing cascading failures (Crossplane trying to load functions before the pods are healthy)
   c) It validates the Helm chart schema
   d) It prevents duplicate installations

3. Testing with 2 "friendly teams" before full launch is recommended because:
   a) Kubernetes does not support more than 2 teams
   b) Real usage by motivated, collaborative teams reveals bugs that internal testing misses — teams that find bugs before the full launch become advocates (they saw the platform improve); teams that find bugs after a "complete" launch announcement become detractors (they expected it to work)
   c) The platform cannot handle more than 2 teams initially
   d) It is a CNCF requirement

4. The CNCF platform maturity Level 3 (Scalable) requirement most directly assessed by the Brewbase IDP is:
   a) Golden path templates (Level 2)
   b) Self-service infrastructure (Crossplane XRDs), multi-tenant namespace design with RBAC and ResourceQuota, and automated team onboarding — teams can provision infrastructure and onboard without the platform team's involvement; the platform scales by reducing per-team operational work
   c) Backstage portal availability
   d) DORA metric collection

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Bootstrap the full Brewbase IDP from scratch on a kind cluster using the bootstrap script. Time each installation step. After bootstrap, run the full platform health check. Write an install log with times, any errors encountered, and how you resolved them.
2. Run the full end-to-end golden path test: onboard `payment-team`, create `payment-api` using the golden path template, verify T0→T5 time. If T0→T5 > 15 minutes: identify the bottleneck step and propose an optimisation. Write the timing breakdown and the optimisation plan.
3. Assess the Brewbase IDP against the full CNCF platform engineering maturity model (5 levels, all capability areas). For each capability area, what is the current Brewbase maturity level? What is the gap to the next level? What is the highest-impact improvement the platform team should make next to advance maturity? Write the assessment as a 1-page report.

## 13. Lesson summary

The Brewbase IDP is an assembly of open-source platform components: Backstage (portal), Argo CD (GitOps), Crossplane (infrastructure API), Kyverno (policy enforcement), ESO (secrets), kube-prometheus-stack (observability), and Forgejo (Git + CI). Bootstrap order matters: cert-manager and Kyverno before workloads; Argo CD before Backstage. The end-to-end golden path test measures T0→T5 from day one. The platform reaches CNCF maturity Level 3 (Scalable) when teams can self-service infrastructure, namespaces, and service creation without the platform team's involvement. Launch with 2 friendly teams before the full rollout; fix real bugs before they become a reputation problem. Measure DORA from the first deployment.

## 14. Further learning

- [Backstage getting started](https://backstage.io/docs/getting-started/) — official setup guide
- [CNCF platform engineering white paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/) — full maturity model
- [Platform engineering community](https://platformengineering.org/) — patterns and case studies
- [Humanitec platform maturity model](https://humanitec.com/resources/platform-engineering-maturity-model) — alternative maturity framework
