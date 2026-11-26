---
id: C28-L11
title: "GPU fundamentals for infrastructure engineers"
course: C28
module: C28-M5
lesson_number: 11
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Large language models and deep learning training require GPUs. Infrastructure engineers are increasingly responsible for provisioning, monitoring, and troubleshooting GPU nodes — even if they never write CUDA code. The GPU hardware stack has four layers that you need to understand: the hardware itself (VRAM, NVLink, InfiniBand), the NVIDIA driver (the kernel module that exposes the GPU to the OS), the CUDA runtime (the C library that ML frameworks call), and the Container Device Interface (CDI, which replaces the NVIDIA Docker runtime). This lesson covers these layers, the DCGM metrics that tell you whether a GPU is healthy and busy, and how to read a simulated DCGM dataset to identify underutilised or failing GPUs.

## 2. Prerequisites

- C24-L01: Kubernetes node architecture (CPU nodes)
- General familiarity with Kubernetes resource model

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the GPU hardware characteristics relevant to infrastructure: HBM memory, NVLink, InfiniBand
2. Explain the GPU software stack: driver → CUDA → container toolkit → CDI
3. Identify the key DCGM metrics for GPU utilisation and health (XID errors)
4. Compare GPU instance types and pricing for common training and inference workloads
5. Read a simulated DCGM dataset to find underutilised or failing GPUs

## 4. Conceptual explanation

### GPU hardware for infrastructure engineers

**The key difference from CPUs:** A CPU has 8-128 cores optimised for sequential, complex tasks. A GPU has thousands of smaller cores (CUDA cores on NVIDIA) optimised for massively parallel matrix operations. Training a neural network is fundamentally a matrix multiplication problem; that is why GPUs are orders of magnitude faster.

**High Bandwidth Memory (HBM):** GPU memory is called VRAM. Modern AI GPUs use HBM (High Bandwidth Memory), not DDR like system RAM. HBM sits physically alongside the GPU die on the same package, providing extremely high bandwidth.

| GPU | VRAM type | VRAM size | Memory bandwidth | Use case |
|---|---|---|---|---|
| NVIDIA H100 SXM | HBM3 | 80 GB | 3.35 TB/s | LLM training |
| NVIDIA A100 SXM | HBM2e | 80 GB | 2.0 TB/s | LLM training/inference |
| NVIDIA L40S | GDDR6 | 48 GB | 864 GB/s | Inference, fine-tuning |
| NVIDIA T4 | GDDR6 | 16 GB | 320 GB/s | Inference (cost-optimised) |
| NVIDIA A10G | GDDR6 | 24 GB | 600 GB/s | Inference, development |

**Why VRAM matters:** A model must fit in VRAM to run on a GPU. A 7 billion parameter model in FP16 (2 bytes per parameter) requires 14 GB VRAM. With KV cache for a 2048-token context, it needs 20-24 GB. This is why inference of 7B models typically requires at least an A10G (24 GB) or L40S (48 GB).

**NVLink:** High-bandwidth interconnect between GPUs within a single node. Used for model parallelism (splitting a model that doesn't fit in one GPU's VRAM across multiple GPUs). H100 NVLink 4.0 provides 900 GB/s between GPUs in a node.

**InfiniBand:** Network interconnect between GPU nodes, used for distributed training across multiple nodes. InfiniBand HDR (200 Gb/s) or NDR (400 Gb/s) provides low-latency, high-bandwidth connectivity. As an infrastructure engineer, you provision InfiniBand on p4d/p4de/p5 (AWS) or A3/A3+ (GCP) instances.

### GPU software stack

```
┌─────────────────────────────────────────────┐
│  ML framework (PyTorch, JAX, TensorFlow)     │  User space
├─────────────────────────────────────────────┤
│  CUDA runtime library (libcuda.so)           │  User space
├─────────────────────────────────────────────┤
│  NVIDIA driver (kernel module)               │  Kernel space
├─────────────────────────────────────────────┤
│  GPU hardware                                │  Hardware
└─────────────────────────────────────────────┘
```

