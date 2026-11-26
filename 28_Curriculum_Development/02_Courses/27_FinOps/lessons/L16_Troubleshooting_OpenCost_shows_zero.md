---
id: C27-L16
title: "Troubleshooting: OpenCost shows zero"
course: C27
module: C27-M6
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: conceptual
estimated_minutes: 80
---

## 1. Lesson introduction

OpenCost is a Prometheus-dependent tool. When it is first installed — or after a cluster event — the most common symptom is "cost shows $0 for everything". This is not a billing issue. It is a dependency issue: OpenCost cannot calculate costs without both Kubernetes API data and Prometheus metrics. This lesson walks through the full OpenCost troubleshooting methodology, from checking the Prometheus connection to verifying kube-state-metrics, to diagnosing cloud pricing API access.

## 2. Prerequisites

- C27-L14: How Kubernetes cost is allocated (OpenCost architecture)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose why OpenCost shows $0 for all namespaces using the diagnostic ladder
2. Verify Prometheus connectivity and kube-state-metrics health
3. Fix the most common OpenCost configuration errors
4. Validate that pricing data is loading correctly from the cloud provider

## 4. Conceptual explanation

### OpenCost architecture and dependencies

OpenCost has three data requirements:
1. **Kubernetes API server** — pod specs, resource requests, namespace labels
2. **Prometheus + kube-state-metrics** — pod lifecycle events, node capacity, actual usage
3. **Cloud pricing API** — instance prices for the nodes running in the cluster

If any of these three are missing, OpenCost shows $0 or incorrect costs.

### Diagnostic ladder: OpenCost shows $0

**Level 1: Check OpenCost pod health**

```bash
# Check OpenCost pod status (not executed — reference)
# kubectl get pods -n opencost
# Expected: STATUS=Running for opencost-* pod

# Check pod logs
# kubectl logs -n opencost -l app=opencost --tail=100

# Common error in logs:
# "Prometheus connection failed: dial tcp: connection refused"
# "kube-state-metrics not found"
# "Cloud pricing API request failed: 403 Forbidden"
```

**Level 2: Verify Prometheus connection**

```bash
# Test Prometheus URL from inside the cluster (not executed — reference)
# kubectl run -it --rm debug --image=alpine --restart=Never --namespace=opencost -- sh
# Inside the pod:
# wget -qO- http://prometheus-server.monitoring.svc.cluster.local/api/v1/query?query=up

# If Prometheus is not reachable:
# Check the namespace (Prometheus may be in 'monitoring', 'prometheus', or 'default')
# kubectl get svc -A | grep prometheus

# Fix: update OpenCost Helm values with correct Prometheus URL
# prometheus:
#   external:
#     enabled: true
#     url: "http://prometheus-server.CORRECT-NAMESPACE.svc.cluster.local"
```

**Level 3: Verify kube-state-metrics**

kube-state-metrics is a Prometheus exporter that publishes Kubernetes object metadata (pod resource requests, node capacity, namespace labels). Without it, OpenCost cannot see resource requests.

```bash
# Check if kube-state-metrics is running (not executed — reference)
# kubectl get pods -A | grep kube-state-metrics
# Expected: a kube-state-metrics pod in Running state

# If not found — install it:
# helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
# helm install kube-state-metrics prometheus-community/kube-state-metrics \
#   --namespace monitoring

# Verify kube-state-metrics is publishing pod resource requests to Prometheus:
# kubectl port-forward svc/prometheus-server 9090:80 -n monitoring
# In browser: http://localhost:9090
# Query: kube_pod_container_resource_requests{resource="cpu"}
# Expected: many rows with pod names, namespaces, and CPU request values
```

**Level 4: Verify cloud pricing data**

OpenCost fetches instance pricing from the cloud provider's public pricing API. If the cluster runs in a region not covered by OpenCost's pricing cache, or if the IAM role lacks permission to call the pricing API, OpenCost uses $0 as the node price.

