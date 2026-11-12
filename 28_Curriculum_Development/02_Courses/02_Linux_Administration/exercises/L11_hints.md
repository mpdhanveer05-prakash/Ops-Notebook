# C02-L11 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the account</summary>

`useradd -r` creates a system account (UID below 1000) and, on Ubuntu, no home directory; add `-s /usr/sbin/nologin`. Check with `getent passwd brewwarm`.
</details>

<details><summary>Hint 2: where does the script write?</summary>

With `StateDirectory=brewbase-warmer`, systemd creates `/var/lib/brewbase-warmer` owned by `User=` before starting the service, and passes its path in the environment variable `STATE_DIRECTORY`. Use `${STATE_DIRECTORY:-/var/lib/brewbase-warmer}` in the script.
</details>

<details><summary>Hint 3: which section?</summary>

`After=`, `Wants=`, `StartLimitIntervalSec=` and `StartLimitBurst=` go in `[Unit]`. Everything about running the process, limits and sandboxing goes in `[Service]`. `WantedBy=` goes in `[Install]`.
</details>

<details><summary>Hint 4: curl failures and set -e</summary>

`curl -s` returns non-zero when the API is down, which would end a `set -e` script. `health=$(curl -s --max-time 5 URL || echo '{"status":"unreachable"}')` keeps the loop alive and records the outage.
</details>

<details><summary>Hint 5: comparing security scores</summary>

Copy the unit to `brewbase-warmer-plain.service` without the four sandboxing lines (do not start it; `systemd-analyze security` can score an unloaded file by path in recent versions, or load it with `daemon-reload` and score it by name). Compare the last line of each report.
</details>

<details><summary>Hint 6: proving the restart</summary>

`systemctl show -p MainPID -p NRestarts brewbase-warmer`, then `sudo kill -9 MAINPID`, wait 6 seconds, and show the same properties again.
</details>
