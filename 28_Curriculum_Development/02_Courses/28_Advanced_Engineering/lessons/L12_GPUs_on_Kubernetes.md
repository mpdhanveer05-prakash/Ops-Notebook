---
id: C28-L12
title: "GPUs on Kubernetes"
course: C28
module: C28-M5
lesson_number: 12
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Kubernetes was designed for CPU workloads. Adding GPUs requires several additional components: a device plugin to expose GPUs as schedulable resources, the NVIDIA GPU Operator to manage the full driver and toolkit stack on nodes, and time-slicing, MPS, or MIG to share GPUs between workloads. Dynamic Resource Allocation (DRA), GA in Kubernetes v1.34, is the modern replacement for the device plugin model and provides structured parameters for GPU requests. This lesson covers the full stack from bare node to scheduled GPU workload, including how Kueue manages GPU quotas and how to diagnose a pod stuck in Pending because no GPU is available.

## 2. Prerequisites

- C28-L11: GPU fundamentals for infrastructure engineers
- C28-L08: ML pipelines and training on Kubernetes (Kueue)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the device plugin model and how `nvidia.com/gpu` resource appears on a Kubernetes node
2. Install and configure the NVIDIA GPU Operator on a node pool
3. Compare time-slicing, MPS, and MIG for GPU sharing between workloads
4. Use Dynamic Resource Allocation (DRA, GA in k8s v1.34) to request GPU resources
5. Configure Kueue quotas for GPU resources and diagnose Pending GPU workloads

## 4. Conceptual explanation

### Device plugin model

The Kubernetes device plugin API allows hardware vendors to expose custom resources (GPUs, FPGAs, SmartNICs) to the scheduler without modifying Kubernetes core.

**How it works:**
1. The NVIDIA device plugin runs as a DaemonSet on every GPU node
2. It calls the Kubelet's device plugin API (`/var/lib/kubelet/device-plugins/nvidia.sock`)
3. It registers `nvidia.com/gpu` as an extended resource with a count (e.g. 8 for a p4d.24xlarge)
4. When a pod requests `nvidia.com/gpu: 1`, the scheduler places it on a node with available GPU capacity
5. The Kubelet calls the device plugin to allocate specific GPU(s) and inject device files into the pod

```yaml
# Pod requesting 1 GPU (not executed — reference)
apiVersion: v1
kind: Pod
metadata:
  name: gpu-training-job
spec:
  containers:
    - name: trainer
      image: pytorch/pytorch:2.4.0-cuda12.4-cudnn9-runtime
      resources:
        requests:
          nvidia.com/gpu: "1"
          cpu: "4"
          memory: "16Gi"
        limits:
          nvidia.com/gpu: "1"   # GPU limits must equal requests
          cpu: "4"
          memory: "16Gi"
      command: ["python", "train.py"]
```

### NVIDIA GPU Operator

