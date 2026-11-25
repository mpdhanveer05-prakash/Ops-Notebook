---
id: C24-L14
title: "Backup tools in practice"
course: C24
module: C24-M5
lesson_number: 14
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Backup strategy decides what to protect and how often; backup tools execute the strategy. This lesson covers four tools for the Brewbase estate: restic for Linux file/directory backups with deduplication and encryption; pg_dump and WAL archiving for PostgreSQL; Windows Server Backup for Windows servers; and Hyper-V / Proxmox built-in backup mechanisms for virtual machines.

## 2. Prerequisites

- C24-L13: Backup strategy and ransomware-resilient design
- C24-L05: KVM, libvirt and Proxmox VE
- C24-L04: Hyper-V in operation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure restic to back up Linux directories to a local or remote repository with encryption and deduplication
2. Set up PostgreSQL continuous archiving (pg_dump for logical + WAL archiving for point-in-time recovery)
3. Configure Windows Server Backup (wbadmin) for scheduled full and incremental backups
4. Use Hyper-V's production checkpoint backup and Proxmox vzdump for VM-consistent backups

## 4. Conceptual explanation

### restic: deduplicated encrypted file backups

restic is a modern backup tool for Linux (and Windows/macOS) that:
- Encrypts all data with AES-256-GCM before storing (encryption key derived from a passphrase)
- Deduplicates at the chunk level (content-defined chunking) — only unique chunks are stored; identical files across hosts or time are stored once
- Supports many repository backends: local directory, SFTP, S3, Azure Blob, Backblaze B2, Rclone
- Snapshots are point-in-time, independent, and can be browsed (`restic ls`, `restic mount`)

**restic key commands:**

```bash
# Initialise a repository
restic -r /backups/restic/brewbase init
# Enter a passphrase (store securely — lose this and all backups are unrecoverable)

# Back up a directory
restic -r /backups/restic/brewbase backup /var/lib/pgsql /etc /home \
    --exclude /var/lib/pgsql/data/pg_wal \
    --tag "brewbase-orders01" \
    --hostname "brew-orders01"

# Back up to S3
export RESTIC_REPOSITORY=s3:s3.amazonaws.com/brewbase-backups-eu-west-1/restic
export RESTIC_PASSWORD_FILE=/etc/restic/password.txt
export AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE
export AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY

restic backup /etc /home --tag "daily"

# List snapshots
restic -r s3:... snapshots
# ID         Time                 Host              Tags       Paths
# a3b4c5d6   2026-11-24 02:00:00  brew-orders01     daily      /etc, /home

# Restore a specific snapshot to a target directory
restic -r s3:... restore a3b4c5d6 --target /restore/

# Prune old snapshots (keep 7 daily, 4 weekly, 12 monthly)
restic -r s3:... forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune

# Check repository integrity
restic -r s3:... check
# Using temporary cache in /tmp/restic-cache-...
# repository a1b2c3d4 opened successfully, password is correct
# [0:00] 100.00%  1 / 1 index files loaded
# no errors were found
```

**Systemd timer for nightly restic backup:**

```ini
# /etc/systemd/system/restic-backup.service
[Unit]
Description=restic backup to S3
After=network-online.target

[Service]
Type=oneshot
EnvironmentFile=/etc/restic/env
ExecStart=/usr/bin/restic backup /etc /home /var/app --tag daily
ExecStartPost=/usr/bin/restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune
```

```ini
# /etc/systemd/system/restic-backup.timer
[Unit]
Description=Run restic backup nightly

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
systemctl enable --now restic-backup.timer
systemctl list-timers restic-backup.timer
```

### PostgreSQL: logical backup (pg_dump) and WAL archiving

**pg_dump** creates a logical backup (SQL statements that recreate the database). It is consistent (the database continues accepting writes during the dump). Use it for logical recovery, schema migrations, or cross-version/cross-platform transfers.

```bash
# Dump a single database (plain SQL)
pg_dump -U postgres -d brewbase_orders -F c -f /backups/pg/brewbase_orders_$(date +%Y%m%d).dump
# -F c = custom format (compressed, selective restore)

# Dump all databases
pg_dumpall -U postgres -f /backups/pg/all_databases_$(date +%Y%m%d).sql

# Restore a custom-format dump
pg_restore -U postgres -d brewbase_orders_restored \
    -F c /backups/pg/brewbase_orders_20261124.dump \
    --verbose

# Restore only a specific table
pg_restore -U postgres -d brewbase_orders -t orders_items \
    /backups/pg/brewbase_orders_20261124.dump
```

**pg_dump limitation:** A dump at 02:00 cannot recover transactions between 02:00 and the failure. For RPO < 24 hours, WAL archiving is required.

**WAL (Write-Ahead Log) archiving for point-in-time recovery:**

