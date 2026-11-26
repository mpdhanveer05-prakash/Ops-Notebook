---
id: C27-L09
title: "Rightsizing and removing waste"
course: C27
module: C27-M4
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 120
---

## 1. Lesson introduction

The single largest source of cloud waste in most organisations is compute over-provisioning — instances and Kubernetes pods that are sized for theoretical peak load but run at 10-15% average CPU utilisation. A 10-node EKS cluster at 12% average CPU utilisation is effectively wasting 88% of compute spend. This lesson covers the four categories of cloud waste, how to identify rightsizing opportunities using percentile analysis, and how to implement automated recommendations with Kubernetes VPA and Goldilocks.

## 2. Prerequisites

- C27-L08: Anomaly detection and cost-spike investigation
- Familiarity with Kubernetes resource requests and limits (C18-L09)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Identify the four categories of cloud waste and calculate their cost
2. Perform percentile analysis on CPU and memory metrics to identify rightsizing candidates
3. Interpret VPA recommendations and apply them safely
4. Use Goldilocks to generate per-namespace rightsizing reports

## 4. Conceptual explanation

### The four categories of cloud waste

**Category 1: Idle resources (highest return)**

Resources that are running and incurring charges but performing no useful work:
- EC2 instances with CPU < 2% for 7+ consecutive days
- Unattached EBS volumes (volume exists but not attached to any instance)
- Unattached Elastic IP addresses (charged $0.005/hour when unattached)
- Idle load balancers (no traffic in 7 days)
- Stopped EC2 instances with EBS volumes still running

```python
import duckdb

conn = duckdb.connect()

# Find resources with zero cost variance (possible idle resources)
# Real implementation would query CloudWatch metrics for CPU < 2%
# This query finds resources running all month with stable (low) cost
# Actual idle detection requires CloudWatch/Prometheus metrics integration

idle_query = """
    SELECT
        ResourceId,
        ResourceName,
        ServiceName,
        RegionId,
        SUM(EffectiveCost) AS monthly_cost,
        COUNT(DISTINCT DATE_TRUNC('day', ChargePeriodStart)) AS days_running,
        SUM(UsageQuantity) AS total_hours
    FROM read_parquet('data/focus/**/*.parquet', hive_partitioning=true)
    WHERE ChargeCategory = 'Usage'
      AND ServiceName = 'Amazon EC2'
      AND UsageUnit = 'Hrs'
      AND MONTH(BillingPeriodStart) = 10
    GROUP BY ResourceId, ResourceName, ServiceName, RegionId
    HAVING days_running = 31  -- ran all month
    ORDER BY monthly_cost DESC
"""

potential_idle = conn.execute(idle_query).df()
print(f"Potential idle EC2 instances running all month: {len(potential_idle)}")
print(f"Total monthly cost: ${potential_idle['monthly_cost'].sum():,.2f}")
```

**Category 2: Over-provisioned resources (most common)**

Resources running but sized too large for actual utilisation:
- EC2 instances at 10-15% average CPU (sized for peak, running at trough)
- RDS instances with low query rate and high memory headroom
- Kubernetes pods with requests far exceeding actual usage
- EBS volumes at 10% capacity utilisation

**Category 3: Suboptimal pricing (rate optimisation)**

Using more expensive pricing options when cheaper options would work:
- On-demand EC2 when Savings Plans would reduce rate by 30-50%
- gp2 EBS when gp3 is 20% cheaper with equal or better performance
- x86 instances when ARM (Graviton) would be 20% cheaper for the same workload

**Category 4: Architectural waste**

Design decisions that create unnecessary cost:
- Multi-layer caching not implemented (each request hits the database)
- Synchronous cross-region API calls (data transfer charges)
- Storing frequently accessed data in infrequent-access storage tier

### Percentile analysis for rightsizing

Average utilisation is misleading for rightsizing. The correct metric is **p95 or p99 CPU utilisation** — the CPU usage level exceeded only 5% or 1% of the time. Sizing to p99 means the application never starves for CPU while eliminating idle headroom.

