---
id: C23-L10
title: "Golden path to production with GitOps and observability defaults"
course: C23
module: C23-M3
lesson_number: 10
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A golden path that stops at "repository created" is not a path to production — it is a path to a repository. This lesson extends the Brewbase template so the generated service deploys to Kubernetes via Argo CD, with metrics, dashboards, alerts, and policy compliance included as defaults, and measures time from template run to first production deploy.

## 2. Prerequisites

- C23-L09: Software templates with the Backstage scaffolder
- C15-L29: Argo CD and GitOps

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Connect template output to Argo CD so new services deploy without manual registration
2. Include metrics, dashboards, alerts, and security scanning defaults in the generated service
3. Ensure generated workloads pass the cluster's admission policies by default
4. Measure time from template run to first production deploy and identify the slowest step

## 4. Conceptual explanation

### GitOps registration pattern

New services must be automatically picked up by Argo CD without a manual registration step. The pattern used by the Brewbase platform: **directory-per-environment convention with an ApplicationSet**.

```
gitops/
├── dev/
│   ├── brewbase-orders-api.yaml   ← existing service
│   └── brewbase-loyalty-api.yaml  ← new service (created by template)
└── prod/
    └── brewbase-orders-api.yaml
```

An ApplicationSet with a Git directory generator watches the `gitops/dev/` directory and creates an Argo CD Application for each file found:

```yaml
# applications/brewbase-dev-services.yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: brewbase-dev-services
  namespace: argocd
spec:
  generators:
    - git:
        repoURL: http://localhost:3001/brewbase/gitops.git
        revision: main
        directories:
          - path: 'gitops/dev/*'
  template:
    metadata:
      name: '{{path.basenameNormalized}}'
    spec:
      project: brewbase-dev
      source:
        repoURL: http://localhost:3001/brewbase/{{path.basenameNormalized}}.git
        targetRevision: main
        path: helm/brewbase-service
      destination:
        server: https://kubernetes.default.svc
        namespace: brewbase-dev
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
```

The template generates a file in `gitops/dev/` as part of its steps. Within minutes of the template completing, Argo CD picks up the new file and deploys the service.

### Observability defaults in the template skeleton

Every generated service includes:

```yaml
# skeleton/helm/brewbase-service/templates/servicemonitor.yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: ${{ values.serviceName }}
  labels:
    prometheus: kube-prometheus
spec:
  selector:
    matchLabels:
      app: ${{ values.serviceName }}
  endpoints:
    - port: http
      path: /metrics
      interval: 30s
```

```yaml
# skeleton/helm/brewbase-service/templates/prometheusrule.yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: ${{ values.serviceName }}-slo-stub
spec:
  groups:
    - name: ${{ values.serviceName }}.slo
      rules:
        - alert: HighErrorRate
          expr: |
            rate(http_requests_total{job="${{ values.serviceName }}",status=~"5.."}[5m])
            / rate(http_requests_total{job="${{ values.serviceName }}"}[5m]) > 0.01
          for: 5m
          labels:
            severity: warning
          annotations:
            summary: "High error rate on ${{ values.serviceName }}"
```

### Security scanning defaults in CI

```yaml
# skeleton/.forgejo/workflows/ci.yaml
name: CI
on: [push, pull_request]
jobs:
  build-and-push:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Build image
        run: docker build -t $SERVICE_NAME:${{ github.sha }} .
      - name: Trivy vulnerability scan
        uses: aquasecurity/trivy-action@master
        with:
          image-ref: $SERVICE_NAME:${{ github.sha }}
          exit-code: '1'
          severity: CRITICAL,HIGH
      - name: Push image
        run: docker push $SERVICE_NAME:${{ github.sha }}
```

### Policy-compliant defaults in the Helm chart

The generated Helm chart passes the cluster's Kyverno policies by default:

```yaml
# skeleton/helm/brewbase-service/values.yaml
image:
  repository: "{{ .Values.image.repository }}"
  tag: latest

securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities:
    drop: [ALL]

resources:
  requests:
    cpu: 50m
    memory: 128Mi
  limits:
    cpu: 200m
    memory: 256Mi

livenessProbe:
  httpGet:
    path: /health
    port: http
  initialDelaySeconds: 30

readinessProbe:
  httpGet:
    path: /health/ready
    port: http
  initialDelaySeconds: 10
```

