# C24 Infrastructure and Systems Engineering: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml) and [`README.md`](README.md)

## The problem space

Cloud adoption has not removed infrastructure; it has made it hybrid. Banks, fintechs, manufacturers, hospitals,
governments and the IT-services companies that support them still run hypervisor clusters, SANs, Active Directory forests
and backup systems, increasingly connected to one or more clouds. The hard problems there are not "how do I create a
VM" but:

- Which platform should 30 VMs run on now that VMware licensing has changed, and how do we migrate them safely?
- Our backups have been green for months. Can we actually restore the database, and how long would it take?
- What happens to logons in the shops when the head-office domain controller dies?
- How do we patch 200 servers every month without an outage, and prove we did?
- If the data centre is lost, what comes back first, where, and how fast?

Infrastructure engineers answer these with designs, automation, measurement and practice. This course teaches that
engineering layer on top of the administration skills from C02, C03 and C04.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C02 Linux Administration (required) | C24 owns hypervisors (Hyper-V, KVM/Proxmox, VMware concepts), storage engineering (RAID, LVM at scale, SAN/NAS, iSCSI, object), backup and restore engineering, enterprise AD/DNS/DHCP design, HA clustering, DR engineering for on-premises estates, fleet hardening (CIS), fleet patching and enterprise operations | C20 Multi-cloud and hybrid |
| C03 Windows Server (required) | | C22 SRE (uses C24 backups in DR drills and game days) |
| C04 Networking (required) | | C25 Observability (infrastructure monitoring tooling) |
| C07 PowerShell, C14 Ansible, C16 Cloud Fundamentals (recommended) | | P14 Cloud backup automation; enterprise extension of P01 |

Ownership boundaries (design principles §4): single-server administration and hardening stay in C02 and C03 (refreshed
via C03-L08 to L19 and C02 links); protocols and load balancing in C04 (C04-L18, L20, L25); DR concepts (RTO/RPO,
strategies) in C16; DR testing culture and postmortems in C22; Kubernetes backup with Velero in C15; Ansible in C14;
Packer images in C13; monitoring tools in C25.

## What the job market says

From the 381 postings analysed for this programme (2026-11-11):

- **Self-hosted and on-premises infrastructure still matters at Indian fintech scale**, and **"DevOps Engineer" in Indian
  IT services** leans on Azure, Microsoft tooling, Jenkins and **Ansible (22.9% of Indian postings)**, typically on
  client-owned estates.
- **Networking (69.5% India), troubleshooting (43.8% / 61.0%) and incident response (47.1% / 55.2%)** are core skills
  in every path; this course practises them at estate scale with a broken-environment lab in every module from module 2.
- **Senior roles own DR, SLOs and cost** (India senior band: designs platforms, owns SLOs/DR/cost, leads migrations),
  so most of C24's outcomes are pitched at senior competency.
- **Azure (29.3% / 41.0%)** dominates Microsoft-centric hybrid estates, which is why Windows, AD, Azure Arc-based
  patching and hybrid DNS appear throughout.
- Infrastructure resources in the research catalogue are theory-heavy (30 matches, 4 hands-on), so every lab is designed
  by us and runs locally.

## What learners build

The **Brewbase estate**: a head office, a primary data centre, a secondary site and shops, modelled on one lab host.

- Lab networks (management, servers, storage, DMZ) and VMs rebuilt from cloud images and a source-of-truth inventory.
- Hyper-V and KVM/Proxmox VE hosts; a vSphere migration plan.
- RAID and LVM storage, Storage Spaces, an iSCSI and NFS storage server with multipath clients.
- A two-site AD with an RODC for shops, Linux servers joined with SSSD, and an IIS web farm behind HAProxy.
- A backup system with an append-only restic repository, PostgreSQL WAL archiving, DC system-state backups, VM backups
  and an **automated restore test that reports measured RTO and RPO** (the core of P14).
- A keepalived load-balancer pair, a Pacemaker cluster with a quorum device and fencing, and a full DR exercise.
- CIS compliance reports before and after remediation, a ring-based patch playbook, and operations records (changes,
  incidents, problems, runbooks).

## How it is taught

- **Problem first.** Lessons open with an operational problem at Brewbase (a degraded array, stale passwords in a
  region, green backups that do not restore).
- **Build it small, then use the real tool.** Learners fail a RAID member by hand before trusting monitoring, run a
  restore manually before automating the test, and move a floating IP by hand before letting keepalived do it.
- **Design and measurement.** Design lessons produce written decisions; HA, backup and DR labs produce numbers (failover
  time, failed requests, RTO, RPO).
- **Theory/practice balance.** About 30% concept and design, 70% hands-on. Two lessons are concept-only (C24-L01
  landscape, C24-L03 hypervisor internals).
- **Lab tiers.** `local-vm` throughout, plus `browser` for VMware Hands-on Labs. No paid cloud; P14's off-site copy is optional.
- **Brewbase.** The orders-api, inventory-api, worker and PostgreSQL are the workloads that the HA, backup, patching and
  DR labs protect.
- **Diagrams.** 20 original diagrams (estate layers, site topology, hypervisor architectures, RAID levels, SAN/NAS,
  AD replication, tiered administration, 3-2-1-1-0, restore pipeline, VIP failover, Pacemaker, DR sequence, CIS loop,
  patch rings, provisioning pipeline, change/incident/problem flow).

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Linux and Windows single-server administration | C02, C03 |
| Protocols, load-balancer configuration basics, VPNs | C04 |
| PowerShell language, Ansible language and roles in depth | C07, C14 |
| Packer image building, Terraform | C13 |
| Kubernetes, including Velero hands-on | C15 |
| Cloud DR services and cloud object storage implementations | C16-C19 |
| Database internals and distributed replication theory | C26 |
| Vulnerability management programme, policy as code, SIEM | C21 |
| Monitoring stack implementation | C25 |
| Postmortem practice, game days, on-call design | C22 |
| Physical data-centre build (cabling, power engineering), Fibre Channel hands-on, VMware certification content | not in this programme (concepts only) |

## Currency notes

- **VMware (DEP-28a, DEP-28b):** free ESXi was removed in 2024 and returned with 8.0U3e with feature limits;
  Workstation and Fusion Pro are free downloads via the Broadcom portal; vSphere is sold as subscription bundles. Labs use
  Hyper-V, KVM and Proxmox VE, with the free VMware Hands-on Labs for vSphere.
- **WSUS deprecated (DEP-19)** but still shipping; **Azure Update Manager** replaces Automation Update Management
  (**DEP-65**); hotpatching for Windows Server 2025 requires Azure Arc and a subscription.
- **Windows Server 2012/R2 retired (DEP-40b)**; use 2025 (or 2022). **CentOS 7/Stream 8 (DEP-20)** and **Ubuntu 20.04
  (DEP-40a)** retired; use Rocky Linux 9 and Ubuntu 24.04.
- **MinIO community edition archived (DEP-55):** evaluate maintenance status before choosing a self-hosted S3-compatible store.
- **Configuration-management landscape:** Puppet open-source builds changed and the OpenVox fork exists (**DEP-31**);
  Salt package repositories moved (**DEP-77**); AWX release model changed (**DEP-76**).
- **Azure AD is Microsoft Entra ID (DEP-18)** for hybrid identity.

## Status

Draft syllabus. No lessons, labs, fault scripts or diagrams exist yet and nothing has been tested.
