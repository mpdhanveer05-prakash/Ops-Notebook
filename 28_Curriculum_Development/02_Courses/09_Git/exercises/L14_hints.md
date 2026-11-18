# L14 Practical Assignment — Hints

**Hint 1 (Clone size measurement):**
`time git clone <url>` for duration. `du -sh <dir>` for disk size. Compare full clone vs `--filter=blob:none` + sparse checkout.

**Hint 2 (Sparse checkout):**
After `git clone --filter=blob:none <url>`, run: `git sparse-checkout init --cone && git sparse-checkout set services/orders-api && git checkout main`.

**Hint 3 (Git LFS migration):**
In a fresh clone: `git lfs install && git lfs track "*.png" && git add .gitattributes && git commit`. Then use `git add --renormalize .` to re-add existing PNGs through LFS. Push to a remote that supports LFS.

**Hint 4 (Submodule):**
`git submodule add <url> libs/shared`. After cloning elsewhere: `git submodule update --init`.

**Hint 5 (pre-commit):**
Create `.pre-commit-config.yaml` with the hooks from section 7.3. Run `pre-commit install`. Then `echo "test  " > test.sh && git add test.sh && git commit -m "test"` to trigger the hook.
