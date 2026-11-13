# C10-LAB12 Ship a Brewbase menu change end to end

> Lesson: [C10-L12 An end-to-end DevOps workflow walkthrough](../../lessons/L12_An_End_To_End_DevOps_Workflow_Walkthrough.md) · Tier: `saas-free` · Cost: free on a public GitHub repository · About 150 minutes · Status: draft

## Objective

Trace one change from backlog item to production and back to learning: create an issue, implement a small menu change through a pull request, tag a release and watch it deploy; then ship a deliberately faulty change, detect it with the smoke check, revert it through the same pipeline and write a five-line blameless note. Compute lead time and recovery time from the timestamps.

## Environment and cost

- **Part A, local rehearsal** (about 30 minutes): Bash, Git and Python 3.12+ on Linux, macOS, or Git Bash on Windows. Offline and free. Uses a local stand-in for the pipeline.
- **Part B, the real exercise** (about 120 minutes): a free GitHub account and a **public** repository. GitHub Actions minutes and GitHub Pages are free for public repositories; a private copy would draw on your plan's monthly allowance. No cloud account is used. This part cannot be scripted without your credentials, and the workflow file was not executed on GitHub when this lab was written: read the Actions logs carefully and compare with what the lesson describes.

## Prerequisites

C10-L12 read; C09 (branches, pull requests, tags, `git revert`); C10-L06 (CI, CD, deployment vs release).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Git | 2.40+ | `git switch`, `git revert -m 1` |
| Python | 3.12+ | standard library only; `PYTHON=python` if `python3` is not found |
| GitHub account | free | Part B only; public repository, Actions and Pages enabled |
| Actions used | `actions/checkout@v4`, `actions/setup-python@v5`, `actions/upload-pages-artifact@v3`, `actions/deploy-pages@v4` | check the latest major version of each before you use the file (lesson section "What changed") |

## What you will build (sketch)

```text
brewbase-web/
  menu.json  build.py  smoke.py  src/index.template.html  tests/test_menu.py
  .github/workflows/pipeline.yml     tests + build on PR/main; deploy to Pages and live smoke check on tag v*
```

## Part A: local rehearsal (offline)

```bash
cd LAB12_Ship_A_Brewbase_Menu_Change_End_To_End
bash setup.sh                           # repository ~/c10-lab12/brewbase-web with v1.0.0 deployed
cd ~/c10-lab12/brewbase-web
```

The local pipeline is `bash ~/c10-lab12/tools/pipeline.sh deploy TAG DEPLOY_TS SMOKE_TS`, which runs the unit tests, builds, "deploys" to `~/c10-lab12/site`, appends to `~/c10-lab12/deployments.log` and smoke-checks the result. Timestamps are arguments so you can give a realistic timeline (UTC, `2026-11-16T10:45:00Z`).

1. **Backlog item.** `cat ~/c10-lab12/issues.log` shows ISSUE-1, opened at 09:00: "Add Oat Cortado to the menu".
2. **Branch and commit.** `git switch -c add-oat-cortado`, add an item to `menu.json` (`{"id": "oat-cortado", "name": "Oat Cortado", "price": 3.90}`), run `python3 -m unittest discover -s tests`, commit with `GIT_AUTHOR_DATE=2026-11-16T09:40:00Z GIT_COMMITTER_DATE=2026-11-16T09:40:00Z git commit -am "Add Oat Cortado (ISSUE-1)"`.
3. **Merge and release.** `git switch main`, merge with `--no-ff` (set the two date variables to 10:30 on the merge too), `git tag v1.1.0`, run the pipeline with deploy time 10:45 and smoke time 10:48.
4. **Faulty change.** Add an item with the price key misspelled (`"prize": 4.50`), merge, tag `v1.2.0`, deploy (14:12, smoke 14:20). The unit tests pass; the smoke check fails.
5. **Recover.** `git revert -m 1 HEAD` (the merge commit), tag `v1.2.1`, deploy (14:47, smoke 14:52).
6. **Compute.** `python3 ~/c10-lab12/tools/lead_time.py ~/c10-lab12`.
7. **Note.** Write five lines to `~/c10-lab12/blameless_note.md`: what happened, why it got through, how we found out, how we recovered, what we will change.
8. **Check.** `bash check.sh` from the lab folder.

Expected (with the timestamps above):

