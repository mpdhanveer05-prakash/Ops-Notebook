# C06-L17 Practical assignment: reference solution

Written for ubu1 (Ubuntu 24.04). On Rocky 9 everything is the same except the cron unit name (`crond`).

## The scripts

`/opt/brewbase-ops/bin/bb-disk-report` (root:root 755):

```bash
#!/usr/bin/env bash
# bb-disk-report - the five largest entries under the Brewbase log directory.
set -euo pipefail
dir=${BB_LOG_DIR:-/var/log/brewbase}
echo "bb-disk-report $(date +%F) for $dir (KiB)"
[[ -d $dir ]] || { echo "no such directory: $dir" >&2; exit 1; }
du -s "$dir"/* 2>/dev/null | sort -rn | head -n 5
```

`/opt/brewbase-ops/bin/bb-clean-exports` (root:root 755):

```bash
#!/usr/bin/env bash
# bb-clean-exports - delete CSV exports older than 7 days.
set -euo pipefail
dir=${BB_EXPORT_DIR:-/var/tmp/brewbase-exports}
if [[ ! -d $dir ]]; then
  echo "nothing to do: $dir does not exist"
  exit 0
fi
n=$(find "$dir" -type f -name '*.csv' -mtime +7 -print -delete | wc -l)
echo "deleted $n export file(s) older than 7 days from $dir"
```

Note `set -o pipefail`: if `find` fails (for example permission denied), the assignment fails and the script exits non-zero instead of printing "deleted 0".

## The cron file

`/etc/cron.d/brewbase-reports` (root:root 644, name without a dot):

```text
# Brewbase reports - owned by the ops team, source in git: brewbase-ops/etc/cron.d/brewbase-reports
SHELL=/bin/bash
PATH=/opt/brewbase-ops/bin:/usr/bin:/bin
MAILTO=""
40 7 * * 1-5 brewbase /opt/brewbase-ops/bin/bb-disk-report 2>&1 | logger -t bb-disk
17 3 * * 0   brewbase /opt/brewbase-ops/bin/bb-clean-exports 2>&1 | logger -t bb-clean
```

## Proof

```bash
systemd-analyze calendar --iterations=2 'Mon..Fri 07:40' 'Sun 03:17'
sudo -u brewbase env -i HOME=/ PATH=/opt/brewbase-ops/bin:/usr/bin:/bin SHELL=/bin/bash \
  /bin/bash -c '/opt/brewbase-ops/bin/bb-disk-report 2>&1 | logger -t bb-disk'
sed 's/^40 7 \* \* 1-5/* * * * */; s/^17 3 \* \* 0  /* * * * */' /etc/cron.d/brewbase-reports \
  | sudo tee /etc/cron.d/brewbase-reports-test >/dev/null
sleep 70; journalctl -t bb-disk -t bb-clean --since "3 min ago" --no-pager
sudo rm /etc/cron.d/brewbase-reports-test
```

Expected: the calendar output shows weekdays at 07:40 and Sundays at 03:17; the journal shows `bb-disk ... bb-disk-report 2026-11-12 for /var/log/brewbase (KiB)` followed by up to five size lines, and a `bb-clean` line.

## Marking notes

- Name with a dot, missing user field, or mode other than `644`: the job never runs on Ubuntu. Fail criterion 1.
- `%` in the crontab line without `\`: fail criterion 4.
- `du -sh | sort -rn` sorts "9.0M" above "12G": accept only if `sort -h` is used with `-h`.
- Accept `systemd-cat -t TAG` instead of `| logger -t TAG`; accept `sun` or `7` for Sunday.
- Bonus (not required): `flock -n` on the cleanup, and the brewbase account having read access to the log directory checked explicitly.
