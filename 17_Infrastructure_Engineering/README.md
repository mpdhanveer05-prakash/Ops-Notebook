# 17 - Infrastructure & Systems Engineering

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Infrastructure engineers run the foundations: Windows and Linux servers, Active Directory, DNS/DHCP, virtualization (VMware, Hyper-V, Proxmox), storage, backup and recovery, high availability, patching and hardening - increasingly automated with Ansible/PowerShell and connected to cloud (hybrid).

## Important concepts

- Windows Server roles: AD DS, DNS, DHCP, Group Policy, IIS
- Virtualization: vSphere, Hyper-V, KVM/Proxmox; live migration
- Storage: block/file/object, SAN vs NAS, RAID, snapshots
- Backup and recovery; 3-2-1 rule; DR testing
- High availability and clustering (Pacemaker, failover clustering)
- Patch management and change control
- Server hardening (CIS Benchmarks) and configuration management
- Data-centre and hybrid networking basics

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M17-001 | [Active Directory Domain Services overview](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/get-started/virtual-dc/active-directory-domain-services-overview) | Official Documentation | Beginner-Intermediate | Theoretical | Free | Stage 2-4 | Active Directory still underpins identity in most enterprises and hybrid Entra ID environments |
| M17-002 | [Hyper-V on Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 3-4 | Microsoft's hypervisor is common in Windows-centric data centres and hybrid environments |
| M17-004 | [Proxmox VE documentation](https://pve.proxmox.com/wiki/Main_Page) | Official Documentation | Beginner-Intermediate | Practical | Freemium | Stage 3-5 | Free, popular VMware alternative ideal for home labs that mirror enterprise infrastructure |
| M17-003 | [VMware Hands-on Labs](https://labs.hol.vmware.com/HOL) | Hands-on Lab / Platform | Intermediate-Advanced | Practical | Free (registration required) | Stage 3-5 | Free access to full enterprise VMware environments that would otherwise require expensive hardware and licences |
| M17-005 | [ClusterLabs Pacemaker documentation (incl. Clusters from Scratch)](https://clusterlabs.org/projects/pacemaker/doc/) | Official Documentation | Advanced | Practical | Free | Stage 4-5 | The standard open-source Linux HA stack used under RHEL/SUSE high-availability add-ons |
| M17-006 | [Velero documentation (Kubernetes backup and restore)](https://velero.io/docs/) | Official Documentation | Intermediate-Advanced | Practical | Free | Stage 5 | The standard open-source tool for Kubernetes backup, restore and cluster migration |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | Tutorial / Guide | Beginner | Free |
| M01-009 | [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) | Video Course | Beginner | Free |
| M02-015 | [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) | Official Documentation | Beginner-Intermediate | Free |
| M02-016 | [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) | Official Documentation | Beginner-Intermediate | Free |
| M02-010 | [systemd documentation (systemd.io and man pages)](https://systemd.io/) | Official Documentation | Intermediate | Free |
| M09-006 | [Ansible documentation](https://docs.ansible.com/) | Official Documentation | Beginner-Intermediate | Free |
| M02-009 | [ArchWiki](https://wiki.archlinux.org/) | Reference / Tool | Intermediate-Advanced | Free |
| M02-011 | [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) | Official Documentation | Intermediate-Advanced | Free |
| M09-012 | [Chef Infra documentation](https://docs.chef.io/) | Official Documentation | Intermediate | Freemium |
| M09-013 | [Puppet documentation](https://help.puppet.com/) | Official Documentation | Intermediate | Freemium |
| M09-014 | [Salt Project documentation (Salt User Guide)](https://docs.saltproject.io/salt/user-guide/en/latest/index.html) | Official Documentation | Intermediate | Free |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | Standard / Framework | Intermediate | Free (registration required) |
| M24-008 | [Zerodha Tech Blog](https://zerodha.tech/blog/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |

**Coverage:** 5 theoretical · 4 practical · 10 combined; 14 official docs/standards; 4 with hands-on practice.

## Practical exercises

1. Build a home lab on Proxmox or Hyper-V with an AD domain controller, DNS and DHCP
2. Join Linux and Windows VMs to the domain and apply a Group Policy
3. Automate patching with Ansible and produce a compliance report
4. Back up and restore a VM and a Kubernetes namespace (Velero); measure RTO
5. Build a two-node Pacemaker cluster with a floating IP

## Related projects

- **B1 - Linux server administration home lab** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b1)
- **I8 - Automated backups and restore testing** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i8)
- **A8 - Automated incident response** (Advanced) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#a8)

## Career relevance

Core for Infrastructure Engineer; useful background for Cloud engineers working in hybrid/enterprise environments.

## Core vs optional

Mandatory for Infrastructure: Windows/Linux administration, AD/DNS/DHCP, virtualization, backup/DR. Optional: VMware specialisation (employer dependent), clustering depth.

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Windows Server Update Services (WSUS)** (Deprecated, 2024-09-20 (no further development)): Plan for cloud-based update management (e.g. Windows Autopatch/Intune for clients, Azure Update Manager for servers); WSUS and Configuration Manager integration keep working.
- **CentOS Linux 7 / CentOS Stream 8** (Retired, 2024-06-30): Rocky Linux or AlmaLinux (RHEL-compatible), RHEL (no-cost developer subscription), or CentOS Stream 9/10 (upstream of RHEL).
- **VMware ESXi free edition (vSphere Hypervisor)** (Changed, 2024-02-12 (removed); 2025-04-10 (8.0U3e free edition)): For home labs: free ESXi 8.0U3e (no support, feature limits), Proxmox VE or KVM/libvirt. VMUG Advantage lab licences now require a VCP certification (2026).
- **VMware Workstation Pro / Fusion Pro** (Changed, 2024-11-11): Download from the Broadcom Support Portal (free account); alternatives VirtualBox, Hyper-V, UTM.
- **Ubuntu 20.04 LTS (Focal Fossa)** (Retired, 2025-05-31): Use Ubuntu 22.04 or 24.04 LTS (cgroup v2 by default).
- **Windows Server 2012 / 2012 R2** (Retired, 2023-10-10 (ESU ended 2026-10-13)): Windows Server 2022 or 2025.
- **Windows 10** (Retired, 2025-10-14): Windows 11 (WSL2 for Linux labs) or a supported LTSC edition.
- **Amazon Linux 2 (and EKS AL2 AMIs)** (Retired, 2025-11-26 (EKS AL2 AMIs); 2026-06-30 (AL2)): Amazon Linux 2023 (dnf; no amazon-linux-extras; no EPEL) or Bottlerocket for EKS nodes.