| Layer | What it is | Your responsibility |
|---|---|---|
| GPU hardware | PCIe/NVLink connected compute card | Provision right instance type |
| NVIDIA driver | Kernel module (`nvidia.ko`), version e.g. 550.90.07 | Install, update, pin version |
| CUDA runtime | User-space library, version e.g. CUDA 12.4 | Pin in container image |
| Container toolkit | Passes GPU device to container (`libnvidia-container`) | Install on node, configure CDI |
| CDI (Container Device Interface) | Standard API for device injection (GA in containerd 1.7+) | Configure via device plugin |
| DCGM | Datacenter GPU Manager: metrics, diagnostics, health | Deploy DCGM Exporter on node |

**Driver version pinning:** CUDA is backwards-compatible within major versions. A CUDA 12.x application runs on a driver that supports CUDA 12.x. As a rule: pin your driver version; never auto-update it. A driver upgrade requires a node reboot, and the new driver may break applications that relied on undocumented behaviour.

**Container Device Interface (CDI):** CDI is the CNCF standard for exposing host devices (GPUs, FPGAs, network cards) to containers. It replaces the older NVIDIA Docker runtime (`--runtime=nvidia`) with a standard mechanism that any container runtime (containerd, CRI-O) supports.

```bash
# Check CDI device spec on a GPU node (not executed — reference)
# ls /etc/cdi/
# → nvidia.yaml  (CDI device spec listing all GPUs)

# Check CDI is working
# crictl run --runtime=runc --env NVIDIA_VISIBLE_DEVICES=0 ... 
# → Container gets /dev/nvidia0, /dev/nvidiactl, /dev/nvidia-uvm
```

### DCGM metrics

DCGM (Datacenter GPU Manager) is NVIDIA's tool for GPU monitoring. DCGM Exporter exports Prometheus metrics.

**Key metrics:**

| Metric | DCGM field | Description | Threshold |
|---|---|---|---|
| GPU utilisation | `DCGM_FI_DEV_GPU_UTIL` | Percentage of time GPU is active (0-100%) | <30% = underutilised |
| Memory utilisation | `DCGM_FI_DEV_MEM_COPY_UTIL` | Memory bandwidth utilisation (0-100%) | - |
| VRAM used | `DCGM_FI_DEV_FB_USED` | VRAM in use (MB) | >90% = OOM risk |
| VRAM free | `DCGM_FI_DEV_FB_FREE` | VRAM free (MB) | - |
| Temperature | `DCGM_FI_DEV_GPU_TEMP` | GPU die temperature (°C) | >85°C = alert |
| Power draw | `DCGM_FI_DEV_POWER_USAGE` | Current power (W) | >TDP = throttle |
| SM clock | `DCGM_FI_DEV_SM_CLOCK` | Streaming multiprocessor clock (MHz) | Drop = throttle |
| XID errors | `DCGM_FI_DEV_XID_ERRORS` | NVIDIA XID error count | >0 = investigate |

**XID errors:** XID (eXtended IDentifier) errors are GPU hardware or driver errors reported by the driver. They are always reported to the kernel log (`dmesg`). XID codes:
- **XID 48**: Double-bit ECC error (memory hardware failure) → page the hardware team
- **XID 61-64**: NVDEC/NVENC failures (video decode/encode) → usually benign
- **XID 79**: GPU has fallen off the bus (PCIe error) → reboot the node
- **XID 94-95**: Illegal address / compute error — usually a software bug (OOM in CUDA) but can be hardware

