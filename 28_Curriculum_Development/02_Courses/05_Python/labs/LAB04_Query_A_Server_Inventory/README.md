# C05-LAB04 Query a server inventory

> Lesson: [C05-L04 Lists, dictionaries and sets for inventories](../../lessons/L04_Lists_Dictionaries_And_Sets_For_Inventories.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft (`setup.sh`, `solution.sh` and `check.sh` were run with CPython 3.13 on Windows under Git Bash and passed all 16 comparisons; not yet run on Ubuntu 24.04 or in CI)

## Objective

Load a provided inventory of 40 Brewbase hosts and answer eight operational questions with lists, dictionaries, sets, comprehensions, `sorted` with keys, and `collections`. Success: your output matches `expected.txt` line for line, and still matches when the checker adds two extra hosts to the inventory.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+. Free. Work in `~/c05-lab04`.

## Prerequisites

- C05-L04 sections 4.1 to 4.9 and 7.4 to 7.7.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | standard library only |

## The data

`inventory.py` defines two names:

- `HOSTS`: a list of 40 dictionaries, each like `{'name': 'web-prod-01', 'role': 'web', 'env': 'prod', 'os': 'ubuntu-24.04', 'tags': ['pci'], 'patched': '2026-06-28'}`. `env` is `prod`, `staging` or `dev`; `tags` is a list (possibly empty); `patched` is an ISO date string.
- `MONITORED`: a set of the host names the monitoring system knows about.

The inventory is synthetic. End-of-life systems for this lab are `ubuntu-20.04` and `centos-7` (both retired; use Ubuntu 22.04/24.04 or Rocky/Alma in new builds).

## Steps

1. **Set up:** `bash setup.sh`. It creates `~/c05-lab04` with `inventory.py`, `expected.txt` and a starter `answers.py`. Open the data in a REPL first: `cd ~/c05-lab04 && python3 -i -c "from inventory import HOSTS, MONITORED"`, then look at `HOSTS[0]`, `len(HOSTS)`, `MONITORED`.
2. **Answer each question** in `answers.py`. Every answer is printed on its own line, starting with `Q1` ... `Q8` and a space:

| Line | Question | Output format |
|---|---|---|
| Q1 | How many hosts per environment? | `Q1 dev=14 prod=.. staging=..` (environments sorted by name) |
| Q2 | Which production hosts run an end-of-life OS? | `Q2 name,name,...` (names sorted, comma-separated, no spaces) |
| Q3 | Which roles have **no** staging host? | `Q3 role,role` (sorted) |
| Q4 | The three most common operating systems | `Q4 os:count,os:count,os:count` (highest count first; ties broken by OS name) |
| Q5 | Hosts tagged `pci` that are **not** in production | `Q5 name,name` (sorted) |
| Q6 | Production hosts per role | `Q6 role=n role=n ...` (roles sorted) |
| Q7 | Inventory versus monitoring, both directions | `Q7 unmonitored=a,b unknown=c,d` (each list sorted; `unmonitored` = in the inventory but not monitored, `unknown` = monitored but not in the inventory) |
| Q8 | The least recently patched **production** host of each role | `Q8 role:name(date) role:name(date) ...` (roles sorted) |

3. **Tools to reach for:** `Counter` (Q1, Q4, Q6), a set comprehension and set difference (Q3, Q7), a list comprehension with `sorted` (Q2, Q5), `defaultdict(list)` and `min(..., key=...)` (Q8). Q4 needs the sort key `(-count, name)`.
4. **Run it:** `cd ~/c05-lab04 && python3 answers.py`.
5. **Check:** `bash check.sh`.

## Validation

`check.sh` runs `answers.py` twice and compares each `Qn` line exactly:

- against `expected.txt` with the provided inventory;
- against a **hidden** inventory with two extra hosts (a `pci` staging cache on CentOS 7 and a third production database), which changes the answers to Q1 to Q8. A script that prints the expected lines as constants fails here.

Each comparison prints `PASS` or `FAIL`; the script exits non-zero if any fails. The final line is `All checks passed.` when everything is right.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ModuleNotFoundError: No module named 'inventory'` | Running from another directory | `cd ~/c05-lab04` first, or run `python3 ~/c05-lab04/answers.py` (the script's folder is searched) |
| Q4 differs only in the order of two systems | Ties follow input order in `most_common` | Sort with `key=lambda kv: (-kv[1], kv[0])` |
| Q3 prints an extra role | Set built from all hosts instead of staging hosts only | `{h["role"] for h in HOSTS if h["env"] == "staging"}` subtracted from all roles |
| Q7 has only one list correct | One direction of the difference missing | Compute `names - MONITORED` and `MONITORED - names` |
| Q8 prints the wrong date | Compared a name or used `max` | `min(group, key=lambda h: h["patched"])` over production hosts only |
| Output has `{'a', 'b'}` or `['a', 'b']` | Printed a collection instead of a joined string | `",".join(sorted(...))` |
| `FAIL hidden: Qn` but provided passes | Constant or special case in your code | Compute every answer from `HOSTS` and `MONITORED` |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab04`; `bash check.sh --cleaned` confirms. Copy `answers.py` somewhere first if you want to keep it.

## Stretch goals

- Print a ninth line, `Q9`, with the hosts that are in production, on an end-of-life OS **and** not monitored.
- Re-implement Q6 with a plain dictionary and `get(key, 0) + 1` instead of `Counter`, then compare the code.
- Turn each question into a function that takes `hosts` and returns a value, and print in a separate loop (preview of C05-L05).