```bash
# /etc/postgresql/16/main/postgresql.conf
wal_level = replica           # minimum for archiving
archive_mode = on
archive_command = 'restic -r s3:s3.amazonaws.com/brewbase-backups-eu-west-1/pgsql backup %p --tag wal && cp %p /backups/pg/wal/%f'
# %p = full path of WAL file, %f = filename only

# Base backup (starting point for PITR)
pg_basebackup -U replication -D /backups/pg/base/$(date +%Y%m%d) -Ft -z -P
# -Ft = tar format, -z = gzip, -P = progress

# Recovery to a point in time (postgresql.conf on the restored server)
recovery_target_time = '2026-11-24 14:30:00'
recovery_target_action = promote
restore_command = 'cp /backups/pg/wal/%f %p'
```

### Windows Server Backup (wbadmin)

Windows Server Backup is built into Windows Server. It supports full, incremental, and bare-metal recovery.

```powershell
# Install Windows Server Backup
Install-WindowsFeature Windows-Server-Backup

# Check available backup targets
Get-WBDisk

# Configure a scheduled backup (full backup to network location)
$policy = New-WBPolicy
$fileSpec = New-WBFileSpec -FileSpec "C:\Inetpub", "C:\Program Files\BrewbaseApp"
Add-WBFileSpec -Policy $policy -FileSpec $fileSpec

$backupLocation = New-WBBackupTarget -NetworkPath "\\brew-backup01\wserver-backups" `
    -Credential (Get-Credential -Message "Backup share credentials")
Add-WBBackupTarget -Policy $policy -Target $backupLocation

Set-WBSchedule -Policy $policy -Schedule 02:00
Set-WBPolicy -Policy $policy

# Trigger an immediate backup
Start-WBBackup -Policy $policy

# Check backup status
Get-WBBackupSet | Select-Object BackupTime, BackupSetDescription, BackupSetId |
    Sort-Object BackupTime -Descending | Select-Object -First 5

# Restore a directory from the latest backup
Start-WBFileRecovery `
    -BackupSet (Get-WBBackupSet | Sort-Object BackupTime -Descending | Select-Object -First 1) `
    -SourcePath "C:\Inetpub\wwwroot" `
    -TargetPath "C:\Restore\wwwroot" `
    -Overwrite $true
```

**wbadmin command-line equivalent:**

```powershell
# Start a one-time backup to a network path
wbadmin start backup -backuptarget:\\brew-backup01\wserver-backups `
    -include:C:\Inetpub,C:\Program Files\BrewbaseApp `
    -allcritical -quiet

# List available versions
wbadmin get versions -backuptarget:\\brew-backup01\wserver-backups

# Restore a specific file from a backup version
wbadmin start recovery -version:11/24/2026-02:00 `
    -itemtype:file `
    -items:C:\Inetpub\wwwroot\web.config `
    -recoveryTarget:C:\Restore `
    -overwrite:Always -quiet
```

### Hyper-V production checkpoint backup

Hyper-V production checkpoints use VSS (Volume Shadow Service) inside the VM to create an application-consistent snapshot. The VM is NOT paused; VSS quiesces applications (SQL Server, Exchange) before snapshotting.

```powershell
# Create a production (VSS-consistent) checkpoint
Set-VM -VMName "brew-orders01" -CheckpointType Production
Checkpoint-VM -VMName "brew-orders01" -SnapshotName "Pre-deployment-$(Get-Date -Format yyyyMMddHHmm)"

# Export VM (creates a full copy including VHDs, config, and checkpoints)
Export-VM -VMName "brew-orders01" -Path "\\brew-backup01\vm-exports"

# Windows Server Backup integration: add Hyper-V VSS component
# In Windows Server Backup policy, enable "Hyper-V" component:
Add-WBHyperVComponent -Policy $policy -VHName "brew-orders01"
```

### Proxmox vzdump

```bash
# Manual VM backup (VM ID 101, local storage, zstd compression)
vzdump 101 --storage local --compress zstd --mode snapshot

# Back up all VMs with snapshot mode (uses LVM/ZFS snapshot; guest runs during backup)
vzdump --all --storage local --compress zstd --mode snapshot

# Schedule via /etc/cron.d/vzdump (or Proxmox Web UI: Datacenter > Backup)
# Proxmox Web UI: Datacenter > Backup > Add
# Schedule: daily at 02:00, all VMs, snapshot mode, storage: backupserver, retention: 7 keep-last

# Restore a VM from vzdump archive
qmrestore /var/lib/vz/dump/vzdump-qemu-101-2026_11_24-02_00_00.vma.zst 200 \
    --storage local-lvm --unique

# LXC restore
pct restore 300 /var/lib/vz/dump/vzdump-lxc-200-2026_11_24-02_00_00.tar.zst \
    --storage local-lvm --unique
