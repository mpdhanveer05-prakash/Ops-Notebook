#!/usr/bin/env bash
# C01-LAB18 reference solution: walk the layer checklist, print the evidence at each layer, fix what it shows,
# then verify from the client side. Handles any combination of the five faults. Uses sudo. Run setup.sh first.
set -euo pipefail

conf=/etc/brewbase-mini/brewbase.env
data=/var/lib/brewbase-mini
db=$data/brewbase.db
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

echo "== Symptom, from the user's side"
curl -s -o /dev/null -w 'GET http://127.0.0.1:8080/ -> %{http_code}\n' --max-time 5 http://127.0.0.1:8080/ || true

echo "== Layer 1: virtual hardware and network"
echo "addresses: $(hostname -I || true)"
if [[ -z $(hostname -I | tr -d ' \n') ]]; then
  if command -v nmcli >/dev/null && [[ $(nmcli networking) == disabled ]]; then
    echo "evidence: nmcli networking -> disabled.  fix: turn networking back on"
    sudo nmcli networking on
    for _ in $(seq 30); do [[ -n $(hostname -I | tr -d ' \n') ]] && break; sleep 1; done
    echo "addresses now: $(hostname -I)"
  else
    echo "no address and not a guest-networking fault: check the VM's network adapter in the hypervisor (C01-L06)"
  fi
fi

echo "== Layer 2: operating system (disk space of the service's data disk)"
df -h "$data"
used=$(df -P "$data" | awk 'NR == 2 {sub(/%/, "", $5); print $5}')
if ((used >= 95)); then
  echo "evidence: data disk ${used}% used. Largest items:"
  sudo du -ah "$data" | sort -h | tail -n 4
  echo "fix: delete the leftover temporary export (not the database!)"
  sudo rm -rf "$data/export-tmp"
  df -h "$data"
fi

echo "== Layer 3: process (is the service running, and enabled at boot?)"
systemctl --no-pager status brewbase-mini | head -n 4 || true
if [[ $(systemctl is-enabled brewbase-mini || true) != enabled ]]; then
  echo "fix: enable the service so it starts at boot"
  sudo systemctl enable brewbase-mini
fi

echo "== Layer 4: port (settings and listening sockets)"
cat "$conf"
ss -ltn | grep -E ':808[0-9] ' || echo "(nothing listening on 808x)"
if ! grep -q '^BREWBASE_PORT=8080$' "$conf"; then
  echo "fix: the documented port is 8080"
  sudo sed -i 's/^BREWBASE_PORT=.*/BREWBASE_PORT=8080/' "$conf"
fi

echo "== Layers 5 and 6: application log and data file"
sudo journalctl -u brewbase-mini -n 5 --no-pager || true
ls -l "$db"
if [[ $(stat -c %U "$db") != brewbase ]]; then
  echo "fix: give the database back to the service account"
  sudo chown brewbase:brewbase "$db"
  sudo chmod 640 "$db"
fi

echo "== Apply: restart once, after all fixes, then wait for the port"
sudo systemctl restart brewbase-mini
for _ in $(seq 50); do port_open 8080 && break; sleep 0.2; done

echo "== Verify from the client side, through the VM's network address"
ip=$(hostname -I | awk '{print $1}')
curl -s "http://$ip:8080/healthz"; echo
curl -s "http://$ip:8080/" | head -c 120 || true; echo " ..."
