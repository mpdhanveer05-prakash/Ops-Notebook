# Course Requirements From the Brief

> The required topics and practical items for each course, as stated in the master prompt (2026-11-11), mapped to our course IDs. Syllabus authors must cover every item listed for their course, or record why it moved to another course (topic ownership, `Curriculum_Design_Principles.md` §4).
> Prompt course numbers differ from folder numbers. This file uses folder/course IDs (`C01`-`C28`).

| Brief | Course ID |
|---|---|
| Course 1 | C01 IT Fundamentals |
| Course 2 | C02 Linux Administration |
| Course 3 | C03 Windows Server (and C07 PowerShell) |
| Course 4 | C04 Networking |
| Course 5 | C05 Python, C06 Bash, C07 PowerShell, C08 Go (YAML, JSON, regex, REST, webhooks, automation split between C05 and C06) |
| Course 6 | C09 Git |
| Course 7 | C10 DevOps Fundamentals |
| Course 8 | C11 CI/CD |
| Course 9 | C12 Docker |
| Course 10 | C13 Terraform & IaC, C14 Ansible |
| Course 11 | C15 Kubernetes |
| Course 12-16 | C16 Cloud Fundamentals, C17 AWS, C18 Azure, C19 Google Cloud, C20 Multi-Cloud |
| Course 17-24 | C21 DevSecOps, C22 SRE, C23 Platform, C24 Infrastructure, C25 Observability, C26 Distributed Systems, C27 FinOps, C28 Advanced |

## C01 Understanding Computers and Information Technology
Topics: what is a computer; how computers work; hardware fundamentals; CPU, RAM and storage; operating systems; files and filesystems; processes and threads; applications and services; client-server architecture; how applications communicate; virtualisation; software development lifecycle; introduction to enterprise IT infrastructure.
Practical: install and configure a virtual machine; explore operating system processes; understand application execution; inspect hardware and system information; build a simple client-server application.

## C02 Linux Administration from Scratch
Topics: Linux fundamentals; distributions; installation; terminal and shell; filesystem hierarchy; file operations; users and groups; permissions; processes; services; systemd; package management; disk management; memory management; networking; SSH; logs; troubleshooting; Bash scripting (introductory; depth in C06); Linux security; server administration.
Labs: create and configure Linux users; configure file permissions; install and manage packages; create systemd services; configure SSH; monitor server resources; troubleshoot failed services; automate administrative tasks.

## C03 Windows Server and PowerShell Fundamentals (PowerShell language depth in C07)
Topics: Windows Server architecture; Windows administration; PowerShell; services; Event Viewer; Active Directory; DNS; DHCP; IIS; Windows Firewall; remote administration; server hardening; automation.
Labs must use legitimate local virtual machines (evaluation media) or free available environments.

## C04 Computer Networking from Scratch
Topics: OSI model; TCP/IP; IP addressing; subnetting; IPv4; IPv6; DNS; DHCP; TCP and UDP; HTTP and HTTPS; TLS; SSH; routing; switching; firewalls; NAT; VPN; load balancing; reverse proxies; CDN; network troubleshooting; cloud networking. Include packet-level explanations and diagrams.
Labs: configure network interfaces; perform subnetting exercises; inspect DNS resolution; analyse network packets; configure firewall rules; build a small virtual network; troubleshoot connectivity failures.

## C05-C08 Programming and Scripting for DevOps
Separate courses or clearly structured modules for: Python, Bash, PowerShell, Go, YAML, JSON, regular expressions, REST APIs, webhooks, automation fundamentals. Teach programming from the perspective of DevOps and infrastructure automation. Include scripts, exercises, debugging and automation projects.
Allocation: C05 Python (incl. programmatic JSON/YAML, REST APIs, webhooks, automation fundamentals); C06 Bash (incl. regex, YAML/JSON syntax primer, jq/yq); C07 PowerShell; C08 Go.

