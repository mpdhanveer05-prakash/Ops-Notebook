#!/usr/bin/env bash
# C05-LAB20 check: starts a local moto server, seeds a known "account", runs your cloudaudit.py against it and compares
# the report with the ground truth; verifies the --fix-tags guard, dry run and tag preservation; then runs your tests
# with the network disabled. Nothing ever talks to AWS: the endpoint is 127.0.0.1 and the credentials are fake.
#   bash check.sh            check ~/c05-lab20/work/cloudaudit.py (or $C05_LAB20_DIR/work/...)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
set -euo pipefail
base=${C05_LAB20_DIR:-$HOME/c05-lab20}
port=${C05_LAB20_PORT:-5199}
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -f $base/work/cloudaudit.py ]] || { echo "FAIL no cloudaudit.py at $base/work (run setup.sh)"; exit 1; }
if [[ -x $base/.venv/bin/python ]]; then py=$base/.venv/bin/python; else py=$base/.venv/Scripts/python.exe; fi

# Fake AWS only: loopback endpoint, dummy keys, no real config files, no instance metadata lookups.
export AWS_ENDPOINT_URL=http://127.0.0.1:$port AWS_ACCESS_KEY_ID=testing AWS_SECRET_ACCESS_KEY=testing
export AWS_DEFAULT_REGION=eu-west-1 AWS_CONFIG_FILE=$base/no-config AWS_SHARED_CREDENTIALS_FILE=$base/no-credentials
export AWS_EC2_METADATA_DISABLED=true
unset AWS_PROFILE AWS_SESSION_TOKEN

"$py" -m moto.server -H 127.0.0.1 -p "$port" >"$base/moto.log" 2>&1 &
moto=$!
echo "$moto" >"$base/moto.pid"
trap 'kill $moto 2>/dev/null || true; rm -f "$base/moto.pid"' EXIT
for _ in $(seq 1 60); do curl -fs "$AWS_ENDPOINT_URL/moto-api/" >/dev/null 2>&1 && break; sleep 0.5; done
curl -fs "$AWS_ENDPOINT_URL/moto-api/" >/dev/null || { echo "FAIL the moto server did not start (see $base/moto.log)"; exit 1; }
"$py" "$base/seed.py" "$base/truth.json" >/dev/null
cd "$base/work"
audit() { "$py" cloudaudit.py "$@"; }

# 1. the report matches the ground truth
set +e
audit --output json >"$base/report.json" 2>"$base/report.err"
rc=$?
set -e
if [[ $rc -eq 1 ]]; then pass "report exits 1 when there are findings"; else fail "report exited $rc, expected 1 (see $base/report.err)"; fi
compare() {
  "$py" - "$base" <<'PY'
import json, sys
base = sys.argv[1]
truth = json.load(open(f"{base}/truth.json"))
try:
    rep = json.load(open(f"{base}/report.json"))
except Exception as exc:
    print(f"report.json is not valid JSON: {exc}"); sys.exit(1)
bad = []
for key in ("stopped_instances", "unattached_volumes"):
    if sorted(rep.get(key, [])) != truth[key]:
        bad.append(f"{key}: got {sorted(rep.get(key, []))}, expected {truth[key]}")
if rep.get("unattached_gib") != truth["unattached_gib"]:
    bad.append(f"unattached_gib: got {rep.get('unattached_gib')}, expected {truth['unattached_gib']}")
for key in ("instances", "volumes", "buckets"):
    got = sorted(rep.get("missing_owner", {}).get(key, []))
    if got != truth["missing_owner"][key]:
        bad.append(f"missing_owner.{key}: got {got}, expected {truth['missing_owner'][key]}")
if bad:
    print("; ".join(bad)); sys.exit(1)
print("stopped instances, unattached volumes (130 GiB) and missing Owner tags all match the seeded ground truth")
PY
}
if msg=$(compare 2>&1); then pass "$msg"; else fail "report differs from the ground truth: $msg"; fi

