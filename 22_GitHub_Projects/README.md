# GitHub Projects & Portfolio Project Catalogue

> Beginner to advanced projects that demonstrate job-ready skills · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

All projects can be built with free tools; cloud costs are noted - always set a budget alert and destroy resources when done.

| ID | Level | Project | Time | Cost |
|---|---|---|---|---|
| [B1](#b1) | Beginner | Linux server administration home lab | 1-2 weeks | Free (local VMs) or cloud free tier |
| [B2](#b2) | Beginner | Bash + Python automation toolkit | 1-2 weeks | Free |
| [B3](#b3) | Beginner | Team Git workflow repository | 2-4 days | Free |
| [B4](#b4) | Beginner | First CI pipeline | 3-5 days | Free (public repo minutes) |
| [B5](#b5) | Beginner | Dockerise a multi-service application | 1 week | Free |
| [B6](#b6) | Beginner | Deploy a web app on a cloud VM with DNS and HTTPS | 3-5 days | Free tier / student credits; domain optional (~USD 10/yr) |
| [I1](#i1) | Intermediate | Complete CI/CD pipeline to production-like deployment | 2-3 weeks | Free tier |
| [I2](#i2) | Intermediate | Kubernetes application deployment with Helm | 2-3 weeks | Free (local cluster) |
| [I3](#i3) | Intermediate | Terraform infrastructure with modules and remote state | 2-3 weeks | Low (destroy after use; stay within free tier) |
| [I4](#i4) | Intermediate | Ansible configuration management | 1-2 weeks | Free |
| [I5](#i5) | Intermediate | Monitoring, logging and alerting stack | 1-2 weeks | Free |
| [I6](#i6) | Intermediate | Secure CI/CD pipeline (DevSecOps) | 2 weeks | Free |
| [I7](#i7) | Intermediate | Cloud networking design | 1-2 weeks | Low (NAT gateways cost money - destroy quickly) |
| [I8](#i8) | Intermediate | Automated backups and restore testing | 1 week | Low |
| [I9](#i9) | Intermediate | Cloud Resume Challenge | 2-4 weeks | Free tier (domain optional) |
| [A1](#a1) | Advanced | Multi-environment cloud infrastructure (landing zone lite) | 3-4 weeks | Low-moderate (destroy when idle) |
| [A2](#a2) | Advanced | Production-grade Kubernetes cluster | 3-5 weeks | Moderate on cloud (use spot/small nodes, tear down) or free with k3s |
| [A3](#a3) | Advanced | GitOps deployment platform | 2-3 weeks | Free locally |
| [A4](#a4) | Advanced | End-to-end DevSecOps / software supply-chain security | 3-4 weeks | Free locally |
| [A5](#a5) | Advanced | Observability architecture with OpenTelemetry | 2-3 weeks | Free |
| [A6](#a6) | Advanced | Internal Developer Platform | 4-6 weeks | Free locally |
| [A7](#a7) | Advanced | Highly available distributed application | 3-4 weeks | Free locally; moderate if multi-AZ cloud |
| [A8](#a8) | Advanced | Automated incident response | 2-3 weeks | Free tiers |
| [A9](#a9) | Advanced | Cloud cost optimisation system | 2 weeks | Low |
| [A10](#a10) | Advanced | Multi-cloud infrastructure with DNS failover | 3-4 weeks | Moderate (destroy promptly) |

<a id="b1"></a>
### B1 - Linux server administration home lab (Beginner)

- **Skills:** Linux CLI, users/permissions, SSH hardening, systemd, firewall, logs
- **Prerequisites:** Module 01-02 basics
- **Reference tutorials/docs:** [Linux Upskill Challenge](https://linuxupskillchallenge.org/), [The Linux Command Line (William Shotts)](https://linuxcommand.org/), [systemd documentation (systemd.io and man pages)](https://systemd.io/), [SSH Essentials: Working with SSH Servers, Clients, and Keys](https://www.digitalocean.com/community/tutorials/ssh-essentials-working-with-ssh-servers-clients-and-keys)
- **GitHub examples / guides:** [SadServers: Linux troubleshooting scenarios](https://sadservers.com/)
- **Expected implementation:** Create 2 VMs (local or free tier). Configure users/groups and sudo, key-only SSH, ufw/nftables, unattended upgrades, a systemd service with logs, and a weekly report of disk/CPU/login activity. Document everything in a README with a troubleshooting log.
- **Estimated time:** 1-2 weeks · **Cost:** Free (local VMs) or cloud free tier
- **What it demonstrates to recruiters:** Proves you can run and secure a Linux server, the baseline for every DevOps/SRE/infra job.

<a id="b2"></a>
### B2 - Bash + Python automation toolkit (Beginner)

- **Skills:** Bash, Python, cron/systemd timers, logging, error handling, ShellCheck
- **Prerequisites:** B1
- **Reference tutorials/docs:** [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide), [ShellCheck (shell script linter)](https://www.shellcheck.net/), [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/), [The Python Tutorial (official)](https://docs.python.org/3/tutorial/), [jq Manual](https://jqlang.org/manual/)
- **GitHub examples / guides:** [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises)
- **Expected implementation:** Write scripts for: log rotation and archiving to object storage, service health checks with alerts (email/Slack webhook), and a Python CLI that queries a REST API and outputs JSON. Add tests, ShellCheck/flake8 linting and a Makefile.
- **Estimated time:** 1-2 weeks · **Cost:** Free
- **What it demonstrates to recruiters:** Shows automation ability and code quality - recruiters look for real scripts, not just tool names.

<a id="b3"></a>
### B3 - Team Git workflow repository (Beginner)

- **Skills:** Git branching, pull requests, code review, protected branches, releases
- **Prerequisites:** Module 05
- **Reference tutorials/docs:** [Pro Git (book)](https://git-scm.com/book/en/v2), [Learn Git Branching](https://learngitbranching.js.org/), [GitHub Docs](https://docs.github.com/en), [Trunk Based Development](https://trunkbaseddevelopment.com/)
- **GitHub examples / guides:** [GitHub Learn (incl. GitHub Skills interactive courses)](https://learn.github.com/skills)
- **Expected implementation:** Create an organisation repo with protected main, required reviews, CODEOWNERS, PR template, issue templates, conventional commits and semantic-version releases with generated changelogs. Simulate a feature, a hotfix and a conflict resolution.
- **Estimated time:** 2-4 days · **Cost:** Free
- **What it demonstrates to recruiters:** Demonstrates collaboration habits every team expects on day one.

<a id="b4"></a>
### B4 - First CI pipeline (Beginner)

- **Skills:** GitHub Actions or GitLab CI, linting, unit tests, artifacts, badges
- **Prerequisites:** B3, basic Python/Node
- **Reference tutorials/docs:** [GitHub Actions documentation](https://docs.github.com/en/actions), [GitLab CI/CD documentation](https://docs.gitlab.com/ci/), [Continuous Integration (Martin Fowler)](https://martinfowler.com/articles/continuousIntegration.html)
- **GitHub examples / guides:** [GitHub Learn (incl. GitHub Skills interactive courses)](https://learn.github.com/skills)
- **Expected implementation:** For a small web app, build a pipeline that lints, runs unit tests on a matrix of versions, caches dependencies, publishes test reports as artifacts and blocks merges on failure.
- **Estimated time:** 3-5 days · **Cost:** Free (public repo minutes)
- **What it demonstrates to recruiters:** Entry-level proof of CI understanding; most junior JDs list a CI tool.

<a id="b5"></a>
### B5 - Dockerise a multi-service application (Beginner)

- **Skills:** Dockerfile, multi-stage builds, Compose, networking, volumes, image scanning
- **Prerequisites:** Module 07
- **Reference tutorials/docs:** [Docker: Get started guides and workshop](https://docs.docker.com/get-started/), [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/), [Docker Compose documentation](https://docs.docker.com/compose/), [OWASP Docker Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html)
- **GitHub examples / guides:** [Example Voting App (Docker samples)](https://github.com/dockersamples/example-voting-app), [DevOps Directive Docker Course](https://github.com/sidpalas/devops-directive-docker-course)
- **Expected implementation:** Containerise a 3-tier app (frontend, API, database). Use multi-stage builds, non-root users, health checks and a Compose file with named volumes and networks. Scan images with Trivy and document size/CVE reductions.
- **Estimated time:** 1 week · **Cost:** Free
- **What it demonstrates to recruiters:** Containers appear in nearly every DevOps JD; optimisation and security details stand out.

<a id="b6"></a>
### B6 - Deploy a web app on a cloud VM with DNS and HTTPS (Beginner)

- **Skills:** Cloud account security, VM/networking, DNS, TLS (Let's Encrypt), NGINX
- **Prerequisites:** B1, Module 03
- **Reference tutorials/docs:** [AWS Free Tier](https://aws.amazon.com/free/), [Azure for Students (and Azure free account)](https://azure.microsoft.com/en-us/free/students/), [Google Cloud Free Program](https://cloud.google.com/free), [NGINX documentation](https://nginx.org/en/docs/), [Let's Encrypt: How It Works & documentation](https://letsencrypt.org/how-it-works/)
- **GitHub examples / guides:** [The Cloud Resume Challenge](https://cloudresumechallenge.dev/)
- **Expected implementation:** Secure a cloud account (MFA, budget alarm, no root keys). Launch a VM in a custom network, serve an app through NGINX with a Let's Encrypt certificate on your own domain/subdomain, restrict inbound ports, and document the architecture with a diagram.
- **Estimated time:** 3-5 days · **Cost:** Free tier / student credits; domain optional (~USD 10/yr)
- **What it demonstrates to recruiters:** Shows end-to-end understanding of networking, DNS, TLS and cloud basics.

<a id="i1"></a>
### I1 - Complete CI/CD pipeline to production-like deployment (Intermediate)

- **Skills:** CI/CD, container registry, OIDC auth to cloud, environments, approvals, rollback
- **Prerequisites:** B4, B5
- **Reference tutorials/docs:** [GitHub Actions documentation](https://docs.github.com/en/actions), [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use), [Jenkins User Documentation (Pipeline)](https://www.jenkins.io/doc/), [Azure Pipelines documentation](https://learn.microsoft.com/en-us/azure/devops/pipelines/)
- **GitHub examples / guides:** [Jenkins Zero to Hero (Abhishek Veeramalla)](https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero), [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo)
- **Expected implementation:** Build -> test -> scan -> push image to GHCR/ECR -> deploy to staging automatically and to production after approval (Cloud Run, ECS or Kubernetes). Use OIDC instead of static keys, environment protection rules and one-click rollback. Re-implement in Jenkins or Azure DevOps for breadth.
- **Estimated time:** 2-3 weeks · **Cost:** Free tier
- **What it demonstrates to recruiters:** The most common DevOps interview project; recruiters ask you to walk through it.

<a id="i2"></a>
### I2 - Kubernetes application deployment with Helm (Intermediate)

- **Skills:** Kubernetes objects, Helm, probes, resources, HPA, Gateway API, RBAC
- **Prerequisites:** Module 08
- **Reference tutorials/docs:** [Kubernetes documentation](https://kubernetes.io/docs/home/), [Helm documentation](https://helm.sh/docs/), [Kubernetes Gateway API](https://gateway-api.sigs.k8s.io/), [A visual guide on troubleshooting Kubernetes deployments](https://learnkube.com/troubleshooting-deployments)
- **GitHub examples / guides:** [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo), [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo)
- **Expected implementation:** Deploy Online Boutique (or your app) on kind/k3s with a custom Helm chart: probes, requests/limits, HPA, PodDisruptionBudgets, ConfigMaps/Secrets, Gateway API routing, namespaces and least-privilege RBAC. Document 5 failure scenarios and how you debugged them.
- **Estimated time:** 2-3 weeks · **Cost:** Free (local cluster)
- **What it demonstrates to recruiters:** Kubernetes skills are among the most requested; troubleshooting write-ups show real depth.

<a id="i3"></a>
### I3 - Terraform infrastructure with modules and remote state (Intermediate)

- **Skills:** Terraform/OpenTofu, modules, remote state + locking, workspaces/environments, CI plan/apply
- **Prerequisites:** Module 09-10
- **Reference tutorials/docs:** [Terraform documentation](https://developer.hashicorp.com/terraform/docs), [HashiCorp Terraform tutorials](https://developer.hashicorp.com/terraform/tutorials), [Terraform Best Practices (free e-book)](https://www.terraform-best-practices.com/), [OpenTofu documentation](https://opentofu.org/docs/)
- **GitHub examples / guides:** [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules), [DevOps Directive Terraform Course](https://github.com/sidpalas/devops-directive-terraform-course)
- **Expected implementation:** Provision a multi-AZ VPC/VNet, bastion-less access (SSM/IAP), an autoscaled app tier and a managed database using your own reusable modules, remote state with locking, and a pipeline that posts `plan` on PRs and applies on merge. Add Checkov and Infracost.
- **Estimated time:** 2-3 weeks · **Cost:** Low (destroy after use; stay within free tier)
- **What it demonstrates to recruiters:** Directly matches the most common Cloud/DevOps JD requirement (Terraform + a cloud).

<a id="i4"></a>
### I4 - Ansible configuration management (Intermediate)

- **Skills:** Ansible inventory, roles, templates, Vault, idempotency, testing
- **Prerequisites:** B1
- **Reference tutorials/docs:** [Ansible documentation](https://docs.ansible.com/), [Red Hat Interactive Labs (Ansible, RHEL, OpenShift)](https://www.redhat.com/en/interactive-labs)
- **GitHub examples / guides:** [Ansible for DevOps examples (Jeff Geerling)](https://github.com/geerlingguy/ansible-for-devops)
- **Expected implementation:** Write roles that configure web servers (NGINX + TLS), a database and monitoring agents across dev/prod inventories, with secrets in Ansible Vault, idempotency checks (second run = no changes) and linting in CI.
- **Estimated time:** 1-2 weeks · **Cost:** Free
- **What it demonstrates to recruiters:** Ansible is heavily requested in Indian IT services and enterprise roles.

<a id="i5"></a>
### I5 - Monitoring, logging and alerting stack (Intermediate)

- **Skills:** Prometheus, Grafana, Loki, Alertmanager, exporters, SLO alerts
- **Prerequisites:** I2
- **Reference tutorials/docs:** [Prometheus documentation](https://prometheus.io/docs/introduction/overview/), [Grafana documentation and tutorials](https://grafana.com/docs/grafana/latest/), [Grafana Loki documentation](https://grafana.com/docs/loki/latest/), [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/)
- **GitHub examples / guides:** [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus), [OpenTelemetry Demo (Astronomy Shop)](https://github.com/open-telemetry/opentelemetry-demo)
- **Expected implementation:** Deploy kube-prometheus and Loki; build RED dashboards for your services, define SLOs and multi-window burn-rate alerts routed to Slack/email, and write a runbook linked from every alert.
- **Estimated time:** 1-2 weeks · **Cost:** Free
- **What it demonstrates to recruiters:** Observability with SLOs is the clearest signal for SRE roles.

<a id="i6"></a>
### I6 - Secure CI/CD pipeline (DevSecOps) (Intermediate)

- **Skills:** Secret scanning, SAST, SCA, IaC scanning, image scanning, DAST, SBOM, signing
- **Prerequisites:** I1
- **Reference tutorials/docs:** [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks), [Gitleaks (secret scanning)](https://github.com/gitleaks/gitleaks), [Semgrep documentation](https://docs.semgrep.dev/), [Trivy documentation](https://trivy.dev/), [Checkov documentation](https://www.checkov.io/), [ZAP (Zed Attack Proxy) documentation](https://www.zaproxy.org/docs/), [Sigstore documentation (cosign, Fulcio, Rekor)](https://docs.sigstore.dev/)
- **GitHub examples / guides:** [OWASP Juice Shop](https://owasp.org/projects/juice-shop), [CI/CD Goat (deliberately vulnerable CI/CD environment)](https://github.com/cider-security-research/cicd-goat)
- **Expected implementation:** Extend I1 with Gitleaks (pre-commit + CI), Semgrep, dependency scanning, Checkov on IaC, Trivy on images, a ZAP baseline scan against a staging deployment of OWASP Juice Shop, SBOM generation and cosign signing. Fail builds on policy; publish a security report.
- **Estimated time:** 2 weeks · **Cost:** Free
- **What it demonstrates to recruiters:** Shows you understand shift-left security - required for DevSecOps and valued everywhere.

<a id="i7"></a>
### I7 - Cloud networking design (Intermediate)

- **Skills:** VPC/VNet design, subnetting, routing, NAT, private endpoints, peering/hub-spoke, DNS
- **Prerequisites:** Module 03, 10 or 11
- **Reference tutorials/docs:** [AWS Documentation](https://docs.aws.amazon.com/), [Azure Architecture Center (incl. Cloud Design Patterns)](https://learn.microsoft.com/en-us/azure/architecture/), [Computer Networks: A Systems Approach](https://book.systemsapproach.org/)
- **GitHub examples / guides:** [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules), [Azure Verified Modules (Bicep and Terraform)](https://azure.github.io/Azure-Verified-Modules/)
- **Expected implementation:** Design and build (with IaC) a hub-and-spoke or multi-VPC network with private subnets, centralised egress, private service endpoints, internal DNS and flow logs. Prove reachability rules with tests and document the CIDR plan.
- **Estimated time:** 1-2 weeks · **Cost:** Low (NAT gateways cost money - destroy quickly)
- **What it demonstrates to recruiters:** Networking depth is a frequent gap; this differentiates Cloud and SRE candidates.

<a id="i8"></a>
### I8 - Automated backups and restore testing (Intermediate)

- **Skills:** Backup scheduling, object storage lifecycle, Velero, restore drills, RPO/RTO
- **Prerequisites:** I2 or B1
- **Reference tutorials/docs:** [Velero documentation (Kubernetes backup and restore)](https://velero.io/docs/), [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html), [PostgreSQL documentation](https://www.postgresql.org/docs/current/)
- **GitHub examples / guides:** [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template)
- **Expected implementation:** Automate database dumps and file backups to object storage with lifecycle rules and encryption; back up a Kubernetes namespace with Velero; run a scheduled restore test that verifies data integrity and reports RTO/RPO.
- **Estimated time:** 1 week · **Cost:** Low
- **What it demonstrates to recruiters:** Restore testing is what real operations teams care about; few candidates show it.

<a id="i9"></a>
### I9 - Cloud Resume Challenge (Intermediate)

- **Skills:** Static hosting, DNS, HTTPS, serverless API, database, IaC, CI/CD, testing
- **Prerequisites:** B6
- **Reference tutorials/docs:** [The Cloud Resume Challenge](https://cloudresumechallenge.dev/)
- **GitHub examples / guides:** [The Cloud Resume Challenge](https://cloudresumechallenge.dev/)
- **Expected implementation:** Follow the challenge on AWS, Azure or GCP: static resume site, visitor counter API (serverless + NoSQL), IaC, CI/CD for front and back end, tests, and a blog post explaining your decisions.
- **Estimated time:** 2-4 weeks · **Cost:** Free tier (domain optional)
- **What it demonstrates to recruiters:** Widely recognised by hiring managers as proof of end-to-end cloud skills.

<a id="a1"></a>
### A1 - Multi-environment cloud infrastructure (landing zone lite) (Advanced)

- **Skills:** Account/subscription structure, IaC at scale, policy as code, CI/CD for infra, secrets
- **Prerequisites:** I3, I6
- **Reference tutorials/docs:** [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html), [Microsoft Cloud Adoption Framework for Azure](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/), [Terraform Best Practices (free e-book)](https://www.terraform-best-practices.com/), [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/)
- **GitHub examples / guides:** [Terraform Example Foundation (Google Cloud)](https://github.com/terraform-google-modules/terraform-example-foundation), [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules)
- **Expected implementation:** Create dev/stage/prod accounts or subscriptions with centralised logging, guardrail policies (SCPs/Azure Policy/OPA), shared networking, environment promotion through PRs, drift detection and documented break-glass access.
- **Estimated time:** 3-4 weeks · **Cost:** Low-moderate (destroy when idle)
- **What it demonstrates to recruiters:** Mirrors real enterprise cloud foundations - strong for senior Cloud/Platform roles.

<a id="a2"></a>
### A2 - Production-grade Kubernetes cluster (Advanced)

- **Skills:** Managed K8s (EKS/AKS/GKE) or HA k3s, Gateway API, cert-manager, autoscaling, policies, backups, upgrades
- **Prerequisites:** I2, I3
- **Reference tutorials/docs:** [Amazon EKS Best Practices Guide](https://docs.aws.amazon.com/eks/latest/best-practices/introduction.html), [AKS baseline architecture (Azure Architecture Center)](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/containers/aks/baseline-aks), [Kubernetes Security Checklist (with Pod Security Standards)](https://kubernetes.io/docs/concepts/security/security-checklist/), [Kyverno documentation and policy library](https://kyverno.io/docs/)
- **GitHub examples / guides:** [Kubernetes The Hard Way](https://github.com/kelseyhightower/kubernetes-the-hard-way), [EKS Workshop](https://www.eksworkshop.com/)
- **Expected implementation:** Provision a cluster with IaC; add Gateway API ingress, cert-manager, external-dns, node and pod autoscaling, Pod Security Standards, Kyverno policies, NetworkPolicies, Velero backups and monitoring. Perform and document a version upgrade with zero downtime.
- **Estimated time:** 3-5 weeks · **Cost:** Moderate on cloud (use spot/small nodes, tear down) or free with k3s
- **What it demonstrates to recruiters:** Demonstrates production Kubernetes ownership, the core of senior DevOps/SRE/Platform roles.

<a id="a3"></a>
### A3 - GitOps deployment platform (Advanced)

- **Skills:** Argo CD or Flux, ApplicationSets, environment promotion, progressive delivery, secrets
- **Prerequisites:** A2
- **Reference tutorials/docs:** [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/), [Flux documentation](https://fluxcd.io/flux/), [OpenGitOps principles](https://opengitops.dev/), [Argo Rollouts documentation](https://argo-rollouts.readthedocs.io/en/stable/)
- **GitHub examples / guides:** [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo), [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo)
- **Expected implementation:** Manage all cluster add-ons and apps from Git with app-of-apps/ApplicationSets, promote releases dev->prod via PRs, use sealed/external secrets, and run canary releases with Argo Rollouts gated on Prometheus metrics.
- **Estimated time:** 2-3 weeks · **Cost:** Free locally
- **What it demonstrates to recruiters:** GitOps is now a common senior requirement; shows modern delivery practice.

<a id="a4"></a>
### A4 - End-to-end DevSecOps / software supply-chain security (Advanced)

- **Skills:** SLSA provenance, SBOMs, signing and verification, admission control, runtime detection, SIEM
- **Prerequisites:** I6, A2
- **Reference tutorials/docs:** [SLSA: Supply-chain Levels for Software Artifacts](https://slsa.dev/), [Sigstore documentation (cosign, Fulcio, Rekor)](https://docs.sigstore.dev/), [CycloneDX SBOM standard](https://cyclonedx.org/), [Kyverno documentation and policy library](https://kyverno.io/docs/), [Falco documentation](https://falco.org/docs/), [Wazuh documentation (open-source SIEM/XDR)](https://documentation.wazuh.com/current/)
- **GitHub examples / guides:** [Kubernetes Goat](https://github.com/madhuakula/kubernetes-goat), [OWASP Juice Shop](https://owasp.org/projects/juice-shop)
- **Expected implementation:** Generate SLSA provenance and SBOMs in CI, sign images, enforce 'only signed images from our registry' at admission, detect suspicious runtime behaviour with Falco, forward events to Wazuh/Elastic and write detection runbooks. Attack your own cluster with Kubernetes Goat scenarios and show detections.
- **Estimated time:** 3-4 weeks · **Cost:** Free locally
- **What it demonstrates to recruiters:** Rare, highly valued portfolio piece for DevSecOps and security-minded platform roles.

<a id="a5"></a>
### A5 - Observability architecture with OpenTelemetry (Advanced)

- **Skills:** OTel Collector, traces/metrics/logs correlation, tail sampling, SLOs, dashboards-as-code
- **Prerequisites:** I5
- **Reference tutorials/docs:** [OpenTelemetry documentation](https://opentelemetry.io/docs/), [Jaeger documentation](https://www.jaegertracing.io/docs/), [Observability Engineering, 2nd Edition (free e-book offered by Honeycomb)](https://www.honeycomb.io/observability-engineering-oreilly-book), [The Art of SLOs (Google workshop materials)](https://sre.google/resources/practices-and-processes/art-of-slos/)
- **GitHub examples / guides:** [OpenTelemetry Demo (Astronomy Shop)](https://github.com/open-telemetry/opentelemetry-demo), [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus)
- **Expected implementation:** Run the OpenTelemetry Demo, route telemetry through a Collector pipeline (processing, sampling) to Prometheus, Loki and Jaeger/Tempo, define SLOs per user journey, inject failures with feature flags and document how you found root causes.
- **Estimated time:** 2-3 weeks · **Cost:** Free
- **What it demonstrates to recruiters:** Shows modern observability and debugging skill - a standout for SRE interviews.

<a id="a6"></a>
### A6 - Internal Developer Platform (Advanced)

- **Skills:** Backstage, software templates, self-service infrastructure, GitOps, golden paths
- **Prerequisites:** A2, A3
- **Reference tutorials/docs:** [Backstage documentation](https://backstage.io/docs/overview/what-is-backstage), [Crossplane documentation](https://docs.crossplane.io/latest/), [CNCF Platforms White Paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/), [Team Topologies (key concepts)](https://teamtopologies.com/key-concepts)
- **GitHub examples / guides:** [Platform Engineering on Kubernetes: companion repository (Mauricio Salatino)](https://github.com/salaboy/platforms-on-k8s)
- **Expected implementation:** Stand up Backstage with a software catalogue and a golden-path template that creates a repo, CI pipeline, Helm chart, Argo CD app, dashboard and alerts; offer self-service databases via Crossplane or Terraform modules; measure lead time before/after.
- **Estimated time:** 4-6 weeks · **Cost:** Free locally
- **What it demonstrates to recruiters:** The flagship project for Platform Engineer roles.

<a id="a7"></a>
### A7 - Highly available distributed application (Advanced)

- **Skills:** Multi-AZ design, caching, queues, database replication, retries/timeouts, load testing, chaos
- **Prerequisites:** A2, Module 18
- **Reference tutorials/docs:** [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library), [Microservice Architecture patterns (microservices.io)](https://microservices.io/patterns/), [Apache Kafka documentation](https://kafka.apache.org/documentation/), [Redis documentation](https://redis.io/docs/latest/), [Grafana k6 documentation (load testing)](https://grafana.com/docs/k6/latest/), [Chaos Mesh documentation](https://chaos-mesh.org/docs/)
- **GitHub examples / guides:** [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo)
- **Expected implementation:** Build or extend a service with Redis caching, an async queue, a replicated database, sensible timeouts/retries with jitter and circuit breaking; load-test to find limits; run chaos experiments (pod kill, latency, AZ loss) and show SLOs hold.
- **Estimated time:** 3-4 weeks · **Cost:** Free locally; moderate if multi-AZ cloud
- **What it demonstrates to recruiters:** Answers the system-design and reliability questions senior interviews focus on.

<a id="a8"></a>
### A8 - Automated incident response (Advanced)

- **Skills:** Alert routing, ChatOps, runbook automation, auto-remediation, postmortems
- **Prerequisites:** I5
- **Reference tutorials/docs:** [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide), [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/), [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template), [Post-mortems collection (Dan Luu)](https://github.com/danluu/post-mortems)
- **GitHub examples / guides:** [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template)
- **Expected implementation:** Route alerts to an on-call tool or Slack, attach runbooks, automate safe remediations (restart, scale, roll back) behind approval, run a game day, and publish a blameless postmortem with action items tracked to closure.
- **Estimated time:** 2-3 weeks · **Cost:** Free tiers
- **What it demonstrates to recruiters:** Shows operational maturity that interviewers probe with 'tell me about an incident'.

<a id="a9"></a>
### A9 - Cloud cost optimisation system (Advanced)

- **Skills:** Cost allocation, tagging policy, OpenCost, Infracost, budgets, rightsizing automation
- **Prerequisites:** I3, A2
- **Reference tutorials/docs:** [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/), [OpenCost](https://opencost.io/), [Infracost](https://www.infracost.io/docs/), [Karpenter documentation](https://karpenter.sh/docs/)
- **GitHub examples / guides:** [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler)
- **Expected implementation:** Enforce tagging with policy, collect cost per team/namespace with OpenCost and cloud billing exports, add Infracost to PRs, and automate a weekly report recommending rightsizing, idle-resource cleanup and commitment coverage.
- **Estimated time:** 2 weeks · **Cost:** Low
- **What it demonstrates to recruiters:** FinOps-aware engineers are in demand for senior Cloud/Platform roles.

<a id="a10"></a>
### A10 - Multi-cloud infrastructure with DNS failover (Advanced)

- **Skills:** Terraform across providers, identity federation, cross-cloud networking/DNS, DR
- **Prerequisites:** A1
- **Reference tutorials/docs:** [Terraform documentation](https://developer.hashicorp.com/terraform/docs), [Google Cloud Architecture Center (incl. Well-Architected Framework)](https://docs.cloud.google.com/architecture), [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html)
- **GitHub examples / guides:** [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules), [Terraform Example Foundation (Google Cloud)](https://github.com/terraform-google-modules/terraform-example-foundation)
- **Expected implementation:** Deploy the same containerised service on two clouds (e.g., AWS + GCP) from one Terraform codebase, with health-checked DNS failover, centralised logging and a documented DR test. Explain when multi-cloud is (and is not) worth the complexity.
- **Estimated time:** 3-4 weeks · **Cost:** Moderate (destroy promptly)
- **What it demonstrates to recruiters:** Demonstrates architectural judgment; most valuable for consulting and senior cloud roles.

## GitHub repositories in the catalogue

| ID | Resource | Level | Nature | Notes |
|---|---|---|---|---|
| M05-004 | [GitHub Docs](https://docs.github.com/en) | Beginner-Intermediate | Combined | GitHub flow: https://docs.github.com/en/get-started/using-github/github-flow |
| M05-005 | [GitHub Learn (incl. GitHub Skills interactive courses)](https://learn.github.com/skills) | Beginner | Practical | skills.github.com now redirects to GitHub Learn; free GitHub account required |
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Beginner-Intermediate | Combined | Free minutes for public repositories; private repos have monthly quotas. The Node 20 action runtime was removed in September 2026 - use action versions built for Node 24 |
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | Intermediate-Advanced | Practical |  |
| M06-012 | [Jenkins Zero to Hero (Abhishek Veeramalla)](https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero) | Beginner-Intermediate | Practical | Community content; check tool versions before use |
| M07-009 | [Example Voting App (Docker samples)](https://github.com/dockersamples/example-voting-app) | Beginner-Intermediate | Practical |  |
| M07-011 | [DevOps Directive Docker Course](https://github.com/sidpalas/devops-directive-docker-course) | Beginner-Intermediate | Practical |  |
| M08-005 | [Kubernetes The Hard Way](https://github.com/kelseyhightower/kubernetes-the-hard-way) | Advanced | Practical | Runs on local VMs; no cloud cost required |
| M08-017 | [Kubernetes Goat](https://github.com/madhuakula/kubernetes-goat) | Intermediate-Advanced | Practical | Run only in an isolated local cluster |
| M08-020 | [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo) | Intermediate | Practical |  |
| M08-021 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | Intermediate-Advanced | Practical | Runs on kind/minikube or any cloud cluster |
| M09-004 | [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules) | Intermediate-Advanced | Practical | GitHub organisation containing many module repositories |
| M09-007 | [Ansible for DevOps examples (Jeff Geerling)](https://github.com/geerlingguy/ansible-for-devops) | Intermediate | Practical | Companion book is paid; examples repository is free |
| M09-020 | [DevOps Directive Terraform Course](https://github.com/sidpalas/devops-directive-terraform-course) | Beginner-Intermediate | Practical | AWS usage may incur small costs |
| M13-015 | [Gitleaks (secret scanning)](https://github.com/gitleaks/gitleaks) | Beginner-Intermediate | Practical |  |
| M14-005 | [OpenTelemetry Demo (Astronomy Shop)](https://github.com/open-telemetry/opentelemetry-demo) | Intermediate-Advanced | Practical |  |
| M14-012 | [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus) | Intermediate-Advanced | Practical | Helm alternative: https://github.com/prometheus-community/helm-charts (kube-prometheus-stack) |
| M15-007 | [Post-mortems collection (Dan Luu)](https://github.com/danluu/post-mortems) | Intermediate-Advanced | Theoretical |  |
| M16-007 | [Platform Engineering on Kubernetes: companion repository (Mauricio Salatino)](https://github.com/salaboy/platforms-on-k8s) | Advanced | Practical | Companion book (Manning) is paid; the tutorials repository is free |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | Intermediate-Advanced | Theoretical |  |
| M20-004 | [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template) | Intermediate | Practical | Template unchanged since 2019 but still applicable; adapt sections to your service |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | Intermediate | Practical |  |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | Beginner-Intermediate | Practical | Challenge steps free; guidebooks are paid; cloud usage usually within free tiers |
| M24-010 | [How They SRE](https://github.com/upgundecha/howtheysre) | Intermediate-Advanced | Theoretical |  |
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | All levels | Combined | Answers are community-written; verify against official docs |
| M26-002 | [90DaysOfDevOps](https://github.com/MichaelCade/90DaysOfDevOps) | Beginner-Intermediate | Combined | Several yearly editions (2022-2024); check dates per lesson |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | Intermediate-Advanced | Theoretical | Exams are paid (see certifications guide) |
