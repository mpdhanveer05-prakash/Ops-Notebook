#!/usr/bin/env bash
# C10-LAB12 setup (local rehearsal): create a Git repository from the template, release v1.0.0 through the local pipeline stand-in.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${C10_LAB12_DIR:-$HOME/c10-lab12}
[[ -e $base ]] && { echo "$base already exists; run cleanup.sh first" >&2; exit 1; }
mkdir -p "$base"
cp -r "$here/files/template_repo" "$base/brewbase-web"
cp -r "$here/files/tools" "$base/tools"
cd "$base/brewbase-web"
export GIT_AUTHOR_DATE=2026-11-13T16:00:00Z GIT_COMMITTER_DATE=2026-11-13T16:00:00Z
git init -q -b main
git config user.name "Lab Learner"
git config user.email "learner@example.invalid"
git config commit.gpgsign false
git add -A
git commit -q -m "Initial Brewbase menu page"
git tag v1.0.0
bash "$base/tools/pipeline.sh" deploy v1.0.0 2026-11-13T16:10:00Z 2026-11-13T16:12:00Z
echo "ISSUE-1 opened 2026-11-16T09:00:00Z Add Oat Cortado to the menu" > "$base/issues.log"
echo "Rehearsal repository ready in $base/brewbase-web"
