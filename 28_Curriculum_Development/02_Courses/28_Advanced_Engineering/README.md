# C28 Advanced Cloud-Native and Emerging Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet, and nothing in this course has been tested.
> Part F (Emerging) · Entry level: specialist → exit level: specialist · About 80 hours · 8 modules · 19 lessons · 18 labs
> **Optional on every career path. Never required for a first job.**

## The pitch

Some engineers are now asked to run things the core curriculum does not cover: a fleet of Kubernetes clusters with eBPF networking, a model registry and training pipeline, a model-serving platform, GPU nodes that cost more per hour than a laptop, or an LLM endpoint whose latency is measured in tokens. This course gives experienced engineers a grounded start on that work. It keeps two tracks apart so you always know what you are learning:

- **Established specialist track (modules 1-2):** multi-cluster operations, eBPF and Cilium, modern platform architecture and cloud-native security advances. Production-proven, but specialist.
- **Emerging track (modules 3-8):** MLOps, model serving, GPU infrastructure, LLM serving and LLMOps, model monitoring, data platforms and AI-assisted operations. Real and growing, but fast-moving; each lesson states its maturity and evidence.

Every required lab runs on a laptop CPU. One optional, clearly costed lab uses a real GPU in the cloud.

## Who it is for

- Experienced platform, SRE and DevOps engineers asked to run ML or LLM workloads on Kubernetes.
- Engineers at AI product companies and research labs whose clusters run GPUs.
- Senior engineers operating several clusters who want eBPF-based networking and observability.
- Architects who must evaluate emerging technology before their organisation adopts it.

If you are preparing for your first DevOps or cloud job, **skip this course** and come back later. Job postings ask first for Linux, networking, a cloud, Kubernetes, Terraform, CI/CD, observability and troubleshooting.

## What you will be able to do

- Run Kubernetes as a fleet with GitOps fan-out and plan fleet upgrades.
- Use Cilium and Hubble for identity-based and L7 network policy, and eBPF tools for zero-code observability.
- Evaluate platform and security building blocks such as Knative, virtual clusters, SPIFFE/SPIRE and CEL admission policies.
- Explain the ML lifecycle and the infrastructure behind it; run MLflow, training pipelines and Kueue on Kubernetes.
- Serve, roll out and troubleshoot models with KServe against SLOs.
- Plan GPU capacity with device plugins, the GPU Operator, Dynamic Resource Allocation and sharing modes.
- Calculate LLM serving memory and throughput, and operate a vLLM-style endpoint with token-level metrics.
- Run evaluation, retrieval and guardrails for LLM applications; monitor models for drift and skew.
- Design guarded AI-assisted operations and make evidence-based adoption decisions.

## How the course is organised

| Module | Track | Title | Lessons |
|---|---|---|---|
| C28-M1 | Established specialist | Advanced Kubernetes operations | L01-L03 |
| C28-M2 | Established specialist | Modern platform architecture and cloud-native security advances | L04-L05 |
| C28-M3 | Emerging | MLOps foundations | L06-L08 |
| C28-M4 | Emerging | Model serving on Kubernetes | L09-L10 |
| C28-M5 | Emerging | GPU infrastructure | L11-L12 |
| C28-M6 | Emerging | LLM serving and LLMOps | L13-L15 |
| C28-M7 | Emerging | Model monitoring and data platform infrastructure | L16-L17 |
| C28-M8 | Emerging | AI-assisted engineering and adopting emerging technology | L18-L19 |

The tracks are independent: take modules 1-2 alone, or the emerging track alone (start at module 3). Within the emerging track, modules 3 → 4 → 5 → 6 build on each other; modules 7 and 8 need module 6.

## Practice

- 18 labs: 17 free and local (Compose, kind, local datasets) and 1 optional `cloud-paid` GPU lab with a cost estimate, budget alert and verified cleanup.
- **8 labs start from a broken system**, one in every module: a policy that breaks DNS, a workload SPIRE will not trust, training jobs that never start, a model that never becomes Ready, GPUs stuck in Pending, a RAG assistant broken by a re-index, a drift alert that is really a unit change, and an assistant that obeys a malicious log line.
- Four skill validations at senior and specialist level.

## Time

About 80 hours: roughly 48 hours of lessons and labs, plus knowledge checks and assignments. The optional GPU lab adds about 3 hours.

## Environment you need

- 16 GB RAM minimum, 32 GB recommended for the emerging-track labs; 60 GB free disk (model files and images are large).
- Docker with Compose v2, kind, kubectl, Helm 4, Python 3.12+, Git. A Kubernetes minor of v1.34 or later for Dynamic Resource Allocation.
- No GPU needed. The optional lab needs a cloud account with GPU quota and a payment method; it is never required.

## Before you start

You need C15 Kubernetes and C05 Python. C25 Observability, C22 SRE, C23 Platform Engineering, C26 Distributed Systems and C21 DevSecOps are recommended for different modules. See [Prerequisites.md](Prerequisites.md).

## How to study it

1. Read the module's track label and maturity notes first; emerging content changes fastest.
2. Check each tool's current release notes before a lab; versions are pinned per lab but this field moves monthly.
3. Keep a technology radar of your own as you go; it feeds the final lesson (L19).

## Files in this folder

- `syllabus.yaml`: the course design (source of truth).
- `Course_Overview.md`: why this course exists, how the tracks are separated, and currency notes.
- `Prerequisites.md`: what you need first, a self-assessment, and skip guidance.
- `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`: generated from `syllabus.yaml`.
- `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/`: filled in later phases.