### Measuring time to first deploy

Track the full golden path end-to-end time:

```
T0: Developer clicks Run in Backstage
T1: Repository created in Forgejo
T2: First CI run passes; image pushed
T3: Argo CD detects new file in gitops/dev/
T4: Argo CD syncs the application
T5: Pod running and ready
T6: ServiceMonitor scraped; metrics in Prometheus
```

Target for Brewbase: T5 − T0 < 15 minutes. The slowest step is typically T2 (CI build time).

## 5. Architecture and working principles

```mermaid
graph TD
    TEMPLATE["Backstage template run\n(T0)"]
    FORGEJO["Forgejo repo created\n(T1)"]
    CI["CI pipeline\n(build, scan, push — T2)"]
    GITOPS["gitops/dev/ file created\n(T3)"]
    ARGOCD["Argo CD ApplicationSet\ndetects new file (T3+5m)"]
    DEPLOY["Pod running and ready\n(T5)"]
    MONITOR["ServiceMonitor scraped\n(T6)"]

    TEMPLATE --> FORGEJO --> CI
    TEMPLATE --> GITOPS --> ARGOCD --> DEPLOY --> MONITOR

    style TEMPLATE fill:#1565c0,color:#fff
    style DEPLOY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 11-minute path:** A Bengaluru GCC platform team measured their end-to-end golden path: T0→T5 = 11 minutes. The breakdown: template (45s), CI (7 min), Argo CD detection + sync (2 min), pod startup (1.5 min). They identified CI as the bottleneck and optimised with Docker layer caching, reducing to 4 min CI time. Total: 7 minutes.

**The missing ServiceMonitor that caused an invisible service:** A team created a service with the golden path but their custom escape hatch Helm chart did not include the ServiceMonitor. For 2 months, the service had no metrics in Prometheus. When an incident occurred, the IC found no metrics for the service. The scorecard (C23-L23) would have caught this — a production service without a ServiceMonitor fails the scorecard check.

**The policy-non-compliant default:** A platform team shipped a golden path where the generated Dockerfile ran as root. For 6 months, all services created from the template ran as root. A security audit caught it. The fix: update the Dockerfile skeleton, run a scorecard campaign to identify all affected services, and open PRs to fix them. If the golden path had been tested against Kyverno policies on first creation, this would have been caught immediately.

## 7. Technical demonstration

```bash
# Template step: generate gitops/dev/ file
# (Added to the template YAML as a new step)

# In template steps, after publish:
- id: gitops-registration
  name: Register in GitOps
  action: publish:gitea:file
  input:
    repoUrl: localhost:3001?owner=brewbase&repo=gitops
    branch: main
    commitMessage: "Register ${{ parameters.serviceName }} in dev"
    files:
      - path: gitops/dev/${{ parameters.serviceName }}.yaml
        content: |
          # Argo CD will pick this up via the ApplicationSet directory generator
          # No content needed; the directory entry triggers ApplicationSet
          service: ${{ parameters.serviceName }}

# Measure time from template run to pod ready
# Script to track golden path timing:

START_TIME=$(date +%s)
SERVICE_NAME="test-service-$(date +%s)"

echo "T0: Starting template run at $(date)"

# (Trigger template run via Backstage API or manually)

