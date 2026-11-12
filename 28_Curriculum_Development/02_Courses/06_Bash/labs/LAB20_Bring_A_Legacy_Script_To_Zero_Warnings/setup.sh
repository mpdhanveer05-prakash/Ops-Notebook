#!/usr/bin/env bash
# C06-LAB20 setup: install ShellCheck and shfmt if missing, and create the work repository
# ~/c06-lab20 (or $C06_LAB20_DIR) with the legacy provision.sh, its templates and the behaviour tests.
#   bash setup.sh        (uses sudo only for apt-get)
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=${C06_LAB20_DIR:-$HOME/c06-lab20}

need=()
command -v shellcheck >/dev/null 2>&1 || need+=(shellcheck)
command -v shfmt >/dev/null 2>&1 || need+=(shfmt)
command -v git >/dev/null 2>&1 || need+=(git)
if ((${#need[@]})); then
  sudo env DEBIAN_FRONTEND=noninteractive apt-get update -qq
  sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${need[@]}" >/dev/null
fi

if [[ -e $work ]]; then
  echo "setup: $work already exists; run cleanup.sh first for a fresh start" >&2
  exit 1
fi
mkdir -p "$work/templates" "$work/tests"
cp "$here/files/provision.sh" "$work/"
cp "$here/files/templates/logging.conf" "$work/templates/"
cp "$here/files/behaviour-tests.sh" "$work/tests/"
printf '*.sh text eol=lf\n' >"$work/.gitattributes"
git -C "$work" init -q
git -C "$work" config user.name "C06 learner"
git -C "$work" config user.email "learner@example.com"
git -C "$work" add -A
git -C "$work" commit -q -m "Legacy provision.sh as inherited"

echo "setup: ready in $work"
echo "  shellcheck $(shellcheck --version | sed -n 's/^version: //p'), shfmt $(shfmt --version)"
echo "  findings in provision.sh: $(shellcheck -f gcc "$work/provision.sh" | wc -l || true)"