```

**Proxmox backup modes:**
- `snapshot`: uses LVM/ZFS snapshot; VM keeps running; guest FS not quiesced unless QEMU guest agent is installed
- `suspend`: VM is briefly suspended (paused) during backup; short pause
- `stop`: VM is shut down, backed up, then restarted; application-consistent; longest downtime

For application-consistent backups without stop mode, install QEMU guest agent in the VM and use snapshot mode — the agent coordinates with Proxmox to quiesce the filesystem.

## 5. Architecture and working principles

```mermaid
graph TD
    ORDERS["brew-orders01\nPostgreSQL + app files"]
    WEB["brew-web01/02\nIIS + content"]
    HV["brew-hvhost01\nHyper-V host"]
    PVE["pve01\nProxmox host"]

    RESTIC["restic nightly\nS3 eu-west-1\n(encrypted + dedup)"]
    WAL["WAL archive\nS3 eu-west-1\n(every 15 min)"]
    WSB["Windows Server Backup\n\\\\brew-backup01\\wserver"]
    VZDUMP["vzdump daily\nbackupserver"]

    ORDERS --> RESTIC
    ORDERS --> WAL
    WEB --> WSB
    HV --> WSB
    PVE --> VZDUMP

    style RESTIC fill:#34a853,color:#fff
    style WAL fill:#34a853,color:#fff
    style WSB fill:#1565c0,color:#fff
    style VZDUMP fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The pg_dump that filled the disk:** A PostgreSQL database grew to 200 GB. The nightly pg_dump to the same server's local disk failed silently when the disk filled at 180 GB — the dump was incomplete but the backup job exited 0 (pg_dump writes to stdout; the shell redirect filled the disk and the redirect failed, not pg_dump). The DBA discovered the issue when they tried to restore 3 months later. Fix: use custom format (`-F c`) with an explicit output file, monitor disk space on backup target, verify dump file size after each run.

**The restic repository that couldn't prune:** A team ran restic backups for 8 months without running `forget --prune`. The S3 bucket grew from 50 GB to 480 GB. The `forget` policy had been configured but `--prune` was not passed — forget marks old snapshots as deleted but does not remove data from the repository. Running `restic prune` reclaimed 320 GB. Fix: always pass `--prune` with `forget`, or run `forget` and `prune` as separate scheduled jobs.

**The Proxmox backup that only got the base image:** A VM had a chain of three LVM snapshots. The vzdump backup captured the base image but not the deltas. After restore, the VM was 6 months old. Fix: always clean up LVM snapshot chains before backing up; use `qemu-guest-agent` for consistent snapshot-mode backups.

## 7. Technical demonstration

```bash
# Verify restic backup health
export RESTIC_REPOSITORY=s3:s3.amazonaws.com/brewbase-backups-eu-west-1/restic
export RESTIC_PASSWORD_FILE=/etc/restic/password.txt

# List last 3 snapshots
restic snapshots --last 3

# Check for data integrity (reads and verifies all data packs)
restic check --read-data-subset 10%
# Using temporary cache in /tmp/restic-...
# loading indexes...
# checking 10.00% of pack files...
# [0:30] 100.00%  128 / 128 packs checked
# no errors were found

# PostgreSQL: check WAL archiving is active
psql -U postgres -c "SELECT pg_walfile_name(pg_current_wal_lsn()), now();"

# Verify last WAL segment was archived
ls -lt /backups/pg/wal/ | head -5
```

## 8. Hands-on lab

**Lab C24-LAB14: Configure backups for the Brewbase estate**

Configure restic backups for `brew-orders01` (application files + PostgreSQL base backup) with a nightly systemd timer, WAL archiving to a local directory, and Windows Server Backup on `brew-web01` for the IIS content. Run each backup once and verify the output.

**Success criteria:**
- `restic snapshots` lists at least one snapshot from `brew-orders01`
- `restic check` returns "no errors were found"
- PostgreSQL WAL files appear in `/backups/pg/wal/` within 5 minutes of a transaction
- `Get-WBBackupSet` lists at least one successful backup from `brew-web01`

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| restic `forget` without `--prune` | Snapshots marked deleted but data not removed; repository grows unboundedly | Always pass `--prune` with `forget` or run `restic prune` separately |
| pg_dump to same disk as database | Backup fails when disk is full; backup fills disk that application needs | Write dumps to a separate volume or network path; monitor backup target disk space |
| Proxmox snapshot mode without guest agent | VM filesystem not quiesced; backup may be inconsistent for databases | Install `qemu-guest-agent` in all VMs; verify agent status in Proxmox UI |
| Windows Server Backup with expired credentials | Backup fails silently if the network share credential has expired or the password changed | Use a service account with a non-expiring password for the backup share; monitor job status |

## 10. Best practices

