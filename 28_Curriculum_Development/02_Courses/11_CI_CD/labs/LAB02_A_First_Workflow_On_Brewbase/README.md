# C11-LAB02 A first workflow on Brewbase

> Lesson: [C11-L02 GitHub Actions fundamentals](../../lessons/L02_GitHub_Actions_Fundamentals.md) · Tier: `saas-free` · Cost: free on a public repository · About 60 minutes · Status: draft, hosted part not yet run (see lab.yaml)

## Objective

Create a workflow with two jobs that prints environment information, passes a computed version from one job to the other with outputs, runs on `push` and `pull_request`, and has read-only permissions. Success: the run graph on GitHub shows both jobs, the second job prints the first job's output, and a pull request from a branch triggers the workflow.

## Environment and cost

A free GitHub account and a **public** repository (hosted-runner minutes are free for public repositories; checked 2026-11-17). A private repository would use the Free plan's monthly allowance (USD 12 of usage, about 2,000 Linux minutes at the standard rate; confirm on your Billing page). Locally: Git, Python 3 with PyYAML, optionally `actionlint`.

## Prerequisites

C11-L02 sections 1 to 7 and a GitHub account you can push to.

## Tools and versions

`git --version`, `python3 -c "import yaml; print(yaml.__version__)"`, optional `actionlint -version` (the checks were written against 1.7.12).

## What you will build

```text
~/c11-lab02/
  tools/                         check_workflow.py and its helper (from setup.sh)
  brewbase-actions/              a Git repository
    .github/workflows/hello.yml  the two-job workflow
    .github/workflows/skeleton.yml   (assignment) the reusable skeleton
```

## Steps

1. `bash setup.sh`, then `cd ~/c11-lab02/brewbase-actions`.
2. Create `.github/workflows/hello.yml` from lesson section 7.1 by typing it (do not copy blindly; read each key). The reference is `files/solution_hello.yml`.
3. Validate locally: `bash check.sh`. Expected: `PASS` lines ending in `ALL CHECKS PASSED` (and `SKIP actionlint ...` if it is not installed).
4. On GitHub create a new **public** repository (no README), then:
   ```bash
   git remote add origin https://github.com/<you>/brewbase-actions.git
   git add -A && git commit -m "Add hello workflow" && git push -u origin main
   ```
   Open the **Actions** tab. Expected: a run named `hello-brewbase` with a graph showing `version` then `report`. Open `report` and read the last line of its log: `The first job computed version 0.1.0+<7 characters>`.
5. Open the `version` job and its **Set up job** section: note the runner image and the `GITHUB_TOKEN` permissions listed there. They should match your `permissions` block.
6. Create a branch `feature/readme`, edit `README.md`, push it and open a pull request. Expected: the workflow runs for the pull request and a check appears at the bottom of it.
7. Break it on purpose: change `needs: version` to `needs: versoin` on the branch, run `actionlint` locally (if installed) and push. Read the error GitHub shows, then fix it.
8. Run the workflow by hand from **Actions, hello-brewbase, Run workflow**.

## Validation

```bash
bash check.sh
```

The script checks the local file only: triggers, read-only permissions, two jobs linked by `needs`, a job output, `GITHUB_OUTPUT` (not `set-output`), pinned versions, and it runs the `compute` step's shell script with a fake output file to confirm the `build_version=0.1.0+<short sha>` line. It cannot see the hosted run; steps 4 to 6 are your evidence (take a screenshot or copy the run URL into `RUNS.md`).

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `check.sh`: `no Python with PyYAML` | PyYAML not installed | `sudo apt install python3-yaml` |
| No run after push | File not on the pushed branch or not in `.github/workflows/`, or a YAML error banner on the workflow | Check the path and the Actions tab; run `actionlint` |
| `report` prints an empty version | Missing job-level `outputs`, or the step has no `id: compute` | Compare with section 7.1 |
| Pull request shows no check | `pull_request` missing from `on`, a `branches` filter that excludes the base branch, or the workflow file has a YAML error | Check `on:` and run `actionlint` |
| "Workflow is awaiting approval" on a pull request | A first-time contributor's fork PR | A maintainer approves the run in the Actions tab |

## Cleanup

```bash
bash cleanup.sh
```

Delete the GitHub repository from its **Settings, Danger zone** if you do not need it.

## Stretch goals

- Add the skeleton from the assignment (`files/solution_skeleton.yml` is the reference) and test `concurrency` with two quick pushes.
- Add a `workflow_dispatch` input and print it safely through `env:`.
- Install `act`, run `act pull_request -n` (dry run) and list three things it cannot reproduce from the hosted run.
