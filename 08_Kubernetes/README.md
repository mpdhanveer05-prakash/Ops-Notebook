# 08 - Kubernetes & Container Orchestration

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Kubernetes is the standard platform for running containers at scale and appears in the majority of DevOps, SRE and platform job descriptions. Learn the core objects, networking, storage, security and troubleshooting, then how managed services (EKS, AKS, GKE) differ.

## Important concepts

- Control plane and node components; the reconciliation loop
- Pods, Deployments, ReplicaSets, Services, Namespaces
- ConfigMaps and Secrets; probes; resource requests/limits
- StatefulSets, DaemonSets, Jobs/CronJobs; persistent volumes and storage classes
- Ingress and Gateway API; Services networking and DNS
- RBAC, ServiceAccounts, Pod Security Standards, NetworkPolicies
- Helm and Kustomize packaging
- Autoscaling (HPA, cluster/node autoscaling) and scheduling (affinity, taints)
- Operators and CRDs
- Troubleshooting (CrashLoopBackOff, Pending, DNS, networking)
- Managed Kubernetes (EKS/AKS/GKE) and upgrades

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M08-003 | [Introduction to Kubernetes (LFS158)](https://training.linuxfoundation.org/training/introduction-to-kubernetes/) | Course / Structured Programme | Beginner | Combined | Free (registration required) | Stage 3 | Free official course from the CNCF's parent organisation; the standard starting point before KCNA/CKA |
| M08-020 | [Kubernetes Tutorial for Beginners: Full Course in 4 Hours (TechWorld with Nana)](https://www.youtube.com/watch?v=X48VuDVv0do) | Video Course | Beginner | Combined | Free | Stage 3 | Among the most-watched free Kubernetes courses; clear visual explanations for beginners |
| M08-002 | [Kubernetes Basics tutorial (kubernetes.io)](https://kubernetes.io/docs/tutorials/kubernetes-basics/) | Tutorial / Guide | Beginner | Practical | Free | Stage 3 | Official first hands-on walkthrough of the core Kubernetes workflow |
| M08-001 | [Kubernetes documentation](https://kubernetes.io/docs/home/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-6 | The authoritative, continuously updated reference used in all CNCF exams (open during CKA/CKAD/CKS) |
| M08-004 | [Killercoda interactive scenarios](https://killercoda.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Freemium | Stage 3-5 | Successor to Katacoda; free Kubernetes and Linux playgrounds plus community exam-style scenarios |
| M08-009 | [kind (Kubernetes IN Docker)](https://kind.sigs.k8s.io/) | Official Documentation | Beginner-Intermediate | Practical | Free | Stage 3-5 | Official lightweight way to practise Kubernetes and test manifests without any cloud cost |
| M08-006 | [A visual guide on troubleshooting Kubernetes deployments](https://learnkube.com/troubleshooting-deployments) | Tutorial / Guide | Intermediate | Practical | Free | Stage 3-6 | Famous troubleshooting flowchart; excellent preparation for on-call and interview debugging rounds |
| M08-010 | [Helm documentation](https://helm.sh/docs/) | Official Documentation | Intermediate | Practical | Free | Stage 3-5 | Helm is the de facto package manager for Kubernetes and appears in most Kubernetes job descriptions |
| M08-011 | [Kustomize: declarative management of Kubernetes objects](https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/) | Official Documentation | Intermediate | Practical | Free | Stage 3-5 | Built into kubectl and widely used with Argo CD/Flux for template-free multi-environment configuration |
| M08-019 | [Kubernetes Security Checklist (with Pod Security Standards)](https://kubernetes.io/docs/concepts/security/security-checklist/) | Official Documentation | Intermediate | Theoretical | Free | Stage 4-5 | Official checklist plus links to Pod Security Standards, the replacement for removed PodSecurityPolicy |
| M08-015 | [EKS Workshop](https://www.eksworkshop.com/) | Hands-on Lab / Platform | Intermediate | Practical | Free content (cloud usage may cost) | Stage 4-5 | Official, regularly updated AWS lab content covering production EKS patterns |
| M08-021 | [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo) | GitHub Repository / Project | Intermediate | Practical | Free | Stage 4-5 | Purpose-built demo app used in Flux, Flagger and many GitOps tutorials; ideal for portfolio projects |
| M08-008 | [Kubernetes Patterns, 2nd Edition (free e-book)](https://www.redhat.com/rhdc/managed-files/cl-oreilly-kubernetes-patterns-ebook-399085-202306-en.pdf) | Book | Intermediate-Advanced | Theoretical | Free | Stage 4-5 | Respected O'Reilly book offered free by Red Hat; bridges Kubernetes objects and application architecture |
| M08-014 | [Amazon EKS Best Practices Guide](https://docs.aws.amazon.com/eks/latest/best-practices/introduction.html) | Official Documentation | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Official, opinionated production guidance used by AWS solution architects |
| M08-016 | [AKS baseline architecture (Azure Architecture Center)](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/containers/aks/baseline-aks) | Official Documentation | Intermediate-Advanced | Theoretical | Free | Stage 4-6 | Microsoft's reference architecture with an accompanying implementation repo; reflects real enterprise expectations |
| M08-012 | [Kubernetes Gateway API](https://gateway-api.sigs.k8s.io/) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 4-5 | The official successor to Ingress; new platforms are standardising on it |
| M08-017 | [Google Kubernetes Engine (GKE) documentation](https://docs.cloud.google.com/kubernetes-engine/docs) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 4-6 | Official docs for the managed Kubernetes service built by Kubernetes' creators |
| M08-005 | [Kubernetes The Hard Way](https://github.com/kelseyhightower/kubernetes-the-hard-way) | GitHub Repository / Project | Advanced | Practical | Free | Stage 4-5 | The classic deep-learning exercise for engineers who must troubleshoot clusters, not just use them |
| M08-007 | [Kubernetes Failure Stories](https://k8s.af/) | Engineering Blog / Case Study | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | Curated real-world postmortems; the fastest way to learn what actually breaks in production clusters |
| M08-018 | [Kubernetes Goat](https://github.com/madhuakula/kubernetes-goat) | Hands-on Lab / Platform | Intermediate-Advanced | Practical | Free | Stage 5 | Free, intentionally vulnerable cluster environment widely used in Kubernetes security training |
| M08-022 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | GitHub Repository / Project | Intermediate-Advanced | Practical | Free | Stage 5 | Realistic polyglot microservices app maintained by Google; used for GitOps, mesh and observability portfolio projects |
| M08-013 | [The Kubebuilder Book (Operators and CRDs)](https://book.kubebuilder.io/) | Book | Advanced | Practical | Free | Stage 5 | Official tutorial-style book for extending Kubernetes, a core platform-engineering skill |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | Tutorial / Guide | Beginner | Free |
| M01-008 | [Cloud Native Glossary](https://glossary.cncf.io/) | Reference / Tool | Beginner | Free |
| M07-007 | [iximiuz Labs](https://labs.iximiuz.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M07-009 | [Example Voting App (Docker samples)](https://github.com/dockersamples/example-voting-app) | GitHub Repository / Project | Beginner-Intermediate | Free |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M13-016 | [Trivy documentation](https://trivy.dev/) | Official Documentation | Intermediate | Free |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | Reference / Tool | Intermediate-Advanced | Free |
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | Official Documentation | Intermediate | Free |
| M09-019 | [Flux documentation](https://fluxcd.io/flux/) | Official Documentation | Intermediate | Free |
| M13-024 | [Kyverno documentation and policy library](https://kyverno.io/docs/) | Official Documentation | Intermediate | Free |
| M24-011 | [CNCF YouTube channel (KubeCon + CloudNativeCon talks)](https://www.youtube.com/@cncf) | Conference Talks | Intermediate-Advanced | Free |
| M06-007 | [Argo Rollouts documentation](https://argo-rollouts.readthedocs.io/en/stable/) | Official Documentation | Intermediate-Advanced | Free |
| M18-011 | [Linkerd documentation](https://linkerd.io/docs/overview/) | Official Documentation | Intermediate-Advanced | Free |
| M19-003 | [OpenCost](https://opencost.io/) | Official Documentation | Intermediate-Advanced | Free |
| M13-022 | [Falco documentation](https://falco.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M14-011 | [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M15-010 | [Chaos Mesh documentation](https://chaos-mesh.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M17-006 | [Velero documentation (Kubernetes backup and restore)](https://velero.io/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M18-010 | [Istio documentation](https://istio.io/latest/docs/) | Official Documentation | Advanced | Free |

**Coverage:** 9 theoretical · 22 practical · 10 combined; 20 official docs/standards; 20 with hands-on practice.

## Practical exercises

1. Deploy Online Boutique on kind; expose it with Gateway API
2. Write a Helm chart for your own app with environment-specific values
3. Apply default-deny NetworkPolicies and open only required paths
4. Break a deployment five ways (bad image, failing probe, wrong selector, no resources, RBAC) and fix each
5. Bootstrap a cluster with Kubernetes the Hard Way
6. Write a minimal operator with Kubebuilder

## Related projects

- **I2 - Kubernetes application deployment with Helm** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i2)
- **A2 - Production-grade Kubernetes cluster** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a2)
- **A3 - GitOps deployment platform** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a3)

## Career relevance

Core for DevOps, SRE, Platform and Cloud DevOps; CKA is the most recognised hands-on certification.

## Core vs optional

Mandatory: core objects, Services/Ingress/Gateway API, Helm, RBAC, troubleshooting. Optional/specialisation: operators, service mesh, cluster internals, multi-cluster.

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Kubernetes dockershim** (Retired, 2022-05-03 (v1.24 release)): Use a CRI runtime (containerd or CRI-O); use the cri-dockerd adapter only if Docker Engine must stay. Images built with Docker run unchanged.
- **Kubernetes PodSecurityPolicy (PSP)** (Retired, 2022-08-23 (v1.25 release)): Pod Security Admission with Pod Security Standards (namespace labels pod-security.kubernetes.io/enforce=baseline or restricted); Kyverno or OPA Gatekeeper for custom policies.
- **ingress-nginx (kubernetes/ingress-nginx community controller)** (Retired, 2026-03 (end of maintenance); repository archived 2026-03-24): Migrate to a Gateway API implementation (Gateway API v1.0 GA since 2023-10-31; ingress2gateway 1.0 released 2026-03-20 converts Ingress objects) or to another maintained Ingress controller. Find usage with: kubectl get pods -A --selector app.kubernetes.io/name=ingress-nginx
- **Kubernetes Endpoints API (core/v1)** (Deprecated, v1.33 (April 2025)): Use EndpointSlice (discovery.k8s.io/v1), e.g. kubectl get endpointslices -l kubernetes.io/service-name=SERVICE
- **Kubernetes cgroup v1 support** (Deprecated, v1.35 (2025-12-17) default refusal; removal planned in v1.38): Run nodes on cgroup v2 (kernel 5.8+; e.g. Ubuntu 22.04+, RHEL 9+, Debian 11+, Amazon Linux 2023, Bottlerocket), systemd cgroup driver for kubelet and runtime. Temporary override: failCgroupV1: false.
- **Kubernetes Dashboard** (Archived, 2026-01-21): Use Headlamp (web or desktop). kubernetes.io published migration guides on 2026-06-01 and 2026-07-13.
- **Linkerd stable releases** (Changed, 2024-02-21 (BEL 2.15.0)): Learners can use Linkerd edge releases or BEL under its free terms; alternatives include Istio or Cilium service mesh.
- **Helm 2 (Tiller) and stable/incubator chart repos** (Retired, 2020-11-13): Use Helm 4 (or Helm 3 until its EOL); find charts on artifacthub.io.
- **Helm 4 / Helm 3 end of life** (Changed, 2025-11-12 (v4.0.0); Helm 3 security support ends 2027-02-10): Learn the Helm 4 CLI; check the Helm 4 overview/changelog for breaking changes, especially plugins and SDK use.
- **Kubernetes package repositories (apt.kubernetes.io / yum.kubernetes.io)** (Replaced, 2023-09-13 (frozen); 2024-03-04 (removed)): Follow the current kubeadm install docs (pkgs.k8s.io/core:/stable:/v1.XX/...) and switch the repository URL for each minor-version upgrade.
- **k8s.gcr.io image registry** (Replaced, 2023-04-03): Use registry.k8s.io for Kubernetes project images.
- **Kubernetes in-tree cloud providers** (Retired, 2024-08-13 (v1.31)): Run the provider's external cloud-controller-manager and CSI drivers.
