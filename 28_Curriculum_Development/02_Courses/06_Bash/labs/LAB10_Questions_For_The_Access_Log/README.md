# C06-LAB10 Questions for the access log

> Lesson: [C06-L10 Searching and slicing text](../../lessons/L10_Searching_And_Slicing_Text_Grep_Cut_Sort_Uniq_And_Friends.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (setup, solution, check and cleanup run locally in Git Bash with GNU tools; not yet run on the course VMs or in CI)

## Objective

Answer ten questions about one day of Brewbase front-end traffic, each with a one-line pipeline that finishes in under five seconds.

## Environment and cost

ubu1 or rocky1 (or the in-browser terminal). Free. `python3` generates the log (present on both VMs). Work directory `~/c06-lab10`; the log is about 25 MB.

## Prerequisites

C06-L10 sections 4 and 7; C06-L09 for patterns.

## Tools and versions

| Tool | Version written against |
|---|---|
| GNU grep | 3.11 (Ubuntu 24.04), 3.6 (Rocky 9) |
| GNU coreutils | 9.4 (Ubuntu 24.04), 8.32 (Rocky 9) |
| Python | 3.12 (Ubuntu 24.04), 3.9 (Rocky 9) - generator and checker only |

## What you will build

```text
~/c06-lab10/
├── access.log     200,000 lines, NGINX combined format + request time (seconds) as the last field
└── answers.sh     q01 ... q10, one function per question, each reading "$LOG"
```

The generator uses a fixed seed: everyone gets the same file, and the checker computes the answers independently in Python.

## Steps

1. `bash setup.sh`. Expected: `200000 .../access.log` and two sample lines. *Why:* a realistic, reproducible log.
2. `cd ~/c06-lab10 && export LC_ALL=C`. *Why:* byte-order sorting is faster and matches the checker.
3. Study one line and decide your delimiters: spaces for the IP, `"` for the request, status and user agent, `:` for the hour.
4. Fill in the functions in `answers.sh`. Allowed tools: grep, cut, sort, uniq, tr, head, tail, wc, paste, join, comm, column (no awk, sed or Python - those come later). Try each one: `. ./answers.sh; q01`.

   | Function | Question | Output format |
   |---|---|---|
   | q01 | Top 5 client IPs | `count ip`, most first |
   | q02 | Every status code | `count status`, most first |
   | q03 | Total 5xx responses | one number |
   | q04 | Totals and 5xx per hour | `HH total errors` for 00-23 in order |
   | q05 | The 5 slowest requests | `seconds path`, slowest first |
   | q06 | Requests from user agents starting `curl/` | one number |
   | q07 | Distinct client IPs | one number |
   | q08 | Top 3 paths that returned 404 | `count path` |
   | q09 | POST requests to exactly `/api/orders` | one number |
   | q10 | Top 3 user agents | `count agent` |

5. `bash check.sh` from the lab folder.

## Validation

`check.sh` sources your `answers.sh`, runs each function with `timeout 5` on `access.log`, normalises runs of blanks (so `uniq -c` padding does not matter) and compares with the Python reference. Each question prints PASS or FAIL with the time taken.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| q02 shows dashes or sizes | Wrong quoted field | `cut -d'"' -f3` then field 2 |
| q04 misses hours or columns are swapped | `join` key or `-o` list | Join on field 2 of `uniq -c` output; `-o 0,1.1,2.1`; `-a 1 -e 0` |
| q05 has a user-agent word instead of a time | `cut -d' '` on a line with variable spaces | `grep -oE '[0-9]+\.[0-9]{3}$'` and `paste` |
| q09 too high | Matching `/api/orders/1234` too | Include the following ` HTTP/` in a `-F` pattern |
| A function takes more than 5 s | Sorting before filtering, UTF-8 locale | Filter first; `export LC_ALL=C` |
| `FAIL q..: function not defined` | Syntax error in `answers.sh` | `bash -n answers.sh` |

## Cleanup

`bash cleanup.sh`; `bash check.sh --cleaned` confirms `~/c06-lab10` is gone.

## Stretch goals

- Add q11: the share of 5xx per hour as a percentage (you will want awk - C06-L12).
- Time each answer with `time` with and without `LC_ALL=C`.
- Install `ripgrep` and compare `rg -c` with `grep -c` on the log.
