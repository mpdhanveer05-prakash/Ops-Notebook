#!/usr/bin/env bash
# C13-LAB01 reference solution: runs both approaches, damages both, re-runs both and writes comparison.md.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab01}"
. "$HERE/files/lib.sh"
find_tools
cd "$LAB_DIR"

echo "== Imperative: run the script twice"
set +e
./script/brewbase.sh "$LAB_DIR/script" >/dev/null 2>&1; FIRST=$?
./script/brewbase.sh "$LAB_DIR/script" >/dev/null 2>&1; SECOND=$?
set -e
LINES="$(grep -c 'listen_port' script/site/conf/brewbase.conf)"
echo "first run exit=$FIRST, second run exit=$SECOND, listen_port lines in conf=$LINES"

echo "== Declarative: init, apply, apply again"
cd decl
"$TF" init -input=false >/dev/null
"$TF" apply -auto-approve -input=false >/dev/null
"$TF" plan -detailed-exitcode -input=false >/dev/null && SECOND_PLAN="no changes (exit 0)" || SECOND_PLAN="changes (exit $?)"
echo "second plan: $SECOND_PLAN"

echo "== Damage the declarative setup by hand, then apply again"
rm -f site/conf/brewbase.conf
docker network rm c13-lab01-decl >/dev/null
set +e
"$TF" plan -detailed-exitcode -input=false >/dev/null; DAMAGED=$?
set -e
"$TF" apply -auto-approve -input=false >/dev/null
"$TF" plan -detailed-exitcode -input=false >/dev/null && AFTER="no changes (exit 0)" || AFTER="changes"
cd ..

cat > comparison.md <<EOF
# Script versus declaration

| | Bash script | Declarative ($TF) |
|---|---|---|
| First run | exit $FIRST | created 3 resources |
| Second run | exit $SECOND (mkdir and docker network create fail) | $SECOND_PLAN |
| listen_port lines in brewbase.conf after two runs | $LINES (duplicated) | 1 |
| After deleting a file and a network by hand | not detected; re-running fails again | plan exit code $DAMAGED (2 means changes); apply repaired it; then $AFTER |

Conclusion: the script is a list of steps that assumed a clean machine. The declaration states the end result,
so the tool computes the difference each time and converges: the second run reports no changes.
EOF
echo "Wrote $LAB_DIR/comparison.md"
