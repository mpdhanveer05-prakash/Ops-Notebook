# Career Learning Paths

> Seven role-specific roadmaps from zero to job-ready · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## What is common to all seven careers

Linux and Bash, networking (TCP/IP, DNS, HTTP/TLS), Python scripting, Git, at least one CI/CD tool, containers, one cloud provider, infrastructure as code basics, monitoring fundamentals, security hygiene (IAM, secrets) and incident basics. Stages 1-2 are shared by every path.

## Core competencies vs optional specialisations

You do **not** need every cloud or every tool before applying. Master one cloud, one CI system, Docker + Kubernetes, Terraform and Prometheus/Grafana; add specialisations (service mesh, second cloud, operators, SIEM, FinOps) only when your target role asks for them.

| Career | Core (mandatory) | Optional / specialisation | Roadmap |
|---|---|---|---|
| DevOps Engineer | Linux, Bash, Python, Git, one CI tool (GitHub Actions/GitLab CI/Jenkins/Azure DevOps), Docker, Kubernetes, Terraform, Ansible, one cloud (AWS or Azure), Prometheus/Grafana. | Second cloud, Go, service mesh, Argo Rollouts, Nexus/Artifactory administration, Pulumi. | [DevOps_Engineer_Path.md](DevOps_Engineer_Path.md) |
| Site Reliability Engineer | Linux internals and troubleshooting, networking, Python or Go, Kubernetes, observability (Prometheus/Grafana/OpenTelemetry), SLOs, incident management, distributed systems and system design. | Chaos engineering tooling, eBPF/performance engineering, service mesh, specific databases/queues. | [SRE_Path.md](SRE_Path.md) |
| Platform Engineer | Kubernetes (deep), Terraform/IaC, GitOps (Argo CD/Flux), CI/CD templating, Go or Python, observability, policy as code, developer-experience and product thinking. | Backstage plugin development (TypeScript), Crossplane, operators, service mesh, multi-cluster management. | [Platform_Engineering_Path.md](Platform_Engineering_Path.md) |
| Cloud Engineer | One cloud in depth (AWS or Azure; GCP where relevant), IAM, VPC/VNet networking, compute and storage services, Terraform or native IaC, Linux, monitoring, security and cost basics. | Second cloud, Kubernetes depth, migration tooling, FinOps certification, specialised networking. | [Cloud_Engineering_Path.md](Cloud_Engineering_Path.md) |
| DevSecOps Engineer | DevOps foundations (CI/CD, containers, Kubernetes, IaC, a cloud) plus OWASP Top 10, SAST/DAST/SCA, secrets management, IAM, container/IaC scanning, policy as code, SBOM/signing, logging/SIEM basics. | Penetration testing depth, threat-intel/SOC skills, compliance auditing, specific commercial tools (Snyk, Prisma, Wiz). | [DevSecOps_Path.md](DevSecOps_Path.md) |
| Infrastructure Engineer | Linux and Windows Server administration, PowerShell and Bash, networking, Active Directory, virtualization (VMware/Hyper-V/Proxmox), backup and recovery, monitoring, Ansible, one cloud for hybrid scenarios. | Kubernetes, Terraform, clustering depth, storage-vendor specialisation, VMware certifications. | [Infrastructure_Engineering_Path.md](Infrastructure_Engineering_Path.md) |
| Cloud DevOps Engineer | One cloud in depth, cloud-native CI/CD (GitHub Actions/Azure DevOps/GitLab), Terraform, Docker, managed Kubernetes (EKS/AKS/GKE), cloud networking/IAM, monitoring, cost awareness. | Second cloud, GitOps depth, service mesh, serverless frameworks, FinOps. | [Cloud_DevOps_Path.md](Cloud_DevOps_Path.md) |

## Expectations by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.
