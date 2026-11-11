# C28 Advanced Cloud-Native and Emerging Engineering: Course Overview

> Draft, 2026-11-11. Describes the design intent of the course; see `syllabus.yaml` for the lesson-level design.

## The problem space

Two kinds of work are reaching infrastructure teams that the core curriculum does not prepare them for.

The first is **scale and depth in cloud-native operations**: organisations that run dozens of clusters, need identity-based network policy and deep kernel-level visibility, and assemble platforms from building blocks such as serverless containers, virtual clusters and workload identity. These technologies are mature, but they are specialist: few teams need them and few postings name them.

The second is **infrastructure for machine learning and large language models**. Models must be trained reproducibly, registered, served behind APIs with latency targets, monitored for drift, and fed by data platforms. LLMs add GPUs that are scarce and expensive, memory arithmetic that decides whether a model fits at all, and new failure modes such as quality regressions caused by an infrastructure change, or an assistant tricked by text in a log. This field moves monthly: projects are donated, renamed and graduated within a year.

The course gives experienced engineers a grounded start on both, while being honest about maturity and demand.

## How "emerging" is kept separate from the core

- The course is **optional on all seven career paths** and is never part of a job-readiness gate.
- Modules carry a **track label** in their titles and summaries: *established specialist* (modules 1-2) or *emerging* (modules 3-8).
- Every emerging lesson states the **maturity** of the projects it uses (for example: Kubeflow graduated in the CNCF on 2026-08-17; KServe accepted as CNCF incubating in 2025; llm-d accepted as CNCF sandbox in March 2026) and flags items that must be re-verified before lessons are written.
- The final lesson (L19) teaches a method for judging emerging technology, using this programme's own deprecation list as evidence of how quickly things change.

## Where it sits in the curriculum

- **Required before:** C15 Kubernetes (every lab runs on kind) and C05 Python (ML and LLM labs are Python).
- **Recommended before:** C25 Observability (metrics, tracing and profiling are reused), C22 SRE (SLOs for inference, guarded automation), C23 Platform Engineering (platform architecture), C26 Distributed Systems (Kafka, caching, meshes) and C21 DevSecOps (supply-chain and policy foundations).
- **After it:** nothing depends on C28. It extends projects P15 (production-grade Kubernetes platform) and P20 (distributed application observability); an optional ML/LLM platform project is proposed in the open questions.

## What the job market says

From the 2026-11-11 research snapshot (276 international, 105 India postings):

- **AI is mentioned often but asked for precisely much less.** "AI/ML" appears in about two-thirds of international postings and 59.0% of India postings, often as boilerplate. Explicit asks for **AI-assisted engineering / GenAI tooling** are 31.2% international and 33.3% India. Module 8 addresses this directly.
- **ML infrastructure / MLOps / model serving** appears in 9.1% of international and 5.7% of India postings; **GPU/HPC/accelerator infrastructure** in 8.3% and 9.5%. These are real but niche, concentrated at AI product companies and research labs.
- **Service mesh, chaos, policy-as-code and eBPF** are rare (eBPF 0% in the India sample). Modules 1-2 are therefore specialisation for engineers already operating at scale.
- The core-curriculum skills (Kubernetes 58.7% / 76.2%, Python 59.8% / 66.7%, observability, troubleshooting) are exactly what these roles build on, which is why C15 and C05 are required.
- The research library itself has almost no MLOps material (one match; flagged as a **Gap**). The emerging track is designed from primary sources: official project documentation and foundation announcements.

## What learners build

- A three-cluster GitOps fleet; a Cilium cluster with L7 policy and Hubble; eBPF-sourced dashboards for an uninstrumented service.
- A Knative scale-to-zero service and a vCluster tenant; SPIRE workload identities and a CEL admission policy.
- A reproducible training container, a shared MLflow service, an Argo Workflows training pipeline admitted by Kueue.
- A KServe-served demand-forecast model with SLOs, canary rollout and autoscaling.
- A simulated GPU cluster using Dynamic Resource Allocation; a measured CPU LLM endpoint; optionally a real single-GPU vLLM endpoint.
- A RAG assistant with an evaluation gate; a drift-monitoring setup; a laptop lakehouse with a feature store.
- A guarded operations assistant, and a written adoption recommendation for a Brewbase AI platform.

