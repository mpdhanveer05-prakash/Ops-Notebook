---
id: C23-L24
title: "Platform cost management and resource efficiency"
course: C23
module: C23-M5
lesson_number: 24
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

A platform that makes it easy to provision infrastructure makes it easy to overspend. This lesson covers platform-level cost management: Kubernetes resource right-sizing, namespace cost attribution, idle resource detection, and the platform team's role in driving cluster efficiency without micromanaging teams.

## 2. Prerequisites

- C23-L16: Multi-tenancy models and namespace design
- C27-L01: FinOps principles and cloud cost visibility (C27 FinOps course)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Attribute Kubernetes costs to teams using namespace labels
2. Identify idle and over-provisioned workloads with VPA recommendations
3. Implement cluster autoscaling and right-sizing without breaking SLOs
4. Report per-team cost to leadership monthly

## 4. Conceptual explanation

### Cost attribution by namespace

Every namespace in Brewbase is labeled with `team` and `environment`. Cost tools use these labels to attribute Kubernetes resource consumption to teams.

**Cost attribution using Kubecost (or OpenCost):**

```bash
# Install OpenCost (open-source Kubecost alternative)
helm install opencost opencost/opencost \
  --namespace opencost --create-namespace \
  --set opencost.prometheus.external.url=http://kube-prometheus-stack-prometheus.monitoring.svc:9090

# Query per-namespace costs (last 7 days)
curl "http://localhost:9090/model/allocation?window=7d&aggregate=namespace" | \
  python3 -c "
import json, sys
data = json.load(sys.stdin)
for ns, cost in sorted(data['data'][0].items(), key=lambda x: -x[1].get('totalCost', 0)):
    if cost.get('totalCost', 0) > 0:
        print(f'{ns}: \${cost[\"totalCost\"]:.2f}/week (CPU: {cost[\"cpuCost\"]:.2f}, Memory: {cost[\"ramCost\"]:.2f})')
"
```

### Vertical Pod Autoscaler (VPA) for right-sizing

VPA observes actual resource usage and recommends (or automatically sets) resource requests and limits.

```yaml
# vpa/orders-api-vpa.yaml
apiVersion: autoscaling.k8s.io/v1
kind: VerticalPodAutoscaler
metadata:
  name: orders-api-vpa
  namespace: orders-team-prod
spec:
  targetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: orders-api
  updatePolicy:
    updateMode: "Off"   # Recommend only; do not auto-update (safe for production)
  resourcePolicy:
    containerPolicies:
      - containerName: orders-api
        minAllowed:
          cpu: 10m
          memory: 50Mi
        maxAllowed:
          cpu: "2"
          memory: "2Gi"
```

```bash
# Check VPA recommendations
kubectl describe vpa orders-api-vpa -n orders-team-prod | grep -A 10 "Recommendation:"
# Example output:
#   Container Recommendations:
#     Container Name: orders-api
#     Lower Bound: cpu: 15m, memory: 80Mi
#     Target: cpu: 50m, memory: 128Mi   <-- recommended requests
#     Upper Bound: cpu: 150m, memory: 256Mi
```

### Identifying idle resources

Idle resources are workloads that exist but have zero or near-zero usage. They cost money without providing value.

```python
# find_idle_workloads.py
import requests

PROMETHEUS_URL = "http://localhost:9090"

def query(promql: str) -> list:
    resp = requests.get(f"{PROMETHEUS_URL}/api/v1/query",
                        params={"query": promql})
    return resp.json().get("data", {}).get("result", [])

# Deployments with 0 requests in the last 7 days
idle_pods = query("""
  kube_deployment_spec_replicas
  * on(namespace, deployment)
  group_left()
  (sum by(namespace, deployment)(
    rate(http_requests_total[7d]) == 0 or absent(http_requests_total)
  ) > 0)
""")

# Pods with average CPU usage < 5m (over-provisioned)
under_utilised = query("""
  avg by(namespace, pod)(
    rate(container_cpu_usage_seconds_total{container!=""}[1h])
  ) < 0.005
""")

print(f"Idle deployments (0 requests/7d): {len(idle_pods)}")
for m in idle_pods:
    ns = m["metric"].get("namespace", "?")
    dep = m["metric"].get("deployment", "?")
    print(f"  {ns}/{dep}")

print(f"\nUnder-utilised pods (CPU < 5m avg): {len(under_utilised)}")
```

### Cluster autoscaling strategy

For the Brewbase kind cluster (local): no autoscaling (single-node kind). For production:

- **Cluster Autoscaler**: adds/removes nodes based on pending pods and node utilisation
- **Karpenter** (AWS): provisions right-sized EC2 instances based on pending pod requirements

**Right-sizing rules:**
1. Set resource limits based on VPA upper bound (not 2× or 10×)
2. CPU requests = VPA target (actual observed P95 usage)
3. Memory requests = VPA target + 20% buffer (memory spikes are harder to recover from)
4. Pod disruption budgets (PDB) prevent cluster autoscaler from draining nodes that would take down the last pod

