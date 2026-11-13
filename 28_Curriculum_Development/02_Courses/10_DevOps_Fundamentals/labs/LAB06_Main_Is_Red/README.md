# C10-LAB06 Main is red

> Lesson: [C10-L06 Continuous integration, delivery and deployment](../../lessons/L06_Continuous_Integration_Delivery_And_Deployment.md) · Tier: `saas-free` (the local part needs no account) · Cost: free · About 90 minutes · Status: draft · Broken start: yes

## Objective

The `main` branch of a tiny Brewbase menu service is failing after two merged pull requests. Read the history and test output to find which change broke it and why each pull request's checks did not catch it, fix it through a branch and a merge, cover the failure with a test, and write down the branch protection settings that would have prevented it.

## Environment and cost

**Part 1 (automated, local, required):** any machine with Bash, Git 2.28 or newer and Python 3.8 or newer. No network, no account, free.

**Part 2 (manual, optional, needs a free GitHub account):** push the repository to your own public GitHub repository, watch the Actions run and set branch protection. GitHub-hosted runner minutes are free for public repositories; a private repository draws on the GitHub Free plan's monthly allowance. Part 2 was not run when this lab was written (see the status note at the end).

## Prerequisites

C10-L06 read; C09 (branch, commit, merge, pull request). Comfort reading a Python traceback.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Git | 2.28+ | recorded with 2.56.0; `git init -b main`, `git bisect run` |
| Python | 3.8+ | recorded with 3.13.17; only `unittest` from the standard library |
| Bash | 4+ | `setup.sh`, `check.sh`, `solution.sh`, `cleanup.sh`, `run_ci.sh` |

## What you will build (sketch)

```text
~/c10-lab06/brewbase-menu/           a git repository created by setup.sh
  .github/workflows/ci.yml           what the CI server runs: the unit tests
  run_ci.sh                          the same command, to run locally
  menu_service/menu.py               the menu and price labels
  tests/                             unit tests
  tag broken-main                    the red state you start from (do not delete)
```

## Steps

### Step 1: set up and see red

```bash
cd labs/LAB06_Main_Is_Red             # the lab folder
bash setup.sh
cd ~/c10-lab06/brewbase-menu
./run_ci.sh 2>&1 | tail -4
```

```text
----------------------------------------------------------------------
Ran 5 tests in 0.01s

FAILED (errors=3)
```

Read the first traceback. It ends with `ValueError: Unknown format code 'd' for object of type 'float'`. Write down which line raised it and which value was a float.

### Step 2: read the history

```bash
git log --graph --oneline --all
git show --stat HEAD~1      # the last merge
```

Draw the graph. Two branches were created from the same starting commit; one changed the unit of prices, the other added an item using the old unit. Answer: was each branch green on its own? (Check out each branch tip and run `./run_ci.sh`; return to main with `git checkout main`.)

### Step 3: find the first bad commit with git bisect

```bash
GOOD=$(git rev-list --max-parents=0 HEAD)
git bisect start HEAD "$GOOD"
git bisect run ./run_ci.sh
git bisect reset
```

Bisect runs `run_ci.sh` at commits between the good and the bad one and reports the first bad commit. Note that it is a **merge commit**: no single pull request was wrong; the combination was.

### Step 4: explain why the pull request checks were green

