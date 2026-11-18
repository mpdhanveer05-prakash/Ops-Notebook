#!/usr/bin/env bash
# C11-LAB02 check (local part): static checks of the workflow and a local run of its compute step.
# It does NOT prove the hosted run; that is verified by looking at the Actions tab (README, step 6).
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab02}"
WF="$LAB_DIR/brewbase-actions/.github/workflows/hello.yml"
[ -f "$WF" ] || { echo "FAIL no $WF"; exit 1; }
FAILS=0
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import yaml' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "FAIL no Python with PyYAML (apt install python3-yaml)"; exit 1; }
cd "$LAB_DIR/tools" || { echo "FAIL no tools folder (run setup.sh)"; exit 1; }
"$PY" check_workflow.py "$WF" || FAILS=$((FAILS + 1))
SK="$LAB_DIR/brewbase-actions/.github/workflows/skeleton.yml"
if [ -f "$SK" ]; then
  "$PY" check_workflow.py "$SK" || FAILS=$((FAILS + 1))
  grep -q 'concurrency:' "$SK" && echo "PASS skeleton has concurrency" || { echo "FAIL skeleton has no concurrency"; FAILS=$((FAILS + 1)); }
  grep -q 'GITHUB_STEP_SUMMARY' "$SK" && echo "PASS skeleton writes a step summary" || { echo "FAIL skeleton does not write GITHUB_STEP_SUMMARY"; FAILS=$((FAILS + 1)); }
  grep -q 'actionlint' "$SK" && echo "PASS skeleton runs actionlint" || { echo "FAIL skeleton does not run actionlint"; FAILS=$((FAILS + 1)); }
fi
if command -v actionlint >/dev/null 2>&1; then
  if actionlint "$WF" ${SK:+$([ -f "$SK" ] && echo "$SK")}; then echo "PASS actionlint reports no problems"; else echo "FAIL actionlint found problems"; FAILS=$((FAILS + 1)); fi
else
  echo "SKIP actionlint not installed (optional; see lesson section 7.4)"
fi
[ "$FAILS" -eq 0 ]
