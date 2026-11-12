#!/usr/bin/env bash
# mutate.sh TOOLKIT_DIR - mutation test for the C06-LAB21 suite.
# Copies the toolkit (bin, lib, tests) five times, plants one bug in each copy, runs the copy's bats suite,
# and reports whether the suite noticed ("caught": at least one test failed).
# Exit 0 if at least 4 of the 5 mutants are caught.
set -euo pipefail

src=$(cd -- "${1:?usage: mutate.sh TOOLKIT_DIR}" && pwd)
bats=${BATS:-$src/tests/test_helper/bats-core/bin/bats}
[[ -x $bats ]] || bats=$(command -v bats) || {
  echo "mutate: bats not found" >&2
  exit 2
}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

# id|file|sed expression|description
# shellcheck disable=SC2016  # the sed expressions are meant literally
mutants=(
  'M1|bin/check-orders|s/rc == 28/rc == 7/|a curl timeout is reported as down, a refused connection as degraded'
  'M2|bin/bb-logs|s/< "\$since"/<= "$since"/|--since drops lines on the given date itself'
  'M3|bin/bb-logs|s/die "unknown option .\$1. (try --help)" 2/die "unknown option '"'"'$1'"'"' (try --help)" 0/|unknown options exit 0'
  'M4|bin/bb-logs|s/local s=\${1\/\/\\"\/\\"\\"}/local s=$1/|CSV quotes inside messages are not doubled'
  'M5|bin/bb-logs|s/want_level=\${2^^}/want_level=$2/|--level becomes case-sensitive'
)

caught=0
for m in "${mutants[@]}"; do
  IFS='|' read -r id file expr desc <<<"$m"
  copy=$work/$id
  mkdir -p "$copy"
  cp -R "$src/bin" "$src/lib" "$src/tests" "$copy/"
  before=$(cksum <"$copy/$file")
  sed -i "$expr" "$copy/$file"
  if [[ $(cksum <"$copy/$file") == "$before" ]]; then
    echo "ERROR $id: the mutation did not apply to $file (was the script changed?)" >&2
    exit 2
  fi
  if "$bats" "$copy/tests" >"$copy/bats.out" 2>&1; then
    echo "SURVIVED $id: $desc"
  else
    echo "CAUGHT   $id: $desc ($(grep -c '^not ok' "$copy/bats.out") failing test(s))"
    caught=$((caught + 1))
  fi
done
echo "mutation score: $caught of ${#mutants[@]} caught"
((caught >= 4))
