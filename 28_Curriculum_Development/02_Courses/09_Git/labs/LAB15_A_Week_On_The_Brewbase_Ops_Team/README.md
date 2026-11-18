# LAB15 — A Week on the Brewbase Ops Team

**Course:** C09 · **Lab ID:** C09-LAB15 · **Automation:** manual  
**Tier:** saas-free · **Cost:** Free personal account on GitHub or GitLab.com; the bot uses a second free account or a token the learner creates; no payment card  
**Time:** 70–90 minutes

## Scenario

A teammate-bot script (run locally with your second account token) simulates a week of work on the protected repository. It opens competing PRs, requests changes on your PRs, force-pushes over a shared feature branch and merges a change that breaks main.

You deliver two features and a hotfix through the full workflow, recover the lost release commits from your own clone, and revert the bad merge through a pull request.

## Setup

```bash
# 1. Ensure the repository from LAB13 exists with branch protection, CODEOWNERS and PR template.
# 2. Create a second GitHub personal account or personal access token.
export BOT_TOKEN=<second-account-token>
bash setup.sh   # clones the repository to a bot directory, creates issues, opens initial PRs
```

## Tasks

**Week simulation:**

1. `bash teammate-bot.sh run` — starts the bot in the background (or run steps manually from SCENARIO.md).
2. Deliver **Feature 1**: pick an issue from `gh issue list`, branch, commit (signed), push, open PR, get reviewer approval, merge.
3. Deliver **Feature 2**: same cycle with a different issue.
4. **Bot force-push event**: the bot force-pushes to `feature/bot-feature`. Recover the lost commits using local reflog.
5. **Bad merge**: the bot merges a breaking change to main. Use `git revert -m 1` to fix it via a PR.
6. **Hotfix**: branch from `v1.0.0`, fix, tag `v1.0.1`, push release branch and tag, cherry-pick to main via PR.
7. Write `docs/retrospective.md` (see section 12 of the lesson).

## Success criteria

The checker (using the platform API via `bash check.sh`) confirms:
- Two merged PRs with reviews.
- Annotated tags `v1.0.0` and `v1.0.1` present and correct.
- Release branch `release/1.0` exists or existed.
- Main is green (no bad merge remains).
- Recovered commits are reachable from `main` or a named branch on the remote.
- `docs/retrospective.md` exists and is non-empty.

## Cleanup

The repositories and issues created by the bot can be deleted after P03 is submitted, or kept as the P03 repository.