```python
import csv
from dataclasses import dataclass
from io import StringIO


SIMULATED_DCGM_CSV = """
gpu_uuid,gpu_index,hostname,DCGM_FI_DEV_GPU_UTIL,DCGM_FI_DEV_FB_USED,DCGM_FI_DEV_FB_FREE,DCGM_FI_DEV_GPU_TEMP,DCGM_FI_DEV_XID_ERRORS,DCGM_FI_DEV_POWER_USAGE
GPU-aaa111,0,node-gpu-01,95,38000,2000,82,0,320
GPU-bbb222,1,node-gpu-01,92,37500,2500,80,0,315
GPU-ccc333,0,node-gpu-02,5,1200,38800,45,0,80
GPU-ddd444,1,node-gpu-02,8,900,39100,47,0,85
GPU-eee555,0,node-gpu-03,78,22000,18000,70,0,210
GPU-fff666,1,node-gpu-03,0,0,40000,35,3,10
GPU-ggg777,0,node-gpu-04,99,39500,500,91,0,330
"""


@dataclass
class GpuStatus:
    gpu_uuid: str
    gpu_index: int
    hostname: str
    gpu_util_pct: float
    fb_used_mb: float
    fb_free_mb: float
    temp_c: float
    xid_errors: int
    power_w: float


def parse_dcgm_csv(csv_text: str) -> list[GpuStatus]:
    reader = csv.DictReader(StringIO(csv_text.strip()))
    return [
        GpuStatus(
            gpu_uuid=row["gpu_uuid"],
            gpu_index=int(row["gpu_index"]),
            hostname=row["hostname"],
            gpu_util_pct=float(row["DCGM_FI_DEV_GPU_UTIL"]),
            fb_used_mb=float(row["DCGM_FI_DEV_FB_USED"]),
            fb_free_mb=float(row["DCGM_FI_DEV_FB_FREE"]),
            temp_c=float(row["DCGM_FI_DEV_GPU_TEMP"]),
            xid_errors=int(row["DCGM_FI_DEV_XID_ERRORS"]),
            power_w=float(row["DCGM_FI_DEV_POWER_USAGE"]),
        )
        for row in reader
    ]


def analyse_gpu_health(gpus: list[GpuStatus]) -> dict:
    """
    Identify GPU health issues from DCGM metrics.
    Returns classified findings.
    """
    underutilised = []
    xid_errors = []
    high_temp = []
    near_oom = []

    for gpu in gpus:
        total_mb = gpu.fb_used_mb + gpu.fb_free_mb
        used_pct = (gpu.fb_used_mb / total_mb * 100) if total_mb > 0 else 0

        if gpu.xid_errors > 0:
            xid_errors.append({"gpu": gpu.gpu_uuid, "host": gpu.hostname, "xid_count": gpu.xid_errors})

        if gpu.temp_c > 85:
            high_temp.append({"gpu": gpu.gpu_uuid, "host": gpu.hostname, "temp_c": gpu.temp_c})

        if used_pct > 90:
            near_oom.append({"gpu": gpu.gpu_uuid, "host": gpu.hostname, "used_pct": round(used_pct, 1)})

        if gpu.gpu_util_pct < 30 and gpu.xid_errors == 0:
            underutilised.append({"gpu": gpu.gpu_uuid, "host": gpu.hostname, "util_pct": gpu.gpu_util_pct})

    return {
        "xid_errors": xid_errors,
        "high_temp": high_temp,
        "near_oom": near_oom,
        "underutilised": underutilised,
    }


def print_analysis(findings: dict) -> None:
    if findings["xid_errors"]:
        print("XID ERRORS (investigate hardware):")
        for g in findings["xid_errors"]:
            print(f"  {g['host']} / {g['gpu']}: {g['xid_count']} XID errors")

    if findings["high_temp"]:
        print("HIGH TEMPERATURE (check cooling):")
        for g in findings["high_temp"]:
            print(f"  {g['host']} / {g['gpu']}: {g['temp_c']}°C")

    if findings["near_oom"]:
        print("NEAR OOM (risk of GPU OOM kill):")
        for g in findings["near_oom"]:
            print(f"  {g['host']} / {g['gpu']}: {g['used_pct']}% VRAM used")

    if findings["underutilised"]:
        print("UNDERUTILISED (review workload scheduling):")
        for g in findings["underutilised"]:
            print(f"  {g['host']} / {g['gpu']}: {g['util_pct']}% GPU util")


if __name__ == "__main__":
    gpus = parse_dcgm_csv(SIMULATED_DCGM_CSV)
    findings = analyse_gpu_health(gpus)
    print_analysis(findings)
    # Expected output:
    # XID ERRORS (investigate hardware):
    #   node-gpu-03 / GPU-fff666: 3 XID errors
    # HIGH TEMPERATURE (check cooling):
    #   node-gpu-04 / GPU-ggg777: 91°C
    # NEAR OOM (risk of GPU OOM kill):
    #   node-gpu-01 / GPU-aaa111: 95.0% VRAM used
    #   node-gpu-04 / GPU-ggg777: 98.8% VRAM used
    # UNDERUTILISED (review workload scheduling):
    #   node-gpu-02 / GPU-ccc333: 5.0% GPU util
    #   node-gpu-02 / GPU-ddd444: 8.0% GPU util
```

