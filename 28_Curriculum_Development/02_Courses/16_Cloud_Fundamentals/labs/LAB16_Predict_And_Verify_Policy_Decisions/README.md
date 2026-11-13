# C16-LAB16 Predict and verify policy decisions

> Lesson: [C16-L16 Cloud identity and access management concepts](../../lessons/L16_Cloud_Identity_And_Access_Management_Concepts.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft · Automation: full

## Objective

Predict allow or deny for twelve Brewbase requests **before** running the evaluator, explain every decision by naming the deciding statement, and write least-privilege policies for three new roles that pass a test suite. Success: twelve predictions made and twelve explanations written, and all fourteen new-role tests pass with no wildcard actions or resources.

## Environment and cost

- Needs Bash (Linux, macOS, or Git Bash on Windows) and Python 3.9 or newer. Standard library only; no account, no network, no secrets.
- If your interpreter is called `python` and not `python3`, run `export PYTHON=python` first.
- Cost: none. Nothing leaves your machine.
- `policy_eval.py` is a teaching model written for this course in its own JSON format. It is not the policy engine of any cloud provider.

## Prerequisites

The lesson text of C16-L16, especially the five evaluation rules in section 4.5.

## What you will have at the end

```text
~/c16-lab16/
  policy_eval.py            the evaluator (do not edit)
  policies/brewbase.json    the Brewbase policy set (do not edit)
  requests_12.json          twelve requests to predict
  tests/new_roles_tests.json fourteen test cases for your new roles
  predictions.txt           you write: 12 lines like "1 Allow"
  explanations.md           you write: one line per request, "R1: ..." to "R12: ..."
  policies/new_roles.json   you write: least-privilege policies for three roles
```

## Steps

### 1. Create the lab folder

```bash
bash setup.sh
cd ~/c16-lab16
```

Expected:

```text
Lab folder ready: /home/you/c16-lab16
Next: write predictions.txt (12 lines like '1 Allow'), run the evaluator, then write explanations.md and policies/new_roles.json.
```

Run `bash check.sh` from the lab source folder. It must **fail** now (no predictions yet).

### 2. Predict

Read `policies/brewbase.json` (guardrails, identity policies, resource policies) and `requests_12.json`. Without running anything, write `predictions.txt`:

```text
1 Allow
2 Deny
...
```

Twelve lines, exactly `<number> Allow` or `<number> Deny`. Decide each request with the five rules of the lesson: look for a matching Deny first, then the guardrail ceiling, then an Allow whose conditions hold, otherwise deny.

### 3. Verify and explain

```bash
python3 policy_eval.py --policies policies/brewbase.json --requests requests_12.json
```

Each line shows the decision, the reason (`allowed by identity policy`, `implicit deny`, `explicit deny in guardrail|identity|resource`) and the deciding statement. A `near miss` line names a statement that matched action and resource but failed a condition. Write `explanations.md`, one line per request in the form `R5: Deny. <your explanation>`, at least a full sentence each (the check wants 25 or more characters after the colon). For every prediction that was wrong, add which rule you forgot.

### 4. Write three least-privilege roles

Create `policies/new_roles.json` with the same structure as `brewbase.json` (an `identity_policies` object keyed by role name; statements with `sid`, `effect`, `actions`, `resources`). Requirements:

| Role | Needs | Must not |
|---|---|---|
| `role/reporting` | read `db/orders`; read objects under `bucket/brewbase-reports/` | write anything, read `db/inventory`, upload reports |
| `role/inventory-api` | read and write `db/inventory`; read `secret/inventory-db` | read `db/orders`, read `secret/orders-db` |
| `role/log-shipper` | put objects under `bucket/brewbase-logs/` | read logs, write to backups, delete anything |

Rules: no `"*"` as a resource, no `"*"` or `"service:*"` as an action. Run the tests until they all pass:

```bash
python3 policy_eval.py --policies policies/brewbase.json --policies policies/new_roles.json --tests tests/new_roles_tests.json
```

Expected at the end: fourteen `PASS` lines and `14/14 tests passed`.

## Validation

From the lab source folder:

```bash
bash check.sh
```

Expected when finished (the INFO line reports how many of your predictions were right and is not a failure either way):

```text
PASS predictions.txt has 12 well-formed lines
PASS evaluator output matches the reference for all 12 requests
INFO 12 of 12 predictions matched the evaluator
PASS explanations.md explains all 12 requests (lines 'R<n>: ...')
PASS new roles use no wildcard actions or resources
PASS all new-role test cases pass (14/14 tests passed)
```

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Python was not found` or a Microsoft Store prompt (Windows) | `python3` is the Store alias | `export PYTHON=python` |
| `evaluator output differs from the reference` | `brewbase.json` or `policy_eval.py` was edited | Run `bash setup.sh` again (it restores them) |
| `explanations.md is missing or too short` | A line is not in the form `R<n>: <text>` or has under 25 characters after the colon | Check the exact prefix `R1: `, `R2: `, ... |
| New-role tests fail with "implicit deny" | A resource name or action is mistyped | Compare with the test file character by character |
| `wildcard grants` | A statement uses `storage:*` or resource `*` | Name the single action and the resource prefix |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes `~/c16-lab16`. Nothing else was created.

## Stretch goals

1. Add a `condition` with `source_ip_in` to `role/reporting` so that it works only from the reporting subnet, and add a must-deny test for an outside address.
2. Add an ABAC statement: allow `db:Read` on any database whose `resource_tag.team` equals the principal's `principal_tag.team` (look at how `_holds` in `policy_eval.py` reads tags from the request context).
3. Find one thing the real policy engine of your favourite cloud does that this model cannot express, and write two sentences about it.

*Verification status:* the scripted flow (setup, check before, solution, check after, cleanup) was run on Windows Git Bash with CPython 3.13 on 2026-11-13; it was not run on Ubuntu 24.04.
