#!/usr/bin/env bash
# C06-LAB21 setup: create ~/c06-lab21 (or $C06_LAB21_DIR) with bb-logs, check-orders and lib/common.sh,
# and install pinned bats-core, bats-support, bats-assert and bats-file in tests/test_helper/.
#   bash setup.sh
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=${C06_LAB21_DIR:-$HOME/c06-lab21}

command -v git >/dev/null 2>&1 || {
  echo "setup: git is required (sudo apt-get install -y git)" >&2
  exit 1
}
if [[ -e $work ]]; then
  echo "setup: $work already exists; run cleanup.sh first for a fresh start" >&2
  exit 1
fi
mkdir -p "$work/tests/test_helper"
cp -R "$here/files/toolkit/bin" "$here/files/toolkit/lib" "$work/"
chmod +x "$work"/bin/*

# Pinned versions: change them deliberately, in one place.
declare -A pins=([bats-core]=v1.11.1 [bats-support]=v0.3.0 [bats-assert]=v2.1.0 [bats-file]=v0.4.0)
for repo in bats-core bats-support bats-assert bats-file; do
  git -c advice.detachedHead=false clone -q --depth 1 --branch "${pins[$repo]}" \
    "https://github.com/bats-core/$repo.git" "$work/tests/test_helper/$repo"
  rm -rf "$work/tests/test_helper/$repo/.git"
done

echo "setup: ready in $work"
echo "  $("$work/tests/test_helper/bats-core/bin/bats" --version); helpers: bats-support v0.3.0, bats-assert v2.1.0, bats-file v0.4.0"
echo "  write your tests in $work/tests/*.bats; run them with tests/test_helper/bats-core/bin/bats tests/"