```bash
# Check OpenCost logs for pricing errors (not executed — reference)
# kubectl logs -n opencost -l app=opencost | grep -i "pric\|cost\|aws\|error"

# Common pricing errors:
# "Failed to fetch AWS pricing: AccessDeniedException"
#   → IAM role for the OpenCost pod needs: pricing:GetProducts
# "No pricing data found for instance type: m7g.xlarge"
#   → OpenCost pricing cache may be outdated; force refresh
# "Using default on-demand pricing for ap-south-1"
#   → OpenCost found the region but is using fallback pricing
```

**IAM policy for OpenCost on AWS:**

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "pricing:GetProducts",
        "ec2:DescribeInstances",
        "ec2:DescribeRegions",
        "ec2:DescribeSpotPriceHistory"
      ],
      "Resource": "*"
    }
  ]
}
```

```hcl
# Terraform: IAM role for OpenCost with IRSA (IAM Roles for Service Accounts)
resource "aws_iam_role" "opencost" {
  name = "opencost-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.cluster.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${replace(aws_iam_openid_connect_provider.cluster.url, "https://", "")}:sub" =
            "system:serviceaccount:opencost:opencost"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "opencost_pricing" {
  role = aws_iam_role.opencost.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["pricing:GetProducts", "ec2:DescribeInstances", "ec2:DescribeRegions"]
      Resource = "*"
    }]
  })
}
```

**Level 5: Check the OpenCost API directly**

If the UI shows $0 but the Prometheus and pricing checks pass, query the OpenCost API directly:

```python
import requests

OPENCOST_URL = "http://localhost:9090"  # via port-forward

def debug_opencost() -> dict:
    """Debug OpenCost data availability."""

    # 1. Check if the API is responding
    try:
        health = requests.get(f"{OPENCOST_URL}/healthz", timeout=5)
        health.raise_for_status()
        print(f"OpenCost health: OK")
    except Exception as e:
        print(f"OpenCost health check failed: {e}")
        return {}

    # 2. Query allocation for a short window (last 1 day)
    try:
        resp = requests.get(
            f"{OPENCOST_URL}/model/allocation",
            params={"window": "1d", "aggregate": "namespace", "accumulate": True},
            timeout=30,
        )
        resp.raise_for_status()
        data = resp.json()
    except Exception as e:
        print(f"Allocation query failed: {e}")
        return {}

    # 3. Check if any allocation data exists
    allocations = data.get("data", [{}])
    if not allocations or not allocations[0]:
        print("PROBLEM: No allocation data returned")
        print("Check: Is kube-state-metrics running?")
        print("Check: Does Prometheus have kube_pod_container_resource_requests metrics?")
        return {}

    # 4. Check if costs are non-zero
    total_cost = sum(
        alloc.get("totalCost", 0)
        for alloc_window in allocations
        for alloc in alloc_window.values()
    )

    if total_cost == 0:
        print("PROBLEM: Allocations exist but all costs are $0")
        print("Check: Is the cloud pricing API accessible?")
        print("Check: Does the IAM role have pricing:GetProducts permission?")
        print("Check: Is the correct AWS region configured?")
        return {}

    print(f"Total allocated cost (1d): ${total_cost:.2f}")
    print(f"Namespaces with allocation: {len(allocations[0])}")
    return data

debug_opencost()
```

### Common fixes table

| Symptom | Root cause | Fix |
|---|---|---|
| All costs $0, no allocation data | kube-state-metrics not installed | Install kube-state-metrics in the monitoring namespace |
| All costs $0, kube-state-metrics running | Wrong Prometheus URL in OpenCost config | Update `prometheus.external.url` in Helm values |
| Costs exist but are very low ($0.01/month for a node that should be $139/month) | IAM role missing `pricing:GetProducts` | Add pricing permission to the OpenCost IAM role |
| Specific namespace shows $0, others are correct | Namespace is excluded from kube-state-metrics scraping | Check kube-state-metrics `namespaces` allow list |
| Spot node costs missing | OpenCost not configured for spot pricing | Enable spot pricing in OpenCost configuration |
| Persistent volume costs missing | PVC storage class not recognised | Configure custom storage pricing in OpenCost values |

### Verifying the fix

After applying a fix, verify that OpenCost is now returning costs:

```bash
# Quick verification commands (not executed — reference)

