# C15 Kubernetes Engineering: Course Overview

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

Once an organisation runs more than a handful of containers, the hard questions are no longer about images. Which
host should this container run on? What restarts it when the host dies? How do other services find it when its IP
changes? How do we roll out a new version without dropping requests, and roll back when it misbehaves? Who is
allowed to change production, and what is a compromised container allowed to reach?

Kubernetes answers these questions with one idea applied everywhere: you declare the state you want through an API,
and controllers continuously work to make reality match it. Deployments, Services, volumes, autoscalers, GitOps
agents and operators are all variations of that loop. Learners who understand the loop can reason about any
Kubernetes feature, including ones that did not exist when they learned it.

The cost of Kubernetes is operational complexity. Most real Kubernetes work is diagnosis: a pod in
CrashLoopBackOff, a Service with no endpoints, a NetworkPolicy that silently drops DNS, an RBAC rule that blocks
a pipeline, a node that went NotReady at 3 a.m. That is why this course spends as much effort on breaking and
fixing clusters as on building them.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C12 Docker: images, networking, Compose, hardening basics | Kubernetes from first cluster to production platform | C22 SRE, C23 Platform Engineering, C26 Distributed Systems, C28 Advanced (all require C15) |
| C04 Networking: IP, DNS, load balancing, NAT | | C17-C19: EKS, AKS, GKE provisioning |
| C02 Linux: processes, systemd, cgroups, journald | | C21 DevSecOps, C25 Observability, C27 FinOps (recommend C15) |
| C06 YAML primer, C09 Git (recommended) | | Projects P10, P15, P16 (owned here) |

C15 is **core** on the DevOps, SRE, Platform and Cloud DevOps paths, **recommended** on Cloud and DevSecOps, and
optional on Infrastructure.

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **Kubernetes** (including EKS/AKS/GKE/OpenShift) appears in **58.7%** of international and **76.2%** of Indian
  postings: the single most requested platform skill and mandatory for DevOps, SRE, Platform and Cloud DevOps roles.
- **Troubleshooting / debugging** appears in **43.8%** and **61.0%**: hence 11 broken-cluster labs, a whole
  troubleshooting module and a troubleshooting skill validation.
- **Argo CD / GitOps** appears in about **12%** internationally (23% of Platform roles) and **25.7%** in India,
  rising to 36-41% at product companies and startups: hence a full GitOps module with both Argo CD and Flux.
- **Helm** appears in **23.8%** of Indian postings: hence three Helm lessons including chart authoring and release debugging.
- Mid-level postings expect engineers to "operate production Kubernetes" and senior ones to own upgrades, DR and
  platform design: hence modules 10 and 11 (kubeadm, upgrades, etcd recovery, managed comparison, readiness reviews).
- Certifications are rarely mandatory (one international posting named a Kubernetes certification), so the course
  aims at working skill, not exam coverage, though it covers most hands-on certification ground.

## What learners build

- Multi-node kind clusters, a CNI swap with packet tracing, and a three-VM kubeadm cluster they upgrade and restore
- The full **Brewbase** system on Kubernetes: Deployments for web, orders-api and inventory-api; a KEDA-scaled
  Python worker; PostgreSQL via CloudNativePG; RabbitMQ and Valkey as StatefulSets; Gateway API routing with TLS
- Kustomize overlays for three environments and a hand-written Brewbase **Helm chart** published to an OCI registry
- RBAC for developers, on-call and CI; restricted Pod Security; default-deny NetworkPolicies; encrypted Secrets
- A monitoring stack with Brewbase ServiceMonitors and an alert, HPA/VPA/KEDA autoscaling and PDB-protected drains
- A GitOps repository driving Argo CD and Flux, PR-based promotion, SOPS-encrypted secrets and a metric-gated canary
- A `BrewbaseShop` CRD and Kubebuilder controller
- A production-style environment bootstrapped from Git and a written readiness review
- Projects **P10** Kubernetes application platform, **P15** Production-grade Kubernetes platform, **P16** GitOps
  deployment platform (all owned by this course)

## How the course is taught

- **Problem first.** Each lesson opens with an operational problem (a release that dropped requests, a pod that
  cannot find its database) before the object that solves it.
- **Mechanism, then tool.** Learners hand-write manifests before Kustomize and Helm, apply them before GitOps, and
  read etcd keys and kube-proxy rules to see what objects become.
- **Theory/practice balance.** Roughly 25% explanation and demonstration, 75% hands-on. 32 of 37 lessons are
  hands-on and the other 5 are mixed; every lesson has a lab.
