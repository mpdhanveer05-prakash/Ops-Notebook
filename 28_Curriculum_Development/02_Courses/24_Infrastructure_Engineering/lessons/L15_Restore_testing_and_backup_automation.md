---
id: C24-L15
title: "Restore testing and backup automation"
course: C24
module: C24-M5
lesson_number: 15
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A backup that has never been restored is an assumption, not a guarantee. Organisations routinely discover on the day of a real disaster that their backups are corrupted, incomplete, or unrestorable to the expected state. This lesson builds an automated restore verification pipeline and demonstrates the deceptive scenario: green backup jobs with restore failures — the most dangerous backup state of all.

## 2. Prerequisites

- C24-L14: Backup tools in practice
- C24-L13: Backup strategy and ransomware-resilient design

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write an automated restore verification script that restores a backup to an isolated environment and validates its content
2. Identify the gap between "backup jobs succeeded" and "backup is restorable" with concrete examples
3. Set up Veeam SureBackup or an equivalent open-source restore test framework
4. Build a backup automation pipeline that wraps backup tools, checks exit codes, enforces retention, and alerts on failure

## 4. Conceptual explanation

### The "green jobs, broken restore" problem

Backup software reports a job as successful when the backup process completed without error. This does not mean:
- The backup data is complete (file-level errors may be logged but not fail the job)
- The backup data is consistent (a mid-write snapshot may have partial writes)
- The restore process works (restore software bugs, missing dependencies, changed schema)
- The backup is restorable to the expected point in time

**Common causes of green jobs with broken restores:**

1. **pg_dump file truncation:** `pg_dump > output.sql` exits 0 even if the redirect filled the disk mid-way. The file exists; the job is green; the restore fails halfway through.
2. **VSS writer errors ignored:** Windows Backup reports success even if one or more VSS writers reported errors. The backup may be missing open database files.
3. **LVM snapshot overflow:** An LVM snapshot fills during backup (the snapshot volume was too small for the write rate). The snapshot becomes invalid; the backup is corrupt.
4. **Encrypted archive with wrong passphrase:** restic or age-encrypted archives are written successfully; a passphrase rotation makes the restore fail.
5. **Network path missing:** Backup software writes to a local staging area, then copies to a network share. The copy step fails silently; local disk fills; backup stops without alerting.

### What restore verification must check

For every backup:
1. **Archive integrity:** Does the backup file/archive pass a checksum or integrity check?
2. **Restorable:** Can the backup be restored to an isolated location without errors?
3. **Content valid:** Does the restored data contain expected content (table rows, file hashes, service starts)?
4. **Timing:** Does the restore complete within the RTO?

### Automated restore verification architecture

```
Backup schedule → Backup runs → Post-backup hook → Restore verification job
                                      ↓                       ↓
                                 Backup store        Isolated test VM
                                                            ↓
                                                    Restore content
                                                            ↓
                                                    Validation script
                                                            ↓
                                                   Pass → alert "Backup verified"
                                                   Fail → alert "RESTORE FAILED"
```

The isolated test VM (or container) must:
- Not be accessible from production networks
- Be restored to a clean state before each verify run (snapshot or fresh image)
- Have the same OS and application version as production (restore a 2026 PostgreSQL dump onto a 2024 PostgreSQL server and it may fail)

### restic restore verification script

