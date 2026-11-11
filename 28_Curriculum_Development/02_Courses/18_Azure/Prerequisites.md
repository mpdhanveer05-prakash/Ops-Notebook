# C18 Microsoft Azure Engineering: Prerequisites

> Status: **draft** · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in | Used in |
|---|---|---|
| Explain service models, regions/zones and shared responsibility | C16-L02, C16-L03 | M1, M6 |
| Open a cloud account safely with MFA and a budget | C16-L04 | C18-L01 |
| Bootstrap a VM with cloud-init and debug a failed boot | C16-L05, C16-L07 | C18-L11, C18-L15 |
| Plan subnets; explain NAT, stateful firewalls, peering and private endpoints | C16-L08 to C16-L10 | M2 |
| Apply a layer-by-layer reachability method | C16-L11 | C18-L10 |
| Predict access decisions with roles, policies and denies | C16-L16, C16-L18 | M1 |
| Explain managed database responsibilities and replication | C16-L14 | C18-L14 |
| Calculate availability; set RTO/RPO; explain DR strategies | C16-L21, C16-L22 | C18-L26 |
| Explain pricing dimensions and hidden costs | C16-L24 | C18-L25 |
| Explain DNS, TLS, load balancing, ports | C04 | M2 |

## Recommended prior knowledge

| Helpful to have | Taught in | Why |
|---|---|---|
| PowerShell and the Az module | C07 | Every lab has Az PowerShell equivalents |
| Linux basics (logs, services, SSH) | C02 | VM labs use Ubuntu Server 24.04 |
| Windows Server and AD concepts | C03 | Entra ID and hybrid identity context; Windows VM options |
| Container images | C12 | Container Apps, ACR and AKS labs (L18-L20) |
| Kubernetes and Helm | C15 | Optional AKS lab (L19) |
| Terraform/OpenTofu or Bicep | C13 | Stretch goals and the capstone IaC option |

C16 lesson IDs are final; other courses are cited by course ID until their syllabuses are final.

## Self-assessment (10 questions)

1. A user has a role at subscription scope. Does it apply to a resource inside a resource group in that subscription?
2. A policy denies creation of public IP addresses; the user is Owner. Can they create one?
3. What is the difference between authentication and authorisation?
4. Two subnets in different peered networks can talk. A third network is peered only with one of them. Can it reach
   the other? Why?
5. What does a private endpoint give a PaaS service, and what must DNS do for it to work?
6. Why should a workload use a managed (workload) identity instead of a stored client secret?
7. RTO is 1 hour and RPO is 15 minutes. Is a nightly backup enough? Why?
8. A health probe checks port 80 but the app listens on 8080. What will the load balancer do?
9. Which costs continue when a VM is stopped but not deallocated (or not deleted)?
10. In JSON, what is the difference between `[]` and `{}`?

### Answer key

1. Yes: role assignments are inherited down the scope hierarchy.
2. No: a deny policy applies regardless of RBAC role (unless an exemption exists).
3. Authentication proves who you are; authorisation decides what you may do.
4. No: peering is not transitive; a hub with routing (or direct peering) is needed.
5. A private IP address in your network; DNS must resolve the service's name to that private address (private DNS zone
   linked to the network).
6. No secret to leak, copy or rotate by hand; the platform issues short-lived tokens tied to the workload.
7. No: a nightly backup can lose up to 24 hours of data, far beyond a 15-minute RPO.
8. Mark the backends unhealthy and stop sending traffic (an outage).
9. Disks and public IPs always; compute too if the VM is only stopped from inside the OS and not deallocated (Azure).
10. `[]` is an array (ordered list); `{}` is an object (key-value pairs).

**Scoring.** Questions 1-9 check C16; question 10 checks basic data-format literacy (C06).
- Fewer than 6 of questions 1-9 right: complete **C16** first (at least M3, M5 and M6).
- Question 10 wrong: read the YAML/JSON primer in **C06** before starting.
- 8 or more right: start the course.

## Hardware, software and accounts

- **Computer:** any machine with a browser and terminal; 8 GB RAM is enough; Docker needs about 4 GB free for M4.
- **Software:** Azure CLI (current), Az PowerShell (optional), Bicep, VS Code, jq, Docker or Podman, Git; optional
  kubectl and kubelogin, Terraform or OpenTofu.
- **Subscription:** one Azure subscription you control. Options (verify current terms): Azure free account (USD 200
  credit for 30 days, 12-month free services if you move to pay-as-you-go within 30 days, always-free services;
  credit or debit card required); Azure for Students (USD 100, academic email, no card); pay-as-you-go. Free Microsoft
  Learn sandboxes no longer exist (DEP-69). Never use an employer's production subscription.
- **Azure DevOps:** a free organisation for L23. If Microsoft-hosted parallel jobs are not available, the lab uses a
  self-hosted agent on your machine.
- **Learners without a subscription:** every lab has a written walkthrough with expected outputs, but the skill
  validations need a subscription.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to test out |
|---|---|---|
| Manage Entra ID, RBAC, policy and locks and debug AuthorizationFailed | M1 (still do L01 for the budget) | Complete C18-LAB05 within 60 minutes without hints |
| Build hub-and-spoke VNets with Private Link and private DNS | M2 | Complete C18-LAB10 within 60 minutes |
| Run VMs, Storage, Key Vault and Azure SQL securely | M3 | Complete C18-LAB15 within 60 minutes |
| Deploy App Service, Functions and containers | L16-L18 | Complete C18-LAB20 within 60 minutes |

AWS or Google Cloud engineers adding Azure as a second cloud usually move fastest through M2-M3 and should spend their
time on M1 (Azure's scope hierarchy, Entra ID and RBAC differ most) and the troubleshooting labs. Nobody tests out of
the capstone (L27), the game day (L28) or the skill validations. Holders of a current AZ-104 typically skip L01-L03 and
L06-L07.
