#!/usr/bin/env bash
# C16-LAB04 check: validates evidence.txt offline. It cannot verify that you really did the steps,
# it checks that the evidence has the right content and contains no secret.
set -uo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab04}"
E="$LAB_DIR/evidence.txt"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

[ -f "$E" ] || { fail "evidence.txt not found in $LAB_DIR (run setup.sh)"; exit 1; }
T="$(mktemp)"; trap 'rm -f "$T"' EXIT
tr -d '\r' < "$E" > "$T"

grep -q 'TODO' "$T" && fail "evidence.txt still contains TODO" || pass "no TODO left"
grep -qE '^MODE: (REAL-ACCOUNT|SAMPLE-WALKTHROUGH)' "$T" && pass "mode declared" || fail "first line must declare MODE: REAL-ACCOUNT or MODE: SAMPLE-WALKTHROUGH"

# 1. MFA
grep -qiE 'mfa|multi-factor|authenticator|security key|passkey' "$T" && pass "MFA described" || fail "section 1 must describe MFA (method and where recovery codes are kept)"
grep -qiE 'recovery' "$T" && pass "recovery method mentioned" || fail "mention where recovery codes or a second MFA device are kept"

# 2. identity: output must look like an identity check and must not be root
if grep -qE '"Arn"|"Account"|EnvironmentName|TenantId|^account *=|\[core\]' "$T"; then pass "identity-check output present"; else fail "paste the identity-check output (aws sts get-caller-identity, az account show or gcloud config list)"; fi
if grep -qE ':root"|:root$|arn:aws:iam::[0-9X]+:root' "$T"; then fail "identity shown is the root/owner identity; use a non-owner identity"; else pass "identity is not root"; fi

# 3. budget thresholds
for n in 50 80 100; do
  grep -qE "(^|[^0-9])$n *(%|percent|Percent|PERCENTAGE)" "$T" && pass "threshold $n percent shown" || fail "budget listing must show a $n percent threshold"
done
grep -qiE 'budget' "$T" && pass "budget mentioned" || fail "section 3 must show the budget"
grep -qE '(^|[^0-9.])5(\.0+)?( |\)|,|$|")' "$T" && pass "monthly amount of 5 present" || fail "budget amount of 5 (USD or equivalent) not found"
grep -qiE 'monthly|MONTHLY' "$T" && pass "monthly period shown" || fail "budget must be monthly"

# 4. tags
for k in owner environment cost-centre expiry; do
  grep -qiE "$k" "$T" && pass "tag '$k' listed" || fail "tag '$k' missing"
done
grep -qiE 'naming' "$T" && pass "naming convention mentioned" || fail "describe your naming convention"

# 5. free offer
grep -qiE 'free|trial|credit' "$T" && pass "free offer described" || fail "describe your free offer, its end date and what happens then"
grep -qiE 'clean' "$T" && pass "cleanup routine described" || fail "describe your cleanup routine (list, delete, verify)"

# secrets
if grep -qE 'AKIA[0-9A-Z]{12,}|ASIA[0-9A-Z]{12,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|aws_secret_access_key|AccountKey=|client_secret' "$T"; then
  fail "possible secret found in evidence.txt: remove it and rotate the credential if it was real"
else
  pass "no obvious secrets"
fi

if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
