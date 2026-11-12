# C02-L13 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: when the status says almost nothing</summary>

If `Loaded:` is not `loaded`, nothing ran: go straight to `systemd-analyze verify /etc/systemd/system/brewbase-orders.service` and `systemctl cat brewbase-orders`. Look at every file listed under `Drop-In:`.
</details>

<details><summary>Hint 2: telling the six faults apart</summary>

Sort by what systemd recorded: `status=203/EXEC` means the program path; `Result: resources` means a file systemd itself needed; a `FATAL` line from the program means the program started and complained (port, directory, setting); `bad-setting` means a unit or drop-in. `start-limit-hit` can follow any of the program failures: scroll up.
</details>

<details><summary>Hint 3: the fault that only fails as the service</summary>

If your manual test works and the service fails, compare how you loaded the settings with how systemd does. Use `systemd-run --pty --uid=brewbase -p EnvironmentFile=/etc/brewbase/orders.env -E ORDERS_PORT=3000 ...` and compare the value the program prints with what you see in the file.
</details>

<details><summary>Hint 4: the failure catalogue</summary>

Use columns: fault, `Result`, exit status, first journal line naming the cause, confirming command, fix. Two rows have the same `Result` (`exit-code`) but different first lines; that is the point of the "read the program's message" rule.
</details>

<details><summary>Hint 5: a prevention change</summary>

Two good options: a drop-in with `[Service]` and `LogsDirectory=brewbase` (systemd then creates `/var/log/brewbase` owned by the service user at every start; remember `daemon-reload`), or a validation script that runs `grep -nE '^[A-Z_]+=.*#' /etc/brewbase/orders.env` and exits non-zero when it finds a match. Show it failing on a bad file and passing on a good one.
</details>

<details><summary>Hint 6: the runbook</summary>

Number the steps 0-7 as in lesson section 4.1. For each step give the exact command, what healthy output looks like and where to go if it is unhealthy. Put `reset-failed` only after "fix", and a single start after that.
</details>
