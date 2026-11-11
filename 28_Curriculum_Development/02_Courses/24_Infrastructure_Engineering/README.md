# C24 Infrastructure and Systems Engineering

> Status: **draft** (syllabus only; no lessons written yet) · Version 0.1 · Updated 2026-11-11
> Level: intermediate → advanced · About 82 hours · 7 modules · 22 lessons · 20 labs
> Source of truth: [`syllabus.yaml`](syllabus.yaml). `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated from it.

## What this course is

C02, C03 and C04 teach you to administer a Linux server, a Windows server and a network. This course teaches you to
engineer an **estate**: many servers on several hypervisors, shared storage, identity across sites, backups that are
proven by restores, services that survive a node failure, a recovery plan for losing a whole site, and a fleet that is
hardened, patched and operated with discipline. You build a scaled-down enterprise estate for Brewbase Coffee Co. on your
own hardware (Hyper-V and KVM/Proxmox VE, with VMware vSphere explored in free hosted labs) and break it, on purpose, in
every module.

## Who it is for

- Infrastructure-path learners after C02, C03 and C04 (this is the path's specialisation course).
- System administrators moving from looking after servers to designing and running an estate.
- DevOps and SRE engineers in organisations with on-premises or hybrid infrastructure.
- Engineers planning a move off VMware or towards hybrid cloud.

## What you will be able to do

- Design an estate for a multi-site organisation and document the trade-offs.
- Run VMs on Hyper-V and KVM/libvirt or Proxmox VE, and compare them with vSphere, including licensing.
- Configure RAID, LVM, Storage Spaces, iSCSI and NFS, and recover from disk failures and full volumes.
- Design multi-site Active Directory, DNS and DHCP, and join Linux servers to the domain.
- Engineer 3-2-1-1-0 backups, automate restore tests and report measured RTO and RPO.
- Build keepalived and Pacemaker HA with quorum and fencing, and run a site-level DR exercise.
- Harden a mixed fleet against CIS benchmarks and patch it in rings with health checks.
- Operate the estate with change, incident and problem records, runbooks and capacity plans.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C24-M1 | The enterprise estate and the lab that models it | L01-L02 | (design and setup) |
| C24-M2 | Virtualisation platforms | L03-L06 | LAB05 KVM host will not run VMs |
| C24-M3 | Storage engineering | L07-L09 | LAB07 degraded RAID array |
| C24-M4 | Enterprise identity, network services and web farms | L10-L12 | LAB10 broken AD inter-site replication |
| C24-M5 | Backup and restore engineering | L13-L15 | LAB15 green backups that cannot be restored |
| C24-M6 | High availability and disaster recovery | L16-L18 | LAB17 split-brain cluster |
| C24-M7 | Fleet security, patching and enterprise operations | L19-L22 | LAB19 hardening broke a service; LAB22 multi-fault Monday |

Skill validations: C24-SV1 design an estate and defend it, C24-SV2 prove a restore, C24-SV3 build and break an HA
service, C24-SV4 operate a broken estate. Projects: **P14 Cloud backup automation** (owned by this course) and the
enterprise extension of **P01**.

## Time

About 67 hours of lessons and labs plus about 15 hours of assignments and skill validations. At 8-10 hours a week, plan on
nine to eleven weeks. Labs are long because estates are big; keep your lab host's rebuild scripts current.

## Environment you need

- A lab host with **16 GB RAM minimum, 32 GB recommended**, 250 GB free SSD, and CPU virtualisation with nested
  virtualisation: Windows 11 Pro/Enterprise with Hyper-V, or Ubuntu 24.04 with KVM/libvirt.
- Guests: Rocky Linux 9 and Ubuntu Server 24.04 cloud images, Windows Server 2025 evaluation (reuse your C03 estate),
  Proxmox VE (current release) nested.
- Tools: restic and rest-server, PostgreSQL, keepalived, Pacemaker/Corosync (`pcs`), targetcli, OpenSCAP with SCAP
  Security Guide, Ansible (current ansible-core), HAProxy; NetBox optional.
- A free VMware Hands-on Labs registration for the vSphere lesson.

**Cost: free.** All labs are local or browser-based. The optional off-site cloud copy in P14 is costed in the project.
With 16 GB RAM, run one module's VMs at a time.

## How to study it

1. Write down the design decision before building anything, then compare it with what happened when it broke.
2. Keep an estate notebook: inventory, diagrams, runbooks and incident notes. It becomes your portfolio.
3. Measure. Every backup, failover and recovery lab asks for a number (RTO, RPO, failed requests); record it.
4. Treat broken labs as real incidents: symptom, hypothesis, evidence, fix, prevention.
5. Do the design skill validation (C24-SV1) last; it draws on every module.

## Where it fits

- **Before:** C02 Linux, C03 Windows Server and C04 Networking (all required). C07 PowerShell, C14 Ansible and C16 Cloud Fundamentals recommended.
- **After:** C20 Multi-cloud and hybrid, C22 SRE (DR testing and game days), C25 Observability.
- **Paths:** core for Infrastructure; optional for the other paths.

## Status and honesty note

Draft syllabus. No lesson, lab, script or diagram exists yet and nothing has been tested. Versions will be pinned in each
lab when it is written.