Create `ANALYSIS.md` at the top of the repository (you will commit it in step 6). Write: the first 7 or more characters of the commit id that `git bisect` reported; three to six sentences on what each pull request changed, why each passed its own checks, and what had to be true to catch the combination (PR 2's tests had to run against a main that already contained PR 1), using the word *semantic* or *combination*; and whether you chose revert or forward fix and why (the word *revert* or *forward*).

### Step 5: fix forward through a branch

```bash
git checkout -b fix-oat-latte-price
```

Edit `menu_service/menu.py` so every price is an integer number of cents (the oat latte is 460), and add a test to `tests/test_menu.py` that fails if any price in `MENU` is not an `int` (use `assertIsInstance(price, int)` inside a loop). Run `./run_ci.sh` until green, then:

```bash
git add -A && git commit -m "Fix main: oat latte price in cents, add regression test"
git checkout main
git merge --no-ff fix-oat-latte-price -m "Merge pull request #3: fix red main"
```

A revert of the second merge (`git revert -m 1 MERGE_COMMIT_ID`, using the id of the second merge) is an equally valid first response; the check accepts any fix that leaves main green with a regression test. If you revert, also add the oat latte again later in a new pull request in cents.

### Step 6: write `PROTECTION.md`

At the top level of the repository, list the branch protection settings that would have stopped this: require a pull request, **require status checks** (name the check `test`), **require branches to be up to date before merging** (or a merge queue), no bypass. Add two sentences saying why PR 2's green check was not enough. Commit `PROTECTION.md` and `ANALYSIS.md` on main (or via another branch).

### Step 7: check your work

```bash
cd ~/c10-lab06/brewbase-menu
git status          # clean
bash ~/path/to/lab/check.sh
```

Run `check.sh` from the lab folder (set `LAB_DIR` if you moved the working folder). Expected:

```text
PASS tests are green on the current checkout
PASS you are on main
PASS working tree is clean (everything committed)
PASS main has 4 commit(s) after the broken state
PASS the fix arrived through a merge of a branch (pull-request style)
PASS a regression test checks that prices are integers
PASS workflow still runs the tests on pull requests
PASS workflow uses no retired runner, artifact action or old checkout
PASS PROTECTION.md names required status checks and up-to-date branches or a merge queue
PASS ANALYSIS.md cites the first bad commit (xxxxxxx)
PASS ANALYSIS.md explains the combination of the two pull requests
PASS ANALYSIS.md says whether you reverted or fixed forward
```

The number of commits after the broken state depends on how many commits you made. After `setup.sh` and before your fix, `check.sh` fails (that is the broken start).

### Part 2 (optional, manual): the same thing on GitHub

1. Create an empty **public** repository in your GitHub account. Add it as a remote and push `main` and the branches: `git remote add origin URL`, `git push -u origin main --tags`, `git push origin --all`. (From the state **after** `setup.sh`, before your fix.)
2. Open the Actions tab. The workflow runs on pushes to main; read the log of the red run and compare it with your local output.
3. Open pull requests for the two branches and merge them in the order of the history. Note what the "up to date" button does.
4. In the repository settings, add a branch ruleset for `main` with the settings from your `PROTECTION.md` and try to merge a failing change. Do not enable settings that need a paid plan; a public repository has the rules you need.
5. Delete the repository when finished, or keep it for C11.

## Validation

`check.sh` checks, in the local repository: tests green on the current checkout; on `main`; working tree clean; at least one commit after the tag `broken-main`; the fix merged from a branch; a regression test using `isinstance` or `assertIsInstance` with `int`; the workflow still has a `pull_request` trigger and runs `unittest` with no retired items (DEP-38, DEP-51); `PROTECTION.md` mentions status checks and up-to-date branches or a merge queue; `ANALYSIS.md` cites the id of the first bad commit and mentions a semantic conflict or combination and revert or forward. It cannot check Part 2 or the quality of your explanation. Self-review: do you know which pull request was "wrong"? (Neither: the combination.)

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `git init -b` is not recognised | Git older than 2.28 | Upgrade Git |
| `python3` not found or opens the Microsoft Store | Only `python` is installed (Windows) | `export PYTHON=python` before running the scripts |
| `git bisect run` reports the wrong commit | Stale `.pyc` files | `run_ci.sh` already sets `PYTHONDONTWRITEBYTECODE=1`; delete `__pycache__` folders if you ran Python another way |
| `check.sh` says "no commit after the broken state" | You committed on a branch and did not merge, or the tag was moved | Merge your fix branch into main; do not delete the tag `broken-main` |
| `check.sh` says "tests fail on the current checkout" | You are on a branch, or the fix is incomplete | `git checkout main`, run `./run_ci.sh` and read the first traceback |
| Merge conflict in `menu.py` | You edited it on two branches | Resolve by hand, run the tests, commit the merge |
| Actions run does not start on GitHub (Part 2) | Actions disabled for the repository, or the workflow is not on the default branch | Enable Actions in the settings; push `.github/workflows/ci.yml` to `main` |

## Cleanup

```bash
bash cleanup.sh
```

Removes `~/c10-lab06`. Delete your GitHub repository separately if you made one.

## Stretch goals

- Add a second job to the workflow that runs `python3 -m unittest` against Python 3.13, and discuss what the matrix costs and what it buys.
- Write a small script that checks every value in `MENU` is an int and call it from `run_ci.sh` before the tests (a fast gate before the slow one).
- Explain what a merge queue does that "require branches to be up to date" does not, and when you would choose each.

## Status note

Part 1 (local repository, bisect, fix, checks) was run in Git Bash on Windows with Git 2.56.0 and Python 3.13.17 on 2026-11-13. Part 2 and the workflow file `ci.yml` were **not** run on GitHub; the action major version (`actions/checkout@v5`) must be checked against the current release before use.