```bash
#!/usr/bin/env bash
# /usr/local/bin/verify-restic-restore.sh
set -euo pipefail

REPO="s3:s3.amazonaws.com/brewbase-backups-eu-west-1/restic"
PASSWORD_FILE="/etc/restic/password.txt"
RESTORE_DIR="/tmp/restic-verify-$$"
SLACK_WEBHOOK="${SLACK_WEBHOOK_URL:-}"

log() { echo "[$(date -Iseconds)] $*"; }
alert_slack() {
    local status="$1" message="$2"
    if [[ -n "$SLACK_WEBHOOK" ]]; then
        curl -s -X POST "$SLACK_WEBHOOK" \
            -H 'Content-type: application/json' \
            --data "{\"text\":\":${status}: Backup verify: ${message}\"}" >/dev/null
    fi
}

cleanup() { rm -rf "$RESTORE_DIR"; }
trap cleanup EXIT

export RESTIC_REPOSITORY="$REPO"
export RESTIC_PASSWORD_FILE="$PASSWORD_FILE"

log "Step 1: Check repository integrity"
if ! restic check --read-data-subset 10% 2>&1 | tee /tmp/restic-check.log | grep -q "no errors were found"; then
    alert_slack "rotating_light" "REPO INTEGRITY FAILED — see /tmp/restic-check.log"
    exit 1
fi

log "Step 2: Get latest snapshot ID"
SNAPSHOT_ID=$(restic snapshots --last 1 --json | jq -r '.[0].id')
log "Latest snapshot: $SNAPSHOT_ID"

log "Step 3: Restore snapshot"
mkdir -p "$RESTORE_DIR"
restic restore "$SNAPSHOT_ID" --target "$RESTORE_DIR" 2>&1 | tail -5

log "Step 4: Validate restored content"

# Check /etc/hostname was restored
if [[ ! -f "$RESTORE_DIR/etc/hostname" ]]; then
    alert_slack "rotating_light" "RESTORE INCOMPLETE: /etc/hostname missing from snapshot $SNAPSHOT_ID"
    exit 1
fi

# Check PostgreSQL base backup (if present in snapshot)
if [[ -d "$RESTORE_DIR/var/lib/pgsql/base" ]]; then
    if [[ ! -f "$RESTORE_DIR/var/lib/pgsql/base/PG_VERSION" ]]; then
        alert_slack "rotating_light" "RESTORE INCOMPLETE: PG_VERSION missing from PostgreSQL base backup"
        exit 1
    fi
    PG_VERSION=$(cat "$RESTORE_DIR/var/lib/pgsql/base/PG_VERSION")
    log "PostgreSQL base backup version: $PG_VERSION"
fi

# Check minimum file count (flag if suspiciously small)
FILE_COUNT=$(find "$RESTORE_DIR" -type f | wc -l)
if [[ "$FILE_COUNT" -lt 100 ]]; then
    alert_slack "rotating_light" "RESTORE SUSPICIOUS: only $FILE_COUNT files in snapshot $SNAPSHOT_ID"
    exit 1
fi

log "Step 5: All checks passed ($FILE_COUNT files restored)"
alert_slack "white_check_mark" "Backup verified: snapshot $SNAPSHOT_ID, $FILE_COUNT files, repo integrity OK"
exit 0
```

### PostgreSQL restore verification

```bash
#!/usr/bin/env bash
# verify-pg-restore.sh — restore latest pg_dump and verify row counts

DUMP_FILE=$(ls -t /backups/pg/*.dump | head -1)
TEST_DB="brewbase_verify_$(date +%s)"
PG_HOST="${PG_HOST:-localhost}"
PG_USER="${PG_USER:-postgres}"

log() { echo "[$(date -Iseconds)] $*"; }

log "Restoring $DUMP_FILE to $TEST_DB"
createdb -U "$PG_USER" -h "$PG_HOST" "$TEST_DB"

if ! pg_restore -U "$PG_USER" -h "$PG_HOST" -d "$TEST_DB" "$DUMP_FILE" 2>&1; then
    log "RESTORE FAILED for $DUMP_FILE"
    dropdb -U "$PG_USER" -h "$PG_HOST" "$TEST_DB"
    exit 1
fi

# Validate row counts
ORDERS_COUNT=$(psql -U "$PG_USER" -h "$PG_HOST" -d "$TEST_DB" -tAc "SELECT COUNT(*) FROM orders;")
if [[ "$ORDERS_COUNT" -lt 1 ]]; then
    log "VALIDATION FAILED: orders table is empty"
    dropdb -U "$PG_USER" -h "$PG_HOST" "$TEST_DB"
    exit 1
fi

log "Verification passed: $ORDERS_COUNT order rows in restored database"
dropdb -U "$PG_USER" -h "$PG_HOST" "$TEST_DB"
exit 0
```

