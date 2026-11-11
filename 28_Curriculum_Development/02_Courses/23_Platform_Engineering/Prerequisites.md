# C23 Platform Engineering: Prerequisites

> Draft · 2026-11-11 · Lesson IDs in other courses are given as course IDs until those syllabuses are final.

## Required prior knowledge

| You need to be able to... | Taught in | Used first in |
|---|---|---|
| Deploy and debug workloads with Deployments, Services, probes, resources and Gateway API routes | C15 | C23-L04 |
| Package applications with Helm and Kustomize | C15 | C23-L09 |
| Deploy with Argo CD and explain sync and health status | C15 | C23-L10 |
| Configure RBAC, ResourceQuota, LimitRange, NetworkPolicy and Pod Security Admission | C15 | C23-L16 |
| Explain CRDs and controllers and install operators | C15 | C23-L13 |
| Write CI pipelines that build, test and publish images | C11 | C23-L09 |
| Write reusable Terraform or OpenTofu modules | C13 | C23-L12 |

## Recommended prior knowledge

| Knowledge | Taught in | Helps with |
|---|---|---|
| Kyverno validate and generate policies, signed images | C21 | C23-L10, C23-L17, C23-L23 |
| Prometheus scraping, Grafana dashboards, alert rules | C25 | C23-L10, C23-L22 |
| DORA metrics and DevOps culture | C10 | C23-L01, C23-L22 |
| Go and Kubernetes client libraries | C08 | Optional custom controller and scaffolder action extensions |
| SQL or Python data analysis | C05 | C23-L22 |

## Self-assessment (10 questions)

1. A Deployment's pods are `Pending`. Name three causes you would check and the command that shows them.
2. What is the difference between a Role and a ClusterRole, and when must you use a ClusterRole?
3. A namespace has a ResourceQuota for CPU requests. What happens when you create a pod without CPU requests?
4. What does a default-deny NetworkPolicy break first in most clusters, and how do you fix it?
5. What does Argo CD mean by `OutOfSync` and by `Degraded`?
6. How do Helm values files and `--set` interact, and which wins?
7. What is a CustomResourceDefinition and what does a controller do with the custom resources?
8. In Terraform, what are module inputs and outputs and why should a module not configure its own provider?
9. Name the four DORA software delivery metrics.
10. What Pod Security Admission level rejects privileged containers but allows most ordinary workloads?

### Answer key

1. Insufficient CPU or memory, unsatisfiable node affinity or taints, unbound PersistentVolumeClaims (also quota); `kubectl describe pod` (events) and `kubectl get events`.
2. A Role is namespaced; a ClusterRole is cluster-wide. Use a ClusterRole for cluster-scoped resources (nodes, namespaces, CRDs) or to reuse one role across namespaces.
3. It is rejected unless a LimitRange supplies default requests.
4. DNS lookups (egress to the cluster DNS service on port 53); add an egress rule allowing DNS.
5. `OutOfSync`: live state differs from Git. `Degraded`: resources exist but are unhealthy (for example failing pods).
6. Later sources override earlier ones; `--set` overrides values files, and later `-f` files override earlier ones.
7. A CRD adds a new API type; a controller watches those objects and reconciles real state towards their spec.
8. Inputs are variables, outputs are exported values; providers belong to the root module so callers control configuration and versions.
9. Deployment frequency, lead time for changes, change failure rate, and time to restore service (failed deployment recovery time in recent DORA reports).
10. `baseline`.

**Scoring:** 9-10: start the course. 7-8: start, and review the refreshers marked in each lesson.
**Fewer than 7:** if you missed questions 1-7 or 10, complete C15 first (this course leans on Kubernetes heavily); if
you missed only 8, review C13; if you missed only 9, read the C10 DORA lesson before module 7.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM strongly recommended, 4+ CPU cores, 50 GB free disk. With 8 GB, run one kind cluster, stop
  Backstage when not in use and skip the vCluster and second-cluster steps (marked optional).
- **Software:** Docker Engine or Podman with Compose v2; kind; kubectl; Helm 4; Argo CD CLI; Crossplane CLI;
  Node.js LTS and Yarn; Git; Python 3; a code editor. Versions are pinned per lab.
- **Windows learners:** use WSL2 for all command-line work and keep the Backstage project inside the WSL filesystem
  for acceptable build speed.
- **Accounts:** none required for core labs. Optional: a cloud account for the managed-database extension in
  C23-LAB14 (about USD 1-3, with budget alert and cleanup).

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to prove it |
|---|---|---|
| Run Backstage with a catalog, TechDocs and the Kubernetes plugin | C23-L04 to C23-L06 | Complete the broken-portal lab C23-LAB07 within 60 minutes |
| Build and maintain Backstage software templates | C23-L09 | Pass C23-SV1 |
| Build Crossplane compositions with functions | C23-L13 | Complete C23-LAB15 and pass C23-SV2 |
| Operate ApplicationSets across clusters | C23-L19 | Complete C23-LAB21 |

Do not skip module 1 or C23-L22: the product brief and the metrics work are what separate a platform engineer from a
tool installer, and C23-SV4 assesses them.
