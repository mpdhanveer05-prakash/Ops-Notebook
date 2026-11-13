# C10-L12 An end-to-end DevOps workflow walkthrough: reference solution

The reference below is the local rehearsal (Part A), which was run and verified: `setup.sh`, `solution.sh` and `check.sh` ran to completion with all checks passing, using Git 2.x and Python 3 on Windows (Git Bash). The GitHub part (Part B) was **not** executed when this was written; the evidence-pack structure below is what a correct Part B run should produce, with the numbers replaced by your own.

## Evidence pack (reference, from the rehearsal timeline)

**1. Steps, practice and evidence**

| # | Step | Practice | Evidence |
|---|---|---|---|
| 1 | ISSUE-1 "Add Oat Cortado to the menu", opened 09:00 | Backlog item with acceptance criteria | The issue and its timestamp |
| 2 | Branch `add-oat-cortado`, one commit at 09:40 | Small batch, trunk-based development | Commit with authored time |
| 3 | Pull request referencing ISSUE-1 | Peer review | PR page, review record |
| 4 | `test-and-build` run on the PR | Continuous integration | Check run, log |
| 5 | Merge at 10:30 with protection requiring the check | Keep main releasable | Merge commit, protection setting |
| 6 | Tag `v1.1.0`, artifact `dist/` built once | Build once, immutable name | Tag; uploaded artifact |
| 7 | `deploy` job finished 10:45 | Automated, repeatable release | Deployment record |
| 8 | `smoke-live` passed 10:48 | Fast feedback from the real environment | Job log: `SMOKE OK 5 items` |
| 9 | Faulty `v1.2.0` deployed 14:12; smoke failed 14:20; revert at 14:35; `v1.2.1` deployed 14:47; smoke passed 14:52 | Rollback by revert through the same pipeline | Revert commit, new tag, deployment records |
| 10 | Five-line note | Blameless learning | `blameless_note.md` |
| 11 | Backlog item "validate that every menu item has a numeric price" | Close the loop | New issue |

**2. Times**

- Change lead time = 10:45 - 09:40 = **65 minutes** (first commit to production).
- Request lead time = 10:45 - 09:00 = 105 minutes (for context, from the issue).
- Detection time = 14:20 - 14:12 = **8 minutes**.
- Recovery time = 14:52 - 14:12 = **40 minutes** (failed deployment to restored service, the passing smoke check). The alternative definition ending at the revert's deployment gives 35 minutes; the pack must state which it used.

**3. Blameless note (five lines)**

```text
What happened: a menu change with a misspelled price key was merged and released as v1.2.0 and showed "$NaN" to customers.
Why it got through: the unit tests check ids and names but not prices, and the smoke check runs only after the release is live.
How we found out: the post-deploy smoke check failed 8 minutes after the release.
How we recovered: we reverted the merge and released v1.2.1 through the same pipeline; recovery took 40 minutes.
What we will change: add a test that every menu item has a numeric price, so this fails before it is released (new backlog item).
```

**4. Pipeline improvement.** Add the price test to `tests/test_menu.py` (and make the build fail, not print `$NaN`, on a missing price). Justification: the fault passed all pre-release checks and cost 40 minutes of recovery; the test would have failed the pull request, so the fault would never have reached customers.

## Marking notes

- Part B evidence: the Actions history shows two change deployments (the good one and the faulty one) and one revert deployment, with the failed `smoke-live` visible on the faulty run.
- Times must be consistent with the timestamps and state their definition and time zone; accept either recovery definition if declared.
- The note must have exactly five lines, name no person and end in a system change.
- A lead time computed from merge or from issue creation is a defect against the DORA definition unless it is clearly labelled as a different measure.
- Check that the learner's own fault passes the unit tests but fails the smoke check; if the fault fails the tests, the learner has not shown the feedback gap (credit partially).

## What to check on the pipeline file

If a Part B run shows warnings about deprecated action runtimes, update the action versions (`checkout`, `setup-python`, `upload-pages-artifact`, `deploy-pages`) to the latest majors. The workflow file in the template was written against the versions named in the lab README and was not executed on GitHub, so a first real run may need small corrections: record them as a finding.
