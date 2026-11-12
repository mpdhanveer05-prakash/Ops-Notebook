#!/usr/bin/env bash
# C06-LAB01 check: run every line in the sandbox and compare with ~/c06-lab01/predictions.txt.
#   bash check.sh            need at least 17 of the 20 Bash predictions right, and an explanation
#                            in misses.md (a line starting with the id) for every wrong prediction
#   bash check.sh --cleaned  confirm cleanup.sh removed ~/c06-lab01
set -euo pipefail
work="$HOME/c06-lab01"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work removed"; fi
  exit $((fails > 0))
fi

for f in bin/printargs lines.txt preamble.sh predictions.txt misses.md sandbox/a.txt; do
  [[ -e $work/$f ]] || { echo "FAIL $work/$f missing (run setup.sh)"; exit 1; }
done
command -v dash >/dev/null || { echo "FAIL dash is not installed (sudo apt-get install dash)"; exit 1; }

# run SHELL LINE: print what printargs printed, or ERROR if the shell failed or printed nothing
run() {
  local out
  out=$(cd "$work/sandbox" && env LC_ALL=C PATH="$work/bin:$PATH" "$1" -c ". ../preamble.sh; $2" 2>/dev/null) || out=ERROR
  printf '%s\n' "${out:-ERROR}"
}
# predicted ID: the text after "ID " in predictions.txt (CR and trailing blanks removed)
predicted() {
  local id=$1 line
  line=$(grep -m1 "^$id " "$work/predictions.txt" || true)
  line=${line%$'\r'}
  line=${line#"$id "}
  printf '%s\n' "${line%"${line##*[![:space:]]}"}"
}

mapfile -t lines <"$work/lines.txt"
right=0 misses=()
for i in "${!lines[@]}"; do
  n=$((i + 1)); id=$(printf '%02d' "$n")
  actual=$(run bash "${lines[i]}")
  if [[ $(predicted "$id") == "$actual" ]]; then right=$((right + 1)); else misses+=("$id"); fi
  if ((n >= 16)); then
    actual=$(run dash "${lines[i]}")
    [[ $(predicted "d$id") == "$actual" ]] || misses+=("d$id")
  fi
done

if ((right >= 17)); then pass "bash: $right of 20 predictions correct (17 needed)"
else fail "bash: $right of 20 predictions correct (17 needed)"; fi
dash_right=0
for id in d16 d17 d18 d19 d20; do [[ " ${misses[*]} " == *" $id "* ]] || dash_right=$((dash_right + 1)); done
echo "INFO dash: $dash_right of 5 predictions correct"

unexplained=()
for id in "${misses[@]}"; do
  grep -Eq "^[[:space:]]*[-*]?[[:space:]]*${id}[[:space:]:.)-]+[[:alpha:]]" "$work/misses.md" || unexplained+=("$id")
done
if ((${#misses[@]} == 0)); then pass "no misses to explain"
elif ((${#unexplained[@]} == 0)); then pass "misses.md explains every miss (${misses[*]})"
else fail "misses.md has no explanation for: ${unexplained[*]} (add a line such as '${unexplained[0]} because ...')"; fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