```text
{
  "good_release": "v1.1.0",
  "change_lead_time_minutes": 65,
  "failed_release": "v1.2.0",
  "recovery_release": "v1.2.1",
  "recovery_time_minutes": 40,
  "detection_time_minutes": 8
}
```

`bash solution.sh` performs all of Part A for you (use it to compare).

## Part B: the real exercise on GitHub

1. **Create the repository.** Make a new **public** repository named `brewbase-web` under your account (no secrets are needed). Copy the contents of `files/template_repo/` into it, commit to `main`. In Settings, Pages, set the source to "GitHub Actions". Under Settings, Branches, add a rule for `main` requiring pull requests and the status check `test-and-build` (setting this up properly is part of the learning; if the check does not appear in the list yet, run the workflow once first).
2. **First release.** `git tag v1.0.0 && git push origin v1.0.0`. Open the Actions tab and watch the three jobs (`test-and-build`, `deploy`, `smoke-live`). Open the Pages URL shown by the `deploy` job.
3. **Issue.** Create an issue "Add Oat Cortado to the menu" with acceptance criteria (it appears in the list with price 3.90, tests pass, the smoke check passes). Note the time it was created.
4. **Change.** Branch `add-oat-cortado`, edit `menu.json`, push, open a pull request referencing the issue. Watch `test-and-build` run on the pull request. Merge it (squash or merge commit), then tag `v1.1.0` and push the tag. Watch the deployment and confirm the live page shows the new item.
5. **Faulty change.** Branch `add-pumpkin-latte` and add `{"id": "pumpkin-latte", "name": "Pumpkin Latte", "prize": 4.50}`. The unit tests pass. Merge, tag `v1.2.0`, push the tag. The `smoke-live` job should fail; the live page shows a price of `$NaN`.
6. **Revert.** On `main`, run `git revert -m 1 <merge-commit>` (or use the Revert button on the merged pull request, which opens a new pull request), merge through the same checks, tag `v1.2.1` and push it. Confirm `smoke-live` passes.
7. **Compute.** From timestamps shown in the GitHub UI (commit time, workflow start and finish times) calculate:
   - change lead time for the Oat Cortado change: first commit to the time the `deploy` job of `v1.1.0` finished;
   - failed deployment recovery time: from the finish of the `deploy` job of `v1.2.0` to the pass of `smoke-live` of `v1.2.1`.
8. **Blameless note.** Five lines: what happened, why it got through, how we found out, how we recovered, what we will change (for example a test that every menu item has a numeric price).

The GitHub Actions history should show two deployments of changes, the faulty one included, and the revert deployment.

## Validation

- Part A: `bash check.sh` exits 0 when the log shows at least four deployments, a failed smoke check followed by a passing one, a revert commit in history, the faulty change gone from `main`, the good change present, computed times greater than zero and a five-line note. After `setup.sh` alone it fails.
- Part B: by hand: the Actions history lists the runs; your computed times fit the timestamps; the note has five lines. There is no automated check because it needs your account.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `pipeline: unit tests FAILED` (Part A) | Invalid JSON in `menu.json` | `python3 -m json.tool menu.json` |
| Pages deploy job fails with a permissions error | Pages source not set to "GitHub Actions", or workflow permissions missing | Settings, Pages; keep the `permissions` blocks of the workflow |
| `deploy` job does not start | The tag does not start with `v`, or the tag was not pushed | `git push origin v1.1.0` |
| Workflow shows a warning about an action version | Action runtimes are retired over time | Update to the latest major version of that action |
| Smoke check passes for the faulty change | You kept the price key | Misspell it exactly as `prize` |
| `git revert` asks for `-m` | Reverting a merge commit | `git revert -m 1 <merge-commit>` |
| Branch protection blocks the revert | Direct pushes are not allowed | Open a pull request for the revert |

## Cleanup

```bash
bash cleanup.sh        # removes the local rehearsal
```

For Part B, delete the repository in its Settings (Danger Zone) when you no longer need it. Nothing else was created: no cloud account, secrets or paid services.

## Stretch goals

- Add a unit test that every item has a numeric `price`, and show that the faulty change now fails in the pull request, not on the live site. What would that do to the lead time and recovery time?
- Move the smoke check before the deploy using `dist/` and discuss what you lose (the check of the real environment).
- Add a `workflow_dispatch` trigger and a "rollback to previous tag" job.