# 1. Check OpenCost allocation for the past 24 hours
# kubectl port-forward svc/opencost 9090:9090 -n opencost
# Then: curl "http://localhost:9090/model/allocation?window=24h&aggregate=namespace"

# Expected output: JSON with non-zero totalCost for each namespace

# 2. Check Prometheus is now returning kube-state-metrics for pods
# curl "http://prometheus.monitoring.svc.cluster.local/api/v1/query?query=count(kube_pod_container_resource_requests)"
# Expected: a count > 0

# 3. Check pricing API in OpenCost logs
# kubectl logs -n opencost -l app=opencost --since=5m | grep -i "price"
# Expected: "Using AWS on-demand pricing for ap-south-1 m7g.xlarge: $0.1528"
```

## 5. Architecture and working principles

```mermaid
graph TD
    OPENCOST["OpenCost pod"]
    K8S_API["Kubernetes API server\n(pod specs, labels)"]
    PROM["Prometheus\n(kube-state-metrics)"]
    KSM["kube-state-metrics\n(pod resource requests, node capacity)"]
    PRICING["AWS Pricing API\n(EC2 on-demand prices)"]
    IAM["IAM Role (IRSA)\n(pricing:GetProducts)"]

    OPENCOST --> K8S_API
    OPENCOST --> PROM
    OPENCOST --> PRICING
    KSM -->|"metrics"| PROM
    IAM -->|"auth"| PRICING

    style KSM fill:#e65100,color:#fff
    style IAM fill:#c62828,color:#fff
