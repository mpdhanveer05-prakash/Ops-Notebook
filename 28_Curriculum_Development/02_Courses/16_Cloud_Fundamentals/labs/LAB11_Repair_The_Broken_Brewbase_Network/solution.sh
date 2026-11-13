#!/usr/bin/env bash
# C16-LAB11 solution: applies the three fixes in the order a layered diagnosis finds them, and writes a sample incident note.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab11}"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
sudo env NL_RUN="$NL_RUN" LAB_DIR="$LAB_DIR" bash -c '
  set -euo pipefail
  source "$LAB_DIR/files/netlab.sh"; source "$LAB_DIR/files/rules.sh"
  WITH_DB=1
  # Fix 1 (route layer): give the app subnet its default route back
  nl_ns "$NS_APP" ip route add default via 10.10.2.1
  # Fix 2 (cloud firewall layer): rebuild the stateless rules WITH the db -> app reply rule
  WITH_DB=1 rules_router_stateless
  # Fix 3 (listening process layer): bind the database stand-in to its subnet address
  bash "$LAB_DIR/files/dbctl.sh" restart --bind 10.10.3.10
'
cat > "$LAB_DIR/incident-note.md" <<'N'
# Incident: orders-api cannot write to the database

## Symptom
orders-api logged ENETUNREACH, then ETIMEDOUT, then ECONNREFUSED toward 10.10.3.10:5432. Orders were not stored.

## Cause
Three independent faults hid one another. 1) The app subnet had no default route, so 10.10.3.0/24 was unreachable.
2) The stateless router rules had no reply rule from the db subnet to the app subnet (source port 5432, ephemeral destination ports).
3) The database process listened on 127.0.0.1 only.

## Fix
Added the default route via 10.10.2.1; added the db to app reply rule for ports 32768-60999; restarted the database bound to 10.10.3.10.

## Prevention
Reachability test from the app subnet to the db port in the deployment pipeline; route tables and ACL rules reviewed as code; a
listen-address check in the database configuration review; flow logs enabled on the data subnet.
N
echo "solution applied"