The GPU Operator (NVIDIA's Helm chart for Kubernetes) installs and manages:
- NVIDIA driver (as a container on each node — avoids host OS driver management)
- Container toolkit (CDI setup)
- DCGM Exporter (Prometheus metrics)
- Device plugin
- Node feature discovery labels (labels nodes with GPU capability)
- MIG manager (if using MIG)

```bash
# Install GPU Operator via Helm (not executed — reference)
# helm repo add nvidia https://helm.ngc.nvidia.com/nvidia
# helm repo update
# helm install gpu-operator nvidia/gpu-operator \
#   --namespace gpu-operator \
#   --create-namespace \
#   --set driver.enabled=true \
#   --set toolkit.enabled=true \
#   --set dcgmExporter.enabled=true \
#   --set mig.strategy=single  # or "mixed" for heterogeneous MIG instances

# After install, check node labels
# kubectl get nodes -l nvidia.com/gpu.present=true \
#   --show-labels | grep nvidia
# → nvidia.com/gpu.count=8
# → nvidia.com/gpu.memory=81920   (MB)
# → nvidia.com/gpu.product=A100-SXM4-80GB
# → nvidia.com/cuda.driver.major=550
```

### GPU sharing: time-slicing, MPS, MIG

Training jobs typically occupy a full GPU. But development workloads, batch inference, and small models may only need a fraction. Three mechanisms share a single physical GPU:

| Mechanism | Isolation | Memory isolation | Latency impact | Use case |
|---|---|---|---|---|
| Time-slicing | Temporal (context switch) | None | Context switch overhead (1-2ms) | Dev workloads, CI testing |
| MPS (Multi-Process Service) | Spatial (concurrent CUDA contexts) | None (shared address space) | Minimal | Batch inference with many small models |
| MIG (Multi-Instance GPU) | Hardware partition | Complete (HBM partition) | None | Mixed criticality (dev + prod on same GPU) |

**MIG** is only available on A100 and H100. It partitions the GPU into 1-7 GPU Instances (GI), each with dedicated HBM memory and CUDA compute units:

| MIG profile | VRAM | Fraction of A100 | Kubernetes resource |
|---|---|---|---|
| `1g.10gb` | 10 GB | 1/7 | `nvidia.com/mig-1g.10gb` |
| `2g.20gb` | 20 GB | 2/7 | `nvidia.com/mig-2g.20gb` |
| `3g.40gb` | 40 GB | 3/7 | `nvidia.com/mig-3g.40gb` |
| `7g.80gb` | 80 GB | Full GPU | `nvidia.com/gpu` |

**Time-slicing configuration (GPU Operator):**

```yaml
# Not executed — reference
# ConfigMap applied to GPU Operator to enable time-slicing
apiVersion: v1
kind: ConfigMap
metadata:
  name: time-slicing-config
  namespace: gpu-operator
data:
  any: |-
    version: v1
    flags:
      migStrategy: none
    sharing:
      timeSlicing:
        renameByDefault: false
        failRequestsGreaterThanOne: false
        resources:
          - name: nvidia.com/gpu
            replicas: 4    # 4 pods can share each physical GPU
```

### Dynamic Resource Allocation (DRA)

DRA (GA in Kubernetes v1.34) is the modern API for requesting structured device resources. Unlike the device plugin model (which only exposes a count), DRA allows pods to request specific device capabilities.

```yaml
# DRA ResourceClaim for a GPU with specific capabilities (not executed — reference)
apiVersion: resource.k8s.io/v1
kind: ResourceClaim
metadata:
  name: gpu-claim
  namespace: ml-training
spec:
  devices:
    requests:
      - name: main-gpu
        deviceClassName: gpu.nvidia.com
        selectors:
          - cel:
              expression: device.attributes["nvidia.com/gpu.memory"].quantity >= "80Gi"
---
apiVersion: v1
kind: Pod
metadata:
  name: llm-trainer
spec:
  resourceClaims:
    - name: gpu
      resourceClaimName: gpu-claim
  containers:
    - name: trainer
      image: pytorch/pytorch:2.4.0-cuda12.4-cudnn9-runtime
      resources:
        claims:
          - name: gpu
```

**DRA advantage over device plugin:** DRA allows requesting a GPU with ≥ 80 GB VRAM (as above), or requesting that two GPUs be on the same NVLink domain, or other structured constraints. The device plugin model only supports count-based allocation.

### Kueue GPU quotas

```yaml
# ResourceFlavor for H100 nodes (not executed — reference)
apiVersion: kueue.x-k8s.io/v1beta1
kind: ResourceFlavor
metadata:
  name: h100-nodes
spec:
  nodeLabels:
    nvidia.com/gpu.product: H100-SXM5-80GB
---
# ClusterQueue with GPU quota
apiVersion: kueue.x-k8s.io/v1beta1
kind: ClusterQueue
metadata:
  name: ml-training-queue
spec:
  namespaceSelector: {}
  resourceGroups:
    - coveredResources: ["nvidia.com/gpu", "cpu", "memory"]
      flavors:
        - name: h100-nodes
          resources:
            - name: nvidia.com/gpu
              nominalQuota: "16"    # 2 × 8-GPU nodes
            - name: cpu
              nominalQuota: "256"
            - name: memory
              nominalQuota: "2Ti"
---
# LocalQueue for the ml-team namespace
apiVersion: kueue.x-k8s.io/v1beta1
kind: LocalQueue
metadata:
  name: ml-team-gpus
  namespace: ml-training
spec:
  clusterQueueName: ml-training-queue
```

### Diagnosing Pending GPU workloads

A GPU pod can get stuck in Pending for several reasons:

```bash
# Step 1: Check pod events (not executed — reference)
# kubectl describe pod gpu-training-job -n ml-training
# → Look for: "Insufficient nvidia.com/gpu", "Unschedulable", "node(s) didn't match"

# Step 2: Check node GPU capacity
# kubectl get nodes -o json | jq '.items[] | {name: .metadata.name, gpus: .status.allocatable["nvidia.com/gpu"]}'
# → If GPU count is null/missing: device plugin not running or driver not installed

# Step 3: Check if GPU Operator pods are running
# kubectl get pods -n gpu-operator
# → If nvidia-device-plugin-daemonset pods are not Running: device plugin failure

# Step 4: For Kueue queued workloads
# kubectl describe workload <workload-name> -n ml-training
# → Condition: Admitted=False
#   Reason: Inadmissible
#   Message: "insufficient quota for nvidia.com/gpu: requested 8, available 0"
#   → Someone else is using all 16 GPUs; workload is queued

# Step 5: Check real node capacity with node feature labels
# kubectl get node <node-name> -o json | jq '.status.allocatable'
# → {"nvidia.com/gpu": "8", "cpu": "96", ...}
# If GPU not shown: check nvidia-device-plugin pod on that node

# Step 6: Check DCGM for XID errors (may have caused GPU to be marked unusable)
# kubectl exec -n gpu-operator daemonset/dcgm-exporter -- nvidia-smi
# → If a GPU shows "No devices were found": XID 79, GPU fallen off bus → cordon node
```

**Diagnostic decision tree:**

```
Pod stuck in Pending with nvidia.com/gpu request
├── kubectl describe pod → "Insufficient nvidia.com/gpu"
│   ├── kubectl get nodes -l nvidia.com/gpu.present=true
│   │   ├── No GPU nodes → provision GPU node pool
│   │   └── GPU nodes exist
│   │       ├── kubectl get pods -n gpu-operator → device plugin CrashLoop → fix driver
│   │       └── GPU nodes at capacity → Kueue queuing or wait for workload completion
├── kubectl describe pod → "Unschedulable: node(s) didn't match node affinity"
│   └── Check nodeSelector / nodeAffinity vs actual node labels
└── Pod in queue (Kueue)
    ├── kubectl describe workload → Inadmissible: quota exceeded → wait
    └── kubectl describe workload → Inadmissible: flavour constraint mismatch
        └── H100 requested but only A100 nodes available → fix ResourceFlavor labels
```

## 5. Architecture diagram

```mermaid
graph TD
    POD["Pod\n(requests nvidia.com/gpu: 1)"]
    SCHED["kube-scheduler"]
    DP["nvidia-device-plugin\n(DaemonSet on GPU nodes)"]
    KUBELET["kubelet"]
    CDI["CDI device spec\n(/etc/cdi/nvidia.yaml)"]
    GPU["Physical GPU\n(/dev/nvidia0)"]

    POD -->|schedule request| SCHED
    SCHED -->|find node with nvidia.com/gpu available| DP
    DP -->|register nvidia.com/gpu count| KUBELET
    KUBELET -->|allocate GPU, inject via CDI| CDI
    CDI -->|/dev/nvidia0 in container| GPU
```

## 6. Lab: C28-LAB12 — GPU workload scheduling and diagnosis

**Objective:** Simulate GPU resource scheduling and quota management with Kueue.

```bash
# Step 1: Create a fake GPU node (for testing without real GPU hardware)
# (Not executed — reference)
# This uses node capacity patching to simulate a GPU node in a kind cluster
# kubectl patch node kind-worker \
#   --subresource status \
#   --type merge \
#   -p '{"status": {"allocatable": {"nvidia.com/gpu": "4"}, "capacity": {"nvidia.com/gpu": "4"}}}'
# kubectl label node kind-worker nvidia.com/gpu.present=true \
#   nvidia.com/gpu.product=A100-SXM4-80GB

# Step 2: Deploy the ResourceFlavor, ClusterQueue, and LocalQueue from Section 4

# Step 3: Submit a job requesting 2 GPUs
# kubectl apply -f gpu-job.yaml
# kubectl get pods -n ml-training
# → Pending if quota has no GPUs available yet (simulated)

# Step 4: Check workload admission
# kubectl get workloads -n ml-training
# kubectl describe workload <name> -n ml-training
# → Admitted: True if GPU capacity available
# → Inadmissible: insufficient quota if fake capacity is 0

# Step 5: Diagnose MIG profile mismatch
# Job requests nvidia.com/mig-3g.40gb but only nvidia.com/gpu nodes exist
# kubectl describe workload → Inadmissible: "no ResourceFlavor provides mig-3g.40gb"
# Fix: either add MIG ResourceFlavor or change job to request nvidia.com/gpu
```

**Success criteria:** ResourceFlavor, ClusterQueue, and LocalQueue created. GPU Job admitted when capacity is available. Quota exhaustion produces `Inadmissible` with clear message. MIG mismatch produces `Inadmissible` with flavour-not-found message.

## 7. Real-world engineering examples

**Adobe (MIG for mixed dev/prod GPU sharing):** Adobe's ML platform team uses MIG on A100 nodes to share GPUs between production inference (gets `3g.40gb` = 40 GB partitions) and developer fine-tuning (gets `1g.10gb` = 10 GB partitions). Without MIG, a developer's experiment would compete with production inference on the same GPU with no memory isolation. With MIG, the hardware enforces that production's 40 GB partition is never touched by development workloads. They run 2× `3g.40gb` and 1× `2g.20gb` on each A100, serving 2 production models and 2 developer sessions per GPU.

**Cohere (Kueue GPU quota management):** Cohere's training infrastructure uses Kueue ClusterQueues to manage GPU allocation across research, fine-tuning, and production training teams. Each team has a LocalQueue with a nominal GPU quota (research: 32 GPUs, fine-tuning: 64 GPUs, production: 128 GPUs). Kueue queues jobs when quota is exhausted and admits them in priority order when GPUs become free. Without Kueue, teams would manually coordinate GPU usage by Slack, leading to both idle GPUs and wasted-queue-slot races.

**Hugging Face (DRA for heterogeneous GPU clusters):** Hugging Face's inference infrastructure serves models on mixed hardware (H100, A100, L40S). DRA allows them to request GPUs by capability: `device.attributes["nvidia.com/gpu.memory"].quantity >= "40Gi"` for 40B+ models, without hardcoding node labels. When they add new GPU types to the cluster, existing DRA ResourceClaims continue to work — the scheduler finds the new hardware automatically. The device plugin model would have required updating all jobs to add new node selectors for each new GPU SKU.

## 8. Knowledge check

1. Why must GPU `limits` equal GPU `requests` in a Kubernetes pod spec:

   a) GPUs cannot be over-committed; a container either has a GPU allocated to it or it does not
   b) The Kubernetes device plugin model for GPUs does not support fractional allocation or over-commitment — unlike CPU (millicores, can over-commit) and memory (can set different limits), a GPU device is allocated atomically to one container at a time by the device plugin; if requests and limits differ, the kubelet rejects the pod with a validation error; the only exceptions are time-slicing (which makes multiple `nvidia.com/gpu: 1` allocations share one physical GPU) and MPS/MIG (which partition the GPU at hardware level); in all these cases, the resource count is still an integer and limits must match requests; this constraint exists because the device plugin API has no mechanism for partial allocation or usage tracking at the fraction level
   c) The NVIDIA driver enforces equal requests and limits at the CUDA API level; a process that exceeds its limit is killed with signal 9
   d) This is a Kubernetes admission webhook rule enforced by the GPU Operator

