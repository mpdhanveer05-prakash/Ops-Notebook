# C06-LAB12 Latency and revenue report

> Lesson: [C06-L12 Reports with awk](../../lessons/L12_Reports_With_Awk.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (run locally with GNU awk and gawk in POSIX mode standing in for mawk; not yet run with real mawk, on the course VMs or in CI)

## Objective

Write `report.sh`, which uses awk (and `sort`) to report latency per endpoint from an orders-api log and revenue per menu item from an orders export joined with a price list - with identical output under mawk and gawk.

## Environment and cost

ubu1 or rocky1. Free. `setup.sh` installs `mawk` and `gawk` (on Rocky, mawk comes from EPEL) and uses `python3` to generate data. Work directory `~/c06-lab12`.

## Prerequisites

C06-L12 sections 4 and 7.

## Tools and versions

| Tool | Version written against |
|---|---|
| mawk | 1.3.4 (Ubuntu 24.04 default awk) |
| gawk | 5.2 (Ubuntu 24.04 package), 5.1 (Rocky 9 default awk) |
| Python 3 | data generator and checker only |

## What you will build

```text
~/c06-lab12/
├── app.log        5,000 orders-api lines + a 2-line stack trace
├── orders.csv     order_id,item,qty,status  (3,000 orders + 1 order for an unknown item)
├── prices.csv     item,price_cents
└── report.sh      you write it
```

## The specification

`report.sh [DIR]` (default: current directory) prints exactly this structure:

```text
== latency by endpoint
endpoint count avg_ms max_ms over_500ms
GET /api/inventory 729 470.6 2956 32.0%
...
== revenue by item (paid orders)
item qty revenue
mocha 527 2002.60
...
```

- Endpoints are `METHOD PATH`, sorted in byte order; `avg_ms` has one decimal, `over_500ms` is the percentage of that endpoint's requests with latency **above** 500 ms, one decimal and a `%`.
- Revenue counts only orders with status `paid`, uses `qty * price_cents`, prints euros with two decimals, sorted by revenue descending (ties by item name).
- Lines without `method=`, `path=` and `latency_ms=` are ignored. An order for an item missing from the price list is reported on **standard error** (mention the item name) and left out.
- Columns may be separated by any number of spaces. Use `awk` and `sort` only (no gawk-only functions, no Python).

## Steps

1. `bash setup.sh`. Note which awk you have: the script prints `awk is ...`.
2. Start with the revenue join (lesson 7.7), then the latency section (lesson 7.6).
3. Compare with both awks: `mkdir -p /tmp/m && ln -sf "$(command -v mawk)" /tmp/m/awk && PATH=/tmp/m:$PATH ./report.sh > m.txt`, the same with gawk, then `diff m.txt g.txt`.
4. `bash check.sh` from the lab folder.

## Validation

`check.sh` runs your script twice with `awk` mapped to mawk and to gawk, compares each output (blanks normalised) with a report computed in Python, checks that `matcha` is reported on standard error, and that both outputs are byte-identical.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Lines in a different order under mawk | `for (k in a)` order | Pipe through `sort` |
| `asort` / `PROCINFO` errors under mawk | gawk-only feature | Sort outside awk |
| Revenue slightly off, like `1752.2999` | Summing euros as floats | Sum cents (integers), divide when printing |
| Headers counted as data | No `FNR == 1 { next }` | Put it as the first rule |
| A stack-trace line creates an endpoint `" "` | No check for missing fields | `next` when method, path or latency is empty |

## Cleanup

`bash cleanup.sh`; `bash check.sh --cleaned`.

## Stretch goals

- Add a p95 latency column per endpoint (collect values per endpoint, sort them outside awk, or use gawk explicitly and say so).
- Let `report.sh` read `-l LIMIT` for the slow threshold and pass it with `-v`.
