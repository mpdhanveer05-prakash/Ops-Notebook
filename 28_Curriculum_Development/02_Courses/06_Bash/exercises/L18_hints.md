# C06-L18 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: a timestamp without % trouble</summary>

Build the file name inside the script: `stamp=$(date +%Y-%m-%dT%H%M)`. If you put `date` in `ExecStart=` directly, every `%` must be written `%%`.
</details>

<details><summary>Hint 2: deleting old archives</summary>

`find /var/backups/brewbase -name 'brewbase-*.tar.gz' -mtime +14 -print -delete`. Test it with `touch -d '20 days ago' /var/backups/brewbase/brewbase-old.tar.gz`.
</details>

<details><summary>Hint 3: which settings go where</summary>

`.timer`: `OnCalendar=*-*-* 01:15:00`, `Persistent=true`, `RandomizedDelaySec=20min`, `[Install] WantedBy=timers.target`. `.service`: `Type=oneshot`, `ExecStart=`, `TimeoutStartSec=30min`, `MemoryMax=200M`, `Nice=15`, `IOSchedulingClass=idle`, `ProtectSystem=strict`, `ReadWritePaths=/var/backups/brewbase`, and no `[Install]`.
</details>

<details><summary>Hint 4: root or not?</summary>

`tar` only needs to read `/var/lib/brewbase` and write to `/var/backups/brewbase`. If the brewbase account owns the data, `User=brewbase` with `/var/backups/brewbase` owned by brewbase is enough. Root is only justified if the data is readable only by root and you cannot change that.
</details>

<details><summary>Hint 5: the catch-up test</summary>

The stamp file appears only after the timer has fired once. Let it fire (or wait), or create it with `sudo touch /var/lib/systemd/timers/stamp-bb-backup.timer`, then: stop the timer, `touch -d '2 days ago'` the stamp, start the timer, and look at NEXT in `list-timers`. With a 20-minute random delay you may wait up to 20 minutes for the run.
</details>

<details><summary>Hint 6: the transient timer</summary>

`sudo systemd-run --on-calendar='*-*-* 12:00' --unit=bb-backup-noon /opt/brewbase-ops/bin/bb-backup`. If it is already past noon, the timer has no elapse today and fires tomorrow; choose a time later today instead.
</details>
