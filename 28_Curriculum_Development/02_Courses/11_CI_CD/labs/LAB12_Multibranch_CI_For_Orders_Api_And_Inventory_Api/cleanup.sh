#!/usr/bin/env bash
# C11-LAB12 cleanup: delete the lab's Gitea repositories and the working copies. The LAB11 stack is left running; use LAB11's cleanup.sh for that.
set -euo pipefail
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab12}"
if [ -f "$LAB11/.env" ]; then
  set -a; . "$LAB11/.env"; set +a
  for r in inventory-api; do
    curl -s -o /dev/null -X DELETE -u "brewadmin:$GITEA_PASSWORD" "http://localhost:3000/api/v1/repos/brewadmin/$r" || true
  done
  rm -f "$LAB11/casc/10-lab12.yaml"
fi
rm -rf "$LAB_DIR"
echo "cleaned (the orders-api repository from LAB11 is kept; restart Jenkins to drop the lab credential)"
