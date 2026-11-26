---
id: C27-L13
title: "Spot and preemptible capacity"
course: C27
module: C27-M5
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: lab
estimated_minutes: 110
---

## 1. Lesson introduction

Spot and preemptible instances are EC2/GCP capacity available at 60-90% discount — with one catch: the cloud provider can reclaim the capacity at any time with 2 minutes' warning. This constraint makes spot ideal for fault-tolerant, stateless workloads (batch jobs, ML training, horizontal application pods) and unsuitable for stateful workloads (database primaries, session stores). The discipline is understanding the interruption model and designing workloads that handle eviction gracefully.

## 2. Prerequisites

- C27-L12: Commitment discounts across providers
- C26-L16: High availability and failure domains (KEDA, PodDisruptionBudgets)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the spot interruption model and design workloads that handle eviction gracefully
2. Configure mixed instance node groups (on-demand + spot) for Kubernetes
3. Implement graceful shutdown on SIGTERM for a containerised application
4. Build a cost-risk model that quantifies when spot savings outweigh interruption risk

## 4. Conceptual explanation

### Spot pricing model

**AWS EC2 Spot:** Available capacity sold at market price (60-90% below on-demand). Price varies by instance type and AZ. When AWS needs the capacity back, the spot instance receives a 2-minute interruption notice via EC2 instance metadata and CloudWatch Events, then is terminated.

**GCP Preemptible:** Available at 60-91% discount. Fixed pricing (not market-based). Preempted with 30-second notice. Maximum 24-hour runtime.

**GCP Spot VMs (2022+):** Similar to AWS Spot — variable pricing, no maximum runtime, 30-second notice.

**Azure Spot:** Variable pricing, 2-minute notice. Eviction policy: "Deallocate" (stops but retains disk) or "Delete" (removes completely).

**Key pricing example (AWS ap-south-1, m7g.xlarge):**
- On-demand: $0.1528/hour
- 1-year Savings Plan: $0.0882/hour (42% discount)
- Spot (average): $0.0459/hour (70% discount)

Spot vs. Savings Plan: spot saves an additional 48% beyond the Savings Plan discount.

### Interruption frequency

Not all spot instances are created equal. Instance types in AZs with low demand have low interruption frequency; popular instance types in busy AZs interrupt frequently.

**AWS Spot Advisor** (spot.aws.amazon.com) publishes interruption frequency data:
- **< 5% interruption rate**: Very low frequency — most instances run for days or weeks uninterrupted
- **5-10%**: Low frequency — still suitable for most batch and stateless workloads
- **10-15%**: Medium frequency — use for workloads that complete in hours
- **> 15%**: High frequency — not suitable unless the workload is fully checkpoint-resilient

**Diversification principle:** Spread spot usage across multiple instance types and AZs. If one type is reclaimed, the other types fill the gap. Using only one spot instance type in one AZ concentrates interruption risk.

```python
# Instance diversification for Spot
# Instead of: 10 × m7g.xlarge (single type)
# Use: 3 types × 3-4 instances each (diversified)

SPOT_DIVERSIFICATION_CONFIG = [
    # (instance_type, az, weight)  — weight normalises different sizes
    ("m7g.xlarge", "ap-south-1a", 1),
    ("m7g.large",  "ap-south-1a", 2),  # 2 large = 1 xlarge
    ("m7g.xlarge", "ap-south-1b", 1),
    ("m7g.large",  "ap-south-1b", 2),
    ("m7g.xlarge", "ap-south-1c", 1),
    ("c7g.xlarge", "ap-south-1a", 1),  # alternative CPU-optimised family
]
```

### Kubernetes Spot node groups

**Mixed instance node groups:** A node group that uses spot instances but falls back to on-demand if spot is unavailable.