### GPU instance types and pricing

| AWS instance | GPU type | GPUs | VRAM total | On-demand $/hr | Use case |
|---|---|---|---|---|---|
| `g4dn.xlarge` | T4 | 1 | 16 GB | $0.526 | Development, small inference |
| `g5.xlarge` | A10G | 1 | 24 GB | $1.006 | Inference, fine-tuning |
| `p3.2xlarge` | V100 | 1 | 16 GB | $3.06 | Older training workloads |
| `p4d.24xlarge` | A100 SXM | 8 | 320 GB | $32.77 | LLM training (100B+ params) |
| `p5.48xlarge` | H100 SXM | 8 | 640 GB | $98.32 | LLM training (frontier models) |
| `trn1.2xlarge` | Trainium 2 | 1 | 32 GB | $1.34 | AWS-native training (up to 50% cheaper than p4d) |

**Spot vs on-demand for GPU workloads:** GPU spot interruption rates (p4d, p5) are very low (< 5%) compared to CPU spot, because GPU capacity is tightly managed. Use spot for training; use on-demand for inference (avoid interruption during serving).

## 5. Architecture diagram

```mermaid
graph TD
    ML["ML framework\n(PyTorch)"] -->|CUDA API calls| CUDA["CUDA runtime\n(libcuda.so, v12.4)"]
    CUDA -->|ioctl| DRIVER["NVIDIA kernel driver\n(nvidia.ko, v550.90)"]
    DRIVER -->|PCIe| GPU["GPU hardware\n(H100 SXM, 80GB HBM3)"]
    CDI["CDI device spec\n(/etc/cdi/nvidia.yaml)"] -->|injects /dev/nvidia*| CONTAINER["Container\n(pod workload)"]
    DCGM["DCGM Exporter\n(DaemonSet)"] -->|reads counters| DRIVER
    DCGM -->|/metrics| PROM["Prometheus"]
```

## 6. Lab: C28-LAB11 — Analyse a simulated DCGM dataset

**Objective:** Parse the simulated DCGM CSV, classify GPU health, and produce a triage report without real GPU hardware.

```bash
# Run the DCGM analysis script (uses the simulated CSV embedded in the code)
# python dcgm_analysis.py
# Expected findings:
# - GPU-fff666 on node-gpu-03: XID errors → cordon node, check dmesg
# - GPU-ggg777 on node-gpu-04: 91°C → check datacenter cooling, alert hardware team
# - GPU-aaa111 on node-gpu-01: 95% VRAM → near OOM, review model batch size
# - GPU-ggg777 on node-gpu-04: 98.8% VRAM → near OOM, highest risk
# - GPU-ccc333, GPU-ddd444 on node-gpu-02: <10% util → no workload scheduled; check Kueue assignments
```

**PromQL equivalents (for real DCGM Exporter setup):**

```promql
# Underutilised GPUs (not executed — reference)
# DCGM_FI_DEV_GPU_UTIL < 30 and DCGM_FI_DEV_XID_ERRORS == 0

# XID error rate (new XID errors in last 5 minutes)
# rate(DCGM_FI_DEV_XID_ERRORS[5m]) > 0

# VRAM utilisation percentage
# DCGM_FI_DEV_FB_USED / (DCGM_FI_DEV_FB_USED + DCGM_FI_DEV_FB_FREE) * 100

# GPU temperature alert
# DCGM_FI_DEV_GPU_TEMP > 85
```

