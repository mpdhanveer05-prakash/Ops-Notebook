#!/usr/bin/env bash
# C10-LAB12 reference solution for the local rehearsal: one good change, one faulty change, a revert, all through the pipeline stand-in.
set -euo pipefail
base=${C10_LAB12_DIR:-$HOME/c10-lab12}
py=${PYTHON:-python3}; "$py" -c 'import sys' >/dev/null 2>&1 || py=python
cd "$base/brewbase-web"
pipe="bash $base/tools/pipeline.sh"

commit() { # commit "message" authored_ts committed_ts
  GIT_AUTHOR_DATE=$2 GIT_COMMITTER_DATE=$3 git commit -q -m "$1"
}
merge() { # merge branch ts
  GIT_AUTHOR_DATE=$2 GIT_COMMITTER_DATE=$2 git merge -q --no-ff -m "Merge $1" "$1"
}

# --- Change 1: add the Oat Cortado (ISSUE-1) ---
git switch -q -c add-oat-cortado
"$py" - <<'PY'
import json
m = json.load(open("menu.json"))
m["items"].append({"id": "oat-cortado", "name": "Oat Cortado", "price": 3.90})
json.dump(m, open("menu.json", "w"), indent=2)
open("menu.json", "a").write("\n")
PY
git add menu.json
commit "Add Oat Cortado to the menu (ISSUE-1)" 2026-11-16T09:40:00Z 2026-11-16T09:40:00Z
"$py" -m unittest discover -s tests >/dev/null
git switch -q main
merge add-oat-cortado 2026-11-16T10:30:00Z
git tag v1.1.0
$pipe deploy v1.1.0 2026-11-16T10:45:00Z 2026-11-16T10:48:00Z

# --- Change 2: a faulty change (price key misspelled) ---
git switch -q -c add-pumpkin-latte
"$py" - <<'PY'
import json
m = json.load(open("menu.json"))
m["items"].append({"id": "pumpkin-latte", "name": "Pumpkin Latte", "prize": 4.50})
json.dump(m, open("menu.json", "w"), indent=2)
open("menu.json", "a").write("\n")
PY
git add menu.json
commit "Add Pumpkin Latte" 2026-11-16T13:50:00Z 2026-11-16T13:50:00Z
git switch -q main
merge add-pumpkin-latte 2026-11-16T14:00:00Z
git tag v1.2.0
$pipe deploy v1.2.0 2026-11-16T14:12:00Z 2026-11-16T14:20:00Z || true

# --- Recovery: revert the merge through the same pipeline ---
GIT_AUTHOR_DATE=2026-11-16T14:35:00Z GIT_COMMITTER_DATE=2026-11-16T14:35:00Z git revert -m 1 --no-edit HEAD >/dev/null
git tag v1.2.1
$pipe deploy v1.2.1 2026-11-16T14:47:00Z 2026-11-16T14:52:00Z

cat > "$base/blameless_note.md" <<'TXT'
What happened: a menu change with a misspelled price key was merged and released as v1.2.0 and showed "$NaN" to customers.
Why it got through: the unit tests check ids and names but not prices, and the smoke check runs only after the release is live.
How we found out: the post-deploy smoke check failed 8 minutes after the release.
How we recovered: we reverted the merge and released v1.2.1 through the same pipeline; recovery took 40 minutes.
What we will change: add a test that every menu item has a numeric price, so this fails before it is released (new backlog item).
TXT
"$py" "$base/tools/lead_time.py" "$base" >/dev/null
