# C03 Windows Server and PowerShell Fundamentals

> Status: **draft** (syllabus only; no lessons written yet) · Version 0.1 · Updated 2026-11-11
> Level: beginner → intermediate · About 66 hours · 7 modules · 21 lessons · 19 labs
> Source of truth: [`syllabus.yaml`](syllabus.yaml). `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated from it.

## What this course is

Windows Server still runs identity, file services and line-of-business applications in most enterprises, and in Indian
IT services it is part of many client environments. This course teaches you to administer it properly: on **Windows
Server 2025 evaluation VMs** that cost nothing, using Server Core by default and remote tools (Windows Admin Center,
RSAT, PowerShell) instead of logging on to servers. You build a small Windows estate for Brewbase Coffee Co. with two
domain controllers, DNS, DHCP failover, Group Policy, an IIS server hosting the Brewbase .NET inventory API over HTTPS,
firewall rules, updates and a hardening baseline, and you fix it each time it breaks.

PowerShell here is "PowerShell for administrators": enough to manage servers well. The language in depth (advanced
functions, modules, Pester, remoting internals, DSC, Az) is **C07**.

## Who it is for

- Infrastructure-path learners (this is a core course for that path).
- Cloud learners who will specialise in Azure or work for Microsoft-centric employers.
- Linux-first DevOps engineers who must support Windows servers, IIS-hosted .NET apps or Active Directory.
- IT support staff moving into server administration.

## What you will be able to do

- Install and configure Windows Server 2025 (Server Core and Desktop Experience) from evaluation media.
- Manage servers remotely with Windows Admin Center, RSAT, WinRM remoting and OpenSSH.
- Administer services, scheduled tasks, disks, SMB shares and event logs, and diagnose failures from evidence.
- Deploy a two-DC Active Directory domain, manage objects at scale with PowerShell and apply Group Policy.
- Run AD-integrated DNS and DHCP with failover, and diagnose name-resolution and addressing faults.
- Host static sites and ASP.NET Core APIs on IIS with HTTPS, and fix 500.30, 502.5 and 503 errors.
- Restrict exposure with Windows Defender Firewall, apply updates, deploy Windows LAPS and a security baseline.
- Rebuild a server from nothing with an idempotent PowerShell script.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C03-M1 | Windows Server foundations and the lab estate | L01-L03 | (setup) |
| C03-M2 | PowerShell for administrators and core system administration | L04-L07 | LAB05 service will not start; LAB07 event-log investigation |
| C03-M3 | Active Directory Domain Services | L08-L11 | LAB10 logon failures; LAB11 GPO not applying |
| C03-M4 | Network infrastructure roles: DNS and DHCP | L12-L13 | LAB12 client cannot find the domain |
| C03-M5 | Web and application hosting with IIS | L14-L15 | LAB15 inventory API returns 503 |
| C03-M6 | Security and remote administration | L16-L19 | LAB16 API unreachable through the firewall |
| C03-M7 | Automation and operations | L20-L21 | LAB21 "Monday morning" multi-fault scenario |

Skill validations: C03-SV1 stand up a domain from evaluation media, C03-SV2 host and secure a .NET API on IIS,
C03-SV3 troubleshoot a broken Windows estate.

## Time

About 55 hours of lessons and labs plus about 11 hours of assignments and skill validations. At 8 hours a week, plan on
eight weeks. Lab builds take longer the first time; the rebuild scripts from C03-L02 make later rebuilds quick.

## Environment you need

- A computer with **16 GB RAM** and **120 GB free disk** (four VMs: two Server Core DCs at 2 GB, one Desktop Experience
  server at 4 GB, one Windows 11 client at 4 GB). With 8 GB RAM, run one DC, the member server and the client only.
- **Hyper-V** (Windows 11 Pro, Enterprise or Education) or **VirtualBox 7** (Windows Home, Linux, Intel macOS).
  Apple-silicon Macs cannot run x64 Windows Server VMs; use a different host.
- **Windows Server 2025 evaluation ISO** (180-day evaluation; 2022 evaluation is a fallback) and **Windows 11 Enterprise
  evaluation** (90 days), both from the Microsoft Evaluation Center.
- PowerShell 7 alongside Windows PowerShell 5.1; Windows Admin Center; RSAT on the client.
- For the IIS lessons: the Brewbase web build and inventory API, supplied with the labs.

**Cost: free.** Evaluation media only, no licence keys, no cloud subscription. Never use unlicensed keys.

## How to study it

1. Build the lab in C03-L02 carefully and keep the rebuild scripts. Checkpoint before every lab.
2. Do each task in PowerShell first, then look at the GUI equivalent, so you learn what the GUI hides.
3. Treat broken labs as incidents: write the symptom, a hypothesis, the evidence and the fix in an incident note.
4. Keep a personal runbook of the commands that solved each problem; it becomes your interview story bank.
5. Take C07 alongside or after this course if you want PowerShell depth.

## Where it fits

- **Before:** C01 (required). C04 Networking recommended (DNS, DHCP, TLS and firewall concepts are refreshed here, not re-taught). C07 recommended in parallel.
- **After:** C24 Infrastructure Engineering (enterprise design, multi-site AD, HA, DR, CIS at scale), C18 Azure, C14 Ansible for Windows.
- **Paths:** core for Infrastructure; recommended for Cloud; optional for the other paths.

## Status and honesty note

Draft syllabus. No lesson, lab, script or diagram exists yet and nothing has been tested. Versions will be recorded in
each lab when it is written.
