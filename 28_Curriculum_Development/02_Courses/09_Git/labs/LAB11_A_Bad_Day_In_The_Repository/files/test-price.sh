#!/usr/bin/env bash
# test-price.sh - the regression test for brewbase-ops bin/price.sh (C09-LAB11).
# Run it from the top of a brewbase-ops working tree:   bash ../tools/test-price.sh
# Exit status follows the git bisect run convention:
#   0 = good (prices correct), 1 = bad (wrong price), 125 = cannot test this commit (skip)
set -u

if [[ ! -f bin/price.sh || ! -f config/menu.csv ]]; then
  echo "SKIP bin/price.sh or config/menu.csv not present in this commit"
  exit 125
fi

fails=0
expect() { # expect <item> <qty> <total>
  local got
  got=$(bash bin/price.sh "$1" "$2" 2>/dev/null)
  if [[ $got == "$3" ]]; then
    echo "ok   $1 x $2 = $got"
  else
    echo "FAIL $1 x $2: expected $3, got ${got:-nothing}"
    fails=$((fails + 1))
  fi
}

# Prices include 5% GST, rounded to the nearest rupee (half rounds up).
expect latte 2 378        # 360 + 18.00
expect cappuccino 3 520   # 495 + 24.75 -> 25
expect espresso 1 126     # 120 + 6.00

if ((fails > 0)); then exit 1; fi
exit 0
