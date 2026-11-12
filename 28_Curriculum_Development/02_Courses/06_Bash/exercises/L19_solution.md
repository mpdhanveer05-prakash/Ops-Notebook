# C06-L19 Practical assignment: reference solution

For ubu1 (Ubuntu 24.04); identical on rocky1 except `crond`.

## `/opt/brewbase-ops/bin/run-job`

```bash
#!/usr/bin/env bash
# run-job TAG COMMAND... - run COMMAND under a lock named after TAG, log its output and its result.
# Exit status: the command's, or 0 when skipped because a previous run holds the lock.
set -uo pipefail

if (($# < 2)); then
  echo "usage: run-job TAG COMMAND [ARG...]" >&2
  exit 2
fi
tag=$1
shift
[[ $tag =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "run-job: bad tag '$tag'" >&2; exit 2; }

exec 9>"/run/lock/$tag.lock"
if ! flock -n 9; then
  logger -t "$tag" -p user.warning "SKIPPED: previous run still active"
  exit 0
fi

start=$(date +%s)
"$@" 2>&1 | logger -t "$tag" -p user.info
rc=${PIPESTATUS[0]}
if ((rc == 0)); then
  logger -t "$tag" -p user.info "OK in $(($(date +%s) - start))s"
else
  logger -t "$tag" -p user.err "FAILED with exit status $rc after $(($(date +%s) - start))s"
fi
exit "$rc"
```

## Cron jobs

`/etc/cron.d/brewbase-runjob-demo` (root:root 644):

```text
SHELL=/bin/bash
PATH=/opt/brewbase-ops/bin:/usr/bin:/bin
MAILTO=""
*/5 * * * * brewbase run-job bb-ok-demo check-orders
*/5 * * * * brewbase run-job bb-failing-demo bb-logs /nonexistent/file.log
```

## Alert template

`/etc/systemd/system/bb-alert@.service`:

```ini
[Unit]
Description=Alert: %i failed

[Service]
Type=oneshot
ExecStart=/usr/bin/logger -p user.crit -t bb-alert "ALERT: %i failed"
```

Drop-in for the job: `sudo systemctl edit bb-nightly.service`, add

```ini
[Unit]
OnFailure=bb-alert@%n.service
```

Test: break the job with a second drop-in that resets `ExecStart=` and sets `ExecStart=/bin/false`, `daemon-reload`, `systemctl start bb-nightly.service`, then `journalctl -t bb-alert -p crit`. Remove the breaking drop-in afterwards.

## `/opt/brewbase-ops/bin/bb-staleness`

```bash
#!/usr/bin/env bash
# bb-staleness TAG MINUTES - exit 1 and log at err if TAG's last "OK" line is older than MINUTES.
set -euo pipefail
tag=${1:?usage: bb-staleness TAG MINUTES}
limit=${2:?usage: bb-staleness TAG MINUTES}
last=$(journalctl -t "$tag" -g '^OK' -n 1 -o short-unix --no-pager -q 2>/dev/null | awk 'NR==1 {print int($1)}')
now=$(date +%s)
if [[ -z $last ]]; then
  logger -t bb-staleness -p user.err "STALE: no OK line for $tag in the journal"
  exit 1
fi
age=$(((now - last) / 60))
if ((age > limit)); then
  logger -t bb-staleness -p user.err "STALE: last OK for $tag was $age min ago (limit $limit)"
  exit 1
fi
echo "fresh: last OK for $tag $age min ago"
```

Scheduled with `*/10 * * * * brewbase run-job bb-staleness-health bb-staleness bb-ok-demo 15` (the journal is readable by members of `systemd-journal` or `adm`; add brewbase to `systemd-journal`, or run this one job as root).

## Proof

```bash
journalctl -t bb-failing-demo -p err --since "15 min ago"      # FAILED with exit status 1
sudo -u brewbase run-job bb-ok-demo sleep 20 & sleep 1; sudo -u brewbase run-job bb-ok-demo true; wait
journalctl -t bb-ok-demo --since "2 min ago"                     # SKIPPED, then OK in 20s
sudo systemctl stop brewbase-orders; sleep 1200; journalctl -t bb-staleness -p err
shellcheck /opt/brewbase-ops/bin/run-job /opt/brewbase-ops/bin/bb-staleness
```

## Marking notes

- `set -e` in `run-job`: failures end the wrapper before it logs `FAILED`; criterion 1 fails.
- `rc=$?` after the pipeline instead of `PIPESTATUS[0]`: the status is `logger`'s, always 0.
- Accept a staleness check based on a timestamp file the job touches on success instead of the journal.
- `journalctl -g` needs journalctl built with PCRE2 (true on Ubuntu 24.04 and Rocky 9).
