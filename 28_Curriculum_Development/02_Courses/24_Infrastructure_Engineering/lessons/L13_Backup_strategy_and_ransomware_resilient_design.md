---
id: C24-L13
title: "Backup strategy and ransomware-resilient design"
course: C24
module: C24-M5
lesson_number: 13
status: draft
validated_on: null
level: advanced
type: concept
estimated_minutes: 150
---

## 1. Lesson introduction

Backups exist to restore from. The worst time to discover your backups are corrupt, incomplete, or inaccessible is after a ransomware attack or a failed disk. This lesson covers backup strategy fundamentals — RPO, RTO, the 3-2-1-1-0 rule — and the specific design decisions that make a backup regime resilient against ransomware, which is the attack class that most commonly destroys backup infrastructure alongside production data.

## 2. Prerequisites

- C24-L09: Networked storage, iSCSI, NFS, SMB and object stores
- C24-L07: Storage fundamentals and RAID

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define RPO and RTO and derive backup frequency and retention from them
2. Explain the 3-2-1-1-0 backup rule and what each number means
3. Identify the characteristics of ransomware-resilient backup storage (immutability, air gap, offline media)
4. Design a complete backup architecture for Brewbase that meets defined RPO/RTO targets

## 4. Conceptual explanation

### Recovery Point Objective (RPO)

RPO is the maximum amount of data loss a business can tolerate, measured in time. It answers: "If a failure happens right now, how old can our most recent restore point be?"

- **RPO = 0**: No data loss tolerated. Requires synchronous replication.
- **RPO = 1 hour**: At most 1 hour of transactions may be lost. Requires at least hourly backups or continuous log shipping.
- **RPO = 24 hours**: Daily backup is sufficient; losing a day's work is acceptable.

For Brewbase:
- Orders database: **RPO = 15 minutes** (losing 15 minutes of orders is a business impact, not a catastrophe)
- Product catalogue: **RPO = 24 hours** (rarely changes; daily backup sufficient)
- Server configuration: **RPO = 1 week** (changes rarely; can rebuild from playbooks if needed)

### Recovery Time Objective (RTO)

RTO is the maximum downtime a business can tolerate before the restored system must be operational. It answers: "How long can we be down?"

- **RTO = 0**: No downtime tolerated. Requires hot standby (always-on replica).
- **RTO = 4 hours**: The service must be restored within 4 hours of declaring a disaster.
- **RTO = 24 hours**: Business can tolerate one full day of outage (possible only for non-critical systems).

For Brewbase:
- Orders API: **RTO = 2 hours**
- Brewbase website: **RTO = 4 hours**
- Internal HR system: **RTO = 48 hours**

**RPO and RTO drive cost:** Achieving RPO = 0 and RTO = 0 for all systems is astronomically expensive. The goal is to right-size protection to business impact.

### Backup types

| Type | Description | Recovery scope | Storage cost |
|---|---|---|---|
| Full | Copy of all data | Complete | High (100% of data each time) |
| Incremental | Only data changed since the last backup (full or incremental) | Full + all incrementals since last full | Low |
| Differential | All data changed since the last full backup | Full + latest differential only | Medium |
| Continuous data protection (CDP) | Journal every write; restore to any point in time | Any moment in time | Highest |
| Log shipping (databases) | Copy transaction logs to standby; apply continuously | To the latest applied log | Low (logs only) |

A common scheme: weekly full + daily incremental. Recovery requires the most recent full plus all incrementals since it.

### Backup retention

Retention is how long backups are kept. Retention must satisfy:
- **Operational restore:** Enough history to recover from ransomware (which may have been encrypting data silently for days before detonation; short retention means you restore into already-encrypted data)
- **Compliance:** Some regulations require 7 years of financial data, 10 years of medical records
- **Storage budget:** More retention = more storage cost

A layered retention scheme (Grandfather-Father-Son):
- Daily backups: retained 30 days
- Weekly backups: retained 6 months
- Monthly backups: retained 2 years
- Yearly backups: retained 7 years

### The 3-2-1-1-0 rule

The classic 3-2-1 rule extended for ransomware resilience:

| Number | Meaning |
|---|---|
| **3** | At least 3 copies of data (production + 2 backups) |
| **2** | On at least 2 different media types (e.g. disk and tape, or local disk and cloud object storage) |
| **1** | At least 1 copy offsite (another DC, another region, cloud) |
| **1** | At least 1 copy offline or air-gapped (physically disconnected, immutable, or on write-once media) |
| **0** | 0 errors on verified restores (backups are only as good as their last verified restore) |

### Ransomware-resilient backup design

Modern ransomware attacks specifically target backup software and storage before detonating:
1. Gain access to backup server credentials (via AD or phishing)
2. Enumerate backup targets and schedules
3. Delete or encrypt backup repositories
4. Encrypt production data
5. Present ransom demand

**Defence layers:**

**Immutability:** An immutable backup store cannot be modified or deleted for a defined period, even by an administrator with full access to the backup software. Implementations:
- S3 Object Lock (WORM mode: Governance or Compliance)
- Veeam Hardened Repository (Linux, `immutable` flag on backups, only SSH access from backup server)
- Tape (inherently write-once after ejection)
- Azure Blob immutability policies

**Air gap:** A backup that is physically disconnected from the network cannot be reached by ransomware over the network. Options:
- Tape rotation off-site
- Cloud backup to a separate tenant/account from production (separated credentials, no cross-access)
- Network-isolated VLAN with no route from the production network, accessed only by a hardened jump host

**Separation of credentials:** The backup service account must not be a Domain Admin. Use a dedicated low-privilege account, ideally with multi-factor authentication for backup console access. Ransomware actors compromise backup systems via AD.

**Veeam Hardened Repository (example):**
- Run on a dedicated Linux server (not domain-joined)
- SSH key-only access from Veeam Backup Server only; SSH password authentication disabled
- Veeam communicates over SSH; the backup files are made immutable with the Linux `chattr +i` flag
- Even the Veeam Backup Server operator cannot delete backups from the hardened repository until the immutability period expires

```bash
# Harden a Veeam Linux repository
# 1. Disable SSH password auth
sed -i 's/#PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config
systemctl restart sshd

# 2. Dedicated low-privilege backup user (no sudo, no shell)
useradd -m -s /bin/bash veeambackup  # Veeam requires a login shell on its repo user
# Veeam will configure immutability via its own agent; do not modify backup files manually

# 3. Verify immutable flag on backup files after a backup run
lsattr /backups/veeam/BrewbaseOrders/*.vbk | head -5
# ----i-----------e-- /backups/veeam/BrewbaseOrders/BrewbaseOrders-01.vbk
```

**Backup encryption:** Encrypt backup data so a stolen tape or object storage bucket is useless without the encryption key. Store keys separately from backup data (key management service, offline HSM, or printed and in a safe).

### Detecting backup compromise

Monitor for:
- Backup jobs failing or being disabled unexpectedly
- Backup repository free space dropping suddenly (mass deletion)
- New logins to the backup console from unusual IPs or at unusual hours
- Shadow copy (VSS) deletions on Windows servers (`vssadmin delete shadows`)

```powershell
# Alert on VSS shadow copy deletions
# Check Windows Event Log for Event ID 8193 (VSS error) and 8194 (unexpected deletion)
Get-WinEvent -FilterHashtable @{LogName='Application'; Id=8194} -MaxEvents 10 |
    Select-Object TimeCreated, Message
```

## 5. Architecture and working principles

```mermaid
graph TD
    PROD["Production servers\nDC1 (10.0.1.x)"]
    PRIMARY["Primary backup\nVeeam + local disk\nbrew-backup01"]
    IMMUTABLE["Hardened repo\nLinux, immutable\nbrew-hardrepo01\n(isolated VLAN)"]
    CLOUD["Cloud object store\nS3 Object Lock\nAWS eu-west-1"]
    TAPE["Tape rotation\nMonthly off-site\n(air gap)"]

    PROD -->|"nightly full + 4h incr"| PRIMARY
    PRIMARY -->|"copy job\n24h delay"| IMMUTABLE
    PRIMARY -->|"copy job\n48h delay"| CLOUD
    CLOUD -.->|"monthly\nphysical rotation"| TAPE

    style IMMUTABLE fill:#c62828,color:#fff
    style CLOUD fill:#1565c0,color:#fff
    style TAPE fill:#4a148c,color:#fff
```