### Veeam SureBackup (concept)

Veeam SureBackup automatically tests VM backups by:
1. Starting the VM from backup in an isolated virtual lab (a sandboxed network, no production traffic)
2. Waiting for the VM to boot
3. Running test scripts (ping, application-level HTTP check, custom scripts)
4. Generating a report: "Backup verified" or "Backup failed verification"
5. Powering off the test VM and discarding it

Configuration requires:
- **Virtual lab:** An isolated Hyper-V or VMware environment with no route to production
- **Application group:** Which VMs to test and in what order (dependency: test database before application)
- **Test scripts:** At minimum `ping`; ideally an HTTP check of `http://[VM-IP]/health`

Veeam SureBackup is an Enterprise licence feature. The open-source equivalent is a CI/CD job that:
1. Creates a snapshot of the backup destination
2. Spins up a test container/VM
3. Restores the backup into it
4. Runs validation scripts
5. Destroys the test environment

### Backup automation: wrapping tools with alerting

```bash
#!/usr/bin/env bash
# /usr/local/bin/run-backup.sh
# Universal backup wrapper: runs a backup command, checks exit code, alerts

BACKUP_NAME="$1"  # e.g., "orders-db-daily"
shift
BACKUP_CMD=("$@")  # the actual backup command

START=$(date +%s)
LOG_FILE="/var/log/backups/${BACKUP_NAME}-$(date +%Y%m%d).log"

mkdir -p "$(dirname "$LOG_FILE")"

log() { echo "[$(date -Iseconds)] $*" | tee -a "$LOG_FILE"; }

log "Starting backup: $BACKUP_NAME"
log "Command: ${BACKUP_CMD[*]}"

if "${BACKUP_CMD[@]}" >> "$LOG_FILE" 2>&1; then
    DURATION=$(( $(date +%s) - START ))
    log "Backup completed in ${DURATION}s"
    # Send success metric to monitoring
    echo "backup_duration_seconds{job=\"$BACKUP_NAME\"} $DURATION" | \
        curl -s --data-binary @- "http://pushgateway.brewbase.local:9091/metrics/job/$BACKUP_NAME"
else
    EXIT_CODE=$?
    log "BACKUP FAILED with exit code $EXIT_CODE"
    # Alert
    curl -s -X POST "${SLACK_WEBHOOK_URL}" \
        -H 'Content-type: application/json' \
        --data "{\"text\":\":rotating_light: Backup FAILED: ${BACKUP_NAME} (exit ${EXIT_CODE}) — see ${LOG_FILE}\"}"
    exit "$EXIT_CODE"
fi
```

```bash
# Usage in cron or systemd
run-backup.sh "orders-db-daily" \
    pg_dump -U postgres -d brewbase_orders -F c -f /backups/pg/brewbase_orders_$(date +%Y%m%d).dump

run-backup.sh "app-files-daily" \
    restic -r s3:s3.amazonaws.com/brewbase-backups-eu-west-1/restic backup /var/app /etc
```

## 5. Architecture and working principles

