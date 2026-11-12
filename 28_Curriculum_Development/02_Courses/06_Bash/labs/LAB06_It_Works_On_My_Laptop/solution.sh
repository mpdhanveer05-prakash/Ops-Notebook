#!/usr/bin/env bash
# C06-LAB06 reference solution: fix each script at its cause and add the guards.
set -euo pipefail
work="$HOME/c06-lab06"
bin="$work/bin"
[[ -d $bin ]] || { echo "run setup.sh first" >&2; exit 1; }

# 1 CRLF: strip the carriage returns (dos2unix does the same) and stop them coming back
sed -i 's/\r$//' "$bin/disk-report.sh"
printf '%s\n' '# Scripts must keep LF line endings (C06-LAB06)' '*.sh text eol=lf' >"$work/.gitattributes"

# 2 Bash features in a #!/bin/sh script: declare Bash, and refuse to run under another shell
cat >"$bin/menu-count.sh" <<'EOF'
#!/usr/bin/env bash
# menu-count.sh - count the items on the Brewbase menu
if [ -z "${BASH_VERSION:-}" ]; then
  echo "menu-count.sh needs bash; run it as ./menu-count.sh or bash menu-count.sh" >&2
  exit 2
fi
items=(espresso latte mocha "flat white")
if [[ ${#items[@]} -gt 0 ]]; then
  echo "menu-count: ${#items[@]} items"
fi
EOF

# 3 alias + PATH from the author's .bashrc: find the tool explicitly and check for it
cat >"$bin/sync-status.sh" <<'EOF'
#!/usr/bin/env bash
# sync-status.sh - report the menu sync status
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATH="$here/../tools:$PATH"
if ! command -v bbctl >/dev/null; then
  echo "sync-status.sh: bbctl not found in $here/../tools or PATH" >&2
  exit 3
fi
status=$(bbctl status --short)
echo "sync-status: bbctl says $status"
EOF

# 4 word splitting on customer names, plus the missing execute bit
cat >"$bin/welcome-letters.sh" <<'EOF'
#!/usr/bin/env bash
# welcome-letters.sh CUSTOMERS OUTDIR - write one welcome letter per customer name (one name per line)
if [[ $# -ne 2 || ! -r $1 ]]; then
  echo "usage: ${0##*/} CUSTOMERS OUTDIR" >&2
  exit 2
fi
customers=$1
out=$2
mkdir -p -- "$out"
while IFS= read -r name || [[ -n $name ]]; do
  [[ -n $name ]] || continue
  printf 'Dear %s, welcome to Brewbase.\n' "$name" >"$out/${name// /_}.txt"
done <"$customers"
echo "welcome-letters: done"
EOF
chmod 0755 "$bin"/*.sh
echo "All four scripts fixed in $bin"