## 6. Real-world engineering examples

**The 3-day old restore:** A retailer was hit by ransomware on a Friday evening. Their backup tool had been silently failing for three days (a configuration drift had changed the backup repository path). The most recent good backup was from Tuesday. They lost Wednesday, Thursday, and Friday's orders — several thousand transactions. Fix: backup monitoring with alerting on job failure; test restores weekly.

**The backup that was also encrypted:** A law firm had a file server infected with ransomware that spread over the network. Their backup destination was a network share on the same domain — the ransomware encrypted the backup files too before detonating. Fix: backup destination on an isolated, non-domain-joined server with immutability or one-way replication.

**The 8-hour restore that took 32 hours:** A database server failed. The team had daily full backups plus hourly transaction log backups. The restore: apply full backup (4 hours), then apply 8 transaction log backups one by one (28 hours total due to serial application). Fix: more frequent full backups (every 4 hours), test the restore process and time it, automate restore playbooks.

## 7. Technical demonstration

```bash
# Verify S3 Object Lock on a backup bucket
aws s3api get-object-lock-configuration --bucket brewbase-backups-eu-west-1
# {
#     "ObjectLockConfiguration": {
#         "ObjectLockEnabled": "Enabled",
#         "Rule": {
#             "DefaultRetention": {
#                 "Mode": "GOVERNANCE",
#                 "Days": 30
#             }
#         }
#     }
# }

# Check a specific object's retention
aws s3api get-object-retention \
    --bucket brewbase-backups-eu-west-1 \
    --key "2026/11/24/orders-db-full.vbk"
# {
#     "Retention": {
#         "Mode": "GOVERNANCE",
#         "RetainUntilDate": "2026-12-24T00:00:00+00:00"
#     }
# }

# PowerShell: check VSS snapshot status
vssadmin list shadows /for=C: | Select-String "Shadow Copy"
vssadmin list providers
```

## 8. Hands-on lab

**Lab C24-LAB13: Design the Brewbase backup architecture**

This is a design and documentation lab (no live tools to run). Using the RPO/RTO table from section 4, design a complete backup architecture for Brewbase that satisfies 3-2-1-1-0.

**Deliverable:** A `backup-design.md` document containing:
- RPO and RTO for each service (orders DB, website, AD, file server, Hyper-V VMs)
- Backup type, frequency and retention for each service
- Diagram (Mermaid) showing backup data flows including immutable repository and cloud object store
- Credentials isolation plan (what account does the backup service run as? What AD groups does it have?)
- Restore runbook for the orders database (step-by-step, timed)

**Success criteria:**
- Every service has an RPO ≤ 24 hours and an RTO ≤ 48 hours
- At least one backup destination is immutable
- Backup service account is not a Domain Admin
- Restore runbook can be executed by a team member who did not design the backup system

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using Domain Admin credentials for backup software | Ransomware compromises backup software through AD lateral movement | Dedicated low-privilege backup account; MFA on backup console |
| Backup destination on same network/domain as production | Ransomware encrypts backups alongside production | Isolated VLAN, non-domain-joined repository, immutability |
| Never testing restores | Backup corruption goes undetected; restore fails under pressure | Automated restore verification after every backup (Veeam SureBackup, Druva InSync verification) |
| Short retention (7 days) | Ransomware encrypting data silently for 2 weeks means you restore into encrypted data | Minimum 30-day daily retention; 6-month weekly retention |

## 10. Best practices

1. **Test restores on a schedule, not an incident** — restore a randomly selected backup to an isolated environment weekly; automate the test and alert on failure.
2. **Separate backup credentials from production AD** — backup systems are high-value targets; keep backup service accounts out of Domain Admins and require MFA for console access.
3. **Keep one backup with a time delay** — a Veeam copy job with a 24-hour delay means ransomware that detonated today cannot immediately compromise yesterday's copy.
4. **Document and time the restore** — a restore runbook that has never been tested against a real restore will have gaps; time the restore and use it to verify RTO.
5. **Monitor backup jobs as critically as production services** — a silent backup failure is worse than no backup at all, because you discover it at the worst possible moment.