```hcl
# EKS managed node group with spot instances
resource "aws_eks_node_group" "spot_workers" {
  cluster_name    = aws_eks_cluster.brewbase.name
  node_group_name = "spot-workers"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = aws_subnet.private[*].id

  # Spot instance configuration
  capacity_type = "SPOT"

  # Multiple instance types for diversification
  instance_types = [
    "m7g.xlarge",
    "m7g.large",
    "m7i.xlarge",
    "c7g.xlarge",
  ]

  scaling_config {
    desired_size = 5
    min_size     = 0
    max_size     = 20
  }

  # Kubernetes node labels for pod scheduling
  labels = {
    "node.kubernetes.io/capacity-type" = "spot"
    "workload-type"                     = "batch"
  }

  # Kubernetes taints to restrict which pods can run on spot
  taint {
    key    = "workload-type"
    value  = "batch"
    effect = "NO_SCHEDULE"
  }
}

# On-demand node group (baseline, never evicted)
resource "aws_eks_node_group" "on_demand_core" {
  cluster_name    = aws_eks_cluster.brewbase.name
  node_group_name = "on-demand-core"
  capacity_type   = "ON_DEMAND"
  instance_types  = ["m7g.xlarge"]

  scaling_config {
    desired_size = 3
    min_size     = 3
    max_size     = 10
  }
}
```

**Pod scheduling on spot vs. on-demand:**

```yaml
# Pods that MUST run on on-demand (stateful, customer-facing critical)
spec:
  tolerations: []  # No spot toleration → cannot schedule on spot nodes
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      nodeSelectorTerms:
        - matchExpressions:
            - key: node.kubernetes.io/capacity-type
              operator: NotIn
              values: ["spot"]
```

```yaml
# Pods that CAN run on spot (batch jobs, non-critical workers)
spec:
  tolerations:
    - key: "workload-type"
      operator: "Equal"
      value: "batch"
      effect: "NoSchedule"
  affinity:
    nodeAffinity:
      preferredDuringSchedulingIgnoredDuringExecution:
        - weight: 100
          preference:
            matchExpressions:
              - key: node.kubernetes.io/capacity-type
                operator: In
                values: ["spot"]
```

### Graceful shutdown: handling SIGTERM

When an EC2 spot instance receives an interruption notice, Kubernetes detects the node is being drained and sends `SIGTERM` to all running pods. The pod has `terminationGracePeriodSeconds` (default: 30 seconds) to finish work and exit cleanly.

**Python application graceful shutdown:**
```python
import signal
import sys
import threading
import logging

logger = logging.getLogger(__name__)

class GracefulShutdown:
    """Context manager for handling spot interruption gracefully."""

    def __init__(self, shutdown_timeout: int = 25):
        self.shutdown_timeout = shutdown_timeout
        self.shutdown_requested = threading.Event()

    def __enter__(self):
        signal.signal(signal.SIGTERM, self._handle_sigterm)
        signal.signal(signal.SIGINT, self._handle_sigterm)
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        pass

    def _handle_sigterm(self, signum, frame):
        logger.info(f"Received signal {signum}. Initiating graceful shutdown...")
        self.shutdown_requested.set()

    @property
    def is_shutting_down(self) -> bool:
        return self.shutdown_requested.is_set()

    def wait_for_shutdown(self):
        self.shutdown_requested.wait()


def run_batch_worker(kafka_consumer, db):
    """Kafka consumer worker with spot interruption handling."""
    with GracefulShutdown(shutdown_timeout=25) as shutdown:
        logger.info("Starting batch worker")

        while not shutdown.is_shutting_down:
            # Poll for messages (short timeout so we check shutdown frequently)
            messages = kafka_consumer.poll(timeout_ms=1000, max_records=10)

            for topic_partition, records in messages.items():
                for record in records:
                    if shutdown.is_shutting_down:
                        logger.info("Shutdown in progress; stopping batch processing")
                        break

                    # Process the record
                    process_order_event(record.value, db)
                    # Commit offset AFTER processing (not before)
                    kafka_consumer.commit()

        logger.info("Graceful shutdown complete")
        kafka_consumer.close()
```