```mermaid
graph TD
    TIMER["Systemd timer\n02:00 nightly"]
    WRAPPER["run-backup.sh wrapper\nexit code checking\nSlack alerting"]
    BACKUP["Backup tool\n(restic / pg_dump / wbadmin)"]
    STORE["Backup store\n(S3 + local)"]
    VERIFY["Restore verify job\n03:00 nightly\nisolated VM"]
    ALERT["Slack / PagerDuty\nalert channel"]

    TIMER --> WRAPPER
    WRAPPER --> BACKUP
    BACKUP --> STORE
    STORE --> VERIFY
    VERIFY -->|pass or fail| ALERT
    WRAPPER -->|exit != 0| ALERT

    style VERIFY fill:#c62828,color:#fff
    style ALERT fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The green-job disaster:** A logistics company had 400 days of "backup successful" in their monitoring dashboard. When a storage array failed, they ran the restore and discovered the last valid restore point was 14 months old. The backup software had been writing to a full disk since then — the write failed silently, the backup tool exited 0, and the monitoring only checked the exit code. The lesson: check the size and content of the output file, not just the exit code.

**The LVM snapshot that filled and went invalid:** A database team ran `lvcreate -L 5G -s` for backup snapshots on a 500 GB volume with high write rate. The 5 GB snapshot volume filled in 20 minutes; the LVM snapshot became invalid; subsequent reads returned I/O errors. The backup tool saw I/O errors, logged them, and exited 0 (non-fatal). Fix: size the snapshot volume at 20% of the source volume; monitor snapshot usage with `lvs` and alert when it exceeds 50%.

**The restore that took 10x longer than expected:** A team planned for a 2-hour RTO. They had tested restore once — 18 months ago — against a 50 GB database. The database was now 500 GB. The restore test on a weekend measured 22 hours. They had never updated their RTO based on data growth. Fix: test restore quarterly; automate the measurement and graph restore time against database size; update the RTO if restore time approaches it.

## 7. Technical demonstration

```bash
# Demonstrate "green job, broken restore" scenario

# Setup: create a pg_dump to a nearly-full filesystem (simulated)
# (In a real demo, use a small loopback device as the backup destination)

fallocate -l 100M /tmp/fake-backup-disk.img
mkfs.ext4 /tmp/fake-backup-disk.img
mkdir -p /mnt/fake-backup
mount /tmp/fake-backup-disk.img /mnt/fake-backup

# Fill the disk to 95%
dd if=/dev/urandom of=/mnt/fake-backup/filler bs=1M count=95 2>/dev/null

# Now try pg_dump — it will silently truncate
pg_dump -U postgres -d postgres > /mnt/fake-backup/backup.sql
echo "pg_dump exit code: $?"  # 0 — success

# Check if the file is complete
wc -l /mnt/fake-backup/backup.sql
tail -5 /mnt/fake-backup/backup.sql
# (last line will be incomplete — not "--\n-- PostgreSQL database dump complete\n--")

# A proper check:
if ! tail -1 /mnt/fake-backup/backup.sql | grep -q "PostgreSQL database dump complete"; then
    echo "BACKUP IS TRUNCATED"