### Monthly cost report

```python
# monthly_cost_report.py
from dataclasses import dataclass
from typing import List

@dataclass
class TeamCostReport:
    team: str
    environment: str
    cpu_requests_cores: float
    memory_requests_gi: float
    weekly_cost_usd: float
    idle_deployments: int
    vpa_potential_savings_usd: float

def format_report(reports: List[TeamCostReport]) -> str:
    total = sum(r.weekly_cost_usd for r in reports)
    total_savings = sum(r.vpa_potential_savings_usd for r in reports)
    lines = [
        "Platform Cost Report — Weekly",
        f"Total cluster cost: ${total:.2f}/week",
        f"Potential savings (VPA right-sizing): ${total_savings:.2f}/week ({total_savings/total:.0%})",
        "",
        f"{'Team':<20} {'Env':<6} {'Cost/week':<12} {'Idle':<6} {'Savings'}",
        "-" * 70,
    ]
    for r in sorted(reports, key=lambda x: -x.weekly_cost_usd):
        lines.append(
            f"{r.team:<20} {r.environment:<6} ${r.weekly_cost_usd:<11.2f} {r.idle_deployments:<6} ${r.vpa_potential_savings_usd:.2f}"
        )
    return "\n".join(lines)
```

## 5. Architecture and working principles

```mermaid
graph TD
    USAGE["Actual resource usage\n(Prometheus metrics)"]
    VPA["VPA recommendations\n(right-size requests)"]
    OPENCOST["OpenCost\n(cost per namespace/team)"]
    IDLE["Idle resource detection\n(0 requests in 7d)"]
    REPORT["Monthly cost report\n(per team, per environment)"]
    ACTION["Platform action\n(open PRs to right-size idle workloads)"]

    USAGE --> VPA & OPENCOST & IDLE --> REPORT --> ACTION

    style USAGE fill:#1565c0,color:#fff
    style ACTION fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 40% cost reduction from VPA right-sizing:** A GCC's Kubernetes cluster was using 40% of allocated CPU. VPA recommendations showed that all 50 deployments were over-provisioned by 3-10×. The platform team ran a right-sizing campaign: opened PRs for all services with VPA target values. 35 of 50 services merged the fix. Cluster CPU utilisation went from 15% to 55%. Node count reduced from 10 to 6. Monthly saving: €4,800.

**The idle deployment that cost €120/month:** A team had deployed a proof-of-concept service 8 months ago. The service received zero traffic for the last 6 months. VPA showed CPU usage of 0.1m (effectively idle). OpenCost showed the namespace cost €120/month (the service's PostgreSQL database was the main cost — a medium-sized Crossplane claim). The scorecard `active-service-definition` check flagged it. The team deleted the service. Monthly saving: €120.

**The team that over-provisioned "just to be safe":** A team set all their pods' CPU limits to 4 CPU "just to be safe." Their actual peak CPU usage was 200m. The platform team's VPA right-sizing campaign showed a 95% reduction in CPU limits was safe. The team was initially reluctant. The platform team showed them 6 months of VPA data: 100% of the time, their pods used <300m CPU. The team updated their limits. No incidents since.

## 7. Technical demonstration

```bash
# Install VPA (requires metrics-server)
kubectl apply -f https://github.com/kubernetes/autoscaler/raw/master/vertical-pod-autoscaler/deploy/vpa-v1-crd-gen.yaml
kubectl apply -f https://github.com/kubernetes/autoscaler/raw/master/vertical-pod-autoscaler/deploy/vpa-rbac.yaml

# Check VPA recommendation for all deployments
kubectl get vpa -A -o custom-columns=\
"NAMESPACE:.metadata.namespace,NAME:.metadata.name,CPU:.status.recommendation.containerRecommendations[0].target.cpu,MEM:.status.recommendation.containerRecommendations[0].target.memory"

# Find over-provisioned workloads (requested CPU > 3x actual)
kubectl top pods -A | awk 'NR>1 {print $1,$2,$3}' | while read ns pod cpu; do
  echo "$ns/$pod: using ${cpu}m CPU"
