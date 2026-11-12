#!/usr/bin/env bash
# C06-LAB20 reference solution: replace provision.sh with the cleaned-up version, install the
# pre-commit hook, and commit.
#   bash solution.sh
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=${C06_LAB20_DIR:-$HOME/c06-lab20}

cp "$here/files/reference/provision.sh" "$work/provision.sh"
install -m 755 "$here/files/pre-commit" "$work/.git/hooks/pre-commit"
cp "$here/files/pre-commit" "$work/tests/pre-commit"   # keep a copy in the repository: hooks are not cloned
shellcheck "$work/provision.sh"
shfmt -i 2 -ci -d "$work/provision.sh"
bash "$work/tests/behaviour-tests.sh" "$work/provision.sh" >/dev/null
git -C "$work" add -A
git -C "$work" commit -q -m "provision.sh: zero ShellCheck findings, shfmt style, pre-commit hook"
echo "solution: done"