```

## 6. Real-world engineering examples

**The first-day OpenCost installation:** A Brewbase SRE installed OpenCost on a Friday afternoon. The dashboard showed $0 for all namespaces. On Monday, they ran through the diagnostic ladder: Level 2 (Prometheus connection) — passed. Level 3 (kube-state-metrics) — the check revealed that the Prometheus helm install used by the team was `kube-prometheus-stack`, which installed kube-state-metrics in the `monitoring` namespace but on a different service name (`kube-prometheus-stack-kube-state-metrics`) than OpenCost expected. The fix: update OpenCost's Prometheus scrape URL to point to the correct endpoint. Cost data appeared within 5 minutes of the fix.

**The IAM permissions gap:** A team deployed OpenCost with a minimal IAM role. After 2 days, all namespace costs showed $0.01/month (the OpenCost fallback when no pricing data is found). The CloudTrail audit showed `AccessDenied` for `pricing:GetProducts` from the OpenCost pod's IAM role. After adding the pricing permission and restarting the OpenCost pod, costs immediately jumped to realistic values ($4,200/month for the production cluster).

## 7. Knowledge check

1. OpenCost shows $0 for all namespaces most commonly because:

   a) The OpenCost license has expired and pricing data is blocked
   b) kube-state-metrics is not running or not being scraped by Prometheus — kube-state-metrics is the Prometheus exporter that publishes `kube_pod_container_resource_requests` metrics; without these metrics, OpenCost cannot determine what resources pods are requesting, so it cannot calculate cost proportions and defaults to $0; kube-state-metrics is typically installed as part of the kube-prometheus-stack Helm chart but may be missing if Prometheus was installed separately; the diagnostic: query Prometheus for `count(kube_pod_container_resource_requests)` and expect a non-zero count
   c) OpenCost requires a cloud provider API key that must be renewed monthly
   d) The OpenCost pod is running in the wrong namespace and cannot access the Kubernetes API

2. The IAM role must include `pricing:GetProducts` because:

   a) AWS billing charges for Kubernetes workloads based on the GetProducts API call count
   b) OpenCost fetches instance prices from the AWS Pricing API (`pricing.ap-south-1.amazonaws.com`) to know what each instance type costs per hour; without this permission, the API call returns `AccessDeniedException` and OpenCost falls back to $0 or a default minimum price; the IAM role used by the OpenCost pod (via IRSA — IAM Roles for Service Accounts) must include `pricing:GetProducts` to fetch the on-demand price for every instance type running in the cluster; for spot instances, `ec2:DescribeSpotPriceHistory` is also needed
   c) `pricing:GetProducts` is required to read Savings Plans discount data
   d) AWS EKS requires all add-on pods to have pricing:GetProducts to report cluster costs to AWS

3. Verifying the Prometheus connection with an in-cluster `wget` or `curl` is the correct diagnostic step because:

   a) The OpenCost UI does not display Prometheus connection errors; the logs do not either
   b) The OpenCost Helm value `prometheus.external.url` takes a Kubernetes service DNS name that must be resolvable from inside the cluster; a URL that resolves from outside the cluster (e.g., using `kubectl port-forward`) may not resolve from inside a pod; running `wget` from a debug pod inside the cluster to the Prometheus service URL validates both DNS resolution and network connectivity from the perspective of a pod in the cluster; this is different from testing from outside the cluster (which may succeed even when inside-cluster connectivity is broken due to Kubernetes network policies or service mesh mTLS)
   c) Prometheus requires authentication that must be verified from inside the cluster
   d) External URLs are blocked by Kubernetes network policies and must be tested internally

4. When Prometheus scrapes kube-state-metrics but costs are still $0.01/month:

   a) kube-state-metrics is reporting incorrect resource requests (always returning 0)
   b) The IAM role is missing the `pricing:GetProducts` permission — OpenCost has the allocation model (from kube-state-metrics) but cannot determine the price per unit of CPU or memory; it falls back to a minimal default price (effectively $0 for practical reporting purposes); this is distinct from missing kube-state-metrics (which causes "no allocation" $0) vs. missing pricing (which causes "correct allocation proportions but $0 price"); the diagnostic: search OpenCost logs for "AccessDenied" or "pricing API" errors
   c) The Prometheus scrape interval is too slow to capture pod events within the 24-hour window
   d) OpenCost requires 7 days of Prometheus data before displaying non-zero costs

**Answers:** 1-b, 2-b, 3-b, 4-b

## 8. Practical assignment

1. Install OpenCost in a local kind cluster WITHOUT kube-state-metrics. Observe that all costs show $0. Install kube-state-metrics. Wait 2-3 minutes. Observe that costs now appear. Document the exact OpenCost log messages before and after the kube-state-metrics installation.
2. Implement the full `debug_opencost()` function above as a production health check script. Add: (a) a check that at least 90% of running pods have non-zero resource requests in Prometheus; (b) a check that at least one pricing record exists for the current instance type; (c) a Slack notification via webhook if any check fails. The script should run as a Kubernetes CronJob every 30 minutes.
3. Research the OpenCost cloud-provider-specific configuration for GCP and Azure. What additional credentials or configuration are required for each? How does OpenCost access GCP Compute Engine pricing (BigQuery export vs. Cloud Billing API vs. public pricing page)? For Azure, how does OpenCost access Azure Retail Prices API?

## 9. Lesson summary

OpenCost showing $0 is a dependency failure, not a billing issue. The diagnostic ladder: check pod health → verify Prometheus URL → verify kube-state-metrics → verify IAM pricing API access → query the allocation API directly. kube-state-metrics is the most common missing dependency; it must be running and scraped by Prometheus for OpenCost to see pod resource requests. The IAM role (via IRSA) must include `pricing:GetProducts` to fetch instance prices; without it, OpenCost falls back to $0.01/month as a placeholder. After any fix, verify by querying `count(kube_pod_container_resource_requests)` in Prometheus and checking the OpenCost allocation API for non-zero totalCost values.

## 10. Further learning

- [OpenCost troubleshooting guide](https://www.opencost.io/docs/troubleshoot/)
- [kube-state-metrics documentation](https://github.com/kubernetes/kube-state-metrics)
- [AWS IAM Roles for Service Accounts (IRSA)](https://docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html)
- [OpenCost configuration reference](https://www.opencost.io/docs/configuration/)
