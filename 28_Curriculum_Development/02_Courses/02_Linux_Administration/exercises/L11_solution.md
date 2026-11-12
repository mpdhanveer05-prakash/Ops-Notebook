# C02-L11 Practical assignment: reference solution

Open only after you have a complete answer of your own. Ubuntu 24.04 (also works on Rocky 9).

## /usr/local/bin/brewbase-warmer

```bash
#!/usr/bin/env bash
# Brewbase menu-cache warmer: every 30 s record the orders API health in last.json and log one line.
set -euo pipefail
out="${STATE_DIRECTORY:-/var/lib/brewbase-warmer}/last.json"
while true; do
  health=$(curl -s --max-time 5 http://127.0.0.1:3000/healthz || echo '{"status": "unreachable"}')
  printf '{"time": "%s", "health": %s}\n' "$(date -Is)" "$health" > "$out.tmp"
  mv "$out.tmp" "$out"          # replace atomically so readers never see half a file
  echo "warmed: $health"
  sleep 30
done
```

```bash
sudo install -m 0755 brewbase-warmer /usr/local/bin/brewbase-warmer
sudo useradd -r -s /usr/sbin/nologin brewwarm
```

## /etc/systemd/system/brewbase-warmer.service

```ini
[Unit]
Description=Brewbase menu-cache warmer
After=brewbase-orders.service
Wants=brewbase-orders.service
StartLimitIntervalSec=60
StartLimitBurst=3

[Service]
Type=simple
User=brewwarm
Group=brewwarm
ExecStart=/usr/local/bin/brewbase-warmer
StateDirectory=brewbase-warmer
Restart=on-failure
RestartSec=5
MemoryMax=64M
TasksMax=16
CPUQuota=10%
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now brewbase-warmer
systemctl is-enabled brewbase-warmer; systemctl is-active brewbase-warmer
sudo cat /var/lib/brewbase-warmer/last.json; ls -l /var/lib/brewbase-warmer/
systemctl show brewbase-warmer -p User -p MemoryMax -p TasksMax -p CPUQuotaPerSecUSec -p Restart -p NoNewPrivileges
```

Expected values: `User=brewwarm`, `MemoryMax=67108864`, `TasksMax=16`, `CPUQuotaPerSecUSec=100ms`, `Restart=on-failure`, `NoNewPrivileges=yes`. `last.json` is owned by `brewwarm`.

## Restart proof

```bash
systemctl show -p MainPID -p NRestarts brewbase-warmer      # e.g. MainPID=5120, NRestarts=0
sudo kill -9 "$(systemctl show -p MainPID --value brewbase-warmer)"
sleep 6
systemctl show -p MainPID -p NRestarts brewbase-warmer      # new MainPID, NRestarts=1
```

## Security comparison

`systemd-analyze security brewbase-warmer | tail -n 1` with and without the four sandboxing lines: the sandboxed version scores clearly lower (better). The exact numbers depend on the systemd version; record your own two figures.

## Why ProtectSystem=strict did not break the output (example)

> `ProtectSystem=strict` makes the whole filesystem read-only for the service. `StateDirectory=brewbase-warmer` tells systemd to create `/var/lib/brewbase-warmer`, give it to `brewwarm`, and mount it read-write inside the service's view, so the one directory it needs stays writable. The temporary file is written in the same directory, and logs go to stdout and the journal, so nothing else needs to be writable.

## Marking notes

- `StartLimit*` must be in `[Unit]`; `After=` and `Wants=` together.
- Reject `User=root`, missing `User=`, `chmod 777`, or a manual `mkdir /var/lib/brewbase-warmer` (the criterion asks for `StateDirectory=`).
- Accept `Type=exec`. Accept a script without the atomic `mv` if it otherwise works, but mention why it matters.
