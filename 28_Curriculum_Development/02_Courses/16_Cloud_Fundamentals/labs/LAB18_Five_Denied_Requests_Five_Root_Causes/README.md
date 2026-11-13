# C16-LAB18 Five denied requests, five root causes

> Lesson: [C16-L18 Troubleshooting: access denied](../../lessons/L18_Troubleshooting_Access_Denied.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft · Automation: full · Starts from a broken environment

## Objective

Five Brewbase operations fail with "access denied". For each, find the deciding statement and its root cause, fix the policies with the narrowest possible change (no wildcard access), and prove the fix with the evaluator's test suite. Success: all five requests allowed and all twelve "must deny" tests still denied.

## Environment and cost

- Needs Bash (Linux, macOS, or Git Bash on Windows) and Python 3.9 or newer, standard library only. No account, network or secret.
- If your interpreter is called `python` and not `python3`, run `export PYTHON=python` first.
- Cost: none. The evaluator is a teaching model written for this course, not a real provider's engine.

## Prerequisites

C16-L16 (the evaluator and the five rules) and the lesson text of C16-L18.

## What you will work with

```text
~/c16-lab18/
  policy_eval.py              the evaluator (do not edit)
  policies/guardrails.json    organisation guardrails: READ-ONLY, you may not change it
  policies/account.json       the account's policies: contains the faults you must fix
  requests_failing.json       the five failing requests (you may change a request's context, never its principal, action or resource)
  tests/must_deny.json        twelve requests that must stay denied
  diagnosis.md                you write
```

## Steps

### 1. Create the broken environment

```bash
bash setup.sh
cd ~/c16-lab18
```

Expected:

```text
Broken environment ready in /home/you/c16-lab18
Run: python3 policy_eval.py --policies policies/guardrails.json --policies policies/account.json --requests requests_failing.json
```

Run `bash check.sh` from the lab source folder. It must **fail** now.

### 2. Establish the baseline

```bash
python3 policy_eval.py --policies policies/guardrails.json --policies policies/account.json --tests tests/must_deny.json
```

Expected: twelve `PASS` lines and `12/12 tests passed`. This is your safety net.

### 3. Diagnose

```bash
python3 policy_eval.py --policies policies/guardrails.json --policies policies/account.json --requests requests_failing.json
```

Five requests print `DENY`. For each, use the four questions (who, what action, on what, under what conditions) and the evaluator's reason to write down: the deciding statement (layer and `sid`, or "none"), and one of the five causes. The five requests have five different causes. Expected shape of the first run (your job is to explain it):

```text
  1 DENY  role/worker queue:Receive queue/order-processing  [implicit deny: no statement allows this; -]
  2 DENY  role/orders-api db:Write db/orders  [explicit deny in identity; identity:role/orders-api:freeze-writes-2024-migration]
  3 DENY  role/backup-job storage:PutObject ...  [explicit deny in guardrail; guardrail:G-EU-ONLY:G-EU-ONLY]
  4 DENY  role/orders-api queue:Send queue/order-processing  [explicit deny in resource; resource:queue/order-processing:queue-vpc-only]
  5 DENY  role/ci-deploy deploy:Update env/prod  [implicit deny: no statement allows this (an allow exists but its condition failed); -]
        near miss: identity:role/ci-deploy:ci-prod failed ['mfa']
```

### 4. Fix, narrowly

Edit `policies/account.json` (and, for the guardrail case, the request's `context`). Rules:

- You may **not** edit `policies/guardrails.json`; the check compares it with the shipped copy. A guardrail is the organisation's; change the request so that it complies.
- You may change a request's `context` values, but not its `principal`, `action` or `resource`.
- No statement may gain `"*"` as a resource or `"service:*"` / `"*"` as an action.
- An Allow cannot fix an explicit Deny: change the Deny (narrow it), not the Allows.
- For a failed condition, prefer a condition that really describes who should be allowed (for example the CI runner network) to deleting it.

After each edit, rerun step 3. Rerun step 2 as well; the must-deny tests must keep passing.

### 5. Write `diagnosis.md`

One line per failure, exactly in this form:

```text
F1: cause=missing-allow. <your explanation of the deciding statement and your fix>
```

Labels: `missing-allow`, `explicit-deny`, `guardrail`, `resource-policy`, `condition`. The explanation after the first sentence must be at least 20 characters. F1 to F5 follow the order of `requests_failing.json`.

## Validation

From the lab source folder:

```bash
bash check.sh
```

Expected when finished:

```text
PASS guardrails.json unchanged
PASS request log still describes the same five operations
PASS all 5 failing requests are now allowed
PASS all 12 must-deny tests still deny (12/12 tests passed)
PASS no wildcard allow statements were added
PASS diagnosis.md names the right cause for F1-F5
```

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `guardrails.json was modified` | The read-only file was changed or replaced | Run `bash setup.sh` again (it restores it) and fix the request instead |
| `only N of 5 failing requests are allowed` | A fix did not take effect, or targets the wrong statement | Rerun step 3 and read the reason text for the request that still fails |
| A must-deny test now allows | The fix was too broad | Narrow the statement to one action and one resource; see which test failed with `grep FAIL tests.out` |
| `wildcard allow statements found` | A new Allow uses `*` | Replace with the single action and the exact resource |
| `diagnosis.md ... wrong cause` | A label is wrong or the format differs | Check the exact `F<n>: cause=<label>. ` prefix |
| `Python was not found` (Windows) | `python3` is the Store alias | `export PYTHON=python` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes `~/c16-lab18`. Nothing else was created.

## Stretch goals

1. Add one more "must deny" test for each of your five fixes (the boundary of what you just allowed) and show that they pass.
2. Write the policy-change note you would attach to a real change request for fix 3 (the guardrail case), as a request to the guardrail's owner for a documented exception, including the risk.
3. Describe how you would find the same five causes in a real AWS, Azure or Google Cloud account (which simulator or audit log for which category); check current documentation for names.

*Verification status:* the scripted flow (setup, check before, solution, check after, cleanup) was run on Windows Git Bash with CPython 3.13 on 2026-11-13; it was not run on Ubuntu 24.04.
