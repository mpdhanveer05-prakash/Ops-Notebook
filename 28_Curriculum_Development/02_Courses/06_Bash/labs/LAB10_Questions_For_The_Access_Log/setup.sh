#!/usr/bin/env bash
# C06-LAB10 setup: generate the 200,000-line Brewbase access log and a starter answers.sh in ~/c06-lab10.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); needs python3, no root
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab10"
mkdir -p "$work"
python3 "$here/files/gen_brewbase_logs.py" access 200000 "$work/access.log" 2026
if [[ ! -f $work/answers.sh ]]; then
  cat > "$work/answers.sh" <<'EOF'
#!/usr/bin/env bash
# answers.sh - one function per question; each prints its answer (C06-LAB10).
# Every function reads "$LOG" and must finish in under 5 seconds. Use only grep, cut, sort, uniq, tr,
# head, tail, wc, paste, join, comm and column.
LOG=${LOG:-access.log}
q01() { :; }   # top 5 client IPs: "count ip", most requests first
q02() { :; }   # every status code: "count status", most frequent first
q03() { :; }   # total number of 5xx responses (one number)
q04() { :; }   # for every hour: "HH total 5xx", hours in order (00-23), 0 when an hour has no 5xx
q05() { :; }   # the 5 slowest requests: "seconds path", slowest first
q06() { :; }   # number of requests whose user agent starts with curl/ (one number)
q07() { :; }   # number of distinct client IPs (one number)
q08() { :; }   # top 3 paths that returned 404: "count path"
q09() { :; }   # number of POST requests to exactly /api/orders (one number)
q10() { :; }   # top 3 user agents: "count agent"
EOF
fi
wc -l "$work/access.log"
head -n 2 "$work/access.log"
