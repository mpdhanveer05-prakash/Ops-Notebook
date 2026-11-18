# L14 Practical Assignment — Reference Solution

```bash
# 1. Full clone measurement
time git clone <large-repo-url> ~/full-clone
du -sh ~/full-clone

# 2. Partial + sparse clone
git clone --no-checkout --filter=blob:none <large-repo-url> ~/sparse-clone
cd ~/sparse-clone
git sparse-checkout init --cone
git sparse-checkout set services/orders-api
git checkout main
du -sh .

# 3. LFS migration (in a copy of the repo)
cp -r ~/full-clone ~/lfs-clone && cd ~/lfs-clone
git lfs install
git lfs track "*.png"
git add .gitattributes && git commit -m "chore: track PNG with LFS"
git add --renormalize .
git diff --cached --name-only  # should list all PNGs
git commit -m "chore: migrate existing PNGs to LFS"

# 4. Submodule
cd ~/full-clone
git submodule add <shared-lib-bare-url> libs/shared
git add .gitmodules libs/shared
git commit -m "chore: add shared validation library as submodule"

# 5. pre-commit hooks
pip install pre-commit
cat > .pre-commit-config.yaml <<'EOF'
repos:
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v4.5.0
    hooks:
      - id: trailing-whitespace
      - id: end-of-file-fixer
      - id: check-yaml
  - repo: https://github.com/koalaman/shellcheck-precommit
    rev: v0.9.0
    hooks:
      - id: shellcheck
EOF
git add .pre-commit-config.yaml && git commit -m "chore: add pre-commit hooks"
pre-commit install

# 6. Test hook
printf '#!/bin/bash\necho "test"   \n' > scripts/test.sh
git add scripts/test.sh
git commit -m "test: trailing whitespace should be caught"
# pre-commit should fail and fix the file
```
