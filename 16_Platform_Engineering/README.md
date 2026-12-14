# 16 - Platform Engineering

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Platform engineering builds internal developer platforms (IDPs) that offer self-service, paved 'golden paths' for building, deploying and operating software. It treats the platform as a product, measures developer experience and wraps Kubernetes, IaC, CI/CD and observability behind simple interfaces.

## Important concepts

- Platform as a product; platform team topology
- Internal developer platforms vs portals
- Golden paths and software templates
- Self-service infrastructure (Crossplane, Terraform modules, operators)
- Service catalogues and ownership (Backstage)
- Multi-tenancy and guardrails (policy as code, quotas)
- GitOps-based delivery
- Measuring success: DORA, SPACE, adoption, developer satisfaction

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M16-001 | [CNCF Platforms White Paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/) | Research Paper / Whitepaper | Intermediate | Theoretical | Free | Stage 4-6 | Vendor-neutral CNCF definition of platform engineering; the shared vocabulary for platform teams |
| M16-006 | [What I Talk About When I Talk About Platforms (Evan Bottcher)](https://martinfowler.com/articles/talk-about-platforms.html) | Tutorial / Guide | Intermediate | Theoretical | Free | Stage 4-5 | Short, widely quoted definition of an internal platform from Thoughtworks |
| M16-002 | [CNCF Platform Engineering Maturity Model](https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/) | Standard / Framework | Intermediate-Advanced | Theoretical | Free | Stage 5-6 | Practical model for planning platform roadmaps and talking to leadership about platform investment |
| M16-004 | [PlatformEngineering.org (community, blog and resources)](https://platformengineering.org/) | Community / Newsletter | Intermediate-Advanced | Theoretical | Freemium | Stage 5-7 | Largest practitioner community for platform engineering, with free articles and talks |
| M16-003 | [Backstage documentation](https://backstage.io/docs/overview/what-is-backstage) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 5-6 | The most widely adopted open-source developer portal framework and the basis of the CBA certification |
| M16-008 | [Crossplane documentation](https://docs.crossplane.io/latest/) | Official Documentation | Advanced | Combined | Free | Stage 5-6 | A core building block for self-service infrastructure in Kubernetes-based platforms |
| M16-007 | [Platform Engineering on Kubernetes: companion repository (Mauricio Salatino)](https://github.com/salaboy/platforms-on-k8s) | GitHub Repository / Project | Advanced | Practical | Free | Stage 5-6 | Free hands-on tutorials that assemble a real platform from CNCF projects |
| M16-005 | [Team Topologies (key concepts)](https://teamtopologies.com/key-concepts) | Book | Intermediate-Advanced | Theoretical | Paid | Stage 6-7 | The organisational model most platform teams cite; often discussed in senior interviews |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | Standard / Framework | Beginner-Intermediate | Free |
| M03-010 | [NGINX documentation](https://nginx.org/en/docs/) | Official Documentation | Beginner-Intermediate | Free |
| M09-017 | [OpenGitOps principles](https://opengitops.dev/) | Standard / Framework | Beginner-Intermediate | Free |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | Standard / Framework | Intermediate | Free |
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | Official Documentation | Intermediate | Free |
| M09-019 | [Flux documentation](https://fluxcd.io/flux/) | Official Documentation | Intermediate | Free |
| M13-024 | [Kyverno documentation and policy library](https://kyverno.io/docs/) | Official Documentation | Intermediate | Free |
| M24-011 | [CNCF YouTube channel (KubeCon + CloudNativeCon talks)](https://www.youtube.com/@cncf) | Conference Talks | Intermediate-Advanced | Free |
| M09-015 | [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M24-003 | [How We Use Golden Paths to Solve Fragmentation in Our Software Ecosystem (Spotify)](https://engineering.atspotify.com/2020/08/how-we-use-golden-paths-to-solve-fragmentation-in-our-software-ecosystem/) | Engineering Blog / Case Study | Intermediate | Free |
| M08-013 | [The Kubebuilder Book (Operators and CRDs)](https://book.kubebuilder.io/) | Book | Advanced | Free |

**Coverage:** 10 theoretical · 3 practical · 6 combined; 11 official docs/standards; 5 with hands-on practice.

## Practical exercises

1. Run Backstage locally, register three services in the catalogue and create a software template
2. Expose a 'database on request' API with Crossplane compositions
3. Design a golden path for a new microservice: repo template, CI, Helm chart, dashboards, alerts
4. Write a one-page platform product brief with users, problems, metrics and roadmap

## Related projects

- **A2 - Production-grade Kubernetes cluster** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a2)
- **A3 - GitOps deployment platform** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a3)

## Career relevance

Core for Platform Engineer; senior DevOps/SRE roles at product companies increasingly expect platform thinking.

## Core vs optional

Mandatory for Platform: Kubernetes, IaC, GitOps, CI/CD templates, developer-experience mindset. Optional: Backstage plugin development, Crossplane, operators.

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
