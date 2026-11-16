#!/usr/bin/env bash
# C12-LAB06 check. Static checks on the project files always run; container checks need docker.
# After setup.sh this script must FAIL; after the fixes (or solution.sh) it must PASS.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab06}"
FAILS=0; SKIPS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
skip() { echo "SKIP $*"; SKIPS=$((SKIPS + 1)); }
[ -f "$LAB_DIR/compose.yaml" ] || { fail "run setup.sh first"; exit 1; }
cd "$LAB_DIR"

# ---- static checks ----
# 1 missing-bin: the CMD path must be the destination of a COPY
cmd=$(sed -n 's/^CMD \["\([^"]*\)".*/\1/p' svc/missing-bin/Dockerfile | head -1)
if [ -n "$cmd" ] && grep -Eq "^COPY .* ${cmd}\$" svc/missing-bin/Dockerfile; then pass "missing-bin: CMD $cmd exists in the image"; else fail "missing-bin: CMD '$cmd' is not a path that is copied into the image"; fi
# 2 crlf: no carriage returns in the entrypoint
if [ "$(tr -cd '\r' < svc/crlf/entrypoint.sh | wc -c)" -gt 0 ]; then fail "crlf: entrypoint.sh still has CRLF line endings"; else pass "crlf: entrypoint.sh uses LF line endings"; fi
# 3 oom: limit must be at least 128 MiB for an ~80 MiB service
lim=$(sed -n 's/^ *mem_limit: *\([0-9]*\)m.*/\1/p' compose.yaml | head -1)
if [ -n "$lim" ] && [ "$lim" -ge 128 ]; then pass "oom: mem_limit ${lim}m leaves headroom for ~80 MiB"; else fail "oom: mem_limit '${lim:-unset}' is too small for the service (~80 MiB working set)"; fi
# 4 wrong-arch: the COPY source must not start with the ELF magic
src=$(sed -n 's/^COPY \([^ ]*\) .*/\1/p' svc/wrong-arch/Dockerfile | head -1)
magic=$(head -c 4 "svc/wrong-arch/$src" 2>/dev/null | od -An -tx1 | tr -d ' \n')
if [ -n "$src" ] && [ -f "svc/wrong-arch/$src" ] && [ "$magic" != "7f454c46" ]; then pass "wrong-arch: $src is not a foreign-architecture binary"; else fail "wrong-arch: COPY source '$src' is an ELF binary for another architecture (or missing)"; fi
# 5 conf-mount: the bind-mount source must be a regular file with a mode= line
if [ -f conf/app.conf ] && grep -q '^mode=' conf/app.conf; then pass "conf-mount: conf/app.conf is a file with mode="; else fail "conf-mount: conf/app.conf is not a regular file with a mode= line"; fi

# ---- container checks (docker needed) ----
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  skip "docker not available: running/healthy state of the five containers NOT verified"
else
  for s in missing-bin crlf oom wrong-arch conf-mount; do
    cid=$(docker compose -f compose.yaml ps -q "$s" 2>/dev/null | head -1)
    if [ -z "$cid" ]; then fail "$s: no container (run docker compose up -d --build)"; continue; fi
    st=$(docker inspect -f '{{.State.Status}}' "$cid"); hl=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$cid")
    if [ "$st" = "running" ] && [ "$hl" = "healthy" ]; then pass "$s: running and healthy"; else fail "$s: status=$st health=$hl"; fi
  done
fi
echo "---"
if [ "$FAILS" -eq 0 ]; then echo "RESULT: all executed checks passed ($SKIPS skipped)"; else echo "RESULT: $FAILS check(s) failed ($SKIPS skipped)"; fi
exit $((FAILS > 0))
