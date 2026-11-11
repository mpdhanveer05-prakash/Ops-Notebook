# C07 PowerShell for Automation: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml) and [`README.md`](README.md)

## The problem space

Every Windows estate and every Azure subscription ends up automated in PowerShell, often badly: scripts that print text
instead of returning objects, swallow errors and report success, store passwords in plain text, only work on the
author's machine, and use modules that were retired years ago. When those scripts run nightly against hundreds of
servers, their bugs become outages. Engineers who write PowerShell well produce tools that are discoverable, testable,
safe to run with `-WhatIf`, and portable between Windows and Linux.

PowerShell's distinctive idea is the **object pipeline**: commands pass structured .NET objects rather than text. Once
learners understand that, filtering, reporting and API work become simpler than in text-based shells. PowerShell 7 is
open source and cross-platform, so the same skills apply to Linux build agents, containers and Azure Automation.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C01 IT Fundamentals (required) | C07 owns the PowerShell language, the pipeline, providers, functions and modules, error handling, data formats, REST calls from PowerShell, SecretManagement, remoting (WinRM and SSH), JEA, scheduling, DSC concepts, the Az module, Pester, signing and execution policy | C18 Azure (Az PowerShell used throughout), C24 Infrastructure (fleet automation, patch reports), C14 Ansible (compared with DSC) |
| C03 Windows Server (recommended; can run in parallel) | | C11 CI/CD (pipelines that run Pester) |
| C06 Bash (recommended): regex, YAML syntax, cron and systemd timers | | |

Ownership boundaries: C03 teaches "PowerShell for administrators" and links here for depth (C03-L04 → C07-L02/L03,
C03-L17 → C07-L14/L15, C03-L20 → C07-L17). Regex syntax and the YAML primer belong to C06; REST in Python to C05; CI/CD and
pipeline secrets to C11; Azure services to C18; IaC (Bicep, Terraform) to C13; Ansible to C14.

## What the job market says

From the 381 postings analysed for this programme (2026-11-11):

- **Azure is named in 29.3% of international and 41.0% of Indian postings.** Azure administration and automation, and
  the AZ-104 certification that 4 Indian postings mention, rely on Az PowerShell.
- **Indian IT-services "DevOps Engineer" postings lean on Microsoft tooling, Azure, Jenkins and Ansible**, typically on
  client Windows estates where PowerShell is the automation language.
- PowerShell itself is rarely a headline keyword in DevOps postings; **Python (59.8% / 66.7%) and Bash (39.0% India)**
  are the default scripting languages. That is why C07 is **core only for the Infrastructure path**, recommended for
  Cloud and optional elsewhere, and why the course stresses transferable skills (testing, error handling, APIs, secrets)
  over syntax trivia.
- **Troubleshooting (43.8% / 61.0%)** is core everywhere: six of seven modules include a broken-script or
  broken-environment lab.

The research catalogue is almost empty for PowerShell (flagged as a **gap**), so the course is designed from Microsoft's
official PowerShell documentation, with Under The Wire and PowerShell 101 as optional practice.

## What learners build

**BrewOps**, a PowerShell module for operating the Brewbase reference application, grown lab by lab:

- `Test-BrewbaseHealth` (advanced function, pipeline input, typed output) against the orders-api `/healthz` and `/readyz` endpoints;
- an orders report that pages through the API with retries and a token from SecretStore;
- log rotation, inventory reconciliation (CSV, JSON, XML) and HTML reporting;
- a JEA endpoint that lets a help-desk group restart only Brewbase services;
- scheduled health reports on Windows (scheduled task) and Linux (systemd timer);
- a DSC configuration for the Brewbase IIS web server;
- an Azure provisioning script migrated from AzureRM to Az;
- a signed 1.0 release with Pester tests above 70% coverage, published to a private repository and tested in CI on Windows and Linux.

## How it is taught

- **Problem first.** Each lesson starts from an operational task ("find which automatic services are stopped on every
  server") or a failure ("the report is empty").
- **Build it small, then use the real tool.** Learners write their own retry loop before using `-MaximumRetryCount`,
  hand-roll a module folder before `New-ModuleManifest`, and apply configuration imperatively before using DSC.
- **Cross-platform by default.** PowerShell 7 is the main runtime; Windows PowerShell 5.1 appears where it still matters
  (DSC 1.1, some Windows-only modules). Labs state which platform they need.
- **Theory/practice balance.** Roughly 25% concept, 75% hands-on; every lesson has a lab, and assignments are checked
  by provided Pester tests.
- **Lab tiers.** `local` for modules 1-4, `local-containers` where the Brewbase orders-api is the REST target,
  `local-vm` for remoting, scheduling, DSC and signing, and one `cloud-free` Azure lab with cost box and cleanup check.
- **Diagrams.** 10 original diagrams (5.1 versus 7, pipeline flow, error flow, retry and pagination, module publishing,
  WinRM and JEA, Get-Test-Set, Az authentication, execution policy, toolkit release flow).

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Windows Server roles (AD, DNS, DHCP, IIS) as administration subjects | C03 |
| Regular-expression syntax in depth, YAML/JSON syntax primer | C06 |
| REST API design and Python clients | C05 |
| CI/CD pipeline design, pipeline secrets and OIDC | C11 |
| Bicep, ARM and Terraform | C13 |
| Ansible (including for Windows) | C14 |
| Azure services, Entra ID administration, Azure Automation runbook platform | C18 |
| Secret scanning tools and supply-chain security | C21 |
| C# binary module development | not in this programme |

## Currency notes

- **AzureRM retired (DEP-64)** on 2024-02-29; Azure Automation stopped running AzureRM runbooks in 2025. Use the Az
  module (C07-L18 migrates a legacy script).
- **Azure AD renamed Microsoft Entra ID (DEP-18)**; AzureAD and MSOnline modules are replaced by Microsoft Graph PowerShell.
- **PowerShell 7.4 LTS** reached end of support in November 2026; use the current LTS and record its version.
- **PowerShellGet v2 → PSResourceGet**: `Install-PSResource` and friends ship with current PowerShell 7 releases.
- **DSC**: DSC 1.1 remains in Windows PowerShell; PSDSC 2 works in PowerShell 7 without the LCM; **DSC v3** is a
  separate cross-platform tool. Azure Automation State Configuration is being retired in favour of Azure Machine Configuration.
- **Windows PowerShell ISE** gets no new features; use VS Code with the PowerShell extension.
- **PowerShell 2.0 engine** removed from current Windows releases.
- **Microsoft Learn free sandboxes retired (DEP-69)**: the Azure lab uses the learner's own free account.

Items without DEP ids are listed as open questions in the syllabus for the research team to verify and add.

## Status

Draft syllabus. No lessons, labs, tests or diagrams exist yet and nothing has been tested.
