#!/usr/bin/env bash
# C16-LAB16 setup: copy the evaluator, the Brewbase policy set and the twelve requests to ~/c16-lab16.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB16_DIR:-$HOME/c16-lab16}
mkdir -p "$base/policies" "$base/tests"
cp "$here/files/policy_eval.py" "$base/"
cp "$here/files/requests_12.json" "$base/"
cp "$here/files/policies/brewbase.json" "$base/policies/"
cp "$here/files/tests/new_roles_tests.json" "$base/tests/"
echo "Lab folder ready: $base"
echo "Next: write predictions.txt (12 lines like '1 Allow'), run the evaluator, then write explanations.md and policies/new_roles.json."