## C09 Git and Version Control
Topics: Git fundamentals; Git architecture; GitHub; GitLab; branching; merging; rebasing; pull requests; merge conflicts; tags; releases; repository management; Git workflows; collaboration.
Project: build a complete Git-based team development workflow (P03).

## C10 Introduction to DevOps Engineering
Topics: what is DevOps; why DevOps exists; traditional IT versus DevOps; DevOps culture; CALMS framework; SDLC; continuous integration; continuous delivery; continuous deployment; infrastructure automation; collaboration; feedback loops; DevOps metrics; DORA metrics; DevOps maturity; real-world DevOps workflows. Include examples from real engineering organisations (illustrative or cited public case studies only).

## C11 CI/CD Engineering
Topics: CI/CD fundamentals; pipeline architecture; build automation; test automation; artifact management; deployment automation; pipeline variables; secrets management; pipeline security; release management; deployment strategies; pipeline optimisation; pipeline troubleshooting.
Tools: Jenkins; GitHub Actions; GitLab CI/CD; Azure DevOps; Bitbucket Pipelines; Nexus; JFrog Artifactory.
Practical projects (each must appear as a lab or project stage): (1) CI pipeline for a Node.js application; (2) CI pipeline for a .NET application; (3) React frontend pipeline; (4) complete CI/CD pipeline using Jenkins; (5) Azure DevOps pipeline; (6) environment-based deployments; (7) blue-green deployment; (8) canary deployment; (9) automated security checks; (10) production-style pipeline with rollback.

## C12 Docker and Containerization
Topics: Docker architecture; images; containers; Dockerfiles; networking; volumes; Compose; registries; optimisation; security.
Practical: containerise a Node.js application; containerise a .NET API; build a multi-container application; create Docker Compose environments; optimise Docker images; secure container images.

## C13 Infrastructure as Code (Terraform & IaC) and C14 Ansible
Topics: IaC principles; Terraform; OpenTofu; Ansible (C14); Pulumi; CloudFormation; Azure Bicep; configuration management (C14); state management; modules; variables; remote state; drift detection; policy as code (intro here, depth in C21); infrastructure testing; GitOps (concepts here, Argo CD/Flux in C15).
Practical: provision cloud infrastructure; create reusable Terraform modules; automate server configuration (C14); deploy multi-environment infrastructure; implement infrastructure validation; build a complete infrastructure automation workflow.

## C15 Kubernetes Engineering (beginner to advanced)
Topics: fundamentals; cluster architecture; control plane; worker nodes; Pods; Deployments; ReplicaSets; Services; ConfigMaps; Secrets; Namespaces; volumes; persistent storage; StatefulSets; DaemonSets; Jobs; CronJobs; Ingress; Gateway API; Helm; Kustomize; RBAC; network policies; operators; CRDs; scheduling; autoscaling; cluster networking; storage; security; observability; troubleshooting; cluster administration; managed Kubernetes; EKS; AKS; GKE.
Practical: deploying applications; configuring services; managing persistent storage; building Helm charts; implementing RBAC; deploying a monitoring stack; configuring autoscaling; implementing GitOps; troubleshooting failed workloads; building production-style Kubernetes environments.
Research current technology status before writing; flag retired/deprecated technologies and use supported alternatives.

## C16 Cloud Computing Fundamentals
Topics: cloud computing; service models; deployment models; regions and availability zones; shared responsibility; cloud networking; cloud security; scalability; high availability; disaster recovery; cloud architecture; cost management.

## C17 AWS Cloud Engineering (beginner to advanced)
IAM; EC2; S3; VPC; Route 53; RDS; Lambda; ECS; EKS; load balancers; Auto Scaling; CloudWatch; CloudTrail; Systems Manager; Organizations; security services; cloud architecture; cost optimisation.

## C18 Microsoft Azure Engineering
Azure fundamentals; Virtual Machines; Virtual Networks; Storage; Entra ID; Azure Monitor; Azure DevOps; AKS; App Services; Functions; Key Vault; Azure SQL; Application Gateway; Load Balancer; Private Link; governance; security; cost management.

