# C11-L22 Practical assignment: reference solution and marking notes

## bluegreen.sh

The reference is `labs/LAB22_*/files/solution/bluegreen.sh`. Additions for the assignment:

```bash
# latency gate inside smoke()
t="$(curl -s -o /dev/null -w '%{time_total}' "http://127.0.0.1:$port/orders")"
awk -v t="$t" 'BEGIN{exit !(t < 0.3)}' || { echo "SMOKE FAIL: /orders took ${t}s on $colour"; return 1; }

# concurrency guard at the start of cmd_release
exec 9>state/lock
flock -n 9 || { echo "another release is running"; exit 1; }
```

A build made with `./build-image.sh v3-slow INVENTORY_LATENCY_MS=800` answers `/orders` in about 0.8 s and must be refused with `SMOKE FAIL: /orders took ...`.

## Expected evidence

- k6 summary with zero failed requests during `release v2` and `rollback` (exit status 0).
- `release v3-bad` output ending in `REFUSING to switch`, exit status 1, `state/active` unchanged.
- `release v3-slow` refused by the latency gate.
- Two simultaneous `./bluegreen.sh release v2 &` runs: one proceeds, the other prints `another release is running` and exits 1; `state/history.log` shows one switch.

## Runbook (what a good one contains)

1. **Release:** `./bluegreen.sh release <tag>`; the script deploys to the idle colour, smoke-tests, switches, verifies.
2. **Roll back:** `./bluegreen.sh rollback`; valid only while the previous colour is warm and unchanged.
3. **Public version did not change:** check the router configuration inside the container (`nginx -T`), whether the reload ran and was accepted, and layers in front of the router (CDN, client caches, long-lived connections).
4. **Warm period:** for example 30 minutes, long enough for the metrics to settle and for long-lived streams to end; after that the old colour is retired and rollback means redeploying the previous digest.
5. **Cannot be rolled back:** contract migrations, messages and emails already sent, payments taken, data written in a new format the old version cannot read.

## Marking

| Criterion | Points |
|---|---|
| Atomic, tested, graceful switch; verified from outside | 3 |
| Smoke test with a marked synthetic transaction; refused release before switching | 3 |
| Second gate works and is demonstrated with a failing build | 3 |
| Concurrency guard demonstrated | 3 |
| Runbook completeness and accuracy | 3 |

Pass: 12 of 15 with no zero in the first two criteria.
