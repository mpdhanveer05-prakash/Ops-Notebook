#!/usr/bin/env bash
# C16-LAB18 setup: copy the evaluator, the (broken) account policies, the read-only guardrails,
# the request log with five failing operations and the twelve must-deny tests to ~/c16-lab18.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB18_DIR:-$HOME/c16-lab18}
mkdir -p "$base/policies" "$base/tests"
rm -f "$base/policies/guardrails.json"
cp "$here/files/policy_eval.py" "$base/"
cp "$here/files/requests_failing.json" "$base/"
cp "$here/files/policies/guardrails.json" "$here/files/policies/account.json" "$base/policies/"
cp "$here/files/tests/must_deny.json" "$base/tests/"
chmod a-w "$base/policies/guardrails.json" 2>/dev/null || true
echo "Broken environment ready in $base"
echo "Run: python3 policy_eval.py --policies policies/guardrails.json --policies policies/account.json --requests requests_failing.json"
