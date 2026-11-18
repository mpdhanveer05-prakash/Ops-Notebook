#!/usr/bin/env bash
# C11-LAB04 check (local part): workflow structure, Dockerfile rules, tag policy, and a local image build when Docker is usable.
# The registry push, multi-platform manifest and digest comparison are manual (README steps 6 to 8).
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab04}"
REPO="$LAB_DIR/brewbase"
WF="$REPO/.github/workflows/orders-api-image.yml"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import yaml' >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "FAIL no Python with PyYAML"; exit 1; }
[ -f "$WF" ] || { echo "FAIL no $WF"; exit 1; }

if (cd "$LAB_DIR/tools" && "$PY" - "$WF" <<'PYEOF'
import sys
import wfcheck as w
wf = w.load_workflow(sys.argv[1])
text = open(sys.argv[1], encoding="utf-8").read()
r = w.Report()
ev = w.events(wf)
r.check("push" in ev and "tags" in (ev["push"] or {}), "triggers on pushes of branches and version tags")
top = wf.get("permissions") or {}
r.check(top.get("contents") == "read" and "packages" not in top, "workflow-level permissions are read-only")
job = list(w.jobs(wf).values())[0]
r.check((job.get("permissions") or {}).get("packages") == "write", "only the image job has packages: write")
r.check("docker/setup-buildx-action" in text and "docker/build-push-action" in text, "uses Buildx and build-push-action")
r.check("linux/amd64" in text and "linux/arm64" in text, "builds linux/amd64 and linux/arm64")
r.check("secrets.GITHUB_TOKEN" in text, "logs in with GITHUB_TOKEN, not a personal token")
r.check("org.opencontainers.image.source" in text and "org.opencontainers.image.revision" in text, "sets OCI source and revision labels")
r.check("type=sha" in text and "type=semver" in text, "tags with the commit SHA and semantic versions")
r.check(":latest" not in text and "type=raw,value=latest" not in text, "does not push a latest tag")
r.check("steps.build.outputs.digest" in text, "prints the pushed digest")
r.check("type=gha" in text, "uses the GitHub Actions build cache")
bad = w.unpinned_refs(w.uses_refs(wf))
r.check(not bad, "actions use a version, not a moving branch")
r.finish()
PYEOF
); then :; else FAILS=$((FAILS + 1)); fi

DF="$REPO/orders-api/Dockerfile"
[ -f "$DF" ] && pass "Dockerfile exists" || fail "no Dockerfile"
grep -Eq '^FROM .*:latest' "$DF" && fail "Dockerfile uses a :latest base image" || pass "base images are not :latest"
grep -q '^USER ' "$DF" && pass "image runs as a non-root USER" || fail "no USER instruction"
grep -q 'npm ci' "$DF" && pass "image installs with npm ci" || fail "image does not use npm ci"

if (cd "$LAB_DIR/tools" && "$PY" version_tags.py | grep -q 'refs/tags/v1.4.0 *-> 1.4.0, 1.4, 1, sha-3f9c2ab'); then pass "tag policy output for v1.4.0"; else fail "tag policy script output"; fi

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  SHA="0123456789abcdef0123456789abcdef01234567"
  if docker build -q -t c11-lab04-orders-api:check --build-arg GIT_SHA="$SHA" --build-arg APP_VERSION=1.4.0 \
       --label org.opencontainers.image.revision="$SHA" "$REPO/orders-api" >/tmp/c11-lab04-build.log 2>&1; then
    pass "docker build succeeds"
    rev="$(docker inspect -f '{{ index .Config.Labels "org.opencontainers.image.revision" }}' c11-lab04-orders-api:check)"
    [ "$rev" = "$SHA" ] && pass "revision label carries the commit SHA" || fail "revision label is '$rev'"
    cid="$(docker run -d -p 127.0.0.1:3101:3000 c11-lab04-orders-api:check)"
    sleep 3
    out="$(curl -s http://127.0.0.1:3101/version || true)"
    docker rm -f "$cid" >/dev/null 2>&1
    echo "$out" | grep -q '"version":"1.4.0"' && echo "$out" | grep -q "$SHA" && pass "/version reports the build arguments" || fail "/version returned: $out"
  else
    fail "docker build failed (see /tmp/c11-lab04-build.log)"
  fi
else
  echo "SKIP docker not available: local image build not checked"
fi
[ "$FAILS" -eq 0 ] && { echo "ALL CHECKS PASSED"; exit 0; }
echo "$FAILS check(s) failed"; exit 1
