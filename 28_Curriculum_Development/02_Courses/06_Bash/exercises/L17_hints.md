# C06-L17 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the five largest entries</summary>

`du -s /var/log/brewbase/* 2>/dev/null | sort -rn | head -n 5` gives size (in KiB) and path. Add `-h` to `du` only if you also use `sort -h`; mixing them sorts wrongly.
</details>

<details><summary>Hint 2: counting deleted files</summary>

`find /var/tmp/brewbase-exports -name '*.csv' -type f -mtime +7 -print -delete | wc -l` deletes and counts in one pass. Create the directory first (or make the script exit 0 with a message when it does not exist) so the job does not fail on a fresh machine.
</details>

<details><summary>Hint 3: the two schedules</summary>

07:40 on weekdays is minute 40, hour 7, weekdays 1-5. Sunday 03:17 is minute 17, hour 3, day of week 0 (or 7, or `sun`). The systemd translations are `Mon..Fri 07:40` and `Sun 03:17`.
</details>

<details><summary>Hint 4: proving it works under cron before the real time</summary>

Run the exact command from each line with `sudo -u brewbase env -i HOME=/ PATH=/usr/bin:/bin SHELL=/bin/bash /bin/bash -c 'COMMAND'`, using the `PATH` value from your file. Then copy each line with `* * * * *` as the schedule into a temporary file `/etc/cron.d/brewbase-reports-test`, wait 70 seconds, read `journalctl -t bb-disk -t bb-clean`, and delete the test file.
</details>

<details><summary>Hint 5: the date line</summary>

Print it inside the script (`date +%F`), not in the crontab line. Then no `%` appears in the crontab at all.
</details>