## 7. Real-world engineering examples

**Cloudflare (DCGM-based GPU health monitoring):** Cloudflare deploys DCGM Exporter as a DaemonSet on every GPU node in their inference fleet. Their Prometheus alerts fire on three conditions: XID error rate > 0 (immediate page, cordons the node), GPU temperature > 88°C (warning, escalates to on-call), and GPU utilisation < 20% for more than 15 minutes during business hours (efficiency alert, triggers Kueue queue investigation). This monitoring caught a PCIe lane degradation (XID 79) on a node that was still passing health checks — without DCGM, the node would have served degraded GPU workloads until applications started OOMing.

**Capital One (GPU sizing analysis):** Capital One's ML platform team uses a weekly DCGM utilisation report to right-size GPU workloads. They found that 40% of their `p3.2xlarge` (V100, 16 GB) jobs were using less than 8 GB VRAM and could be moved to `g5.xlarge` (A10G, 24 GB, $1.00/hr vs $3.06/hr). This analysis saved $180,000/month. The key metric was `DCGM_FI_DEV_FB_USED` — if the peak VRAM usage was less than 65% of capacity, the workload was a candidate for a smaller instance.

**LinkedIn (NVLink bandwidth as a training efficiency signal):** LinkedIn's distributed LLM training uses 8× A100 nodes with NVLink 3.0 (600 GB/s). They monitor NVLink bandwidth utilisation with `DCGM_FI_DEV_NVLINK_BANDWIDTH_TOTAL`. When NVLink utilisation exceeds 80%, their tensor parallelism degree is too high relative to communication overhead. When it drops below 20%, they're not utilising the interconnect and could increase the model shard size. This metric drove their decision to use pipeline parallelism (fewer NVLink calls) over tensor parallelism for their 70B parameter models on this hardware.

## 8. Knowledge check

1. Why does a 7B parameter model in FP16 require at least 24 GB of VRAM to serve inference at a 2048-token context length:

   a) PyTorch requires 1.5× model weights as VRAM overhead for autograd computation graphs during inference
   b) The model weights require 14 GB (7 billion × 2 bytes for FP16), and the KV cache for a 2048-token context (storing keys and values for each attention layer) requires an additional 6-10 GB depending on the number of layers and attention heads — totalling 20-24 GB; this is why the T4 (16 GB) cannot serve 7B models at a 2048-token context (the weights alone fit, but the KV cache does not); VRAM sizing must account for both: weights + KV cache + activation memory + framework overhead; this is the fundamental arithmetic every infrastructure engineer supporting LLM workloads must understand
   c) CUDA requires that the model weights and input batch be stored contiguously; padding the 14 GB to the next power of 2 (16 GB) leaves no room for computation buffers
   d) The NVIDIA driver reserves 8 GB of VRAM for telemetry and power management on A10G instances

2. The Container Device Interface (CDI) replaces which predecessor mechanism for GPU device injection in containers:

   a) The `gpu-device-plugin` Kubernetes DaemonSet, which exposed GPU resources via the Kubernetes extended resource API
   b) The NVIDIA Docker runtime (`--runtime=nvidia` or `--runtime=nvidia-container-runtime`) — the predecessor was an NVIDIA-specific modification to Docker and containerd that injected GPU devices via a container runtime hook; CDI is a container-runtime-agnostic standard so any OCI-compatible runtime (containerd 1.7+, CRI-O, podman) can inject GPU devices without NVIDIA-specific patches; CDI uses a device spec file (`/etc/cdi/nvidia.yaml`) that describes which host devices and libraries to inject; this is part of the broader CNCF standardisation of hardware accelerator access
   c) The `nvidia-smi` command line, which was used to allocate GPUs to containers before Kubernetes had a device plugin API
   d) The CUDA Driver API, which was replaced by CDI in CUDA 12.0 for container-aware GPU access