**Kubernetes terminationGracePeriodSeconds:**
```yaml
spec:
  terminationGracePeriodSeconds: 30  # Match to spot interruption notice (2 min AWS, 30s GCP)
  containers:
    - name: batch-worker
      lifecycle:
        preStop:
          exec:
            command: ["/bin/sh", "-c", "sleep 5"]  # Give time for load balancer drain
```

### PodDisruptionBudget for spot node groups

```yaml
# Ensure at least 2 replicas of a critical batch worker always run
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: batch-worker-pdb
spec:
  minAvailable: 2  # At least 2 replicas survive any eviction event
  selector:
    matchLabels:
      app: batch-worker
```

### Cost-risk model for spot workloads

Before using spot for a workload, quantify the cost of an interruption:

```python
def spot_cost_risk_model(
    workload_name: str,
    hourly_on_demand_cost: float,
    spot_discount_pct: float,       # e.g., 0.70 = 70% cheaper
    interruption_rate_pct: float,   # from AWS Spot Advisor
    interruption_cost: float,       # $ lost per interruption (retried work, customer impact)
    monthly_hours: float = 730,     # hours/month
) -> dict:
    """
    Calculate expected cost with spot vs. on-demand.
    """
    # On-demand scenario
    monthly_on_demand_cost = hourly_on_demand_cost * monthly_hours

    # Spot scenario
    hourly_spot_cost = hourly_on_demand_cost * (1 - spot_discount_pct)
    monthly_spot_cost = hourly_spot_cost * monthly_hours

    # Expected monthly interruptions
    # Interruption rate is per instance; assume 1 instance
    expected_monthly_interruptions = interruption_rate_pct / 100 * 30  # per day × 30 days

    # Expected monthly interruption cost
    expected_interruption_cost = expected_monthly_interruptions * interruption_cost

    # Total expected cost with spot
    total_spot_cost = monthly_spot_cost + expected_interruption_cost

    # Net saving
    net_monthly_saving = monthly_on_demand_cost - total_spot_cost
    break_even_interruption_cost = (monthly_on_demand_cost - monthly_spot_cost) / expected_monthly_interruptions if expected_monthly_interruptions > 0 else float('inf')

    return {
        "workload": workload_name,
        "monthly_on_demand_cost": monthly_on_demand_cost,
        "monthly_spot_cost": monthly_spot_cost,
        "expected_interruptions_per_month": expected_monthly_interruptions,
        "expected_interruption_cost_per_month": expected_interruption_cost,
        "total_spot_cost": total_spot_cost,
        "net_monthly_saving": net_monthly_saving,
        "break_even_interruption_cost": break_even_interruption_cost,
        "recommendation": "use_spot" if net_monthly_saving > 0 else "use_on_demand",
    }

# Example: Brewbase's offline analytics job
result = spot_cost_risk_model(
    workload_name="daily_analytics_job",
    hourly_on_demand_cost=0.1528,   # m7g.xlarge
    spot_discount_pct=0.70,
    interruption_rate_pct=5,         # < 5% from Spot Advisor
    interruption_cost=15.0,          # 1 hour of re-processing + engineer time
)
print(result)
```

### Workload suitability matrix

| Workload type | Spot suitable? | Reason |
|---|---|---|
| Batch data processing | Yes | Jobs are idempotent; re-run from last checkpoint |
| ML training (checkpointing) | Yes | PyTorch/TensorFlow checkpoint every N steps |
| Kafka consumer workers | Yes | Kafka rebalances; no data loss; slightly increased lag |
| Stateless API pods (non-critical) | Yes with PDB | At least 2 on-demand pods always available |
| PostgreSQL primary | No | Data loss risk; interruption causes failover |
| Kafka broker | No | Leader election during interruption causes unavailability |
| Redis/Valkey primary | No | Cache data loss; application falls back to database (expensive) |
| Session-serving API pods | Carefully | Requires aggressive PDB + fast autoscaling |

## 5. Architecture and working principles

