# C18 Microsoft Azure Engineering

> Status: **draft** (syllabus only; lessons not yet written, nothing has been tested) · Version 0.1 · 2026-11-11
> Part D, Cloud engineering · Level: beginner → advanced · About 80 hours · 28 lessons in 6 modules
> First-cloud choice group: choose Azure for Microsoft-centric and Indian IT-services employers (C17 AWS is the default)

## The pitch

Your IT-services employer has just won a retail client that runs on Microsoft: Entra ID for every user, .NET
applications, SQL databases and strict governance rules. The client wants Brewbase, the coffee-chain ordering system,
on Azure. In this course you build it, starting with a subscription that has a budget, policies and least-privilege
roles, and finishing with Brewbase running zone-redundantly on App Service, Container Apps or AKS, with private access
to its databases and secrets, alerts that work, a secure score you have improved and a bill you can explain. Every
service appears when Brewbase needs it, and every module ends with something broken for you to fix.

## Who it is for

- Learners who finished C16 and are targeting Microsoft-centric employers or Indian IT services (Azure appears in 41%
  of Indian and 29% of international postings in our research)
- Windows Server and Active Directory administrators moving to cloud and DevOps roles
- .NET developers who deploy to Azure
- AWS or Google Cloud engineers adding Azure as a second cloud

## What you will be able to do

- Structure and govern subscriptions with management groups, Azure Policy, tags, locks and budgets
- Manage Entra ID identities and grant least-privilege Azure RBAC, using managed identities instead of secrets
- Build VNets with NSGs, routing, peering and Private Link with private DNS; choose the right load balancer
- Run VMs and scale sets, Storage, Key Vault, Azure SQL Database and PostgreSQL Flexible Server securely
- Deploy to App Service, Functions, Container Apps and AKS, and choose between them
- Monitor with Azure Monitor, KQL and Application Insights; improve posture with Defender for Cloud
- Explain where Azure DevOps fits and deploy without secrets using workload identity federation
- Diagnose authorization, policy, network, data-access and platform start-up failures
- Control cost and design a zone-redundant architecture with a regional DR plan

## How the course is organised

| Module | Title | Lessons | Break-the-machine lab |
|---|---|---|---|
| C18-M1 | A governed Azure foundation | L01-L05 | Authorization and policy failures (L05) |
| C18-M2 | Brewbase's network on Azure | L06-L10 | Brewbase cannot reach its database (L10) |
| C18-M3 | VMs, storage, secrets and databases | L11-L15 | Boot, storage and database access failures (L15) |
| C18-M4 | App platforms, containers and AKS | L16-L20 | Brewbase will not start on the platform (L20) |
| C18-M5 | Monitoring, security and delivery | L21-L24 | What changed, and why did nobody get alerted? (L24) |
| C18-M6 | Cost management and the Brewbase capstone | L25-L28 | Capstone game day (L28) |

## Time

About 64 hours of lessons and labs plus about 16 hours of assignments and skill validations: **about 80 hours**.
At 8 hours a week, plan for 10 weeks. The capstone (L27) needs one uninterrupted day.

## Environment you need

- Azure CLI and/or the Az PowerShell module (AzureRM is retired, DEP-64), or Azure Cloud Shell
- Bicep (bundled with Azure CLI) and VS Code with the Bicep extension
- Docker or Podman; kubectl and kubelogin for the optional AKS lab
- One Azure subscription that you control: an Azure free account (credit card required, USD 200 for 30 days plus
  12-month and always-free services), Azure for Students (USD 100, academic email, no card) or pay-as-you-go. Verify
  current terms. Microsoft Learn's free sandboxes no longer exist (DEP-69).

## Cost

- **Core labs (cloud-free):** about USD 0-5 of credit in total, using free tiers (F1 App Service, Azure SQL Database free
  offer, 12-month B-series VM and PostgreSQL hours, Container Apps and Functions grants) and deleting each resource
  group the same day.
- **Optional labs (cloud-paid):** Private Link, load balancers, AKS, the capstone and game day: about USD 15-35 in total
  if deleted the same day.
- **If forgotten:** Application Gateway v2 about USD 180-250 per month, Bastion Basic about USD 140 per month, NAT
  gateway about USD 32 per month plus data. Ranges only; verify current pricing.
- Lesson 1 creates a budget before anything billable exists. Every lab deploys into one tagged resource group and ends
  by deleting it and checking `az group list`.
- The free account's credit lasts 30 days; plan to finish the cloud-heavy modules in that window or move to
  pay-as-you-go with the budget in place.

## How to study it

1. Do M1 carefully: most Azure failures you will meet later are RBAC, policy or identity problems.
2. Use one resource group per lab and delete it the same day.
3. In troubleshooting labs, form a hypothesis from the error code before opening the portal.
4. Keep your incident notes; the game day and C18-SV2 use the same format.
5. Finish with the three skill validations; they, not lesson completion, mark the course complete.

## After this course

C13 Terraform (and Bicep comparison), C11 CI/CD (Azure Pipelines depth), C15 Kubernetes, C07 PowerShell, then C21
DevSecOps, C22 SRE, C24 Infrastructure (hybrid identity and enterprise operations) or C27 FinOps.

## Status

Draft syllabus. Lessons, labs and setup scripts will be written from `syllabus.yaml`. Nothing has been executed or
validated. `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated by
`_tools/build_curriculum.py`.