done
```

## 8. Hands-on lab

There is no technical lab for this lesson. Cost management is a monitoring and reporting concern; the lab work is in C23-L25.

**Design exercise:** For the Brewbase platform (kind cluster, 4 teams, 10 services), design the cost attribution model: (a) what metrics do you collect? (b) how do you attribute cost to teams when a node runs multiple teams' pods? (c) what is the per-team cost reporting cadence? (d) what is the platform team's escalation policy when a team's costs spike unexpectedly?

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| VPA in Auto mode in production | Unexpected pod restarts during VPA updates | Use VPA in `Off` or `Initial` mode in production; apply VPA recommendations via PRs |
| No cost attribution before cost conversation | Teams dispute their cost share | Add namespace labels from day one; use OpenCost for attribution before the first cost review |
| Right-sizing without PodDisruptionBudget | Cluster autoscaler drains all pods of a service | Add PDB (minAvailable: 1) to all production Deployments before enabling cluster autoscaler |

## 10. Best practices

1. **VPA `Off` mode in production** — recommendations only; apply them via PRs reviewed by the team; never auto-update production pod resources.
2. **Cost attribution from day one** — add `team` and `environment` labels to all namespaces during onboarding; retroactive attribution is difficult.
3. **Monthly cost review** — share per-team costs with team leads monthly; teams that see their cost are teams that optimise.
4. **Idle resource alerts** — alert when a Deployment has received 0 HTTP requests for 7 days; teams often forget about PoC services.
5. **Right-sizing is a campaign, not a one-time fix** — services are deployed with new resources and over-provisioned again; run VPA right-sizing campaigns quarterly.

## 11. Knowledge check

1. VPA `updateMode: "Off"` is preferred over `"Auto"` in production because:
   a) VPA Auto mode uses more cluster resources
   b) VPA Auto mode restarts pods to apply new resource requests — in production, unplanned pod restarts can cause brief service disruptions; `Off` mode generates recommendations without applying them, allowing the team to review and apply via a PR during a planned maintenance window
   c) VPA Auto mode is not supported in Kubernetes 1.30+
   d) VPA Auto mode requires cluster-admin permissions

2. OpenCost (or Kubecost) attributes Kubernetes costs to teams by:
   a) Reading cloud billing APIs and dividing by team count
   b) Using namespace labels (`team`, `environment`) to aggregate Prometheus resource usage metrics — CPU and memory requests/limits and actual usage — and multiplying by the per-unit cost of a CPU core and GiB of RAM; this produces a per-team, per-environment cost breakdown without requiring cloud billing API access
   c) Reading service account names and mapping them to teams
   d) Using Kubernetes ResourceQuota data

3. Idle resource detection (0 HTTP requests for 7 days) is a platform-level concern because:
   a) Teams never know their own services are idle
   b) Idle workloads consume cluster resources (CPU reservation, memory, database costs) that could be used by active services or released to reduce node count; at scale, idle workloads can represent 10-30% of cluster cost — the platform team has the visibility (OpenCost, Prometheus) to identify them, while teams often don't monitor services after initial deployment
   c) Kubernetes automatically terminates idle workloads
   d) Idle workloads cause network congestion

4. The platform team's role in cost management is:
   a) Directly editing teams' Deployment resource limits
   b) Providing cost visibility (per-team OpenCost report), right-sizing recommendations (VPA), and idle resource alerts — but not forcing changes; the platform team opens PRs with recommendations and teams decide to merge; a mandatory top-down cost cut without team buy-in damages trust and may break SLOs
   c) Allocating a fixed monthly budget per team
   d) Managing all cloud billing independently of teams

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a weekly cost report script that queries OpenCost for per-namespace costs, queries Prometheus for idle deployments (0 HTTP requests in 7d), queries VPA for right-sizing recommendations, and generates a Markdown report with: total cluster cost, top 5 most expensive namespaces, idle workloads list, and right-sizing potential savings. Write the Python script.
2. Research KEDA (Kubernetes Event-Driven Autoscaler). How does KEDA differ from HPA (Horizontal Pod Autoscaler)? Can KEDA scale a Deployment to 0 replicas when there is no queue traffic? How would you configure KEDA for a Brewbase worker service that processes Kafka messages (scale to 0 when queue is empty, scale up when queue depth > 10)?
3. For a production GCC cluster with 15 application teams and 300 Deployments: design the cost governance process. Who receives the monthly cost report? What is the escalation policy when a team's cost increases >20% month-over-month? Who approves exceptions to the ResourceQuota limits? Write the cost governance policy document (1 page).

## 13. Lesson summary

Platform cost management has three components: visibility (OpenCost cost attribution by namespace label), right-sizing (VPA recommendations applied via PR, never auto-applied in production), and idle detection (Prometheus alert on 0 HTTP requests for 7 days). The platform team provides visibility and recommendations; teams own their cost decisions. Monthly cost reviews with team leads drive organic optimisation — teams that see their cost are teams that right-size. VPA right-sizing campaigns (quarterly) can reduce cluster costs by 30-50% at mature platforms. Idle resource detection prevents "forgotten PoC" services from accumulating costs indefinitely.

## 14. Further learning

- [OpenCost](https://www.opencost.io/) — open-source Kubernetes cost visibility
- [Vertical Pod Autoscaler](https://github.com/kubernetes/autoscaler/tree/master/vertical-pod-autoscaler) — right-sizing reference
- [KEDA](https://keda.sh/) — Kubernetes event-driven autoscaling
- [FinOps Foundation Kubernetes framework](https://www.finops.org/projects/kubernetes-cost-allocation/) — cost allocation best practices
