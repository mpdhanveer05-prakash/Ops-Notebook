#!/usr/bin/env bash
# Run one lab's validation sequence (see 03_Practical_Labs/Lab_Automation_Standard.md).
# Usage: run_lab.sh <path/to/labs/LABxx_Name> [report.json]
# Exit 0 only if every step behaved as expected.
set -uo pipefail

lab_dir=${1:?usage: run_lab.sh <lab dir> [report.json]}
report=${2:-}
lab_dir=$(cd "$lab_dir" && pwd)
name=$(basename "$lab_dir")

field() { # read a scalar from lab.yaml without needing a YAML parser
  sed -n "s/^$1:[[:space:]]*//p" "$lab_dir/lab.yaml" | head -n1 | sed 's/[[:space:]]*#.*$//; s/^"//; s/"$//'
}

automation=$(field automation)
broken=$(field broken_start)
results=()
status=pass

step() { # step <name> <script> <expect: pass|fail>
  local label=$1 script=$2 expect=$3 rc
  if [[ ! -f "$lab_dir/$script" ]]; then
    results+=("\"$label\": \"missing\""); status=fail; echo "[$name] $label: MISSING $script"; return
  fi
  echo "[$name] --- $label ($script, expect $expect)"
  (cd "$lab_dir" && bash "./$script"); rc=$?
  if { [[ $expect == pass && $rc -eq 0 ]] || [[ $expect == fail && $rc -ne 0 ]]; }; then
    results+=("\"$label\": \"ok\""); echo "[$name] $label: ok (exit $rc)"
  else
    results+=("\"$label\": \"unexpected exit $rc\""); status=fail; echo "[$name] $label: UNEXPECTED exit $rc"
  fi
}

if [[ $automation == manual ]] || { [[ $automation == partial ]] && [[ ! -f "$lab_dir/solution.sh" ]]; }; then
  echo "[$name] automation=$automation: skipped ($(field reason))"
  status=skipped
else
  [[ $automation == partial ]] && echo "[$name] automation=partial: running the scripted part ($(field reason))"
  step setup setup.sh pass
  [[ $broken == true ]] && step broken_check check.sh fail
  step solution solution.sh pass
  step check check.sh pass
  step cleanup cleanup.sh pass
fi

if [[ -n $report ]]; then
  {
    printf '{"lab": "%s", "status": "%s", "date": "%s", "platform": "%s", "kernel": "%s", "steps": {' \
      "$name" "$status" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$( (. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") || uname -s)" "$(uname -r)"
    (IFS=,; printf '%s' "${results[*]}")
    printf '}}\n'
  } >"$report"
fi

echo "[$name] RESULT: $status"
[[ $status != fail ]]
