# C02-L12 Knowledge check: answers

1. **c) When `/var/log/journal` exists.** `auto` means "persistent if the directory is there, volatile in `/run/log/journal` otherwise". (a) describes `Storage=persistent`, (b) `volatile` or `none`; rsyslog (d) is unrelated to where journald stores its own files.

2. ```bash
   sudo journalctl -b -1 -u brewbase-orders -p warning --since "06:00" --until "07:00" -o short-iso
   ```
   `-b -1` previous boot, `-u` the unit (its own lines and systemd's lines about it), `-p warning` warning or worse, the time range in local time (prefix `TZ=UTC` if the question is in UTC), `-o short-iso` ISO 8601 timestamps. A time without a date means today; for an earlier day write the full date, e.g. `--since "2026-11-09 06:00"`.

3. **Fields beginning with `_` are added by journald itself** from what the kernel knows about the sending process (its UID, PID, command, cgroup/unit), so a program cannot forge them. `MESSAGE` (and `SYSLOG_IDENTIFIER`) are written by the program and can say anything: any user can run `logger -t sshd "Accepted password for root"`. To find real sshd messages, filter on `_COMM=sshd` or `_SYSTEMD_UNIT=ssh.service` (Ubuntu) / `sshd.service` (Rocky).

4. **The kernel ring buffer starts empty at every boot**, so `dmesg` only shows the current boot. With a persistent journal, read the previous boot's kernel messages with **`sudo journalctl -k -b -1`** (add `-p warning` or `-n 100` to focus on the end), and the whole previous boot with `sudo journalctl -b -1 -n 200`. If the journal was volatile, check rsyslog's files (`/var/log/kern.log`, `/var/log/syslog` on Ubuntu; `/var/log/messages` on Rocky), then make the journal persistent.

5. **Ubuntu:** `/var/log/auth.log`; **Rocky:** `/var/log/secure`. Journal: `sudo journalctl -u ssh` on Ubuntu 24.04 and `sudo journalctl -u sshd` on Rocky 9 (or `-t sshd` on both, which selects by identifier).

6. **Put the change in a drop-in** such as `/etc/systemd/journald.conf.d/50-persistent.conf` with a `[Journal]` section, so package updates never touch it and the change is visible on its own. Complete it with **`sudo systemctl restart systemd-journald`** and **`sudo journalctl --flush`** (moves the volatile journal into `/var/log/journal`). Check with `journalctl --disk-usage` and, after a reboot, `journalctl --list-boots`.

7. **The stub writes to stdout, so journald records the line with priority 6 (info)**; the word ERROR is only text inside `MESSAGE`. `-p err` filters on the `PRIORITY` field. Find it by text: `sudo journalctl -u brewbase-orders -g 'ERROR'` (or `-g error`, which is case-insensitive). The longer-term fix is an application that sets priorities (journal API, or `<3>` prefixes with `SyslogLevelPrefix=`, which systemd honours by default).

8. **`create` + `postrotate` reload:** logrotate renames the file, creates a new empty one and tells the program to reopen its log (reload, SIGHUP). No lines are lost, but the program must support reopening. Choose it whenever it does (nginx, rsyslog, most daemons). **`copytruncate`:** logrotate copies the file and truncates the original in place; the program keeps writing to the same open file. It works with programs that cannot reopen, but lines written between copy and truncate are lost, and the program must use append mode. Choose it for simple or third-party programs that cannot be signalled, such as the course stub.

9. ```bash
   sudo logrotate -d /etc/logrotate.d/brewbase     # dry run: syntax and decisions, no changes
   sudo logrotate -f /etc/logrotate.d/brewbase     # force a rotation now
   ls -l /var/log/brewbase/
   ```
   Expect, for each `X.log`: a new (empty or truncated) `X.log` and `X.log.1.gz`, the previous `.1.gz` moved to `.2.gz` and so on, with at most 14 compressed old files per log. With `delaycompress` the newest would be `X.log.1` (uncompressed) instead.

10. **4 GiB.** `SystemMaxUse=` defaults to 10% of the filesystem, capped at 4 GiB: 10% of 40 GiB is 4 GiB, which equals the cap. (`SystemKeepFree=`, 15% capped at 4 GiB, could lower this further only if the filesystem were nearly full.) Setting an explicit `SystemMaxUse=` documents the decision.