## How the course is taught

- **Problem first.** Lessons open with the operational problem (a policy that broke DNS, a model that never becomes Ready, answers that went wrong after a re-index) before the technology.
- **Arithmetic before hardware.** GPU and LLM lessons teach memory and throughput calculations first and check them against measurements on CPU, so learners can reason about GPUs without owning one.
- **Balance.** About 25% concept and 75% practice. 16 of 19 lessons are hands-on; L19 is the only lesson without a lab.
- **Lab tiers.** `local-containers` and `local-k8s` for all required work; `local` for dataset analysis; one optional `cloud-paid` lab with an estimated cost of about USD 3-6, a budget alert and verified cleanup.
- **Brewbase continues.** A demand-forecasting model, a menu assistant and a triage assistant extend Brewbase into ML and LLM territory, so the infrastructure lessons stay concrete.
- **Assessment.** Knowledge checks include calculation and "is this claim supported?" questions; four skill validations, one per major area.

## Deliberately out of scope (and who owns it)

| Topic | Owner or reason |
|---|---|
| Kubernetes fundamentals, Helm, GitOps basics, Gateway API | C15 Kubernetes |
| Platform engineering practice, Backstage, golden paths | C23 Platform Engineering |
| Supply-chain security, policy engines (Kyverno, Gatekeeper), Falco basics | C21 DevSecOps |
| Telemetry foundations, Prometheus, OpenTelemetry | C25 Observability |
| SLOs, incident management, guarded remediation basics | C22 SRE |
| Kafka, caching, service mesh basics, system design | C26 Distributed Systems |
| GPU and Kubernetes cost management in depth | C27 FinOps |
| Data science and model development (statistics, feature engineering, training algorithms) | Outside this programme; we cover only what infrastructure engineers must know |
| Building LLM applications or prompt engineering as a discipline | Outside this programme; covered only as operational concerns |

## Currency notes (what changed)

- **Kubeflow** and **Karmada** graduated in the CNCF (2026-08-17 and 2026-09-08), **Knative** in 2025; **Keptn**, **Open Service Mesh** and **SMI** are archived (DEP-44).
- **Dynamic Resource Allocation** reached GA in Kubernetes v1.34 (2025), changing how GPUs and other devices can be requested.
- **KServe** moved to the CNCF as an incubating project (accepted 2025); **llm-d** joined the CNCF sandbox in March 2026.
- **kube-proxy IPVS mode** is deprecated (DEP-49) and **cgroup v1** support is being removed (DEP-06); both matter for eBPF dataplanes.
- **Linkerd** stable releases moved to a vendor (DEP-24); Cilium and Istio are the mesh alternatives discussed.
- **MinIO** community edition is archived (DEP-55), affecting many MLflow, Kubeflow and lakehouse tutorials; labs use local filesystem or another maintained store.
- **Bitnami** charts and images are no longer freely maintained (DEP-27), affecting many MLflow and data-platform charts.
- **Redis** licence change and **Valkey** (DEP-25) apply to feature-store online stores.
- **Kubecost** is now IBM's; **OpenCost** remains the open-source option for GPU cost allocation (DEP-37).
- **Helm 4** is current (DEP-30b).
- Items flagged for re-verification when lessons are written: the status of Grafana Beyla as OpenTelemetry eBPF Instrumentation, KServe deployment-mode naming, OpenTelemetry GenAI semantic conventions, and Kubeflow Trainer naming.

## Honesty note

This is a draft design for a fast-moving field. Versions, project status and cloud prices will be re-checked and pinned when lessons and labs are written. Nothing has been executed yet, and no GPU lab has been costed by running it.