2. The key difference between MIG and time-slicing for GPU sharing is:

   a) MIG is only available on consumer GPUs (RTX series); time-slicing works on datacenter GPUs (A100, H100)
   b) MIG provides complete hardware isolation between partitions (each MIG instance has dedicated HBM memory and CUDA compute units, so one partition cannot access another's memory); time-slicing is temporal (the GPU context-switches between workloads, like CPU time-sharing) with no memory isolation (a process could potentially read another's VRAM); MIG is the right choice when you need security isolation between tenants or when a runaway workload in one partition must not affect another; time-slicing is simpler and works on all NVIDIA GPUs but provides no memory isolation; MIG is only available on A100 and H100
   c) Time-slicing supports up to 8 replicas per GPU; MIG supports up to 32 partitions
   d) MIG requires the NVIDIA MIG manager to be installed separately from the GPU Operator

3. When a Kueue workload shows `Admitted=False, Reason=Inadmissible, Message="no ResourceFlavor provides nvidia.com/mig-3g.40gb"`, the correct fix is:

   a) Add more GPU nodes to the cluster — the error means no nodes have enough GPU capacity
   b) Either add a ResourceFlavor that covers `nvidia.com/mig-3g.40gb` (meaning: nodes with A100/H100 configured in MIG mode with 3g.40gb instances and the matching node label) or change the Job to request `nvidia.com/gpu` instead of a MIG profile; the error means the ClusterQueue has no ResourceFlavor that provides that specific MIG resource type; this is a configuration mismatch — the job was written for MIG hardware but the cluster only has non-MIG GPU nodes; Kueue cannot admit a workload if no ResourceFlavor can satisfy its resource request
   c) Increase the `nominalQuota` for `nvidia.com/mig-3g.40gb` in the ClusterQueue
   d) Restart the Kueue controller — the error is a caching bug that clears on restart

