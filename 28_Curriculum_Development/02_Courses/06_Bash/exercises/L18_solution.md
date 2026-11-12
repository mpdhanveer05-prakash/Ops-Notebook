# C06-L18 Practical assignment: reference solution

For ubu1 (Ubuntu 24.04, systemd 255); identical on rocky1.

## Preparation

```bash
sudo install -d -o brewbase -g brewbase -m 750 /var/lib/brewbase /var/backups/brewbase
echo demo | sudo -u brewbase tee /var/lib/brewbase/orders.db >/dev/null
```

## `/opt/brewbase-ops/bin/bb-backup` (root:root 755)

```bash
#!/usr/bin/env bash
# bb-backup - archive /var/lib/brewbase and prune archives older than 14 days.
set -euo pipefail
src=${BB_DATA_DIR:-/var/lib/brewbase}
dest=${BB_BACKUP_DIR:-/var/backups/brewbase}
keep_days=${BB_KEEP_DAYS:-14}
stamp=$(date +%Y-%m-%dT%H%M)
out=$dest/brewbase-$stamp.tar.gz

tar -czf "$out.partial" -C "$(dirname "$src")" "$(basename "$src")"
mv "$out.partial" "$out"
echo "created $out ($(du -h "$out" | cut -f1))"
pruned=$(find "$dest" -name 'brewbase-*.tar.gz' -mtime +"$keep_days" -print -delete | wc -l)
echo "pruned $pruned archive(s) older than $keep_days days"
```

Writing to `.partial` and renaming means a killed run never leaves a truncated archive with a valid-looking name.

## Units

`/etc/systemd/system/bb-backup.service`:

```ini
[Unit]
Description=Brewbase data backup

[Service]
Type=oneshot
User=brewbase
ExecStart=/opt/brewbase-ops/bin/bb-backup
SyslogIdentifier=bb-backup
TimeoutStartSec=30min
MemoryMax=200M
Nice=15
IOSchedulingClass=idle
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ReadWritePaths=/var/backups/brewbase
```

`/etc/systemd/system/bb-backup.timer`:

```ini
[Unit]
Description=Nightly Brewbase data backup at 01:15

[Timer]
OnCalendar=*-*-* 01:15:00
Persistent=true
RandomizedDelaySec=20min

[Install]
WantedBy=timers.target
```

## Proof

```bash
sudo systemd-analyze verify /etc/systemd/system/bb-backup.{service,timer}   # no output
sudo systemctl daemon-reload
sudo systemctl enable --now bb-backup.timer
systemctl list-timers bb-backup.timer
sudo systemctl start bb-backup.service && journalctl -u bb-backup -n 5 --no-pager
tar -tzf "$(ls -t /var/backups/brewbase/*.tar.gz | head -n1)"
sudo -u brewbase touch -d '20 days ago' /var/backups/brewbase/brewbase-old.tar.gz
sudo systemctl start bb-backup.service; ls /var/backups/brewbase
# catch-up
sudo systemctl stop bb-backup.timer
sudo touch -d '2 days ago' /var/lib/systemd/timers/stamp-bb-backup.timer
sudo systemctl start bb-backup.timer; systemctl list-timers bb-backup.timer   # NEXT within 20 minutes
# properties
systemctl show bb-backup.timer -p Persistent -p RandomizedDelayUSec
systemctl show bb-backup.service -p MemoryMax -p Nice -p TimeoutStartUSec
# transient timer (pick a time later today)
sudo systemd-run --on-calendar='*-*-* 23:50' --unit=bb-backup-adhoc /opt/brewbase-ops/bin/bb-backup
systemctl list-timers bb-backup-adhoc.timer
```

Expected properties: `Persistent=yes`, `RandomizedDelayUSec=20min`, `MemoryMax=209715200`, `Nice=15`, `TimeoutStartUSec=30min`. `systemctl is-enabled bb-backup.service` prints `static`.

## Marking notes

- Service enabled or given an `[Install]` section: fail ("static" criterion).
- `ProtectSystem=strict` without `ReadWritePaths=` for the backup directory: the job fails with "Read-only file system"; the learner should have seen and fixed it.
- Running as root without a written justification: deduct; accept with a reason such as "the data directory is root-only by vendor design".
- The catch-up evidence must be a run started by the timer (journal shows `Starting bb-backup.service` without a manual `systemctl start` at that time). If the learner did not wait for the random delay, accept `list-timers` NEXT within 20 minutes plus a later journal entry.
