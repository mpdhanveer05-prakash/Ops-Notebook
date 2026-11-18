# LAB09 — The Same Change Through Three Review Flows

**Course:** C09 · **Lab ID:** C09-LAB09 · **Automation:** manual  
**Tier:** saas-free · **Cost:** Free personal accounts; uses repositories from C09-LAB08; no payment card  
**Time:** 55–70 minutes

## Scenario

Open one pull request on GitHub, one merge request on GitLab and one pull request on Bitbucket Cloud for small brewbase-ops changes. Review each using a second free account or a study partner, respond with fixup commits, and merge with a different merge method each time.

## Tasks

1. **GitHub PR (squash merge):**
   - Branch: `feature/orders-api-retry`
   - Change: add `retry_count: 3` to `config/orders-api.yml`
   - Open PR, have reviewer leave a suggestion, apply it, approve, merge with squash.

2. **GitLab MR (merge commit):**
   - Branch: `feature/inventory-api-pool`
   - Change: set `pool_size: 10` in `config/inventory-api.yml`
   - Open MR, review, approve, merge with merge commit (not squash).

3. **Bitbucket PR (rebase):**
   - Branch: `feature/health-script-v2`
   - Change: update header comment in `scripts/health.sh`
   - Open PR, review, approve, merge with rebase.

4. Write `docs/merge-methods.md` comparing the three resulting `git log` outputs. Commit it and push to all three platforms.

## Success criteria

- Three PRs/MRs merged with resolved threads.
- `git log --oneline` on each platform's main shows the expected shape.
- `docs/merge-methods.md` committed and pushed to all three remotes.

## Cleanup

No cleanup needed; the branches are deleted by the merge operations.
