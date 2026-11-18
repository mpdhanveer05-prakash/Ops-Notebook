# C09-L02 Practical assignment: reference solution

## Reference script

```bash
#!/usr/bin/env bash
# setup-git.sh — configure a complete Git baseline for a developer workstation or CI runner.
#
# Usage: setup-git.sh NAME EMAIL
#   NAME   Developer's full name (quoted if it contains spaces)
#   EMAIL  Developer's email address
#
# Exit codes:
#   0  Configuration applied successfully
#   2  Wrong number of arguments
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: setup-git.sh NAME EMAIL" >&2
  exit 2
fi

name="$1"
email="$2"

# Identity and defaults
git config --global user.name  "$name"
git config --global user.email "$email"
git config --global init.defaultBranch main
git config --global core.editor nano
git config --global core.autocrlf input

# Template directory so every git init gets the right .gitattributes
TEMPLATE_DIR="$HOME/.config/git/template"
git config --global init.templateDir "$TEMPLATE_DIR"
mkdir -p "$TEMPLATE_DIR"

cat > "$TEMPLATE_DIR/.gitattributes" <<'EOF'
* text=auto
*.sh text eol=lf
EOF

echo "Git baseline configured for: $name <$email>"
echo "Template directory: $TEMPLATE_DIR"
echo ""
echo "Verify with:"
echo "  git config --global --list --show-origin"
echo "  git init /tmp/test-repo && cat /tmp/test-repo/.gitattributes"
```

## Why this solution satisfies the acceptance criteria

1. **Argument check:** `[[ $# -ne 2 ]]` exits 2 with a usage message if the wrong number of arguments is passed.
2. **Idempotent:** `git config --global key value` replaces the existing key; running the script twice produces an identical `~/.gitconfig`. Proof: `git config --global --list | sort | uniq -d` prints nothing.
3. **Template propagation:** `init.templateDir` causes `git init` to copy `.gitattributes` into every new repository.
4. **Line-ending check:** after setup, in a new repo, `printf 'echo hi\r\n' > t.sh && git add t.sh && git ls-files --eol t.sh` shows `i/lf … attr/text eol=lf`.
5. **No hardcoded values:** `user.name` and `user.email` come from `$1` and `$2`.

## Marking rubric (10 points)

| Criterion | Points | Notes |
|---|---|---|
| Script accepts exactly two arguments and exits 2 with usage on wrong count | 2 | Check: `bash setup-git.sh 2>&1; echo $?` should print usage and exit 2 |
| Sets all five required `git config --global` values | 2 | Check: `git config --global --list` shows all five |
| Idempotent (no duplicate keys after two runs) | 2 | Check: `git config --global --list \| sort \| uniq -d` prints nothing |
| `init.templateDir` configured and `.gitattributes` created in template | 2 | Check: `git init /tmp/test && cat /tmp/test/.gitattributes` |
| `*.sh` file committed after setup shows `i/lf` in `git ls-files --eol` | 2 | Check: in a fresh repo, `printf 'x\r\n' > t.sh && git add t.sh && git ls-files --eol t.sh` |

**Total: 10 points.** A script that hardcodes a name or email scores 0 on the last criterion and loses 2 points on the fifth criterion (name/email from arguments), maximum 6/10.