```mermaid
graph TD
    SPOT_NG["Spot node group\n(m7g.xlarge + m7g.large + c7g.xlarge)"]
    OD_NG["On-demand node group\n(m7g.xlarge × 3)"]
    BATCH["Batch pods\n(tolerate spot, SIGTERM handler)"]
    API["API pods\n(on-demand only, PDB minAvailable=2)"]
    KEDA["KEDA\n(scale batch from Kafka lag)"]
    INT_NOTICE["Spot interruption notice\n(2 min warning)"]
    DRAIN["Node drain\n(SIGTERM → pods)"]
    RESCH["Pod reschedule\n(another spot or on-demand)"]

    SPOT_NG --> BATCH
    OD_NG --> API
    KEDA -->|"scale batch pods"| SPOT_NG
    INT_NOTICE -->|"node cordoned"| DRAIN
    DRAIN -->|"graceful shutdown"| BATCH
    BATCH -->|"rescheduled"| RESCH
    RESCH --> SPOT_NG

    style INT_NOTICE fill:#c62828,color:#fff
    style RESCH fill:#2e7d32,color:#fff
```

## 6. Real-world engineering examples

**Netflix and spot:** Netflix runs a substantial portion of their encoding and data processing workloads on AWS Spot. Their Chaos Monkey tool (which randomly terminates instances) means their applications are always designed to handle termination gracefully — spot interruptions are just another form of random termination. Netflix's approach: treat spot interruption as a normal operational event, not an emergency.

**Brewbase's offline analytics on spot:** Brewbase moved their nightly order analytics job (10 hours, processes all orders from the past 24 hours) from on-demand m7g.4xlarge ($0.6112/hour) to spot ($0.1834/hour, 70% discount). The job checkpoints every 1,000 orders to S3. If interrupted, it restarts from the last checkpoint (< 5 minutes of re-work). Monthly saving: (0.6112 - 0.1834) × 10 hours × 30 days = $128.34/month. Expected interruptions per month at 5% rate: 1.5 interruptions. Expected cost of restart: $5. Net saving: $123.34/month. ROI is clear — use spot.

## 7. Knowledge check

1. Spot instances are suitable for Kafka consumer workers because:

   a) AWS waives spot interruption charges for Kafka consumer groups
   b) When a Kafka consumer pod is evicted (spot interruption), Kafka's consumer group rebalances — the partition previously owned by the evicted consumer is reassigned to another running consumer within seconds; the in-flight messages that were not committed are redelivered (at-least-once semantics); if the consumer is idempotent, there is no data loss or duplication; consumer lag increases temporarily while the partition is unassigned and then caught up; this is acceptable for batch/analytics consumers; for the orders service (critical, low-latency consumer), spot is not appropriate because the rebalance window (5-30 seconds) causes message processing delay visible to customers
   c) Kafka consumer groups automatically pause consumption on spot instances to prevent data loss
   d) AWS guarantees no interruption for Kafka-related spot instances due to the streaming workload classification

2. `terminationGracePeriodSeconds: 30` matches the spot interruption model because:

   a) AWS sends the interruption notice exactly 30 seconds before termination
   b) AWS sends the spot interruption notice 2 minutes before termination; Kubernetes' default `terminationGracePeriodSeconds` of 30 seconds means that after SIGTERM is sent, Kubernetes waits 30 seconds before SIGKILL; this 30-second window is enough for a Kafka consumer to finish its current batch, commit offsets, and exit cleanly; for GCP preemptible, the notice is only 30 seconds — the grace period must be shorter; the application must save any in-progress work within the grace period; the grace period is shorter than the interruption notice window to ensure the application exits cleanly before the cloud provider terminates the instance
   c) A 30-second shutdown window is required by the FOCUS specification for spot usage reporting
   d) The grace period must equal the spot interruption notice window to prevent SIGKILL