4. Dynamic Resource Allocation (DRA) improves on the device plugin model for GPU requests by:

   a) DRA allows fractional GPU requests (e.g. 0.5 GPU) while device plugins only support whole integers
   b) DRA allows structured capability-based requests (e.g. "GPU with ≥ 80 GB VRAM", or "two GPUs on the same NVLink domain") using CEL expressions, while device plugins only expose a count of identical resources; with device plugins, selecting GPU type requires node selectors or tolerations (a cluster-operator-managed label); DRA puts the selection logic in the ResourceClaim itself; this matters for heterogeneous clusters (mixed H100 + A100 + L40S) where different models need different VRAM minimums; DRA also enables topological constraints (NVLink co-location) that are impossible with device plugins
   c) DRA was introduced to replace Kueue; with DRA, GPU quota management is built into the Kubernetes scheduler
   d) DRA supports CPU requests in the same ResourceClaim as GPU requests, allowing atomic co-allocation

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install the NVIDIA GPU Operator on a kind cluster using the instructions in Section 4 (or refer to their quickstart for a cluster without real GPUs using the stub mode). Verify that `kubectl get nodes` shows `nvidia.com/gpu.present=true` and `nvidia.com/gpu.count` labels. Submit a Pod requesting 1 GPU and confirm it is scheduled (or explain why it is Pending if no real GPUs are available).
2. Configure time-slicing on the GPU Operator to allow 4 pods per physical GPU. Submit 5 pods each requesting `nvidia.com/gpu: 1`. Observe that the first 4 are scheduled and the 5th is Pending (exceeds physical GPU capacity × time-slicing replicas). What does `kubectl describe pod` show for the 5th pod?
3. Research MIG profiles for the A100 80GB GPU. List all available MIG profiles, their VRAM allocations, and the Kubernetes resource name for each. What is the maximum number of `1g.10gb` instances you can configure on a single A100 80GB? Write the GPU Operator ConfigMap for this configuration.

