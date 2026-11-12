# C02-L13 Knowledge check: answers

1. **b) In the program path in `ExecStart=`.** `203/EXEC` is one of systemd's own exit codes: it failed at the step of executing the program, so the program never ran. Python code (a) cannot be at fault if Python never started; (c) and (d) are network and data layers the service never reached. Check the path with `ls -l` and `command -v`.

2. **b) `systemctl reset-failed UNIT`.** It clears the failed state and the start-limit counter. `daemon-reload` (a) re-reads unit files but does not clear the counter; `enable` (c) only changes boot behaviour; (d) deletes old journal files. Fix the cause first, otherwise the next start loops again.

3. `start-limit-hit` only says that the unit was started more than `StartLimitBurst` times within `StartLimitIntervalSec`. Something made each of those starts fail: that is the cause. In the journal (`journalctl -u UNIT -b`), read upwards past "Start request repeated too quickly" and the "Scheduled restart job" lines to the first run after the change, where the program's own message (or systemd's `Failed at step ...`) names the cause.

4. A process `python3` with PID 2544 listens on `127.0.0.1:3000`, the address and port the service needs, so the service cannot bind it. Next: find out what that process is before stopping it: `systemctl status 2544` (shows which unit it belongs to) or `ps -o user,pid,args -p 2544`. Then stop it properly (`sudo systemctl stop <that unit>`) if it should not be there, and start the service once (after `reset-failed` if it hit the start limit).

5. `sudo systemd-run --pty --uid=brewbase -p EnvironmentFile=/etc/brewbase/orders.env -E ORDERS_PORT=3000 /usr/bin/python3 /opt/brewbase/orders_api.py`. `--pty` shows the output in your terminal; `--uid` runs it as the service account; `-p EnvironmentFile=` uses systemd's parser for the settings file; `-E` sets the variable that the drop-in normally provides. (Acceptable simpler answer for permission-only questions: `sudo -u brewbase env ORDERS_PORT=3000 ... python3 /opt/brewbase/orders_api.py`, with the caveat that Bash may parse the env file differently.)

6. Against `User=root`: (1) it hides the cause instead of removing it: the file is owned by the wrong account, probably after a restore or a manual step, and that will happen again; (2) every bug or vulnerability in the service now runs with full control of the server, against least privilege (C02-L06). Evidence: `systemctl show -p User UNIT` (the service user), `ls -l /var/lib/app/state.db` and `ls -ld /var/lib/app` (owner and modes), and `sudo -u <user> test -w /var/lib/app/state.db`. Fix: `sudo chown <user>:<group>` the directory and file with a restrictive mode (for example 750/640); on Rocky also check `ls -Z` for the SELinux label. Better still, let systemd manage the directory with `StateDirectory=app`.

7. A drop-in **adds** to list-type settings; `ExecStart=` now has two entries, and only `Type=oneshot` services may have more than one, so systemd refuses the unit (`bad-setting`). Fixes: (1) in the drop-in, put an empty `ExecStart=` line before the new one to clear the inherited value; or (2) remove the drop-in if the debugging change is no longer wanted. Either way run `systemd-analyze verify` and `sudo systemctl daemon-reload` before starting.

8. The unit is not started at all; its journal shows `Dependency failed for <unit>` and the job ends with result `dependency`. Look next at `db.service`: `systemctl status db.service` and `journalctl -u db.service -b`, and fix that service first. `systemctl list-dependencies <unit>` shows everything the unit pulls in.

9. Example:
   ```text
   Symptom:    08:01 /healthz on ubu1 refused; order screens could not reach the orders API.
   Evidence:   systemctl status: failed (Result: start-limit-hit), status=1/FAILURE;
               journal 08:00:39 "FATAL ORDERS_LOG_LEVEL must be one of ..., got 'info   # was debug ...'".
   Cause:      a comment added after the value in /etc/brewbase/orders.env became part of the value;
               every start exited 1 and the unit hit its start limit.
   Fix:        08:17 moved the comment to its own line; reset-failed; one start; 08:19 /healthz 200.
   Prevention: start the program with new settings (systemd-run) before restarting; alert on start-limit-hit.
   ```
   The original mixes symptom and fix, gives no evidence, and "restarted it a few times" was part of the problem, not the fix.
