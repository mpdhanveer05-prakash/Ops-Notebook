# C06-L15 Practical assignment: reference solution

Open only after you have a complete answer of your own.

**Verification status:** checked with `bash -n` and ShellCheck (no findings). jq was not available on the authoring machine, so the script itself was not run; the expected values below were computed from the LAB15 data with Python. Run it on ubu1 against the stub (`bash setup.sh` in LAB15) and compare.

## standup.sh

```bash
#!/usr/bin/env bash
# standup.sh - morning summary of Brewbase orders from the API (C06-L15 assignment)
# Usage: standup.sh [--since ISO_TIME] [BASE_URL]
# Exit: 0 summary printed, 1 unexpected data, 2 API unreachable or usage error
set -euo pipefail
since=""
if [[ ${1:-} == --since ]]; then
  [[ -n ${2:-} ]] || { echo "usage: $0 [--since ISO_TIME] [BASE_URL]" >&2; exit 2; }
  since=$2; shift 2
fi
base=${1:-http://127.0.0.1:8065}

orders=$(curl -fsS "$base/orders.json") || { echo "cannot fetch $base/orders.json" >&2; exit 2; }

jq -e 'type == "array" and all(.[]; has("status") and has("total_cents") and has("created_at"))' \
  <<< "$orders" > /dev/null || { echo "orders.json: an order lacks status, total_cents or created_at" >&2; exit 1; }

# Restrict to the time window once; every report below reads the filtered array.
window=$(jq -c --arg since "$since" 'map(select($since == "" or .created_at >= $since))' <<< "$orders")

echo "Orders by status:"
jq -r 'group_by(.status) | map([.[0].status, length]) | sort_by(-.[1])[] | @tsv' <<< "$window" | column -t
jq -r '[.[] | select(.status == "paid") | .total_cents] | add // 0
       | "Revenue: \(. / 100 | floor).\(. % 100 | tostring | if length < 2 then "0" + . else . end) EUR"' <<< "$window"
echo "Largest paid orders:"
jq -r 'map(select(.status == "paid")) | sort_by(-.total_cents)[:3][] | "\(.id) \(.total_cents)"' <<< "$window"
jq -r '[.[].customer.email // empty] | unique | "Distinct customers: \(length)"' <<< "$window"
```

## Expected output on the LAB15 data (no `--since`)

```text
Orders by status:
paid       26
cancelled  9
pending    4
refunded   1
Revenue: 123.50 EUR
Largest paid orders:
BB-000127 1030
BB-000138 870
BB-000118 850
Distinct customers: 40
```

## Notes

- jq has no `printf`; the revenue line builds `123.50` from `floor` of the euros and the cents padded to two digits. `@text` of `123.5` would lose the zero.
- `sort_by(-.[1])` sorts descending by count; `sort_by` is stable, so ties keep `group_by`'s alphabetical order.
- `$since == "" or .created_at >= $since` makes the option optional inside one filter; ISO-8601 timestamps in the same time zone compare correctly as strings.
- `.customer.email // empty` skips orders without a customer instead of counting `null` as an address.

## Marking notes

- Any use of shell interpolation inside a jq filter fails the task.
- The shape check must run before any output and make the script exit 1.
- `curl` without `-f` lets an HTML error page reach jq: deduct.
