#!/usr/bin/env bash
# C01-LAB18 check: is brewbase-mini v2 healthy again, layer by layer, seen from outside the service?
#   bash check.sh            check your work (inside the VM; no sudo needed)
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Prints PASS/FAIL lines; exits 0 only if everything passes. It cannot see your host: confirm the host
# browser yourself (README, Validation).
set -euo pipefail

unit=/etc/systemd/system/brewbase-mini.service
conf=/etc/brewbase-mini/brewbase.env
data=/var/lib/brewbase-mini
db=$data/brewbase.db
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

if [[ ${1:-} == --cleaned ]]; then
  [[ -e $unit ]] && fail "$unit still exists" || pass "the service unit is gone"
  [[ -e /opt/brewbase-mini ]] && fail "/opt/brewbase-mini still exists" || pass "/opt/brewbase-mini is gone"
  mountpoint -q "$data" 2>/dev/null && fail "$data is still mounted" || pass "the data disk is unmounted"
  grep -q 'brewbase-mini' /etc/fstab && fail "/etc/fstab still mentions brewbase-mini" || pass "/etc/fstab is clean"
  id brewbase >/dev/null 2>&1 && fail "user brewbase still exists" || pass "user brewbase is gone"
  port_open 8080 && fail "something still listens on port 8080" || pass "nothing listens on port 8080"
  exit $((fails > 0))
fi

command -v curl >/dev/null || { echo "FAIL curl is not installed (sudo apt install -y curl)"; exit 1; }
[[ -f $unit ]] || { echo "FAIL brewbase-mini v2 is not installed (run setup.sh)"; exit 1; }

# Layer 1: virtual hardware and network. Does the VM have an address the hypervisor can deliver to?
vm_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
[[ -n $vm_ip ]] && pass "layer 1 network: the VM has a network address ($vm_ip)" \
                || fail "layer 1 network: the VM has no network address other than loopback"

# Layer 2: operating system. Is the service's data disk mounted with free space?
if mountpoint -q "$data"; then
  free_kib=$(df -P -k "$data" | awk 'NR == 2 {print $4}')
  ((free_kib >= 1024)) && pass "layer 2 OS: data disk $data has ${free_kib} KiB free" \
                        || fail "layer 2 OS: data disk $data is full (${free_kib} KiB free)"
else
  fail "layer 2 OS: data disk $data is not mounted"
fi

# Layer 3: process. Is the service running now, and will it start at boot?
state=$(systemctl is-active brewbase-mini 2>/dev/null || true)
[[ $state == active ]] && pass "layer 3 process: service is active" || fail "layer 3 process: service is '$state', not active"
boot=$(systemctl is-enabled brewbase-mini 2>/dev/null || true)
[[ $boot == enabled ]] && pass "layer 3 process: service is enabled at boot" || fail "layer 3 process: service is '$boot', not enabled at boot"

# Layer 4: port. Configured and actually listening on all addresses, port 8080?
port=$(sed -n 's/^BREWBASE_PORT=//p' "$conf")
host=$(sed -n 's/^BREWBASE_HOST=//p' "$conf")
[[ $port == 8080 ]] && pass "layer 4 port: settings use port 8080" || fail "layer 4 port: settings use port '$port', the documented port is 8080"
[[ $host == 0.0.0.0 ]] && pass "layer 4 port: settings listen on all addresses" || fail "layer 4 port: settings listen on '$host', not 0.0.0.0"
if ss -ltnH 2>/dev/null | awk '{print $4}' | grep -Eq '^(0\.0\.0\.0|\*):8080$'; then
  pass "layer 4 port: something listens on 0.0.0.0:8080"
else
  fail "layer 4 port: nothing listens on 0.0.0.0:8080"
fi

# Layer 6 (data) before 5, so its message explains a failing health check: can the service read its database?
owner=$(stat -c %U "$db" 2>/dev/null || echo missing)
[[ $owner == brewbase ]] && pass "layer 6 data: $db belongs to the service account" \
                         || fail "layer 6 data: $db belongs to '$owner', the service runs as 'brewbase'"

# Layer 5: application, tested the way the user reaches it: through the VM's network address.
base="http://${vm_ip:-127.0.0.1}:8080"
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$base/healthz" || true)
[[ $code == 200 ]] && pass "layer 5 application: GET $base/healthz -> 200" || fail "layer 5 application: GET $base/healthz -> ${code:-no answer}"
if curl -s --max-time 5 "$base/" | grep -q '<h1>Brewbase menu</h1>'; then
  pass "layer 5 application: the menu page loads from $base/"
else
  fail "layer 5 application: the menu page does not load from $base/"
fi
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H 'Content-Type: application/json' \
       -d '{"item_id": 1}' "$base/orders" || true)
[[ $code == 201 ]] && pass "layer 6 data: a test order is saved (POST /orders -> 201)" \
                   || fail "layer 6 data: a test order cannot be saved (POST /orders -> ${code:-no answer})"

if ((fails == 0)); then
  echo "All checks passed. Confirm the menu in your HOST browser and finish your incident note."
else
  echo "$fails check(s) failed."
fi
exit $((fails > 0))
