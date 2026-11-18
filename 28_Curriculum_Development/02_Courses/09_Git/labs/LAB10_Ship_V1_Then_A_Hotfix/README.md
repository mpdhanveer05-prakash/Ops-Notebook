# LAB10 — Ship v1.0.0, Then a Hotfix

**Course:** C09 · **Lab ID:** C09-LAB10 · **Automation:** manual  
**Tier:** local · **Cost:** Free · **Time:** 35–50 minutes

## Scenario

You have a brewbase-ops repository with ten commits. Three sets of change descriptions are provided. Decide the correct SemVer version for each set, tag v1.0.0, start v1.1.0 work on main, and then apply a hotfix on a release branch.

## Setup

```bash
bash setup.sh   # creates brewbase-ops with 10 commits and provided change sets
cd brewbase-ops
git log --oneline
```

## Tasks

1. Read `change-sets.md` (created by setup.sh). For each of the three change sets, decide: PATCH, MINOR or MAJOR? Write your reasoning in `versioning-decisions.md`.
2. Generate a changelog with `git log --format="- %s" | grep -E "^- (feat|fix)"`. Add a `CHANGELOG.md`.
3. Commit the changelog and tag `v1.0.0` as an annotated tag.
4. Push main and the tag.
5. Add two new commits to main (representing v1.1.0 features).
6. Create `release/1.0` from the `v1.0.0` tag.
7. Apply the provided bug fix on `release/1.0` and tag `v1.0.1`.
8. Cherry-pick the fix onto main.
9. Run `bash check.sh` to verify.

## Success criteria

`bash check.sh` confirms:
- `v1.0.0` is an annotated tag pointing at the changelog commit.
- `v1.0.1` is an annotated tag on `release/1.0`.
- Main contains the hotfix commit (cherry-picked).
- No lightweight tags exist for v1.0.0 or v1.0.1.
- `versioning-decisions.md` exists and is non-empty.

## Cleanup

```bash
bash cleanup.sh
```
