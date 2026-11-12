#!/usr/bin/env bash
# make-fixture.sh DIR - create the Brewbase receipt export fixture used by C06-LAB02 in DIR
set -euo pipefail
dir=${1:?usage: make-fixture.sh DIR}
mkdir -p "$dir"
cd "$dir"
names=(
  'Receipt 2026-11-03 [Store 4].CSV'
  '-receipt 2026-11-04.csv'
  $'receipt\n2026-11-05.csv'
  'RECEIPT_2026-11-06 (copy).csv'
  'receipt-2026-11-07.csv'
  '  Receipt   2026-11-08 .csv'
  'Receipt [2026-11-09] --final--.Csv'
  'notes.txt'
)
for n in "${names[@]}"; do
  printf 'receipt export: %s\n' "${n//$'\n'/ }" >"./$n"
done