3. An XID 79 error on a GPU node indicates:

   a) The GPU is thermally throttling due to exceeding its TDP (thermal design power) limit
   b) The GPU has fallen off the PCIe bus — this is a hardware-level PCIe link failure where the GPU is no longer reachable from the CPU; XID 79 (GPU Fallen Off the Bus) requires an immediate node reboot and investigation of the PCIe lane; if the error persists after reboot, the node needs hardware replacement; this is distinct from XID 48 (double-bit ECC memory error, also serious) and XID 94/95 (illegal memory access, often a software OOM); infrastructure engineers must cordon the node immediately on XID 79 to prevent new workloads from being scheduled to a failing GPU
   c) The model exceeded the GPU's VRAM capacity and was killed by the CUDA out-of-memory handler
   d) The NVIDIA driver version is incompatible with the CUDA runtime version in the container

4. The difference between NVLink and InfiniBand in a GPU cluster is:

   a) NVLink is used for model parallelism within a single node (GPU-to-GPU at 600-900 GB/s); InfiniBand connects nodes in distributed training (200-400 Gb/s per link)
   b) NVLink is an NVIDIA proprietary standard; InfiniBand is an open standard administered by CNCF
   c) InfiniBand is faster than NVLink; production GPU clusters always prefer InfiniBand for intra-node communication
   d) NVLink requires CUDA 12.0+; InfiniBand works with all CUDA versions

**Answers:** 1-b, 2-b, 3-b, 4-a

## 9. Practical assignment

1. Run the `dcgm_analysis.py` script from Section 4 and interpret the output. For each finding, write the operational response you would take as an on-call infrastructure engineer: (a) XID errors on GPU-fff666; (b) high temperature on GPU-ggg777; (c) VRAM near OOM on GPU-aaa111; (d) low utilisation on node-gpu-02's GPUs.
2. Extend the `analyse_gpu_health()` function to also detect power throttling: a GPU is throttling if its `DCGM_FI_DEV_SM_CLOCK` drops below 80% of its rated maximum clock speed. Add a `throttling` list to the returned dict. Add a hypothetical GPU to `SIMULATED_DCGM_CSV` with low SM clock and verify it is flagged.
3. Research the VRAM requirements for running the following models at a 4096-token context in FP16: (a) Llama 3.1 8B, (b) Mistral 22B, (c) Llama 3.1 70B. For each, state the minimum GPU instance type (from the pricing table in Section 4) needed and the estimated hourly cost on AWS.

## 10. Lesson summary

GPU infrastructure for ML has four hardware characteristics you must understand: VRAM capacity (determines model fit), HBM bandwidth (determines throughput), NVLink (intra-node parallelism), and InfiniBand (inter-node distributed training). The software stack is: GPU → NVIDIA driver (kernel module, pin version) → CUDA runtime (in container image) → CDI (device injection, replaces NVIDIA Docker runtime). DCGM Exporter provides Prometheus metrics for GPU health: `DCGM_FI_DEV_GPU_UTIL` (0-100%), `DCGM_FI_DEV_FB_USED` (VRAM), `DCGM_FI_DEV_GPU_TEMP`, and `DCGM_FI_DEV_XID_ERRORS`. XID errors are always serious: XID 79 (GPU fallen off bus) → cordon and reboot; XID 48 (ECC error) → hardware replacement. Right-size GPU instances by monitoring peak VRAM usage and GPU utilisation; moving from p3.2xlarge to g5.xlarge for under-utilised workloads can reduce costs by 67%.

## 11. Further learning

- [NVIDIA DCGM documentation](https://docs.nvidia.com/datacenter/dcgm/latest/)
- [DCGM Exporter for Kubernetes](https://github.com/NVIDIA/dcgm-exporter)
- [Container Device Interface specification](https://github.com/cncf-tags/container-device-interface)
- [NVIDIA XID error reference](https://docs.nvidia.com/deploy/xid-errors/index.html)