# Poll for pod ready
while true; do
  POD_STATUS=$(kubectl get pods -n brewbase-dev -l app=$SERVICE_NAME \
    -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
  if [ "$POD_STATUS" = "True" ]; then
    T5=$(date +%s)
    echo "T5: Pod ready at $(date) — Total: $((T5 - START_TIME)) seconds"
    break
  fi
  sleep 10
done
```

## 8. Hands-on lab

**Lab C23-LAB10: From template to running service in minutes**

Extend the template so the new service deploys to the dev namespace on kind via Argo CD, with metrics, a Grafana dashboard, and baseline alerts, and passes Kyverno policies.

**Success criteria:**
- Template run creates repository, pushes to `gitops/dev/`, triggers Argo CD sync
- Pod running and ready in dev namespace within 15 minutes of template run
- ServiceMonitor created; metrics visible in Prometheus
- Chart passes Kyverno `require-non-root-container` policy
- T0→T5 time recorded with per-step breakdown

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| ApplicationSet polling interval too long | 10-minute delay between file creation and app deployment | Set `requeueAfterSeconds: 30` on the Git generator |
| Generated Helm chart fails Kyverno | Service never deploys; admission denied | Test skeleton Helm chart against Kyverno policies in template regression CI |
| ServiceMonitor selector does not match pod labels | No metrics scraped; service invisible to Prometheus | Ensure `spec.selector.matchLabels` in ServiceMonitor matches pod `app` label |

## 10. Best practices

1. **GitOps registration must be part of the template** — not a manual step after template completion; the path to production is not complete until Argo CD is configured.
2. **Test the full golden path end-to-end** — T0→T5 must be measured; if it takes >30 minutes, adoption will suffer.
3. **Include policy compliance by default** — test the generated Helm chart against the cluster's Kyverno policies in the template's regression test; catch policy violations before they block deployment.
4. **Ship metrics with the service** — a ServiceMonitor and a default SLO stub in every generated service; teams should not need to add monitoring after creation.
5. **Dashboard as code in the chart** — a Grafana dashboard ConfigMap in the chart means every new service has a Grafana dashboard on first deploy.

## 11. Knowledge check

1. The ApplicationSet directory generator picks up new services by:
   a) Scanning the Backstage catalog for new components
   b) Watching a Git directory and creating an Argo CD Application for each new file — services register themselves by adding a file to the GitOps repository, without any manual Argo CD configuration
   c) Reading the Backstage catalog API for new components
   d) Polling the container registry for new images

2. Including a `ServiceMonitor` in the golden path template skeleton is valuable because:
   a) It is required by the Kubernetes cluster's admission policy
   b) Every service created from the template automatically gets Prometheus scraping, without the development team needing to add monitoring after service creation — monitoring is a default, not an afterthought
   c) ServiceMonitors reduce Prometheus resource usage
   d) It is required for Argo CD sync to succeed

3. The golden path's generated Helm chart should pass the cluster's Kyverno policies by default because:
   a) Kyverno policies are required by all Kubernetes clusters
   b) If the generated chart fails policy at deploy time, the first Argo CD sync fails and the service never runs — policy compliance must be a default to avoid blocking the golden path
   c) Kyverno policies reduce Helm chart complexity
   d) The Backstage scaffolder validates Helm charts against Kyverno automatically

4. Time from template run to pod ready (T0→T5) is the primary golden path metric because:
   a) It is the only metric the CNCF maturity model requires
   b) It captures the full end-to-end developer experience: from starting the golden path to having a running, monitored service — the number directly measures whether the platform is delivering its promise
   c) It is easier to measure than lead time
   d) It is required for the DORA deployment frequency metric

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Measure the T0→T5 time for your golden path. Record the time taken at each step (template, CI, Argo CD detection, pod startup). Identify the slowest step. What optimisation would have the biggest impact on total time?
2. Add a Grafana dashboard ConfigMap to the generated Helm chart skeleton. The dashboard should show: (a) HTTP request rate by status code, (b) P99 latency, (c) error rate. Use the Grafana dashboard JSON format and store it as a ConfigMap with the `grafana_dashboard: "1"` label. Verify the dashboard appears in Grafana after deploying the generated service.
3. Research progressive delivery tools (Argo Rollouts, Flagger) and how they integrate with a Backstage golden path. How would you modify the golden path template to include an Argo Rollout resource instead of a Deployment, with a default canary analysis template that checks the error rate SLI? What percentage canary steps would you recommend as defaults?

## 13. Lesson summary

The golden path to production connects template output to GitOps deployment, observability defaults, and policy compliance. The ApplicationSet directory generator picks up new service files automatically — no manual Argo CD registration. The skeleton includes a ServiceMonitor (Prometheus scraping), a PrometheusRule (default SLO stub alert), a Grafana dashboard ConfigMap, and a policy-compliant security context. The T0→T5 time measures whether the platform delivers its promise; the target is <15 minutes. Identify and optimise the slowest step (usually CI build time).

## 14. Further learning

- [Argo CD ApplicationSets](https://argo-cd.readthedocs.io/en/stable/user-guide/application-set/) — official reference
- [kube-prometheus-stack](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack) — Prometheus + Grafana + operator setup
- [Kyverno policy library](https://kyverno.io/policies/) — ready-made policies including non-root container
