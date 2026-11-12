#!/usr/bin/env bash
# C06-LAB01 reference solution: the correct predictions (Bash 5.2 on Ubuntu 24.04, LC_ALL=C, the setup sandbox).
# A learner writes these by hand; CI uses this file to prove the checker and the key agree.
set -euo pipefail
work="$HOME/c06-lab01"
[[ -d $work ]] || { echo "run setup.sh first" >&2; exit 1; }
cat >"$work/predictions.txt" <<'EOF'
01 2: <Ada> <Lovelace>
02 1: <Ada Lovelace>
03 0:
04 1: <>
05 3: <a.txt> <b.txt> <c d.txt>
06 1: <*.txt>
07 3: <a.txt> <b.txt> <c d.txt>
08 1: <*.txt>
09 1: <*.log>
10 1: <.env>
11 2: <hello> <world>
12 1: <  hello   world  >
13 2: <xAda> <Lovelacey>
14 4: <$name> <$name> <$name> <a b>
15 2: <Ada> <Lovelace>
16 2: <50> <12>
17 2: <fileA.conf> <fileB.conf>
18 1: <  hello   world  >
19 2: <a.txt> <b.txt>
20 1: <Ada_Lovelace>
d16 2: <50> <12>
d17 1: <file{A,B}.conf>
d18 1: <  hello   world  >
d19 2: <a.txt> <b.txt>
d20 ERROR
EOF
printf '%s\n' "# Misses" "none - all 25 predictions correct" >"$work/misses.md"
echo "Reference predictions written to $work/predictions.txt"
