#!/usr/bin/env bash
# C09-LAB01 setup: creates a test folder holding a shell script saved with Windows (CRLF) line endings,
# as if a teammate had just edited it in a Windows editor. It does NOT touch your Git configuration.
# Re-running deletes the test folder (and any repository you made in it) and starts again.
#   C09_WORK=/some/dir   create the folder somewhere else (default ~/c09-work)
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab01"
TEST="$DIR/line-endings-test"

if [[ -e "$DIR" && ! -e "$DIR/.c09-lab01" ]]; then
  echo "FAIL $DIR exists but was not created by this lab; move it away first." >&2
  exit 1
fi
command -v git >/dev/null || { echo "FAIL git is not installed (lesson section 4.5)" >&2; exit 1; }

rm -rf -- "$DIR"
mkdir -p "$TEST"
touch "$DIR/.c09-lab01"

# The script, written line by line with CRLF endings (\r\n), exactly as a Windows editor would save it.
printf '%s\r\n' \
  '#!/usr/bin/env bash' \
  '# deploy-menu.sh: copy the current Brewbase menu into the live release (edited on Windows)' \
  'set -euo pipefail' \
  '' \
  'src="${1:-menu.html}"' \
  'dest="${2:-/srv/brewbase-web/current/public/menu.html}"' \
  'echo "Deploying $src to $dest"' \
  'install -m 0644 -- "$src" "$dest"' > "$TEST/deploy-menu.sh"

printf '%s\n' \
  'Brewbase ops: line-endings test folder (C09-LAB01).' \
  'deploy-menu.sh was saved on Windows. Make sure the repository stores it with LF and as executable.' > "$TEST/NOTES.txt"

cat <<EOF
Created $TEST
  deploy-menu.sh  (CRLF line endings, not yet executable)
  NOTES.txt

Next: configure Git globally (README step 2), then make $TEST a repository (README step 3).
When you think you are done:  bash check.sh
EOF
