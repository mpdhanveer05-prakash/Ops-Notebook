# C16-L11 Troubleshooting: orders-api cannot reach the database: reference solution

Verification status: `reachcheck.sh` below was run on 2026-11-13 under Git Bash on Windows against **mock** `ip` and `nc` programs that imitate the four situations (healthy, no route, refused, timeout); it printed the expected PASS and FAIL lines and exit codes. It has **not** been run against the real LAB11 network, because the authors' machine has no Linux network namespaces. The fourth-fault example commands were not run.

## Part 1: reachcheck.sh

```bash
#!/usr/bin/env bash
# reachcheck.sh ADDRESS PORT [NAME]  : layered reachability check. Read-only; changes nothing.
set -uo pipefail
ADDR="${1:?usage: reachcheck.sh ADDRESS PORT [NAME]}"; PORT="${2:?port}"; NAME="${3:-}"
if [ -n "$NAME" ]; then
  got=$(getent hosts "$NAME" | awk '{print $1}' | head -n1)
  if [ "$got" = "$ADDR" ]; then echo "PASS dns: $NAME resolves to $got"
  else echo "FAIL dns: $NAME resolves to '${got:-nothing}', expected $ADDR; next: check the DNS zone and resolver"; exit 1; fi
fi
if r=$(ip route get "$ADDR" 2>&1) && ! grep -qi unreachable <<<"$r"; then echo "PASS route: $(head -n1 <<<"$r")"
else echo "FAIL route: $r; next: inspect 'ip route' and the subnet route table (is the default route missing?)"; exit 1; fi
start=$(date +%s)
out=$(nc -vz -w 3 "$ADDR" "$PORT" 2>&1); rc=$?
secs=$(( $(date +%s) - start ))
if [ $rc -eq 0 ]; then echo "PASS connect: TCP $ADDR:$PORT opened"
elif [ "$secs" -ge 2 ]; then echo "FAIL connect: timed out after ${secs}s ($out); next: packets are dropped, capture at both ends and check cloud and host firewalls and reply rules"; exit 1
else echo "FAIL connect: refused or failed at once ($out); next: on the server run 'ss -ltnp' and check the listen address and port"; exit 1; fi
if [ "${SERVER_SIDE:-0}" = "1" ]; then
  if ss -ltn | grep -Eq "(${ADDR}|0\.0\.0\.0|\*|\[::\]):${PORT}\b"; then echo "PASS listener: $PORT is listening on a reachable address"
  else echo "FAIL listener: nothing listens on $ADDR:$PORT"; exit 1; fi
fi
exit 0
```

Run it from the client namespace: `sudo ip netns exec c16-app bash reachcheck.sh 10.10.3.10 5432`. Run with `SERVER_SIDE=1` inside `c16-db` to add the listener check (in that case the connect test goes to the server's own address, so also run it from the client).

Expected on the healthy network:

```text
PASS route: 10.10.3.10 via 10.10.2.1 dev a-eth src 10.10.2.10 uid 0
PASS connect: TCP 10.10.3.10:5432 opened
```

## Part 2: sample fourth fault, a host firewall REJECT on the database

Fault (design to try; not run): inside the database namespace add a rule that rejects the app subnet with a TCP reset.

```bash
sudo ip netns exec c16-db nft add table inet stale
sudo ip netns exec c16-db nft add chain inet stale input '{ type filter hook input priority 0; policy accept; }'
sudo ip netns exec c16-db nft add rule inet stale input ip saddr 10.10.2.0/24 tcp dport 5432 reject with tcp reset
```

Symptom: `orders-api` fails at once with `ECONNREFUSED`, exactly like the loopback fault, and `reachcheck.sh` reports `FAIL connect: refused or failed at once`. The suggested next step (`ss -ltnp`) shows the database **is** listening on `10.10.3.10:5432`, which rules out the process layer and sends you to the host-firewall layer: `sudo ip netns exec c16-db nft list ruleset` shows the stale rule. Fix: `sudo ip netns exec c16-db nft delete table inet stale`, then repeat the script (all PASS). The point of the exercise: the same error word has two causes, and the layer order separates them.

## Part 3: incident note (for the fault above)

```markdown
# Incident: orders-api refused by the database although it was listening

## Symptom
orders-api failed at once with ECONNREFUSED toward 10.10.3.10:5432. reachcheck.sh reported FAIL at the connect layer, but ss showed the database listening on 10.10.3.10:5432.

## Cause
A leftover host firewall table on the database host rejected TCP 5432 from the app subnet with a reset, so the symptom matched a missing listener although the process was healthy.

## Fix
Deleted the stale nftables table and repeated reachcheck.sh (all PASS).

## Prevention
Host firewall rules are managed as code and applied by the same pipeline as the instance (no manual tables); a post-change reachability test from the app subnet; flow logs on the data subnet to show REJECT decisions.
```

## Marking notes

- Full marks need: layered order; stop at first failure; the timeout versus refusal distinction; no firewall changes; an incident note with four headings and two prevention controls that are mechanisms.
- Common errors: testing only on `localhost`; the script changing rules to "fix" things; prevention items like "be careful"; a fourth fault that is just one of the lab's three.
- A learner's fourth fault may differ; accept any fault that is reproduced, shown by output, and mapped to a layer.