1. **Store the restic passphrase separately from the repository** — use a password manager, secrets vault, or printed copy in a safe; losing the passphrase makes all backups unrecoverable.
2. **Schedule PostgreSQL base backup weekly** — WAL-only recovery from an old base backup takes exponentially longer as more WAL must be replayed; a fresh base backup weekly caps recovery time.
3. **Run `restic check` monthly** — detect repository corruption before a restore is needed.
4. **Use vzdump schedule in Proxmox Web UI rather than cron** — the UI enforces retention policies automatically and avoids conflicting backup jobs running simultaneously.
5. **Redirect backup tool output to a log file and alert on non-zero exit codes** — silent failures are the most dangerous; a 3-line wrapper script that emails or Slack-alerts on failure is worth more than any other backup feature.

## 11. Knowledge check

1. restic's deduplication works by:
   a) Compressing backup files after transfer
   b) Splitting data into variable-length chunks using a content-defined chunking algorithm; each chunk is identified by its hash (SHA-256); if a chunk with that hash already exists in the repository, it is not stored again; this means files that share content (or a file backed up daily with small changes) result in only the new chunks being stored; deduplication is global across all hosts and all snapshots in a repository
   c) Storing only the differences between consecutive backups
   d) Eliminating duplicate files by filename

2. PostgreSQL WAL archiving provides what capability beyond pg_dump?
   a) Faster restore times for large databases
   b) Point-in-time recovery (PITR) — by restoring a base backup and replaying archived WAL segments, you can recover the database to any point in time (down to the transaction level), not just the moment the last pg_dump was taken; this is what makes it possible to achieve RPO = 15 minutes for a database that is too large to dump every 15 minutes
   c) Automatic table-level compression
   d) Replication to multiple standby servers

3. Windows Server Backup's "critical volumes" option backs up:
   a) Only the C: drive
   b) All volumes required to recover the operating system: system volume (C:), boot volume, EFI system partition, and any volumes containing Active Directory database, SYSVOL, or certificate store; this option is used for bare-metal recovery (BMR) — restoring the entire server from scratch; application data volumes (D:, E:) are not included unless added explicitly
   c) All volumes on the server
   d) Only volumes with VSS writers registered

4. Proxmox vzdump `--mode snapshot` with QEMU guest agent installed provides:
   a) A paused VM backup with no data inconsistency
   b) An application-consistent backup while the VM continues running: the guest agent coordinates with Proxmox to freeze (quiesce) the filesystem before the LVM/ZFS snapshot is taken and thaw it immediately after (the freeze lasts milliseconds); the resulting backup is equivalent to a VSS snapshot on Windows — open file handles are flushed and databases are in a consistent state; without the guest agent, snapshot mode makes no consistency guarantees
   c) A full shutdown-and-restart cycle for every backup
   d) A backup that captures only the VM's memory state

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Bash script that wraps a restic backup and sends a Slack webhook notification on completion (success or failure). The notification should include: hostname, backup duration, snapshot ID (from `restic snapshots --last 1`), and total repository size (from `restic stats`). Use the `SLACK_WEBHOOK_URL` environment variable for the webhook.
2. Research Barman (Backup and Recovery Manager for PostgreSQL). How does Barman differ from manual WAL archiving with `archive_command`? What additional features does it provide (streaming replication backup, WAL streaming, catalog management, verify)? When would you choose Barman over manual WAL archiving for Brewbase?
3. Proxmox Backup Server (PBS) is a purpose-built backup appliance for Proxmox. Compare PBS to using local `vzdump` with a NFS storage target: storage efficiency (deduplication in PBS vs no dedup in vzdump), restore granularity (single-file restore from PBS vs full VM restore from vzdump), network protocol, and licensing. Write a recommendation for whether Brewbase should deploy PBS.

## 13. Lesson summary

restic provides encrypted, deduplicated Linux file backups to any S3-compatible backend; a systemd timer drives nightly runs and `forget --prune` enforces retention. PostgreSQL WAL archiving combined with periodic base backups enables point-in-time recovery to any transaction, satisfying a 15-minute RPO without dumping the entire database every 15 minutes. Windows Server Backup (`wbadmin`) handles Windows Server file and system state backups with VSS consistency. Hyper-V production checkpoints and Proxmox vzdump (with QEMU guest agent for consistency) protect VMs. In all cases: encrypt the backup data, store credentials separately, and run regular restore verification — a backup that has not been restored is an untested assumption.

## 14. Further learning

- [restic documentation](https://restic.readthedocs.io/en/latest/)
- [PostgreSQL continuous archiving and PITR](https://www.postgresql.org/docs/current/continuous-archiving.html)
- [Windows Server Backup documentation](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/wbadmin)
- [Proxmox vzdump documentation](https://pve.proxmox.com/wiki/Vzdump)
- [Proxmox Backup Server](https://pbs.proxmox.com/docs/installation.html)
