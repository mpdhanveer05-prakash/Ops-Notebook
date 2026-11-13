#!/usr/bin/env bash
# C16-LAB04 cleanup: remove the local evidence folder. It does not touch your cloud account:
# see the README "Cleanup" section for the account-side steps (nothing billable was created).
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab04}"
case "$LAB_DIR" in
  */c16-lab04|*/c16-lab04/) rm -rf "$LAB_DIR"; echo "Removed $LAB_DIR" ;;
  *) echo "Refusing to delete $LAB_DIR (not a c16-lab04 folder)"; exit 1 ;;
esac
