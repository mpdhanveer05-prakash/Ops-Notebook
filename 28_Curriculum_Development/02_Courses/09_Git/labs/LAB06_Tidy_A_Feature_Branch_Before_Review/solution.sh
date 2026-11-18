#!/usr/bin/env bash
# C09-LAB06 reference solution: what a learner types, made non-interactive.
#   1. git rebase main                      (one conflict in README.md: keep both table rows)
#   2. git rebase -i --autosquash main      (todo list edited by a small script instead of an editor)
#   3. git cherry-pick -x <fix> onto release/1.4
set -euo pipefail
work="${C09_LAB06_DIR:-$HOME/c09-lab06}"
repo="$work/brewbase-ops"
cd "$repo"
# CI machines have no Git identity; use a neutral one only if none is configured.
if [[ -z $(git config user.email || true) ]]; then
  export GIT_COMMITTER_NAME="Lab Solution" GIT_COMMITTER_EMAIL="solution@brewbase.example"
fi
git() { command git -c commit.gpgsign=false -c rebase.autoSquash=false -c rebase.updateRefs=false "$@"; }

git switch feature/menu-backup
git log --oneline --graph --all

# --- 1. rebase onto the updated main --------------------------------------------------------------
if ! git rebase main; then
  git status --short
  # Both sides added a row after rotate-logs: keep both rows, i.e. delete only the three marker lines.
  sed -i -e '/^<<<<<<< /d' -e '/^=======$/d' -e '/^>>>>>>> /d' README.md
  git add README.md
  GIT_EDITOR=true git rebase --continue
fi

# --- 2. clean up with an interactive rebase -------------------------------------------------------
tools=$(mktemp -d)
trap 'rm -rf "$tools"' EXIT
# The todo editor: reorder, squash, reword and drop by matching each line's subject.
cat > "$tools/todo.sh" <<'TODO'
#!/usr/bin/env bash
f=$1
line() { grep -m1 -E "^[a-z]+ [0-9a-f]+ (# )?$1\$" "$f" | sed -E "s/^[a-z]+ /$2 /"; }
{
  line 'fix\(healthcheck\): raise the curl timeout to 5 seconds' pick
  line 'feat\(backup\): add menu backup script' pick
  line 'fixup! feat\(backup\): add menu backup script' fixup
  line 'wip' fixup
  line 'typo' fixup
  line 'debug: list the backup directory' drop
  line 'remove debug' drop
  line 'docs: add menu-backup to the README' reword
  line 'fixup! docs: add menu-backup to the README' fixup
} > "$f.new"
mv "$f.new" "$f"
echo "--- todo list used:" >&2; cat "$f" >&2
TODO
# The message editor for the reword: replace the subject line.
cat > "$tools/msg.sh" <<'MSG'
#!/usr/bin/env bash
sed -i '1s/^docs: add menu-backup to the README$/docs(readme): list the menu backup script/' "$1"
MSG
GIT_SEQUENCE_EDITOR="bash '$tools/todo.sh'" GIT_EDITOR="bash '$tools/msg.sh'" git rebase -i --autosquash main
git log --oneline main..feature/menu-backup

# --- 3. cherry-pick the fix onto the release branch -----------------------------------------------
fix=$(git log --format=%H --grep='^fix(healthcheck): raise the curl timeout to 5 seconds$' main..feature/menu-backup)
git switch release/1.4
git cherry-pick -x "$fix"
git log -1 --format='%h %s%n%b' release/1.4
git switch feature/menu-backup
git log --oneline --graph --all