```python
import pandas as pd
import numpy as np

def compute_rightsizing_recommendation(
    cpu_samples: list[float],  # CPU utilisation percentage samples (e.g., 1-minute intervals)
    memory_samples: list[float],  # Memory utilisation percentage samples
    current_vcpus: float,
    current_memory_gb: float,
    buffer_pct: float = 0.20,  # 20% safety buffer above p99
) -> dict:
    """
    Recommend rightsized instance based on p99 utilisation + buffer.
    """
    cpu_array = np.array(cpu_samples)
    mem_array = np.array(memory_samples)

    p50_cpu = np.percentile(cpu_array, 50)
    p95_cpu = np.percentile(cpu_array, 95)
    p99_cpu = np.percentile(cpu_array, 99)
    p99_mem = np.percentile(mem_array, 99)

    # Required capacity: p99 + 20% buffer
    required_cpu_pct = p99_cpu * (1 + buffer_pct)
    required_mem_pct = p99_mem * (1 + buffer_pct)

    required_vcpus = current_vcpus * required_cpu_pct / 100
    required_memory_gb = current_memory_gb * required_mem_pct / 100

    return {
        "current_vcpus": current_vcpus,
        "current_memory_gb": current_memory_gb,
        "p50_cpu_pct": round(p50_cpu, 1),
        "p95_cpu_pct": round(p95_cpu, 1),
        "p99_cpu_pct": round(p99_cpu, 1),
        "p99_mem_pct": round(p99_mem, 1),
        "required_vcpus": round(required_vcpus, 2),
        "required_memory_gb": round(required_memory_gb, 1),
        "overprovisioned_cpu_pct": round((current_vcpus - required_vcpus) / current_vcpus * 100, 0),
        "recommendation": "downsize" if required_vcpus < current_vcpus * 0.7 else "keep",
    }

# Example: orders-api running on 4 vCPU / 8 GB node
result = compute_rightsizing_recommendation(
    cpu_samples=[np.random.uniform(5, 25) for _ in range(10080)],  # 1 week of 1-min samples
    memory_samples=[np.random.uniform(30, 55) for _ in range(10080)],
    current_vcpus=4.0,
    current_memory_gb=8.0,
)
print(result)
```

### Kubernetes VPA (Vertical Pod Autoscaler)

VPA in **Recommendation mode** (not Auto mode) analyses container CPU and memory usage and suggests right-sized resource requests.

```yaml
# VPA in Recommendation mode — does NOT automatically change pods
# Only provides recommendations; engineers apply them manually
apiVersion: autoscaling.k8s.io/v1
kind: VerticalPodAutoscaler
metadata:
  name: orders-api-vpa
  namespace: orders
spec:
  targetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: orders-api
  updatePolicy:
    updateMode: "Off"  # "Off" = recommendation only; "Auto" = live updates
  resourcePolicy:
    containerPolicies:
      - containerName: "orders-api"
        minAllowed:
          cpu: "100m"
          memory: "128Mi"
        maxAllowed:
          cpu: "4"
          memory: "4Gi"
        controlledResources: ["cpu", "memory"]
```

**Reading VPA recommendations:**
```bash
# View recommendations (not executed — reference)
# kubectl describe vpa orders-api-vpa -n orders

# Output:
# Recommendation:
#   Container Recommendations:
#     Container Name:  orders-api
#     Lower Bound:
#       Cpu:     100m
#       Memory:  200Mi
#     Target:
#       Cpu:     250m      ← Recommended requests (apply this)
#       Memory:  512Mi
#     Uncapped Target:
#       Cpu:     250m
#       Memory:  512Mi
#     Upper Bound:
#       Cpu:     500m
#       Memory:  1Gi
```

**Applying VPA recommendations:**
```yaml
# Before VPA recommendation
resources:
  requests:
    cpu: "1"      # 1,000m
    memory: "2Gi"
  limits:
    cpu: "2"
    memory: "4Gi"

# After applying VPA recommendation
resources:
  requests:
    cpu: "250m"   # -75% CPU request → less cluster capacity consumed
    memory: "512Mi"  # -75% memory request → more pods per node
  limits:
    cpu: "500m"
    memory: "1Gi"
```

