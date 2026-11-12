# C06-L17 Knowledge check: answers

1. **a) `45 6 * * 1-5`.** Minute first, then hour. (b) swaps them and is invalid (hour 45). (c) restricts day of month to 1-5, not weekdays. (d) runs at 06:00 and 06:45 because `*/45` in the minute field is minutes 0 and 45.

2. **`*/20` runs at minutes 0, 20 and 40.** `*/5` runs 12 times an hour (0, 5, ..., 55), so 12 x 24 = **288 times a day**.

3. A user crontab line has five time fields and the command. Lines in `/etc/cron.d/` need a **sixth field, the user** to run as. Without it, cron reads the first word of the command (for example `/opt/brewbase-ops/bin/check-orders`) as a user name, finds no such user, and does not run the job. Add `brewbase` (or the right account) between the schedule and the command. The file must also be owned by root, mode `644`, and named with letters, digits, `-` and `_` only.

4. The command contained `date +%F`. Cron turned the first unescaped `%` into a newline and passed the rest to the command as standard input, so the shell received `... $(date +` and failed with a syntax error; no report was written. Fix: escape as `date +\%F` in the crontab, or move the command into a script where `%` needs no escaping.

5. Debian's `run-parts` (used for `/etc/cron.daily` on Ubuntu) **skips file names containing a dot**, so `backup.sh` is never run and nothing is logged. Rename it `backup` (or `bb-backup`). `run-parts --test /etc/cron.daily` lists exactly what would run; the script would have been missing from the list.

6. For example:

   ```text
   # /etc/cron.d/brewbase-health  (root:root, 0644)
   SHELL=/bin/bash
   PATH=/usr/bin:/bin
   MAILTO=""
   */5 * * * * brewbase /opt/brewbase-ops/bin/check-orders 2>&1 | logger -t bb-health
   ```

   `2>&1` before the pipe sends stderr into `logger` too. `MAILTO=""` stops mail. Equivalent: `systemd-cat -t bb-health /opt/brewbase-ops/bin/check-orders`, which also keeps the job's exit status.

7. Any four of: `PATH` is only `/usr/bin:/bin` (commands in `/usr/local/bin`, `/opt`, `/usr/sbin` are "not found"); `SHELL` is `/bin/sh` (dash on Ubuntu, so bash syntax in the crontab line fails); the current directory is `$HOME` (relative paths point somewhere else); `~/.bashrc` and `~/.profile` are not read (aliases, exported variables and functions are missing); there is no terminal (prompts for passwords or host keys hang or fail); the locale may differ (sorting and number formats change); output goes to mail rather than the screen (errors vanish).

8. Every job scheduled for a time when the laptop is off: cron does not catch up, so `cron.daily` (06:25 on Ubuntu) rarely runs. Rocky 9 uses **anacron**: `/etc/cron.hourly/0anacron` starts it hourly and it runs each periodic directory once its period (1, 7 or about 30 days) has passed, using timestamps in `/var/spool/anacron/`. For your own jobs, a **systemd timer with `Persistent=true`** (C06-L18) runs a missed job once at the next boot.

9. **b).** When both day of month and day of week are restricted, cron runs the job when **either** matches: 09:00 on the 1st of every month, and 09:00 on every Monday.
