# C06-L19 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the wrapper's exit status</summary>

After `"$@" 2>&1 | logger -t "$tag"`, read `${PIPESTATUS[0]}` immediately, on the next line; any other command overwrites it. Do not use `set -e` in the wrapper itself: a failing job would end the wrapper before it logs `FAILED`.
</details>

<details><summary>Hint 2: testing SKIPPED</summary>

Start a slow job in the background through the wrapper (`run-job bb-ok-demo sleep 20 &`), then run the same tag again in the foreground. The second must log `SKIPPED` and exit 0.
</details>

<details><summary>Hint 3: the alert template</summary>

`bb-alert@.service` is a template: `%i` is the part after `@`. `OnFailure=bb-alert@%n.service` in the job's `[Unit]` section passes the failing unit's full name. The template needs `Type=oneshot` and `ExecStart=/usr/bin/logger -p user.crit -t bb-alert "ALERT: %i failed"`.
</details>

<details><summary>Hint 4: reading the last OK time</summary>

`journalctl -t TAG -g '^OK' -n 1 -o short-unix --no-pager` prints a line starting with seconds since the epoch, for example `1762962301.123456 ubu1 TAG[123]: OK in 1s`. `awk '{print int($1)}'` extracts it; compare with `date +%s`. If there is no line at all, that is also stale.
</details>

<details><summary>Hint 5: make the health check write OK lines</summary>

The staleness check needs a success line to look for. Run the health check through `run-job` (cron) or rely on systemd's `Finished` line for the timer (`-g '^Finished'` with `-u bb-health.service`). Document which you chose.
</details>