## C19 Google Cloud Engineering
Google Cloud fundamentals; Compute Engine; Cloud Storage; IAM; VPC; GKE; Cloud Run; Cloud Functions (now Cloud Run functions); Cloud Build; Cloud Monitoring; Cloud Logging; BigQuery; Cloud SQL; Security Command Center; cloud architecture; cost optimisation.

## C20 Multi-Cloud and Hybrid Cloud Engineering
Multi-cloud fundamentals; hybrid infrastructure; cloud migration; cross-cloud networking; identity federation; infrastructure portability; multi-cloud operations; cloud governance; resilience; cost optimisation.
**All cloud courses:** do not teach services as disconnected definitions; use real deployment scenarios and architecture exercises.

## C21 DevSecOps Engineering
Topics: secure SDLC; SAST; DAST; SCA; container security; IaC security; secret scanning; dependency scanning; SBOM; supply-chain security; vulnerability management; OWASP; Zero Trust; IAM; compliance; security automation.
Tools: SonarQube / SonarCloud; Gitleaks; Trivy; Checkov; Semgrep; OWASP ZAP; Snyk; Falco; Vault; Kyverno; OPA / Gatekeeper.
Build a complete end-to-end DevSecOps project (P17).

## C22 Site Reliability Engineering
SRE principles; Google's SRE practices; SLIs; SLOs; SLAs; error budgets; toil reduction; monitoring; alerting; incident management; postmortems; capacity planning; reliability engineering; disaster recovery; chaos engineering; performance engineering; distributed systems (theory owned by C26); on-call operations. Include realistic production incidents and troubleshooting exercises.

## C23 Platform Engineering
Platform engineering; internal developer platforms; developer experience; platform as a product; Backstage; golden paths; self-service infrastructure; Kubernetes platforms; multi-tenancy; GitOps; platform automation; service catalogues; platform governance; developer productivity. Build an end-to-end Internal Developer Platform project (P18).

## C24 Infrastructure and Systems Engineering
Enterprise infrastructure; Windows Server; Linux administration; Active Directory; DNS; DHCP; IIS; virtualisation; VMware; Hyper-V; storage; networking; backup; disaster recovery; high availability; server hardening; infrastructure automation; enterprise operations. (Administration basics owned by C02/C03/C04; this course is the enterprise layer.)

## C25 Monitoring and Observability Engineering
Monitoring; logging; metrics; tracing; distributed tracing; OpenTelemetry; Prometheus; Grafana; Loki; Elastic Stack; OpenSearch; Jaeger; Datadog; New Relic; alerting; dashboards; observability architecture. Build practical observability environments.

## C26 Distributed Systems and Production Engineering
Distributed systems; microservices; event-driven systems; message queues; Kafka; RabbitMQ; Redis; API gateways; service meshes; Istio; Linkerd; scalability; caching; fault tolerance; high availability; performance; system design; production operations.

## C27 FinOps and Cloud Cost Engineering
Cloud financial management; cost allocation; cloud budgets; resource optimisation; reserved instances; savings plans; Kubernetes cost optimisation; cost monitoring; FinOps frameworks; cost-aware architecture.

## C28 Advanced Cloud-Native and Emerging Engineering
MLOps; AI infrastructure; AI platform engineering; LLMOps; GPU infrastructure; model deployment; model monitoring; data platform infrastructure; cloud-native security; advanced Kubernetes operations; modern platform architecture. Keep emerging topics distinct from mandatory foundational DevOps competencies.

## Projects (P01-P24) — required sections for every project (later phase)
Overview; business problem; architecture; technical requirements; learning objectives; prerequisites; tools; repository structure; implementation steps; configuration examples; testing strategy; security requirements; deployment instructions; monitoring requirements; failure scenarios; troubleshooting; final acceptance criteria; portfolio presentation guidance.
