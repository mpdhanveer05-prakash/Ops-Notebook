#!/usr/bin/env bash
# cleanroom.sh REPO - install and test a fresh clone of REPO the way a clean machine would see it.
# The "clean machine" is simulated without touching this one: an empty HOME under a temporary directory,
# and a PATH containing only a base set of commands plus the commands listed in the toolkit's
# DEPENDENCIES file. On Ubuntu, awk is mawk (as on a fresh install), even if gawk is installed here.
# Runs: git clone; make install PREFIX=<tmp>/prefix; make test; the tests again against the installed copy.
# Exit 0 only if everything passes.
set -euo pipefail

repo=$(cd -- "${1:?usage: cleanroom.sh REPO}" && pwd)
room=$(mktemp -d)
trap 'rm -rf -- "$room"' EXIT
mkdir -p "$room/bin" "$room/home/learner"

base=(bash sh env cat cp mv rm mkdir rmdir ln ls chmod install readlink dirname basename date grep sed sort
  uniq head tail tr wc cut find mktemp make git printf test touch sleep id uname tee xargs cksum stat expr
  seq kill ps true false diff cmp sha1sum mkfifo flock nproc getconf tput)
mapfile -t deps < <(grep -Ev '^[[:space:]]*(#|$)' "$repo/DEPENDENCIES" 2>/dev/null || true)
for c in "${base[@]}" "${deps[@]}"; do
  p=$(command -v "$c" 2>/dev/null || true)
  if [[ -n $p && $p == /* ]]; then ln -sf "$p" "$room/bin/$c"; fi
done
if command -v mawk >/dev/null 2>&1; then
  ln -sf "$(command -v mawk)" "$room/bin/awk"
elif command -v awk >/dev/null 2>&1; then
  ln -sf "$(command -v awk)" "$room/bin/awk"
fi
echo "cleanroom: PATH has $(find "$room/bin" -maxdepth 1 | wc -l) commands; awk is $(readlink "$room/bin/awk" || echo none)"
echo "cleanroom: declared dependencies: ${deps[*]:-none}"

clean() { env -i HOME="$room/home/learner" USER=learner LOGNAME=learner LANG=C.UTF-8 PATH="$room/bin" "$@"; }

clean git clone -q "$repo" "$room/src"
cd "$room/src"
clean make --no-print-directory install PREFIX="$room/prefix"
clean make --no-print-directory test
clean env BB_TEST_BIN="$room/prefix/bin" tests/test_helper/bats-core/bin/bats tests/
echo "cleanroom: install and tests passed on the simulated clean machine"
