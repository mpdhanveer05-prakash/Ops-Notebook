# LAB06 — Tidy a Feature Branch Before Review

**Course:** C09 · **Lab ID:** C09-LAB06 · **Automation:** manual  
**Tier:** local · **Cost:** Free · **Time:** 40–55 minutes

## Scenario

A provided feature branch for the brewbase-ops repository has nine messy commits: typo fixes, a debug commit, commits in the wrong order and WIP messages. Main has also moved on with a new commit that conflicts with one of your commits.

Before opening a pull request, tidy the branch so reviewers can focus on the logic, not the noise.

## Setup

```bash
bash setup.sh
cd brewbase-ops
git log --oneline feature/ops-cleanup
git log --oneline main
```

## Tasks

1. **Rebase onto main** (`git rebase main` from `feature/ops-cleanup`). One conflict will appear; resolve it and continue.
2. **Interactive rebase** (`git rebase -i main`) to:
   - Squash or fixup the typo-fix commits into the commits they fix.
   - Drop the debug commit.
   - Reorder two commits so the config change comes before the script change.
   - Reword any commit message that does not follow Conventional Commits format.
3. After the rebase, `git log --oneline main..feature/ops-cleanup` should show **exactly three** clean commits.
4. **Cherry-pick** the rollback script commit onto `release/2.1` using `-x`.
5. Run `bash check.sh` to verify the result.

## Success criteria

`bash check.sh` confirms:
- Exactly three commits on `feature/ops-cleanup` ahead of main.
- All three commit messages follow Conventional Commits format.
- No WIP or debug commits remain.
- `release/2.1` contains exactly one cherry-picked commit with a `(cherry picked from commit ...)` annotation.

## Cleanup

```bash
bash cleanup.sh
```