fi
```

## 8. Hands-on lab

**Lab C24-LAB15: Build the broken-environment restore test**

Configure the "green jobs, broken restore" scenario deliberately:
1. Set up a pg_dump backup to a near-full filesystem
2. Run the backup — observe exit code 0
3. Attempt to restore — observe failure
4. Write a verification script that detects the truncated dump
5. Add the verification script as a post-backup hook in the wrapper

**Success criteria:**
- The initial restore verification fails and produces a clear error message identifying the truncated dump
- The fixed backup (to a correctly-sized destination) passes verification
- The wrapper script sends a Slack notification for both success and failure (use a test Slack webhook or log to stdout)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Checking only exit code of backup command | pg_dump, tar, robocopy return 0 on partial completion | Also check output file size, presence of completion marker, and content spot-check |
| Restore tests use production database credentials | Restore test could accidentally modify or overwrite production data | Use isolated test environment with separate credentials and no production network route |
| Restore test only verifies file count | A table with 0 rows or a corrupted index passes file count checks | Validate row counts, run application-level health check, start the service |
| Restore never timed | RTO assumption invalidated by data growth | Automate restore timing; alert if measured restore time > 50% of RTO |

## 10. Best practices

1. **Treat restore failures as P1 incidents** — a failed restore test means you have no backup for that system; escalate immediately, not on the next business day.
2. **Isolate the restore test environment completely** — a test restore that can reach production DNS, databases, or message queues may accidentally modify production data.
3. **Test the full restore path, not just the archive** — restoring the archive to disk is step 1; starting the service, running the application, and verifying data are the actual test.
4. **Keep restore verification logs for audit** — backup compliance audits often require proof that restores were tested; a log with timestamps and results satisfies this.
5. **Automate RTO measurement** — time every restore test; graph it over time; alert when measured time is within 20% of the RTO target.

## 11. Knowledge check

1. A backup tool exits with code 0 after a pg_dump. The backup is considered successful by monitoring. However, the dump may be corrupt if:
   a) The database was under load during the dump
   b) The dump was written to a filesystem that reached 100% capacity mid-way through; the write operation silently truncated the output file when no space remained, but pg_dump reported success because the error came from the OS write system call, not from the pg_dump process itself; a valid pg_dump file ends with the line `-- PostgreSQL database dump complete`; absence of that line indicates truncation
   c) The database had indexes that were rebuilding
   d) The dump ran during the maintenance window

2. Veeam SureBackup verifies a VM backup by:
   a) Checking the size of the backup file against the original VM size
   b) Starting the VM from the backup image in an isolated virtual lab (a sandboxed network with no production connectivity), waiting for the VM to boot, running test scripts (at minimum an ICMP ping; ideally an application-level HTTP health check), and reporting whether the VM started and passed all tests; this is the only way to verify that the backup is both bootable and functional
   c) Computing a checksum of the backup file and comparing it to a stored checksum
   d) Restoring individual files from the backup and comparing them to the originals

3. The "green jobs, broken restore" scenario is dangerous because:
   a) It consumes more storage than expected
   b) Monitoring shows all backup jobs as successful, giving false confidence; the team does not discover the backups are unrestorable until a real disaster occurs — typically under time pressure, when stress is highest and options are fewest; without automated restore verification, this state can persist undetected for months or years
   c) It causes the backup software to slow down over time
   d) It violates data protection regulations automatically

4. An automated restore verification script should validate, at minimum:
   a) That the backup file exists and has a non-zero size
   b) That the backup archive passes an integrity check (restic check, pg_restore dry-run, or checksum), that the archive can be fully restored to an isolated location, that the restored data contains expected content (row counts, specific files, service startup), and that the restore completes within the RTO; size and existence are necessary but not sufficient — a 1 GB truncated dump has non-zero size
   c) That the backup completed within the backup window
   d) That the backup destination has sufficient free space for the next backup

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a complete backup verification CI/CD pipeline using GitHub Actions (or any CI system). The pipeline should: trigger on a schedule (daily at 03:00), restore the latest restic snapshot to a temporary directory, run three validation checks (file count, presence of a known configuration file, and a checksum of a critical file), and post the result to Slack. The pipeline should fail and alert if any validation fails.
2. Write a PowerShell script that wraps `wbadmin start backup` and validates the backup afterward: runs the backup, checks the exit code, retrieves the latest backup set, verifies its timestamp is within the last 2 hours, checks for any VSS writer errors in the Windows Event Log (Event ID 8194), and exits non-zero with a detailed error message if any check fails.
3. Research the concept of "backup sprawl" — an estate where backups are configured inconsistently, with different tools, to different destinations, with varying retention, and monitored manually. How would you audit an estate of 200 servers for backup coverage and standardise it? What tooling would help? Write a 1-page runbook for a backup coverage audit.

## 13. Lesson summary

Backup success messages from backup software measure whether the backup process ran without error — not whether the resulting backup is restorable. The gap between these two is bridged only by automated restore verification: restoring each backup to an isolated environment, validating its content, and alerting on failure. The "green jobs, broken restore" state is the most dangerous backup state: monitoring is green, the team has false confidence, and the failure is discovered under maximum pressure. Veeam SureBackup and open-source equivalents automate this test for VM backups. A universal backup wrapper script enforces exit code checking, logging, and Slack alerting regardless of the underlying backup tool. Restore time must be measured regularly against the RTO target, as data growth invalidates old RTO calculations.

## 14. Further learning

- [Veeam SureBackup documentation](https://helpcenter.veeam.com/docs/backup/vsphere/surebackup_job.html)
- [restic check documentation](https://restic.readthedocs.io/en/latest/045_working_with_repos.html#checking-integrity-and-consistency)
- [PostgreSQL pg_restore documentation](https://www.postgresql.org/docs/current/app-pgrestore.html)
- [The 3-2-1-1-0 rule (Veeam)](https://www.veeam.com/blog/321-backup-rule.html)
