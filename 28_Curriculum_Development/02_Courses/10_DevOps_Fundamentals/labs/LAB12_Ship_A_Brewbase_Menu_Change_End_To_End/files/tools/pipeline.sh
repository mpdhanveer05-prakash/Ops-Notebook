#!/usr/bin/env bash
# Local stand-in for the GitHub Actions pipeline, so the lab can be rehearsed offline.
#   pipeline.sh deploy TAG DEPLOY_TS SMOKE_TS
# Runs tests and build in the repository, "deploys" dist/ to ../site, appends to ../deployments.log, then smoke-checks ../site.
# Timestamps are UTC ISO strings such as 2026-11-16T10:45:00Z; they are arguments so that a lab run has realistic durations.
set -euo pipefail
cmd=${1:?usage: pipeline.sh deploy TAG DEPLOY_TS SMOKE_TS}
tag=${2:?tag}
deploy_ts=${3:?deploy timestamp}
smoke_ts=${4:?smoke timestamp}
[[ $cmd == deploy ]] || { echo "unknown command $cmd" >&2; exit 2; }
repo=$(pwd)
work=$(dirname "$repo")
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python

"$py" -m unittest discover -s tests >/dev/null 2>&1 || { echo "pipeline: unit tests FAILED, nothing deployed"; exit 1; }
rm -rf dist
"$py" build.py dist >/dev/null
rm -rf "$work/site"
cp -r dist "$work/site"
sha=$(git rev-parse --short "$tag")
echo "$deploy_ts DEPLOY $tag $sha" >> "$work/deployments.log"
if out=$("$py" smoke.py "$work/site"); then
  echo "$smoke_ts SMOKE $tag OK" >> "$work/deployments.log"
  echo "pipeline: $tag deployed; $out"
else
  echo "$smoke_ts SMOKE $tag FAIL" >> "$work/deployments.log"
  echo "pipeline: $tag deployed; $out"
fi
rm -rf dist
