# C16-L09 Cloud firewalls, stateful and stateless: reference solution

**Not executed.** The commands below were written on a machine without Linux network namespaces and `nftables` and have not been run by the authors; they follow the LAB08 and LAB09 scripts, which have the same status. Run them on Ubuntu 24.04 and correct any difference before relying on them.

## Part 1: stateful rule set for the db namespace

```bash
sudo ip netns exec c16-db nft -f - <<'N'
flush ruleset
table inet c16db {
  chain input {
    type filter hook input priority 0; policy drop;
    iifname "lo" accept
    ct state established,related accept
    ip saddr 10.10.2.10 tcp dport 5432 accept
  }
}
N
```

One allow rule, default deny, replies automatic.

## Part 2: stateless router rules for app to db

```bash
# request: app -> db on 5432
sudo ip netns exec c16-rtr nft insert rule inet c16acl forward iifname '"r-app"' oifname '"r-db"' \
  ip saddr 10.10.2.10 ip daddr 10.10.3.10 tcp dport 5432 accept
# reply: db -> app, from 5432 to the ephemeral range
sudo ip netns exec c16-rtr nft insert rule inet c16acl forward iifname '"r-db"' oifname '"r-app"' \
  ip saddr 10.10.3.10 ip daddr 10.10.2.10 tcp sport 5432 tcp dport 32768-60999 accept
```

Without the second rule the app-to-db connection hangs and `curl` reports `(28) Connection timed out`, exactly like the LAB09 web-to-app case: the request is allowed, the reply is dropped.

## Part 3: `test_policy.sh`

```bash
#!/usr/bin/env bash
# PASS/FAIL for the Brewbase policy on the LAB08/LAB09 network. Run with sudo.
rc=0
inns() { ip netns exec "$1" "${@:2}"; }
ok()   { local d=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS $d"; else echo "FAIL $d"; rc=1; fi; }
blk()  { local d=$1; shift; if "$@" >/dev/null 2>&1; then echo "FAIL $d"; rc=1; else echo "PASS $d"; fi; }
ok  "web -> app 3000 allowed"        inns c16-web curl -fsS -m 3 http://10.10.2.10:3000/healthz
ok  "app -> db 5432 allowed"         inns c16-app curl -fsS -m 3 http://10.10.3.10:5432/
blk "web -> db 5432 blocked"         inns c16-web curl -fsS -m 3 http://10.10.3.10:5432/
blk "host -> app blocked"            curl -fsS -m 2 http://10.10.2.10:3000/healthz
blk "web -> app 3001 blocked"        inns c16-web curl -fsS -m 3 http://10.10.2.10:3001/x
ok  "app -> internet 8000 allowed"   inns c16-app curl -fsS -m 3 http://198.51.100.1:8000/hello.txt
exit $rc
```

(The `python3 -m http.server 5432 --bind 10.10.3.10` stand-in must be running in the db namespace, serving any directory; the request needs a file to return, so create `index.html` in it.) The script is plain shell, was syntax-checked only, and was not executed.

## Part 4: `policy-notes.md` (sample)

```markdown
web -> orders-api 3000 is the "web calls orders-api" row: an allow at the app firewall (stateful) and a request and reply rule pair at the router (stateless). app -> postgres 5432 is the "orders-api calls postgres" row, with the same pair. Web to db has no row, so it is dropped by default deny at the db and by the router. The host reaches only web on 8080, the one internet-facing row. Replies are covered by connection tracking on app and db and by the ephemeral-range rules on the router. The egress rule I would add for app: allow outbound tcp 5432 to db and tcp 443 to the payment API addresses only, and drop the rest, after logging for a week to confirm nothing else is used.
```

## Marking

| Criterion | Evidence |
|---|---|
| Six PASS lines, one FAIL when the reply rule is removed | run the script, then delete the reply rule and run again |
| db rule set: policy drop, established/related, exactly one allow | Part 1 |
| Router set has no `ct state` | `nft list table inet c16acl \| grep -c 'ct state'` prints 0 |
| No `0.0.0.0/0` to a database port | all rules name 10.10.2.10 and 10.10.3.10 |
| Notes name tier rows and one egress rule | Part 4 |

Common weak answers: adding `ct state` to the router to make it "work" (that is stateful, not the exercise); opening 5432 from every address; skipping the proof that the missing reply rule causes the timeout.