**Savings calculation:**
- Cluster has 10 × m7g.xlarge (4 vCPU, 16 GB RAM) = $1,395/month
- Before: 10 orders-api pods × 1 vCPU request = 10 vCPU total (needs 3 nodes just for requests)
- After: 10 orders-api pods × 250m request = 2.5 vCPU total (fits on 1 node)
- Node count reduction: 10 → 7 (the freed 3 nodes are used by other workloads or removed)
- Monthly saving: 3 × $139.50 = $418.50

### Goldilocks: namespace-level VPA reports

Goldilocks (from FairwindsOps) generates VPA recommendations for every Deployment in a namespace and presents them in a web UI with estimated savings.

```yaml
# Install via Helm (not executed — reference)
# helm repo add fairwinds-stable https://charts.fairwinds.com/stable
# helm install goldilocks fairwinds-stable/goldilocks --namespace goldilocks --create-namespace

# Label a namespace for Goldilocks to monitor
# kubectl label ns orders goldilocks.fairwinds.com/enabled=true
# kubectl label ns payments goldilocks.fairwinds.com/enabled=true

# Access Goldilocks dashboard
# kubectl port-forward svc/goldilocks-dashboard 8080:80 -n goldilocks
# Open http://localhost:8080
```

**Goldilocks report example:**
```
Namespace: orders

Deployment: orders-api
  Container: orders-api
  Current Requests: CPU 1000m / Memory 2048Mi
  Recommended (Guaranteed QoS): CPU 250m / Memory 512Mi
  Recommended (Burstable QoS): CPU 100m / Memory 256Mi
  Estimated Monthly Savings: $62.00

Deployment: order-processor  
  Container: order-processor
  Current Requests: CPU 500m / Memory 1024Mi
  Recommended: CPU 150m / Memory 384Mi
  Estimated Monthly Savings: $28.00

Namespace Total Estimated Savings: $90.00/month
```

### ARM/Graviton migration

AWS Graviton3 (ARM64) instances cost 20% less than equivalent x86 instances for the same workload. For containerised workloads (most cloud-native applications), migration requires:

1. Rebuild container images for ARM64 (or multi-arch images):
```dockerfile
# Multi-arch build (not executed — reference)
# docker buildx create --use
# docker buildx build --platform linux/amd64,linux/arm64 -t orders-api:latest --push .
```

2. Update node group instance type:
```hcl
resource "aws_eks_node_group" "orders" {
  # Before: instance_types = ["m7i.xlarge"]    # x86, $139.50/month
  # After:  instance_types = ["m7g.xlarge"]    # Graviton (ARM), $111.60/month
  instance_types = ["m7g.xlarge"]
}
```

For Brewbase's 10-node cluster: 10 × ($139.50 - $111.60) = $279/month savings.

### Non-production scheduling

Non-production environments (staging, development) do not need to run 24/7. A Kubernetes CronJob that scales deployments to 0 replicas at night reduces non-production compute cost by 65-70%.

```yaml
# Scale staging to 0 at 10 PM IST (16:30 UTC)
apiVersion: batch/v1
kind: CronJob
metadata:
  name: scale-down-staging
  namespace: staging
spec:
  schedule: "30 16 * * *"  # 10 PM IST
  jobTemplate:
    spec:
      template:
        spec:
          serviceAccountName: cluster-scaler
          containers:
            - name: kubectl
              image: bitnami/kubectl:1.31
              command:
                - /bin/sh
                - -c
                - |
                  kubectl scale deployment --all --replicas=0 -n staging
                  kubectl scale statefulset --all --replicas=0 -n staging
          restartPolicy: OnFailure
---
# Scale back up at 9 AM IST (3:30 UTC)
apiVersion: batch/v1
kind: CronJob
metadata:
  name: scale-up-staging
  namespace: staging
spec:
  schedule: "30 3 * * 1-5"  # 9 AM IST, Monday-Friday only
  jobTemplate:
    spec:
      template:
        spec:
          serviceAccountName: cluster-scaler
          containers:
            - name: kubectl
              image: bitnami/kubectl:1.31
              command:
                - /bin/sh
                - -c
                - kubectl rollout restart deployment --all -n staging
          restartPolicy: OnFailure
```