- **Lab tiers.** `local-k8s` (kind) for 34 labs, `local-vm` for the three kubeadm administration labs. The
  managed-Kubernetes lesson validates cloud-specific Helm values offline, with an optional paid stretch.
- **Broken-cluster labs.** 11 labs (at least one per module from module 2) start from a symptom and a fault script.
  Module 8 adds a timed scenario runner and a multi-fault game day. Each ends with an incident note.
- **Brewbase throughout**, including its failure switches (`DROP_READINESS`, `ORDERS_MEMORY_LEAK`,
  `WORKER_CRASH_RATE`, `INVENTORY_LATENCY_MS`) to create realistic faults and canary failures.
- **Assessment.** Knowledge checks per lesson; five skill validations from junior to senior, one of them a 90-minute
  broken-cluster task; three owned projects.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C15 does instead |
|---|---|---|
| Vendor-specific managed-cluster provisioning (EKS, AKS, GKE) | C17, C18, C19 | L36 compares them and validates chart values offline |
| Policy engines (Kyverno, OPA Gatekeeper), Vault/OpenBao, image signing, runtime security (Falco) | C21 | Built-in ValidatingAdmissionPolicy (L21); SOPS/ESO overview (L22, L30) |
| PromQL, alert design, Grafana, log and trace pipelines | C25 | Deploys kube-prometheus-stack and one alert (L26) |
| SLOs, incident management, postmortems, DR testing | C22 | Incident notes and a game-day lab refresh them (L28, L35) |
| Service mesh (Istio, Linkerd), event-driven design | C26 | Not covered beyond Gateway API |
| Multi-tenancy at scale, IDPs, Crossplane, GitOps at platform scale | C23 | Namespace quotas and AppProjects only |
| Blue-green/canary on VMs and containers, CI credentials | C11 | Kubernetes-native progressive delivery (L31) |
| Backup and restore engineering in general | C24 | etcd snapshots and Velero concepts for clusters (L15, L35) |
| Kubernetes cost allocation and optimisation | C27 | OpenCost visibility in the readiness review (L37) |
| GPU scheduling, AI workloads, advanced operations | C28 | None |
| Container images, Dockerfiles, image hardening basics | C12 | Refreshed via owner links |

## Currency notes (what changed)

Kubernetes moves fast and many tutorials are outdated. Affected lessons carry a "What changed" note:

- **ingress-nginx retired** (DEP-04, March 2026; repository archived): the course teaches Gateway API with Envoy
  Gateway, lists other maintained implementations and uses `ingress2gateway` for migration. The Ingress API is frozen,
  not removed.
- **dockershim removed** (DEP-02) and **containerd 1.x end of support** (DEP-50): nodes use containerd 2.x or CRI-O.
- **PodSecurityPolicy removed** (DEP-03): Pod Security Admission plus ValidatingAdmissionPolicy.
- **Endpoints API deprecated** (DEP-05): EndpointSlices. **kube-proxy IPVS mode deprecated** (DEP-49): nftables.
- **cgroup v1 refused by default from v1.35** (DEP-06): cgroup v2 nodes with the systemd driver.
- **Kubernetes Dashboard archived** (DEP-07): Headlamp or k9s.
- **Legacy package repositories and k8s.gcr.io gone** (DEP-45, DEP-46): pkgs.k8s.io and registry.k8s.io.
- **Legacy ServiceAccount token Secrets** (DEP-48): `kubectl create token` and bound tokens.
- **In-tree cloud providers removed** (DEP-47): external cloud-controller-manager and CSI drivers.
- **Helm 4 released; Helm 3 security support ends 2027-02-10** (DEP-30b); Helm 2 and the stable repo are history (DEP-30a).
- **Bitnami catalogue change** (DEP-27): upstream images and charts or operators.
- **Weaveworks shut down** (DEP-08): Flux continues as a CNCF graduated project; Weave Net is archived.
- **Promtail and Grafana Agent end of life** (DEP-21a/b): Grafana Alloy or the OpenTelemetry Collector.
  **Prometheus 3.0** breaking changes (DEP-43).
- **EKS aws-auth ConfigMap deprecated** (DEP-63): access entries. **Amazon Linux 2 end of life** (DEP-58).
- **Kubecost acquired by IBM** (DEP-37): OpenCost for cost visibility. **MinIO community archived** (DEP-55).
- **RKE1 end of life** (DEP-71): RKE2 or K3s. **CNCF project lifecycle changes** (DEP-44).

Versions will be pinned and recorded in each lab when written. This syllabus is a draft and has not been tested.