# 2. --count-objects uses a paginator
if out=$(audit --count-objects brewbase-logs 2>&1) && "$py" -c 'import json,sys; d=json.loads(sys.argv[1]); assert d["objects"]==7 and d["pages"]==3, d' "$out" 2>/dev/null; then
  pass "--count-objects brewbase-logs: 7 objects in 3 pages of 3"
else
  fail "--count-objects brewbase-logs should report 7 objects in 3 pages; got: $out"
fi

# 3. the guard: --fix-tags needs --dry-run or --yes
set +e; audit --fix-tags unassigned >/dev/null 2>&1; rc=$?; set -e
if [[ $rc -eq 2 ]]; then pass "--fix-tags without --dry-run or --yes is refused (exit 2)"; else fail "--fix-tags without --dry-run/--yes exited $rc, expected 2"; fi

# 4. dry run changes nothing and prints what it would do
set +e; dry=$(audit --fix-tags unassigned --dry-run 2>&1); rc=$?; set -e
if [[ $rc -eq 0 && $(grep -c 'would tag' <<<"$dry") -eq 11 ]]; then pass "--dry-run lists 11 would-be changes (3 instances, 6 volumes, 2 buckets) and exits 0"; else fail "--dry-run exited $rc and printed $(grep -c 'would tag' <<<"$dry") 'would tag' lines, expected exit 0 and 11"; fi
audit --output json >"$base/after-dry.json" 2>/dev/null || true
if cmp -s "$base/report.json" "$base/after-dry.json"; then pass "the report is identical after --dry-run (nothing was changed)"; else fail "the report changed after --dry-run"; fi

# 5. the real run tags everything and keeps the bucket's existing tags
set +e; audit --fix-tags unassigned --yes >"$base/fix.out" 2>&1; rc=$?; set -e
if [[ $rc -eq 0 ]]; then pass "--fix-tags unassigned --yes exits 0"; else fail "--fix-tags --yes exited $rc (see $base/fix.out)"; fi
set +e; audit --output json >"$base/report2.json" 2>/dev/null; set -e
if "$py" -c 'import json,sys; m=json.load(open(sys.argv[1]))["missing_owner"]; assert not any(m.values()), m' "$base/report2.json" 2>/dev/null; then
  pass "after the fix no resource is missing an Owner tag"
else
  fail "resources are still missing an Owner tag after --fix-tags --yes"
fi
if "$py" - <<'PY' 2>/dev/null
import boto3
tags = {t["Key"]: t["Value"] for t in boto3.client("s3").get_bucket_tagging(Bucket="brewbase-tmp")["TagSet"]}
assert tags == {"Env": "dev", "Owner": "unassigned"}, tags
PY
then pass "brewbase-tmp kept its Env=dev tag (put_bucket_tagging did not overwrite it)"; else fail "brewbase-tmp lost its existing tags: put_bucket_tagging replaces the whole tag set"; fi

# 6. no keys in code
if grep -Eq 'AKIA[0-9A-Z]{16}|aws_secret_access_key\s*=|aws_access_key_id\s*=' cloudaudit.py; then
  fail "cloudaudit.py contains an access key or passes keys in code: use the credential provider chain"
else
  pass "no access keys in cloudaudit.py"
fi

# 7. your own tests pass with the network disabled
if "$py" -m pytest -q --disable-socket -p no:cacheprovider tests >"$base/pytest.out" 2>&1; then
  n=$(grep -Eo '[0-9]+ passed' "$base/pytest.out" | head -n 1 | grep -Eo '[0-9]+' || echo 0)
  if [[ ${n:-0} -ge 6 ]]; then pass "$n tests pass with --disable-socket"; else fail "only ${n:-0} tests found; write at least 6"; fi
else
  fail "tests failed or errored (see $base/pytest.out)"; tail -n 12 "$base/pytest.out"
fi
exit $((fails > 0))