## 10. Lesson summary

The device plugin model exposes `nvidia.com/gpu` as a schedulable Kubernetes resource via a DaemonSet on each GPU node. The NVIDIA GPU Operator installs driver, toolkit, DCGM Exporter, and device plugin as a Helm chart — the preferred approach for managed GPU nodes. GPU sharing options: time-slicing (temporal, no memory isolation, all GPU types), MPS (concurrent CUDA contexts, no memory isolation), MIG (hardware partitions with dedicated HBM, A100/H100 only). DRA (GA in k8s v1.34) replaces device plugins with structured, capability-based resource requests using CEL expressions. Kueue ClusterQueues with `nvidia.com/gpu` resources provide quota management and fair-share scheduling. Diagnose Pending GPU pods by checking: device plugin DaemonSet, node GPU labels, Kueue workload admission status, and XID errors in DCGM.

## 11. Further learning

- [NVIDIA GPU Operator documentation](https://docs.nvidia.com/datacenter/cloud-native/gpu-operator/latest/)
- [Kubernetes DRA documentation](https://kubernetes.io/docs/concepts/scheduling-eviction/dynamic-resource-allocation/)
- [NVIDIA MIG guide](https://docs.nvidia.com/datacenter/tesla/mig-user-guide/)
- [Kueue GPU resource management](https://kueue.sigs.k8s.io/docs/tasks/run_job/)
