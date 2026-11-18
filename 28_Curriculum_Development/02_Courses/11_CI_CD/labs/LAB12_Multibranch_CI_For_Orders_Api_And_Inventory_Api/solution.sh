#!/usr/bin/env bash
# C11-LAB12 reference solution: commit the reference Jenkinsfiles, open a feature branch and a pull request in Gitea.
# The Gitea organisation folder (multibranch scanning) is created in the Jenkins UI: see README step 3.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab12}"
set -a; . "$LAB11/.env"; set +a
GIT="http://brewadmin:${GITEA_PASSWORD}@localhost:3000/brewadmin"
cp "$HERE/files/solution/Jenkinsfile.orders-api" "$LAB_DIR/orders-api/Jenkinsfile"
cp "$HERE/files/solution/Jenkinsfile.inventory-api" "$LAB_DIR/inventory-api/Jenkinsfile"
for r in orders-api inventory-api; do
  (cd "$LAB_DIR/$r"
   git -c user.name=lab -c user.email=lab@example.test add Jenkinsfile
   git -c user.name=lab -c user.email=lab@example.test commit -q -m "Add Jenkinsfile" || true
   git push -q "$GIT/$r.git" main
   git checkout -q -B feature/add-notes
   echo "// feature work" >> "$( [ "$r" = orders-api ] && echo server.js || echo src/InventoryApi/Stock.cs )"
   git -c user.name=lab -c user.email=lab@example.test commit -q -am "feature change"
   git push -q -f "$GIT/$r.git" feature/add-notes
   git checkout -q main)
  curl -fsS -u "brewadmin:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
    -d '{"title":"Feature change","head":"feature/add-notes","base":"main"}' \
    "http://localhost:3000/api/v1/repos/brewadmin/$r/pulls" >/dev/null 2>&1 || echo "pull request for $r already exists"
done
echo "Jenkinsfiles pushed. Trigger 'Scan Organization Folder Now' in Jenkins if builds do not start."
