# C24 Infrastructure and Systems Engineering: Prerequisites

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

C24 starts at intermediate level. It assumes you can already administer Linux and Windows servers and reason about
networks. It does not re-teach those skills; lessons refresh them in a paragraph and link to the owning lesson.

## Required knowledge

| You should be able to... | Taught in |
|---|---|
| Administer Linux: users, permissions, systemd, packages, SSH, journald, basic LVM | C02 |
| Troubleshoot a failed Linux service from logs | C02 |
| Build Windows Server evaluation VMs and manage them remotely | C03-L02, C03-L03 |
| Deploy and administer an AD domain with DNS and DHCP, users, groups and GPOs | C03-L08 to C03-L13 |
| Host an application on IIS over HTTPS | C03-L14, C03-L15 |
| Apply Windows updates and a security baseline | C03-L18, C03-L19 |
| Subnet and route networks, configure NAT and firewalls | C04-L04 to C04-L10 |
| Explain DNS and DHCP operation and diagnose failures | C04-L12, C04-L13 |
| Configure HAProxy with health checks and explain load-balancing concepts | C04-L18, C04-L20 |
| Diagnose connectivity with a layered method | C04-L23 |

## Recommended knowledge

| Helpful to have | Taught in | If you skip it |
|---|---|---|
| PowerShell advanced functions and remoting | C07-L07, C07-L14 | Lab scripts are provided; you will adapt rather than write them |
| Ansible playbooks, roles and inventories | C14 | Patching and CIS labs provide playbooks; you will modify them |
| RTO, RPO and DR strategies | C16 | C24-L13 and L18 include refreshers |
| Git basics | C09 | Needed from C24-L21 for the source-of-truth workflow |
| Docker Compose | C12 | Needed only to run Brewbase services and optional NetBox |

## Self-assessment (10 questions)

1. A Linux service fails at boot. Which two commands show you why?
2. How do you extend an ext4 or XFS file system on an LVM logical volume after adding space to the volume group?
3. What are the five FSMO roles, and which one is the authoritative time source for a domain?
4. A Windows client gets logon errors about time. What is the allowed default clock skew for Kerberos, and how do you check time sync?
5. Where should domain members point for DNS, and why not a public resolver?
6. What is the usable host count of a /26?
7. A client can ping a server by IP but `curl https://app.brewbase.test` fails. Name three things to check, in order.
8. What does HAProxy returning 503 tell you that 502 does not?
9. What does a GPO's link order and "enforced" setting control?
10. Why is a VM snapshot or checkpoint not a backup?

### Answer key

1. `systemctl status <unit>` and `journalctl -u <unit> -b` (any equivalent such as `journalctl -xe` is acceptable).
2. `lvextend -r -L +SIZE /dev/VG/LV` (or `lvextend` then `resize2fs` for ext4 / `xfs_growfs` for XFS).
3. Schema master, domain naming master, RID master, PDC emulator, infrastructure master; the PDC emulator of the forest root domain.
4. 5 minutes by default; `w32tm /query /status` (and `/source`), comparing with the PDC emulator.
5. To domain controllers (AD-integrated DNS), because clients locate DCs through SRV records that public resolvers do not have.
6. 62.
7. Name resolution (`dig` / `Resolve-DnsName`), port reachability (firewall, `nc` / `Test-NetConnection`), then TLS (`openssl s_client`) and the application response (`curl -v`).
8. 503 means HAProxy has no healthy server in the backend; 502 means a server answered with an invalid response or closed the connection.
9. Link order sets precedence between GPOs linked to the same container (lower number wins); enforced stops lower-level containers from overriding or blocking the GPO.
10. It lives on the same storage and depends on the parent disk, so losing or corrupting the storage loses both; it is also not isolated from ransomware or administrator mistakes.

**Scoring:** if you got **fewer than 7 right**, finish the missing prerequisite first: questions 1-2 → **C02**,
3-5 and 9 → **C03 module 3-4**, 6-8 → **C04 modules 2-7**. Question 10 is covered in C24-L03 and C24-L13.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Lab host RAM | 16 GB minimum (one module's VMs at a time); 32 GB recommended (most labs concurrently) |
| Disk | 250 GB free SSD |
| CPU | x86-64 with VT-x/AMD-V and nested virtualisation (Hyper-V on Intel or AMD with Windows 11; KVM with `nested=1`). Apple-silicon Macs are not supported |
| Host OS | Windows 11 Pro/Enterprise with Hyper-V, or Ubuntu 24.04 with KVM/libvirt |
| Guest media | Rocky Linux 9 and Ubuntu 24.04 cloud images; Windows Server 2025 evaluation (180 days); Proxmox VE ISO (current release) |
| Software | restic and rest-server, PostgreSQL, keepalived, pcs/Pacemaker/Corosync, targetcli, iscsi-initiator-utils, nfs-utils, OpenSCAP and scap-security-guide, ansible-core, HAProxy, fio, qemu-img; NetBox optional (containers) |
| Accounts | VMware Hands-on Labs (free registration) for C24-LAB06. Optional for P14 only: a cloud free-tier or student account with a budget alert |
| Low-spec option | Run the Windows estate and the Linux estate on separate days; use the browser VMware lab; skip the optional WSFC stretch in C24-LAB17 |

## Skip guidance for experienced learners

| If you can already... | Consider skipping | Prove it with |
|---|---|---|
| Operate Hyper-V and KVM/Proxmox in production | M2 L04-L05 (read L06 for the licensing changes) | C24-LAB05 without hints |
| Run RAID, LVM, iSCSI and NFS in production | M3 | C24-LAB07 and C24-LAB09 |
| Run multi-site AD with Linux integration | M4 L10-L11 | C24-LAB10 |
| Build Pacemaker clusters with fencing | C24-L17 | C24-SV3 |

Do not skip **M5 (backup and restore)** or **C24-L18 (DR)**: restore evidence is the most common gap in experienced
candidates and the core of P14. Everyone should also take **C24-SV1**, the design validation.