3. Instance type diversification reduces spot interruption risk because:

   a) AWS offers discount pricing on diversified spot requests that reduces total cost further
   b) Spot interruptions often happen simultaneously for all instances of the same type in the same AZ — when AWS needs capacity for a specific instance type (e.g., `m7g.xlarge` in `ap-south-1a`), all spot `m7g.xlarge` instances in that AZ may be reclaimed at once; if a cluster is using only `m7g.xlarge` in `ap-south-1a`, the entire spot capacity could be simultaneously reclaimed; using multiple instance types (`m7g.xlarge`, `m7g.large`, `m7i.xlarge`, `c7g.xlarge`) across multiple AZs ensures that a capacity reclamation event for one type does not eliminate all spot capacity
   c) Diversified instance types are eligible for higher spot discounts than single-type requests
   d) AWS schedules diversified spot requests on hardware with lower failure rates

4. The PodDisruptionBudget with `minAvailable: 2` protects against spot interruption by:

   a) Preventing Kubernetes from scheduling more than 2 pods on spot nodes simultaneously
   b) Guaranteeing that Kubernetes will not voluntarily drain a spot node if doing so would reduce the number of available replicas below 2 — when a spot node receives an interruption notice, Kubernetes cordons the node (no new pods) and then drains it (evicts pods); if the PDB would be violated by the drain (fewer than 2 replicas would remain), Kubernetes waits until new pods are scheduled on other nodes before completing the drain; for a spot interruption (involuntary disruption), the PDB constraint is respected for the drain operation but not for the actual node termination (AWS terminates the instance regardless); the PDB ensures that the drain-and-reschedule sequence respects replica minimums, not that interruptions are prevented
   c) The PDB schedules replacement pods on on-demand nodes automatically before spot eviction
   d) PodDisruptionBudgets prevent spot instances from being selected for reclamation by AWS

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Using the `spot_cost_risk_model` function above, calculate the ROI for three Brewbase workloads: (a) daily analytics batch job (10 hours/night, m7g.4xlarge, 5% interruption rate, $20 interruption cost); (b) order-notification worker (continuous, m7g.xlarge, 10% interruption rate, $50 interruption cost per customer complaint); (c) ML recommendation model training (8 hours/week, m7g.8xlarge, 7% interruption rate, checkpointing every 10 minutes, $5 interruption cost). Which workloads should use spot and which should use on-demand?
2. Implement the SIGTERM handler in a Kafka consumer Python script. The consumer should: (a) on SIGTERM, stop polling for new messages; (b) finish processing the current batch (up to 10 messages); (c) commit offsets; (d) call `consumer.close()`; (e) exit with code 0. Test by sending SIGTERM to a running consumer process and verifying that offsets are committed before exit.
3. Research AWS Spot Instance interruption frequency using the AWS Spot Advisor (spot.aws.amazon.com). For `ap-south-1`, find: (a) the three instance types with the lowest interruption frequency (< 5%); (b) the three instance types with the highest interruption frequency (> 15%); (c) why `c5.xlarge` and `m5.xlarge` tend to have higher interruption frequencies than `c7g.xlarge` or `m7g.xlarge`. What does this suggest about which instance families to prefer for spot usage?

## 9. Lesson summary

Spot and preemptible instances provide 60-90% cost reductions for workloads that handle interruption gracefully: batch jobs, Kafka consumers, ML training with checkpointing, and stateless horizontal pods. The two design requirements are graceful shutdown (SIGTERM handler that finishes in-flight work and exits cleanly within the grace period) and diversification (multiple instance types and AZs to avoid simultaneous reclamation). Kubernetes spot node groups use taints and tolerations to separate spot-eligible workloads from critical stateful workloads, which always run on on-demand nodes. PodDisruptionBudgets ensure that the drain-and-reschedule sequence respects minimum replica counts. A cost-risk model quantifies the ROI of spot: net saving = spot discount × monthly cost − expected interruptions × interruption cost.

## 10. Further learning

- [AWS Spot Instance best practices](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/spot-best-practices.html)
- [AWS Spot Advisor (interruption frequency)](https://spot.aws.amazon.com/spot-advisor/)
- [Karpenter: AWS-native spot node provisioner](https://karpenter.sh/)
- [GCP Spot VMs documentation](https://cloud.google.com/compute/docs/instances/spot)
