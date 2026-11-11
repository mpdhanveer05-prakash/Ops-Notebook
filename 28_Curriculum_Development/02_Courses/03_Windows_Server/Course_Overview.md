# C03 Windows Server and PowerShell Fundamentals: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml) and [`README.md`](README.md)

## The problem space

A Brewbase barista cannot log on to a till. The inventory website shows "503 Service Unavailable". A Group Policy that
should lock down shop PCs is not applying. Each of these is a Windows Server problem, and each is common in the
enterprises and IT-services companies where many DevOps and infrastructure engineers work. Windows Server provides
identity (Active Directory), name resolution and addressing (DNS, DHCP), file sharing, web hosting (IIS) and the
platform for many .NET applications. An engineer who can only click through wizards cannot automate it, and an
engineer who has never seen it cannot support the hybrid estates that cloud migrations create.

This course teaches Windows Server administration the way it is done well today: Server Core first, remote management,
PowerShell for repeatable work, least privilege, and evidence-based troubleshooting from event logs and command output.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C01 IT Fundamentals (required) | C03 owns Windows Server administration: installation, administration tools, services, storage and shares, Event Viewer, AD DS (as an administrator), Group Policy administration, DNS and DHCP server roles, IIS, Windows Defender Firewall, remote administration, updates, hardening basics | C24 Infrastructure (enterprise AD design, multi-site, HA, DR, CIS at fleet scale, fleet patching) |
| C04 Networking (recommended): DNS, DHCP, TLS, firewall concepts | | C07 PowerShell in depth (can run in parallel) |
| C07 PowerShell (recommended, parallel) | | C18 Azure (Entra ID, hybrid identity, Azure Update Manager); C14 Ansible for Windows |

Topic ownership (design principles §4) shapes the boundaries: protocol theory is refreshed from C04 lessons
(C04-L10 firewalls, L12 DNS, L13 DHCP, L14 HTTP, L15 TLS); PowerShell language depth is linked to C07 lessons
(C07-L02, L03, L14, L15, L17); storage engineering, fleet patching and CIS benchmarks are handed to C24.

## What the job market says

From the 381 postings analysed for this programme (2026-11-11):

- **Azure appears in 29.3% of international and 41.0% of Indian postings**, the first cloud for IT-services and
  Microsoft-centric employers, where Windows Server, Active Directory and hybrid identity come with the territory.
- India-specific pattern: **"DevOps Engineer" is the IT-services title**, and those postings lean on Microsoft tooling,
  Azure, Jenkins and Ansible, often on client-owned Windows estates.
- **Troubleshooting (43.8% international, 61.0% India)** and **incident response (47.1% / 55.2%)** are core skills; the
  course has a broken-environment lab in every module from module 2 and a multi-fault capstone.
- Windows Server rarely appears as a headline skill in DevOps postings, which is why the course is **optional** for most
  paths and **core only for Infrastructure** (where the research module lists AD, DNS/DHCP and Windows administration as
  mandatory) and recommended for Cloud.

The research catalogue is thin here (8 Windows/PowerShell resources, 1 hands-on; free Microsoft Learn sandboxes retired,
DEP-69), so every lab is designed by us from Microsoft's official documentation and runs on local evaluation VMs.

## What learners build

The **Brewbase Windows estate**: DC01 and DC02 (Server Core domain controllers with AD-integrated DNS and DHCP failover)
for `corp.brewbase.test`, APP01 (Desktop Experience, Windows Admin Center, IIS hosting the Brewbase web front end and the
.NET inventory API over HTTPS, a Managers SMB share) and CLIENT01 (Windows 11 with RSAT). Along the way learners produce:

- an inventory script and an HTML health report run as a scheduled task;
- a CSV-driven onboarding script for 40 shop staff with an AGDLP group design and delegated help-desk rights;
- GPOs for shop tills, passwords, firewall rules, updates and the Microsoft security baseline;
- an idempotent build script that turns a fresh VM into a domain-joined, hardened IIS server;
- a folder of incident notes from eight broken-environment labs.

## How it is taught

- **Problem first.** Every lesson opens with a support ticket or outage at Brewbase head office or a shop.
- **PowerShell first, GUI second.** Learners do each task with cmdlets, then see the console equivalent, so the course
  produces administrators who can automate. Server Core is the default installation.
- **Theory/practice balance.** Roughly 30% concept, 70% hands-on. Two lessons are concept-only (C03-L01 architecture and
  licensing, C03-L08 how AD works); every other lesson has a lab.
- **Lab tier.** `local-vm` for all labs (Windows Server evaluation VMs plus a Windows 11 evaluation client). The Brewbase
  inventory API runs directly on IIS rather than in containers.
- **Troubleshooting labs.** Fault scripts break the estate realistically (expired service-account passwords, disabled
  GPO links, deleted SRV records, app pools without folder rights, Public firewall profile) and learners diagnose from
  symptoms.
- **Diagrams.** 16 original diagrams, including the lab topology, Kerberos authentication, GPO processing order, the IIS
  request pipeline and a Windows troubleshooting order.

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| PowerShell language depth, modules, Pester, JEA, DSC, Az module | C07 |
| Protocol theory (DNS, DHCP, TLS, HTTP, firewalls) | C04 |
| Multi-site AD design, RODCs, AD forest recovery, enterprise DNS/DHCP design | C24 |
| Storage Spaces, iSCSI, failover clustering, Hyper-V Replica, backup strategy | C24 |
| Fleet patching, CIS benchmarks at scale | C24 |
| Microsoft Entra ID, hybrid identity, Azure services | C18 |
| Ansible for Windows | C14 |
| Enterprise PKI with AD Certificate Services | not yet owned (open question in the syllabus) |
| Exchange, SharePoint, SQL Server administration | not in this programme |

## Currency notes

- **Windows Server 2012/R2 retired (DEP-40b)**; extended security updates ended in October 2026. Labs use Windows Server
  2025 (2022 as fallback). Windows Server 2022 left mainstream support in October 2026.
- **Windows 10 retired (DEP-40c)**; the admin client is Windows 11.
- **WSUS deprecated (DEP-19)**: still ships and is supported, but no new development; Azure Update Manager replaces
  Automation Update Management (**DEP-65**). Hotpatching for Windows Server 2025 needs Azure Arc and a paid subscription.
- **Azure AD is Microsoft Entra ID (DEP-18)**; AzureAD and MSOnline PowerShell modules are replaced by Microsoft Graph PowerShell.
- **Free Microsoft Learn sandboxes retired (DEP-69)**: hence local evaluation VMs.
- Windows platform changes taught but not yet in the deprecation data (open question in the syllabus): NTLM deprecated in
  favour of Kerberos; WMIC and VBScript deprecated (use CIM cmdlets and PowerShell); the PowerShell 2.0 engine removed;
  SMB1 absent by default; TLS 1.0/1.1 disabled; OpenSSH Server in-box on Windows Server 2025; Windows LAPS built in.

## Status

Draft syllabus. No lessons, labs, fault scripts or diagrams exist yet and nothing has been tested.
