# C06-L19 Knowledge check: answers

1. The `CMD` line proves cron **started** the job, so it rules out outcome A (did not start). It is B (started and failed) or C (succeeded but wrote elsewhere or nothing). Next steps: (1) find what the job printed: look for `No MTA installed, discarding output` next to the `CMD` line and add output capture (`2>&1 | logger -t backup` or `>> /var/log/backup.log 2>&1`) so the next run talks; (2) reproduce it in cron's environment now: `env -i` with cron's `PATH`, `SHELL` and `HOME`, as the job's user, from its home directory, and read the error. Also check `find / -newer` a reference file for output written in an unexpected place (outcome C).

2. The timer is enabled (it will be started at the next boot) but **not active**: it was never started, so it is not armed and has no next elapse. Fix: `sudo systemctl start bb-report.timer` (in future, `enable --now`). If it still shows NEXT `-`, read `systemctl status bb-report.timer` for a parse error and check the schedule with `systemd-analyze calendar`.

3. **b).** cron turns the first unescaped `%` into a newline and passes the remaining text to the command's standard input, so the shell receives `date +` and whatever followed, usually a syntax error. Write `date +\%Y\%m\%d` in the crontab, or move the command into a script.

4. The user manager runs only while the user is logged in, because **linger** is not enabled. On weekdays the user is logged in at 14:00, on Saturday not, so the timer does not exist on Saturday. Fix: `sudo loginctl enable-linger USER`. Prove it on a weekday: log the user out completely (`loginctl terminate-user USER` or close all sessions), confirm `loginctl show-user USER -p Linger` says `yes` and `user@UID.service` is still active, then wait for 14:00 (or temporarily set a schedule a few minutes ahead) and check `journalctl --user -u ...` as the user, or `journalctl _UID=UID`. Better still for shared work: make it a system timer with `User=`.

5. `systemd-analyze verify` checks that the unit files parse and that settings are known. `*-*-2 02:30` **is** a valid expression ("02:30 on the 2nd of every month"), so there is nothing to report. Only reading `systemd-analyze calendar '*-*-2 02:30'`, where the normalized form `*-*-02 02:30:00` and a next elapse weeks away reveal the mistake, catches it. The same applies to `list-timers` NEXT after deployment.

6. For example:

   ```text
   */5 * * * * bbreport flock -n /run/lock/bb-sync.lock /opt/brewbase-ops/bin/bb-sync 2>&1 | logger -t bb-sync
   ```

   In `/etc/cron.d/` (with the user field); in a user crontab, drop `bbreport`. `flock -n` makes a second copy exit at once instead of running alongside the first.

7. The shell sees the exit status of the **last** command, `logger`, which almost always succeeds. Ways to keep the job's status: run it inside a bash wrapper with `set -o pipefail` (the pipeline then fails if the job fails) or read `${PIPESTATUS[0]}`; use `systemd-cat -t X job`, which connects output to the journal and returns the job's own status; or have the job log by itself and not use a pipe; or make it a timer, where systemd records the status.

8. Under cron the current directory is the user's home directory, so the relative path `config/sync.conf` resolves to `$HOME/config/sync.conf`. Fix inside the script: locate its own directory and build paths from it:

   ```bash
   here=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)
   conf=${SYNC_CONF:-$here/config/sync.conf}
   ```

   (An absolute path, or `cd "$here"` at the start, also works; `readlink -f` resolves symlinks such as one in `/usr/local/bin`.)

9. "Alert on absence" means alerting when an expected **success** signal does not arrive in time (a dead man's switch), instead of only when an error appears. Example: the job never starts at all (cron file ignored because of a dot in its name, timer not enabled, user manager not running, machine off). Nothing runs, so no error is ever logged; only the missing `OK` line or the stale timestamp reveals it.
