# C02-L11 Knowledge check: answers

1. **b) `WantedBy=multi-user.target` in `[Install]`.** `systemctl enable` reads the `[Install]` section and creates a link in `multi-user.target.wants/`, so starting that target at boot pulls the service in. (a) is ordering only and pulls nothing in; (c) would make the service pull in the target, the wrong direction; (d) controls restarts, not boot.

2. **`loaded`:** systemd parsed the unit file, found in `/etc/systemd/system/` (an administrator's unit). **`disabled`:** no `WantedBy=` link exists, so boot will not start it. **`preset: enabled`:** the distribution's preset policy would enable it by default (Ubuntu enables new units by default); it is informational. **`active (running)`:** someone started it by hand and it runs now. **At reboot it will not start.** If it should, run `sudo systemctl enable brewbase-orders` and confirm with `is-enabled`.

3. **A package update replaces files in `/usr/lib/systemd/system/` and silently removes your change**, and nobody can see what was modified. Put the change in a drop-in instead: `sudo systemctl edit nginx` (creates `/etc/systemd/system/nginx.service.d/override.conf`) or a named file in that directory plus `daemon-reload`. To see it afterwards: **`systemctl cat nginx`** (unit plus drop-ins with their paths) and **`systemd-delta`** (all overrides on the system); `systemctl status` also shows a `Drop-In:` line.

4. **Drop-in** (for example `/etc/systemd/system/app.service.d/10-safe-mode.conf`):
   ```ini
   [Service]
   ExecStart=
   ExecStart=/usr/local/bin/app --safe-mode
   ```
   then `sudo systemctl daemon-reload && sudo systemctl restart app`. `ExecStart=` is a list setting: without the empty line, the new command is **added** to the original, and systemd refuses the unit (`Service has more than one ExecStart= setting ... Refusing`, Loaded: `bad-setting`) for any type except `oneshot`.

5. **`Wants=B`** starts B too, but this unit starts even if B fails. **`Requires=B`** starts B too, and this unit fails (or is stopped) if B fails (or is stopped). **`After=B`** says nothing about starting B: it only orders the two **if both are being started** in the same transaction. If nothing else starts B, `After=B` alone has no effect, and if you write `Wants=B` without `After=B`, both start in parallel. That is why they are normally used together.

6. **Port 8000.** systemd's rule is that variables read from an `EnvironmentFile=` override variables set with `Environment=`, regardless of where the lines appear (a drop-in is no exception). Change the value in the environment file, or remove `ORDERS_PORT` from the file and set it in the drop-in. Verify with `systemctl show brewbase-orders -p Environment` plus the file, and with `ss -ltn`.

7. **`MemoryMax=268435456`** (256 × 1024 × 1024 bytes; systemd uses binary units). When the service's processes together need more than that, the kernel first reclaims memory inside the cgroup (page cache, swap if allowed); if it still cannot stay under the limit, the **OOM killer kills a process in the service's cgroup** only. The unit fails with `Result: oom-kill` and, with `Restart=on-failure`, systemd starts it again after `RestartSec=`.

8. **`kill -9`:** the main process dies from SIGKILL, which systemd counts as an unclean exit; the unit goes through `failed`/`activating (auto-restart)` and systemd starts it again after `RestartSec=`, incrementing `NRestarts`. **`systemctl stop`:** systemd sends SIGTERM to every process in the cgroup, waits up to `TimeoutStopSec=` (then SIGKILL), and leaves the unit `inactive (dead)`; a requested stop never triggers `Restart=`.

9. Any four: **`NoNewPrivileges=yes`** (no privilege gain through setuid programs or file capabilities); **`PrivateTmp=yes`** (own `/tmp`, so no reading or planting files in the shared `/tmp`); **`ProtectSystem=full`** or `strict` (cannot modify `/usr`, `/boot`, `/etc`, or with `strict` anything except allowed paths); **`ProtectHome=yes`** (cannot see users' home directories); also `PrivateDevices=yes`, `ProtectKernelTunables=yes`, `RestrictAddressFamilies=AF_INET AF_INET6`, `CapabilityBoundingSet=`. **`ProtectSystem=strict`** would break writes to `/var/log/brewbase` unless you add `ReadWritePaths=/var/log/brewbase` or use `LogsDirectory=brewbase` (`full` leaves `/var` writable).

10. **Socket activation.** On Ubuntu 24.04, `ssh.socket` (systemd itself) listens on port 22 from boot and starts `ssh.service` only when the first connection arrives, handing it the listening socket; after that first login `ssh.service` is active. Port 22 belongs to the socket unit: check `systemctl status ssh.socket` or `systemctl list-sockets`. Changing the SSH port therefore needs `daemon-reload` and `restart ssh.socket` (C02-L19).