**Savings calculation:**
- Staging cluster: 5 nodes × $111.60 = $558/month
- Running hours: 24/7 = 744 hours/month
- Scheduled hours: 9 AM - 10 PM = 13 hours × 5 days × 4 weeks = 260 hours/month
- Saving: (744 - 260) / 744 = 65% → $363/month

## 5. Architecture and working principles

```mermaid
graph TD
    METRICS["Prometheus/CloudWatch\n(CPU, memory metrics)"]
    VPA["VPA Recommender\n(recommendation mode)"]
    GOLD["Goldilocks\n(namespace report)"]
    FOCUS_DATA["FOCUS billing data\n(idle resource scan)"]
    RECS["Rightsizing recommendations\n(ranked by savings)"]
    ENG["Engineering team\n(applies recommendations)"]
    VERIFY["Post-change verification\n(no SLO degradation)"]

    METRICS --> VPA
    VPA --> GOLD
    GOLD --> RECS
    FOCUS_DATA -->|"idle resource scan"| RECS
    RECS -->|"weekly review"| ENG
    ENG -->|"applies changes"| VERIFY
    VERIFY -->|"confirmed saving"| RECS

    style RECS fill:#e65100,color:#fff
    style VERIFY fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**Lyft's rightsizing impact:** Lyft published a case study on their Kubernetes resource rightsizing initiative. Before VPA adoption, the average pod CPU request was 4× the actual p99 CPU usage (engineers over-requested to avoid performance issues). After running Goldilocks for 60 days and applying recommendations with a 30% buffer above p99, cluster size reduced from 450 to 280 nodes. Savings: $890,000/year. Zero SLO degradation during the 3-month rollout. Key insight: the safety buffer (30% above p99) was sufficient to handle traffic spikes without throttling.

**Brewbase's staging cost halved:** Before non-production scheduling, Brewbase's staging cluster ran 24/7 at $558/month. After implementing the scale-down CronJob (10 PM to 9 AM weeknights, all weekend), the cluster ran 260 hours/month instead of 744 — a 65% reduction. Combined with downsizing staging nodes from m7g.xlarge to t4g.large (4 nodes instead of 5, smaller instance type): staging cost dropped from $558/month to $98/month. Saving: $460/month.

## 7. Knowledge check

1. P99 CPU utilisation is used for rightsizing instead of average CPU utilisation because:

   a) AWS billing uses p99 CPU as the basis for EC2 instance pricing
   b) Average CPU utilisation masks peaks — an application running at 10% CPU average but 85% CPU for 1 hour/day during batch processing would be starved for CPU if sized to the average; p99 represents the 99th percentile of observed utilisation — the application peaks above this only 1% of the time (about 7 minutes/day for a 24/7 service); sizing to p99 ensures the application has sufficient CPU for 99% of its operating time; adding a 20% buffer above p99 provides headroom for unexpected spikes; average-based sizing routinely leads to CPU throttling at peak, causing application latency spikes that appear as performance regressions, not cost incidents
   c) Cloud provider pricing is based on p99 CPU usage; average CPU is not metered
   d) P99 is easier to calculate from CloudWatch metrics than average

2. VPA in `updateMode: "Off"` (Recommendation mode) is safer than `updateMode: "Auto"` because:

   a) Auto mode requires a minimum cluster size of 10 nodes to function safely
   b) Auto mode evicts pods to apply new resource requests — a pod with an updated resource request must be restarted; during restart, available capacity may be insufficient if the new request exceeds what the node can spare; in production, this can cause unexpected pod evictions during peak traffic; Recommendation mode provides suggestions that the engineering team reviews and applies through a controlled deployment (a Helm values update or a GitOps PR), which respects the rollout strategy and can be rolled back; for high-traffic production workloads, Recommendation mode is always safer; Auto mode is appropriate for development/staging environments where unexpected pod evictions have no customer impact
   c) Auto mode permanently overwrites the resource requests in the Deployment YAML
   d) Auto mode doubles resource requests as a safety buffer, defeating the rightsizing purpose

3. The non-production scheduling CronJob saves 65% of staging costs because:

   a) Kubernetes scales to zero automatically when no traffic is received
   b) Non-production environments typically have no business requirement to run outside business hours — staging is used for integration tests and code review, which happen during the working day; scaling deployments to 0 replicas at 10 PM stops pod execution but keeps the Kubernetes objects (Deployments, Services, ConfigMaps) intact; scaling up the next morning restores the environment within 2-3 minutes; the nodes themselves can be drained and terminated by Cluster Autoscaler when all pods are scaled to 0, eliminating node costs entirely; 65% saving corresponds to reducing from 24 hours to 13 hours per weekday (no weekend operation)
   c) AWS applies a 65% discount to instances that are stopped for more than 8 hours per day
   d) Kubernetes CronJobs are exempt from EC2 instance charges

4. Graviton (ARM) instances save 20% vs. x86 for most containerised workloads because:

   a) AWS subsidises ARM instances to encourage migration off legacy x86 hardware
   b) Graviton3 processors have better performance-per-dollar for general compute workloads — they achieve comparable or better throughput per dollar for CPU-bound workloads (web servers, API services, data processing) while costing 20% less than equivalent x86 instances; the prerequisite is that all container images must be built for ARM64 (or multi-arch); most language runtimes (JVM, Python, Node.js, Go) have ARM64 builds and perform comparably on ARM; the cost saving compounds with Savings Plans (a 1-year Savings Plan on ARM instances saves 40-50% vs. on-demand x86); the tradeoff is the migration effort (rebuild images, test on ARM, update Terraform) and rare cases where vendor-supplied binaries are x86-only
   c) AWS provides Graviton-specific Reserved Instance discounts that are not available for x86
   d) ARM processors use less electricity, and AWS passes the electricity savings to customers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Install VPA in a local Kubernetes cluster (kind or minikube) in Recommendation mode. Deploy a sample CPU-intensive workload with deliberately oversized resource requests (e.g., `cpu: "2"` for a process that uses 100-200m). After running for 30 minutes, read the VPA recommendation and calculate the cost saving if this ran on 10 pods on a 3-node m7g.xlarge cluster.
2. Implement the full idle resource scan: query the FOCUS Parquet data to find EC2 instances that ran all month (28+ days) and cost more than $50/month. Cross-reference with CloudWatch CPU metrics (use the Boto3 `get_metric_statistics` API) to find instances with average CPU < 5% over 7 days. Calculate the total monthly cost of identified idle instances.
3. Research AWS Compute Optimizer (a managed rightsizing service). How does its recommendation algorithm differ from VPA? What data sources does it use (CloudWatch? EC2 instance metadata?)? Can it recommend ARM/Graviton instances as alternatives to x86? Compare its recommendations to VPA for the same workload — which produces more aggressive recommendations?

## 9. Lesson summary

Cloud waste falls into four categories: idle resources (run but do nothing), over-provisioned resources (sized for peak, running at trough), suboptimal pricing (on-demand when commitments apply), and architectural waste (design decisions that generate unnecessary cost). Rightsizing uses p99 CPU and memory percentiles (not averages) to recommend correct resource sizes, with a 20% buffer for safety. Kubernetes VPA in Recommendation mode generates per-container rightsizing suggestions; Goldilocks aggregates them into namespace-level reports with savings estimates. Non-production scheduling (scale to 0 at night and weekends) reduces staging costs by 65%. ARM/Graviton instances save 20% for most containerised workloads and require only a container image rebuild.

## 10. Further learning

- [Goldilocks documentation](https://goldilocks.docs.fairwinds.com/)
- [Kubernetes VPA documentation](https://github.com/kubernetes/autoscaler/tree/master/vertical-pod-autoscaler)
- [AWS Compute Optimizer](https://aws.amazon.com/compute-optimizer/)
- [Graviton migration guide](https://github.com/aws/aws-graviton-getting-started)
