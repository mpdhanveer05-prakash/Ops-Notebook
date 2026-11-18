# LAB14 — Make a Heavy Repository Fast and Safe

**Course:** C09 · **Lab ID:** C09-LAB14 · **Automation:** manual  
**Tier:** local · **Cost:** Free · **Time:** 50–65 minutes

## Scenario

A provided generator creates a monorepo with 5,000 commits, large binary assets in `assets/` and three services. You will measure the full clone impact, then apply each technique to make it manageable.

## Setup

```bash
bash setup.sh   # generates the large repository and a shared-lib bare repo
cd brewbase-heavy
git log --oneline | wc -l   # should show ~5000
du -sh .
```

## Tasks

1. **Measure the full clone:** `time git clone <path> ~/full-clone && du -sh ~/full-clone`. Record the numbers.
2. **Partial + sparse clone:**
   - `git clone --filter=blob:none <path> ~/sparse-clone`
   - `cd ~/sparse-clone && git sparse-checkout init --cone && git sparse-checkout set services/orders-api && git checkout main`
   - `du -sh .` — record the size reduction.
3. **LFS migration (in a copy):**
   - `git lfs install && git lfs track "*.png" && git add .gitattributes && git commit`
   - `git add --renormalize . && git commit -m "chore: migrate PNGs to LFS"`
4. **Add the shared-lib submodule:** `git submodule add <shared-lib-bare-url> libs/shared && git commit`
5. **Install pre-commit hooks:** create `.pre-commit-config.yaml`, run `pre-commit install`.
6. **Prove the hook blocks a bad commit:** add a script with trailing whitespace and attempt to commit.

## Success criteria

- Two size measurements recorded (before/after sparse checkout).
- LFS migration committed in the copy.
- Submodule initialised correctly (`git submodule status` shows the commit hash).
- `git commit` blocked by trailing-whitespace hook.

## Cleanup

```bash
bash cleanup.sh
```
