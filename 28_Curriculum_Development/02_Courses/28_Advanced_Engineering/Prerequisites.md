# C28 Advanced Cloud-Native and Emerging Engineering: Prerequisites

> Draft, 2026-11-11. C22, C25 and C26 lesson IDs are from their draft syllabuses; other courses are named until their lesson IDs are linked.

This is a specialist course. It assumes you can already operate Kubernetes and write Python comfortably. It does **not** assume any machine-learning background.

## Required knowledge

| You need to be able to... | Why | Where it is taught |
|---|---|---|
| Operate Kubernetes: Deployments, Services, Jobs, RBAC, taints/tolerations, resource requests, CRDs and operators, Helm | Every lab installs operators and debugs scheduling | C15 Kubernetes |
| Use GitOps with Argo CD or Flux | L01 fleet management | C15 Kubernetes |
| Explain NetworkPolicy and the role of the CNI plugin | L02 Cilium | C15 Kubernetes, C04 Networking |
| Write Python with virtual environments, third-party libraries, HTTP clients and tests | ML, LLM and assistant labs | C05 Python |
| Package Python applications in containers | Training and serving images | C12 Docker |

## Recommended knowledge, by module

| Helpful knowledge | Used in | Where it is taught |
|---|---|---|
| PromQL, Grafana, OpenTelemetry SDKs, profiling | M1 (L03), M4, M6, M7 | C25-L04, C25-L13, C25-L21 |
| SLIs, SLOs and burn-rate alerting | M4 (L10), M7 (L16) | C22-L03, C22-L06 |
| Guarded automation and incident response | M8 (L18) | C22-L21 |
| Platform architecture and multi-tenancy | M2 (L04) | C23 Platform Engineering |
| Supply-chain security and policy engines | M2 (L05) | C21 DevSecOps |
| Kafka, caching, service mesh | M7 (L17), M1 (L02) | C26-L10, C26-L12, C26-L15 |
| Cloud account management and budgets | Optional GPU lab (L14) | C17, C18 or C19; C27 FinOps |
| Basic statistics (mean, distribution, percentile) | M7 (L16) | C01, or any introductory statistics source |

## Self-assessment (10 questions)

1. A pod is Pending with the event "0/3 nodes are available: 3 node(s) had untolerated taint". What do you change?
2. What does a CRD plus an operator give you that a Helm chart alone does not?
3. How does an Argo CD Application know which cluster to deploy to?
4. What is the role of a CNI plugin, and what does a NetworkPolicy need from it?
5. In Python, how do you pin dependency versions so a container build is reproducible?
6. A container requests 2 CPU and 4 GiB and has no limits. On which resource can it be OOM-killed, and why?
7. What is the difference between a Kubernetes Job and a Deployment?
8. Write a PromQL expression for the 99th-percentile latency from a histogram named `request_duration_seconds`.
9. What does an SLO burn rate of 10 mean?
10. A model has 7 billion parameters stored in 16-bit precision. Roughly how much memory do the weights need?

### Answer key

1. Add a matching toleration to the pod (or remove/adjust the taint if it is wrong).
2. Continuous reconciliation: the operator watches the custom resource and keeps acting on the system (upgrades, failover), rather than rendering manifests once.
3. Through its destination (cluster server URL or name, and namespace), referring to a cluster registered with Argo CD.
4. The CNI plugin sets up pod networking; NetworkPolicy is enforced only if the CNI implementation supports it.
5. A lock file or pinned requirements (exact versions, ideally with hashes), installed in the image build.
6. Memory: with no limit it can use node memory until the node is under pressure, then it can be OOM-killed or evicted; CPU is compressible and only throttled.
7. A Job runs pods to completion; a Deployment keeps a set of long-running pods available.
8. `histogram_quantile(0.99, sum by (le) (rate(request_duration_seconds_bucket[5m])))`.
9. The error budget is being consumed ten times faster than the rate that would exactly use it up over the SLO window.
10. About 14 GB (7 billion × 2 bytes), before the KV cache and runtime overhead.

**Scoring:** questions 1-7 are required knowledge. If you got **fewer than 6 of 1-7** right, finish C15 (questions 1-4, 6, 7) or C05 (question 5) first. Questions 8-9 test the recommended C25 and C22 knowledge: if you missed them, take those courses before modules 4, 6 and 7. Question 10 previews module 6.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM minimum, 32 GB recommended; 60 GB free disk (model files, ML images). A CPU with AVX2 helps CPU inference speed. **No GPU is needed.**
- **Software:** Docker with Compose v2, kind, kubectl, Helm 4, Python 3.12+ with venv, Git. For L02, the ability to create a kind cluster without a default CNI. Kubernetes v1.34 or later node images for Dynamic Resource Allocation (L12).
- **Accounts:** none for required labs. Open-weight models are downloaded from public model hubs; some require accepting a licence on the hub (the lab lists models that do not). The **optional** GPU lab (L14) needs a cloud account with GPU quota, a payment method and a budget alert; expect about USD 3-6 if you delete everything the same day.

## Skip guidance for experienced learners

| If you already... | You can skip | How to prove it |
|---|---|---|
| Run a multi-cluster GitOps fleet | L01 | Complete the L01 lab unaided |
| Operate Cilium in production | L02-L03 | Pass skill validation C28-SV4 |
| Run MLflow and training pipelines on Kubernetes | L06-L08 | Complete the L08 troubleshooting lab unaided |
| Operate KServe or another model-serving platform | L09-L10 | Pass C28-SV1 |
| Operate GPU clusters | L11-L12 | Submit C28-SV3 |
| Serve LLMs in production | L13-L14 (keep L15) | Submit C28-SV3 with an LLM workload |

You can also take only one track: modules 1-2 (established specialist) or modules 3-8 (emerging). L19 (adopting emerging technology) is useful to everyone.
