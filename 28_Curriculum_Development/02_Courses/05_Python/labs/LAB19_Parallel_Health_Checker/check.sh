#!/usr/bin/env bash
# C05-LAB19 check: runs healthcheck.py sequentially, with threads and with asyncio against the mock fleet and verifies
# (1) every failure is reported and nothing healthy is reported as failed, (2) the concurrent modes finish under the
# target, (3) the mock's own counter shows the concurrency cap was respected, (4) a smaller cap is honoured.
#   bash check.sh            check ~/c05-lab19/work/healthcheck.py (or $C05_LAB19_DIR/work/healthcheck.py)
#   bash check.sh --cleaned  confirm cleanup.sh removed the work directory
# Environment: TARGET_SECONDS (default 5) is the wall-time target for the concurrent modes.
set -euo pipefail
base=${C05_LAB19_DIR:-$HOME/c05-lab19}
port=${C05_LAB19_PORT:-3190}
target=${TARGET_SECONDS:-5}
cap=20
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -f $base/work/healthcheck.py ]] || { echo "FAIL no healthcheck.py at $base/work (run setup.sh)"; exit 1; }
if [[ -x $base/.venv/bin/python ]]; then py=$base/.venv/bin/python; else py=$base/.venv/Scripts/python.exe; fi
url=http://127.0.0.1:$port

"$py" "$base/mock_fleet.py" "$port" >/dev/null 2>&1 &
mock=$!
trap 'kill $mock 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do curl -fs "$url/_stats" >/dev/null 2>&1 && break; sleep 0.2; done
curl -fs "$url/_stats" >/dev/null || { echo "FAIL the mock fleet did not start on port $port"; exit 1; }
curl -fs "$url/_truth" >"$base/truth.json"

# run MODE CONCURRENCY: run the checker, leave its summary in $base/MODE-CONCURRENCY.json and the mock's stats beside it
run() {
  local mode=$1 conc=$2 out="$base/$1-$2.json"
  curl -fs -X POST "$url/_reset" >/dev/null
  set +e
  (cd "$base/work" && "$py" healthcheck.py "$mode" --base "$url" --concurrency "$conc" --out "$out" >/dev/null 2>"$base/$mode-$conc.err")
  local rc=$?
  set -e
  curl -fs "$url/_stats" >"$base/$mode-$conc.stats"
  return $rc
}

# verify MODE CONCURRENCY LIMIT_SECONDS MIN_PEAK: compare the summary with the truth and the mock's counter
verify() {
  "$py" - "$base" "$1" "$2" "$3" "$4" <<'PY'
import json, sys
base, mode, conc, limit, min_peak = sys.argv[1], sys.argv[2], int(sys.argv[3]), float(sys.argv[4]), int(sys.argv[5])
truth = json.load(open(f"{base}/truth.json"))
summary = json.load(open(f"{base}/{mode}-{conc}.json"))
stats = json.load(open(f"{base}/{mode}-{conc}.stats"))
want = set(truth["failing"]) | set(truth["timeouts"])
got = {f["n"] for f in summary["failures"]}
problems = []
if summary["total"] != 200: problems.append(f"total is {summary['total']}, expected 200")
if got != want: problems.append(f"failures differ: missing {sorted(want - got)}, unexpected {sorted(got - want)}")
reasons = {f["n"]: f["reason"] for f in summary["failures"]}
if any(reasons.get(n) != "timeout" for n in truth["timeouts"]): problems.append("hung hosts must be reported with reason 'timeout'")
if any(reasons.get(n) != "http 503" for n in truth["failing"]): problems.append("unhealthy hosts must be reported with reason 'http 503'")
if summary["seconds"] > limit: problems.append(f"took {summary['seconds']} s, limit {limit} s")
if stats["max_in_flight"] > conc: problems.append(f"the mock saw {stats['max_in_flight']} requests in flight, cap is {conc}")
if stats["max_in_flight"] < min_peak: problems.append(f"the mock saw at most {stats['max_in_flight']} requests in flight; expected at least {min_peak}")
if problems:
    print("; ".join(problems)); sys.exit(1)
print(f"{summary['ok']} ok, {summary['failed']} failed (all expected), {summary['seconds']} s, peak in flight {stats['max_in_flight']} (cap {conc})")
PY
}

for spec in "sequential 1 120 1" "threads $cap $target 8" "async $cap $target 8" "threads 5 30 3" "async 5 30 3"; do
  read -r mode conc limit minpeak <<<"$spec"
  label="$mode (cap $conc)"
  # exit 1 is expected (failures were found); a crash also exits 1, so look for the summary file as well
  rm -f "$base/$mode-$conc.json"
  run "$mode" "$conc" || true
  if [[ -s $base/$mode-$conc.json ]]; then
    if msg=$(verify "$mode" "$conc" "$limit" "$minpeak" 2>&1); then pass "$label: $msg"; else fail "$label: $msg"; fi
  else
    fail "$label: healthcheck.py wrote no summary (crashed?); last lines of $base/$mode-$conc.err:"
    tail -n 3 "$base/$mode-$conc.err" || true
  fi
done

# the two concurrent modes must be clearly faster than the sequential one
[[ -s $base/threads-20.json && -s $base/async-20.json && -s $base/sequential-1.json ]] && "$py" - "$base" <<'PY' && pass "concurrent runs are at least 3x faster than sequential" || fail "concurrent runs are not 3x faster than sequential"
import json, sys
b = sys.argv[1]
seq = json.load(open(f"{b}/sequential-1.json"))["seconds"]
fast = max(json.load(open(f"{b}/{m}-20.json"))["seconds"] for m in ("threads", "async"))
print(f"sequential {seq} s, slowest concurrent {fast} s")
sys.exit(0 if seq >= 3 * fast else 1)
PY
exit $((fails > 0))
