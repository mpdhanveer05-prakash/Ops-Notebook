# C11-LAB25 Harden a deliberately vulnerable workflow

> Lesson: [C11-L25 Pipeline security and the OWASP CI/CD Top 10](../../lessons/L25_Pipeline_Security_And_The_OWASP_CI_CD_Top_10.md) · Tier: `saas-free` · Cost: free on a public GitHub repository; analysis tools run locally · About 120 minutes · Status: draft, static rules run; GitHub steps not run

## Objective

A provided set of workflows contains six weaknesses: script injection from an issue title, a `pull_request_target` workflow that checks out fork code, `write-all` permissions, tag-pinned actions, a secret exposed to pull-request jobs, and a self-hosted runner label on pull-request jobs. Exploit one safely in your own fork, then fix all six. Success: `zizmor` and `actionlint` report no high-severity findings, the six static rules in `check.sh` pass, and the exploit pull request no longer runs privileged code.

## Environment and cost

A Linux shell (Ubuntu 24.04 or Git Bash for the static rules), a free GitHub account and a **public fork** of your own practice repository. Optional local tools: `zizmor` and `actionlint` (install them from their official project pages; the lab does not install anything for you). Never run this lab on a repository that has real secrets, and never register a self-hosted runner on a public repository.

## Prerequisites

Sections 1 to 8 of C11-L25; C11-L19 (workflow basics, secrets and environments).

## What you start with

`bash setup.sh` copies `.github/workflows/` with `ci.yml`, `issue-triage.yml` and `pr-preview.yml` into `~/c11-lab25`. They are training material and contain no real secrets.

## Steps

1. `bash setup.sh`, then `bash check.sh`. Expect six failing rules. Read each message.
2. **Exploit one weakness (manual, in your own fork).** Push the vulnerable folder to a new public repository you own. Open an issue whose title is `x"; echo INJECTED; echo "` (the quotes break out of the `echo` string). Open the `issue-triage` run log and find the line printed by your injected command. Write down what the title was and what ran. Do not put anything harmful in the title; the point is seeing a command you did not write run.
3. Fix weakness 1: pass the title through an environment variable (`env: TITLE: ${{ github.event.issue.title }}` and `echo "New issue: $TITLE"`). Re-open an issue with the same title and confirm it is printed as text.
4. Fix weakness 2: in `pr-preview.yml`, do not use `pull_request_target` to build fork code. Use `pull_request`, no secrets, read-only token, `persist-credentials: false`. Explain in two sentences what `pull_request_target` runs with and why a checkout of the fork head is dangerous.
5. Fix weakness 3: set `permissions: contents: read` at the top of every workflow and widen per job only where needed.
6. Fix weakness 4: pin every `uses:` to a full 40-character commit SHA with the version in a comment. Look up each SHA yourself on the action's repository (release tag to commit). The provided solution uses **placeholder** SHAs: they will not resolve, so replace them with real ones if you run the workflow.
7. Fix weakness 5: remove the `NPM_TOKEN` from the job environment of the pull-request-triggered workflow. If publishing needs it, move it to a separate workflow that runs only on tags or `main`, with an environment that needs approval.
8. Fix weakness 6: run pull-request jobs on `ubuntu-24.04` (hosted), not on `self-hosted`.
9. Run `bash check.sh` until the six rules pass. If installed, run `zizmor .github/workflows` and `actionlint` and fix what they report at high severity.
10. **Confirm the exploit is dead (manual).** Re-open an issue with the injection title and open a pull request from a second fork or branch that adds `run: echo "would steal $NPM_TOKEN"` to a test script. Show that the token is empty or absent and that the title is printed as text.

## Validation

```bash
bash check.sh
```

Six rules (injection, `pull_request_target` checkout, permissions, SHA pinning, secrets in PR workflows, self-hosted runners on PR jobs), then `actionlint` and `zizmor` when installed (otherwise SKIP). The rules are grep and awk heuristics over the workflow text; they find the planted problems, not every possible one, which is why the real analysers matter. The GitHub-side exploit and confirmation (steps 2 and 10) are not automated.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Rule 4 still fails | An action line lacks a 40-hex SHA, or the SHA is followed by text without a space | Use `uses: owner/repo@<40 hex> # vX.Y.Z` |
| Rule 1 still fails | The expression is still inside a `run:` line | Move it to `env:` and use `"$VAR"` |
| `actionlint` complains about the placeholder SHA | It is not a real commit | Replace with the real SHA |
| zizmor needs a token for some audits | Online audits need the GitHub API | Run offline (default without a token) or pass a token |
| Workflow does not run in the fork | Actions disabled on forks by default | Enable workflows in the fork's Actions tab |

## Cleanup

```bash
bash cleanup.sh
```

Delete your practice repository on GitHub when finished.

## Stretch goals

- Add Dependabot (or Renovate) configuration for `github-actions` so SHA pins are updated by reviewed pull requests.
- Add a `CODEOWNERS` rule for `.github/workflows/`.
- Add a repository ruleset requiring review for workflow changes.
