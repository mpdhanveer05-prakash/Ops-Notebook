# LAB05 — The Half-Finished Merge

**Course:** C09 · **Lab ID:** C09-LAB05 · **Automation:** manual  
**Tier:** local · **Cost:** Free · **Time:** 45–60 minutes

## Scenario

A teammate was merging two feature branches into `main` on the brewbase-ops repository and left halfway through. The build is red and `git status` looks strange. Starting from that broken state, you will:

1. Identify what went wrong using `git status` and `git log --graph`.
2. Fix or redo the merge so that all conflicts are resolved correctly.
3. Remove any committed conflict markers.
4. Verify that the checker script passes.

## Setup

```bash
bash setup.sh
cd brewbase-ops
git status
git log --oneline --graph --all
```

## Tasks

1. Run `git status`. Identify all unmerged paths and any files marked as "both modified".
2. For `config/orders-api.yml`: resolve the conflict keeping both the timeout and pool settings. Remove the markers. Stage the file.
3. For `scripts/health.sh`: the incoming branch's version is correct. Use `git checkout --theirs` to take it.
4. For `config/legacy.conf`: the deletion (from the incoming branch) is the intended outcome. Accept it with `git rm`.
5. Complete the merge with `git merge --continue`.
6. Run `git grep '<<<<<<<'` to confirm no markers remain.
7. Run `bash check.sh` and confirm all checks pass.

## Success criteria

- `bash check.sh` exits 0 with "All checks passed".
- No conflict markers in any tracked file (`git grep '<<<<<<<'` returns no matches).
- `git log --oneline --graph` shows one correct three-way merge commit.

## Cleanup

```bash
bash cleanup.sh
```
