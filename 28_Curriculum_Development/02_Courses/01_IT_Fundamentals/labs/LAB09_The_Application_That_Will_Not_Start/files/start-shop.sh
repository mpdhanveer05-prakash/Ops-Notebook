#!/usr/bin/env bash
# Brewbase shop start-up (C01-LAB09, written for this course).
# Runs each app from its configured working directory, the way a service manager
# would, and reports each app's exit code. Usage: ./start-shop.sh
LAB="$(cd "$(dirname "$0")" && pwd)"
APPS="$LAB/apps"
failed=0

run_app() {   # run_app NAME WORKING_DIRECTORY
  local name="$1" workdir="$2" code
  echo "--- starting $name (working directory: $workdir)"
  ( cd "$workdir" && "$APPS/$name" )
  code=$?
  echo "--- $name exited with code $code"
  if [ "$code" -ne 0 ]; then failed=$((failed + 1)); fi
}

#       app             working directory
run_app menu-board      "$APPS"
run_app stock-report    "$APPS"
run_app open-shop       "$APPS"
run_app price-list      "$APPS"

echo "=== $((4 - failed)) of 4 apps started"
[ "$failed" -eq 0 ]