## 11. Knowledge check

1. RPO = 15 minutes for the orders database means:
   a) The database must be restored within 15 minutes of a failure
   b) At most 15 minutes of transaction data may be lost; backups or replication must capture the state of the database at least every 15 minutes; this drives the choice of hourly transaction log backups, WAL archiving, or continuous replication rather than a nightly full backup alone
   c) The backup process completes within 15 minutes
   d) Data is replicated to 15 different locations

2. The fourth "1" in the 3-2-1-1-0 rule (offline or air-gapped copy) is specifically important for ransomware resilience because:
   a) It reduces the cost of storage by using cheaper media
   b) Ransomware spreads over the network and can reach any storage that is network-accessible; an offline or air-gapped copy (tape removed from the library, object store in a separate cloud account with no cross-credential access, or a physically disconnected drive) cannot be reached over the network; even if ransomware encrypts all production data and all online backup storage, the offline copy survives
   c) It provides faster restore times for large datasets
   d) Compliance regulations require an offline copy

3. A Veeam Hardened Repository provides immutability through:
   a) Encrypting all backup files with a password
   b) Running on a dedicated Linux server (not domain-joined) where backup files are marked immutable with the Linux `chattr +i` attribute; Veeam communicates with the repository over SSH; the immutability flag prevents deletion or modification of backup files even by the Veeam Backup Server operator until the immutability period expires; SSH password authentication is disabled so only the Veeam server's SSH key can connect
   c) Storing backups on write-once optical media
   d) Replicating backups to a second Veeam server automatically

4. Grandfather-Father-Son (GFS) retention with daily/weekly/monthly/yearly tiers is preferred over flat 30-day retention because:
   a) It is simpler to configure in backup software
   b) It satisfies multiple requirements simultaneously: short-term operational recovery (daily backups for 30 days), medium-term ransomware resilience (weekly backups for 6 months — if ransomware dormancy exceeds 30 days, monthly backups still provide a clean restore point), and long-term compliance (yearly backups for 7 years); flat 30-day retention meets only the operational requirement
   c) It uses less storage than flat retention
   d) It is required by all data protection regulations

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Use the Veeam Community Edition documentation to map out a backup configuration for Brewbase: list each job type (VM backup, file backup, agent-based), schedule, retention policy, and repository target. Identify which jobs require Veeam Enterprise or Enterprise Plus licences versus Community Edition.
2. Research the Cyber Resiliency Act (EU) or NIST CSF 2.0 Recover function. What backup and recovery requirements does each framework impose on operators of "important entities"? How do they translate to RPO and RTO targets? Map Brewbase's backup design to the relevant requirements.
3. Write a PowerShell script that checks the last backup status for all Hyper-V VMs using the Hyper-V backup VSS writer event log (Event ID 1, Source: Microsoft-Windows-Backup). For each VM, output: VM name, last successful backup date, days since last backup, and a PASS/FAIL status (FAIL if > 1 day since last backup).

## 13. Lesson summary

RPO (recovery point objective) defines maximum acceptable data loss in time; RTO (recovery time objective) defines maximum acceptable downtime. The 3-2-1-1-0 rule — three copies, two media types, one offsite, one offline/immutable, zero restore errors — is the foundation of enterprise backup design. Ransomware attacks specifically target backup infrastructure; defences include immutable backup repositories (S3 Object Lock, Veeam Hardened Repository with `chattr +i`), air-gapped copies (tape off-site, isolated cloud account), time-delayed copy jobs, and separated backup credentials. Backups without tested restores are not backups — the "0" in 3-2-1-1-0 means zero errors on verified restores.

## 14. Further learning

- [Veeam Hardened Repository documentation](https://helpcenter.veeam.com/docs/backup/vsphere/hardened_repository.html)
- [Veeam 3-2-1-1-0 rule](https://www.veeam.com/blog/321-backup-rule.html)
- [NIST SP 800-34 Contingency Planning Guide](https://csrc.nist.gov/publications/detail/sp/800-34/rev-1/final)
- [AWS S3 Object Lock documentation](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
