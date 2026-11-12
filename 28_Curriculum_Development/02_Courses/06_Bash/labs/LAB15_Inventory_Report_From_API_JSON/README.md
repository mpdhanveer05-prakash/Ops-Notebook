# C06-LAB15 Inventory report from API JSON

> Lesson: [C06-L15 Querying and transforming JSON with jq](../../lessons/L15_Querying_And_Transforming_JSON_With_Jq.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft (scripts pass `bash -n` and ShellCheck, the stub API and the Python reference were run locally; jq was not available there, so `solution.sh` and `check.sh` have **not** been run end to end yet - CI on Ubuntu 24.04, where jq is preinstalled, is the first full run)

## Objective

Write `inventory-report.sh`, a jq-based script that turns Brewbase API JSON and saved cloud-CLI and kubectl output into five reports - and refuses to report when the data is not what it expects.

## Environment and cost

ubu1 or rocky1. Free. Needs `jq`, `curl` and `python3` (the stub API is Python's built-in web server on `127.0.0.1:8065`; the checker uses port 8066). No cloud account or cluster: the AWS and Kubernetes outputs are saved samples.

## Prerequisites

C06-L15 sections 4 and 7.

## Tools and versions

| Tool | Version written against |
|---|---|
| jq | 1.7.1 (Ubuntu 24.04); 1.6 on Rocky 9 also works for this lab |
| curl | distribution version |

## What you will build

```text
~/c06-lab15/
├── api/inventory.json  api/orders.json          served by the stub at http://127.0.0.1:8065/
├── samples/ec2-describe-instances.json            saved "aws ec2 describe-instances" output
├── samples/kubectl-get-pods.json                  saved "kubectl get pods -o json" output
├── serve-api.sh                                   start/stop the stub
└── inventory-report.sh  ->  out/low-stock.tsv  out/orders-by-status.csv  out/unowned-instances.txt
                             out/pods-not-running.txt  out/inventory-updated.json
```

## The specification

`inventory-report.sh [BASE_URL] [OUTDIR]` (defaults `http://127.0.0.1:8065` and `out`) fetches `/inventory.json` and `/orders.json`, reads `samples/` from the current directory and writes:

| File | Content |
|---|---|
| `low-stock.tsv` | items with `stock < reorder_level`, sorted by sku: `sku TAB name TAB stock TAB reorder_level` (jq `@tsv`) |
| `orders-by-status.csv` | header `"status","count","total_cents"`, then one `@csv` line per status, sorted by status |
| `unowned-instances.txt` | InstanceIds without a tag whose key is exactly `owner` (lowercase), one per line |
| `pods-not-running.txt` | `name phase` for pods whose phase is not `Running` |
| `inventory-updated.json` | the inventory with `reorder_level` of the item `$BB_SKU` (default `MILK-WHL`) set to the **number** `$BB_LEVEL` (default 36), everything else unchanged |

Before writing anything, check with `jq -e` that every item has a string `sku` and numeric `stock` and `reorder_level`, and every order a string `status` and numeric `total_cents`. On bad data: message on stderr, exit 1, no reports. If the API cannot be fetched: exit 2. Pass `BB_SKU` and `BB_LEVEL` with `--arg`/`--argjson`.

## Steps

1. `bash setup.sh` (starts the stub). Try `curl -fsS http://127.0.0.1:8065/inventory.json | jq '.items[0]'`.
2. Develop each filter on the command line (lesson section 7), then put it in the script.
3. Add the shape check at the top; test it by editing a copy of `api/inventory.json`, deleting one `stock`, and serving the copy: `bash serve-api.sh start /path/to/copy 8070`.
4. Run `./inventory-report.sh` and inspect `out/`.
5. `bash check.sh` from the lab folder.

## Validation

`check.sh` starts its own stub on port 8066, runs your script with `BB_SKU=CUP-08 BB_LEVEL=16` into a temporary folder, compares the four text files byte for byte and the JSON file as data with outputs computed in Python, checks that `--arg` is used, then serves an inventory where one item has no `stock` and expects a non-zero exit, a message on stderr and no `low-stock.tsv`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `curl: (7) Failed to connect` | Stub not running | `bash serve-api.sh start ~/c06-lab15/api` |
| `Cannot iterate over null` on instances | An instance has no `Tags` | `.Tags[]?` |
| `...0005` missing from unowned list | Matching `Owner` case-insensitively | Keys are case-sensitive; the rule is exactly `owner` |
| `reorder_level` became `"16"` | `--arg` makes a string | `--argjson` |
| Reports written from bad data | Shape check after the reports, or no `-e` | Check first with `jq -e`, exit before writing |
| CSV numbers quoted | Numbers turned into strings | Keep `length` and `add` as numbers |

## Cleanup

`bash cleanup.sh` stops the stub and removes `~/c06-lab15`; `bash check.sh --cleaned` confirms.

## Stretch goals

- Add `--format json` that writes all reports as one JSON document instead of five files.
- Read the real outputs: if you have an AWS account or a kind cluster (C15), run your filters on live `aws ec2 describe-instances` or `kubectl get pods -A -o json`.
- Port one filter to `yq` (C06-L16) and compare.
