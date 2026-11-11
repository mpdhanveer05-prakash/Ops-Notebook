# C15 Kubernetes Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons are not written yet. Nothing in this course has been tested end to end.
> Part C, DevOps engineering core · Level: intermediate → advanced · About 112 hours · 37 lessons · 37 labs · 11 broken-cluster labs

Kubernetes is the most requested platform skill in DevOps, SRE and platform job postings, and the one most often
tested by "here is a broken cluster, fix it" interviews. This course takes you from why orchestration exists to
running a production-style platform: workloads, Services and Gateway API, storage and StatefulSets, Kustomize and
Helm 4, RBAC, Pod Security Admission and NetworkPolicy, scheduling and autoscaling, monitoring hooks, GitOps with
Argo CD and Flux, canary releases with Argo Rollouts, operators, and cluster administration with kubeadm. The whole
Brewbase system (React, Node.js, .NET, Python worker, PostgreSQL, Valkey, RabbitMQ) is the application throughout.
Every module from the second onward includes a lab that starts from a broken cluster, and module 8 is dedicated to
systematic troubleshooting.

## Who this course is for

- Learners who finished Docker (C12), Linux (C02) and networking (C04) on the DevOps, SRE, Platform or Cloud DevOps paths
- Developers and operators who deploy to Kubernetes but cannot yet debug it or explain what it is doing
- Engineers preparing to join an on-call rotation for Kubernetes-hosted services
- Platform engineers who need GitOps, operators and cluster administration before C23
- Learners preparing for hands-on Kubernetes certifications (the course is not exam-specific, but covers the ground)

## What you will be able to do

- Explain the control loop and every cluster component, and point to the failing one from a symptom
- Deploy, configure, update and roll back multi-service applications
- Expose services with Services, EndpointSlices, CoreDNS and Gateway API, and trace pod traffic through a CNI
- Run stateful services with PVCs, StatefulSets and operators, and back them up
- Package applications with Kustomize overlays and Helm charts, and debug failed releases
- Secure clusters with RBAC, Pod Security Admission, admission policies, NetworkPolicy and encrypted Secrets
- Place and scale workloads with affinity, taints, spread constraints, HPA, VPA, KEDA and PDBs
- Diagnose CrashLoopBackOff, Pending, ImagePullBackOff, DNS, policy, RBAC, admission and node failures
- Deliver with GitOps (Argo CD and Flux), promote by pull request and run metric-gated canaries
- Build, upgrade, back up and restore a kubeadm cluster; compare EKS, AKS and GKE

## How the course is organised

| Module | Title | Lessons | Hours | Broken-cluster lab |
|---|---|---|---|---|
| C15-M1 | How Kubernetes thinks | L01-L03 | 6.0 | – (foundations) |
| C15-M2 | Running workloads | L04-L08 | 10.0 | LAB07 the API keeps restarting |
| C15-M3 | Networking: Services, CNI and Gateway API | L09-L12 | 9.0 | LAB12 404s and 503s |
| C15-M4 | Storage and stateful applications | L13-L15 | 6.5 | LAB15 the database will not come back |
| C15-M5 | Packaging: Kustomize and Helm | L16-L19 | 8.5 | LAB19 the release that will not upgrade |
| C15-M6 | Security: identity, access and isolation | L20-L22 | 7.25 | LAB22 default deny broke the coffee shop |
| C15-M7 | Scheduling, scaling and resilience | L23-L25 | 6.75 | LAB23 everything is Pending |
| C15-M8 | Observability and troubleshooting | L26-L28 | 8.0 | LAB27 eight failing workloads; LAB28 platform game day |
| C15-M9 | GitOps and progressive delivery | L29-L31 | 8.0 | LAB30 Flux will not reconcile |
| C15-M10 | Extending and administering clusters | L32-L35 | 10.75 | LAB35 the control plane forgot everything |
| C15-M11 | Production Kubernetes | L36-L37 | 5.25 | LAB37 the go-live review |

Full lesson detail is in `Course_Syllabus.md` (generated from `syllabus.yaml`); objectives are in
`Learning_Objectives.md`; optional external reading is in `Further_Reading.md`.

## Time

- Lessons and their in-lesson labs: about 86 hours
- Practical assignments, module drills and skill validations: about 26 hours
- Projects on top: P10 (2-3 weeks), P15 (3-5 weeks), P16 (2-3 weeks), part-time

At 8 hours a week, expect about 14 weeks for the course itself. Learners whose path only recommends C15 (Cloud)
can stop after module 8 and return to modules 9-11 later.

## Environment you need

- 16 GB RAM recommended (8 GB works for single-node clusters, but not for the monitoring and GitOps labs together)
- Docker Engine or Podman (from C12), kind (current release), kubectl matching the cluster minor, Helm 4
- k9s or Headlamp (the Kubernetes Dashboard is archived), cloud-provider-kind for LoadBalancer Services
- Module 10: three Ubuntu Server 24.04 VMs (Multipass, VirtualBox or Hyper-V), 2 vCPU and 2-4 GB each
- A free GitHub account, or a local Git server container, for GitOps labs
- Each lab records the exact Kubernetes and tool versions it was written against (planned against the v1.36/v1.37 line)

**Cost: free.** All core labs are local. Lesson L36 has an optional stretch on one managed cloud cluster
(about USD 3-5 if deleted the same day) with a budget alert and verified cleanup; it is never required.

## How to study it

1. Keep the order of modules 1-8; modules 9-11 can be taken in any order after module 8.
2. Write manifests by hand before generating them; the API is the subject, kubectl is the tool.
3. In broken-cluster labs do not read the fault script. Start from the symptom, record hypotheses and evidence,
   and write the incident note each lab asks for. Module 8 drills are timed: repeat them until you are fast.
4. Keep one Git repository for all your Brewbase manifests and charts; by module 9 it becomes your GitOps repository.
5. Finish with skill validations C15-SV1 to SV5 and the projects P10, P15 and P16.

Experienced learners can test out of modules: see `Prerequisites.md`.

## Where this course sits

- **Before:** C12 Docker, C04 Networking, C02 Linux (required); C06 Bash/YAML and C09 Git (recommended)
- **After:** C22 SRE, C23 Platform Engineering, C26 Distributed Systems and C28 Advanced Engineering require it;
  C17-C19 add vendor-managed clusters; C21, C25 and C27 recommend it

## Files in this folder

| File | What it is |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course matters, how it is taught, out-of-scope topics, currency notes |
| `Prerequisites.md` | Required knowledge, self-assessment and skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated; do not edit |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |

## Status

Draft syllabus. All lessons, labs, diagrams and assessments are `planned`. Nothing has been executed or validated.
