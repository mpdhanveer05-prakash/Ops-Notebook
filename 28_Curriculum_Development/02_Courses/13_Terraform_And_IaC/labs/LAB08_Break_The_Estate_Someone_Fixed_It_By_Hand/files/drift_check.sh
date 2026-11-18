#!/usr/bin/env bash
# A scheduled drift check: exit 0 = no drift, 2 = drift or pending changes, 1 = error. Run from the configuration folder.
set -uo pipefail
TOOL_BIN="${TOOL_BIN:-terraform}"
"$TOOL_BIN" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
RC=$?
case "$RC" in
  0) echo "OK no drift" ;;
  2) echo "DRIFT changes detected: run '$TOOL_BIN plan' and decide: revert or adopt" ;;
  *) echo "ERROR the plan failed" ;;
esac
exit "$RC"
