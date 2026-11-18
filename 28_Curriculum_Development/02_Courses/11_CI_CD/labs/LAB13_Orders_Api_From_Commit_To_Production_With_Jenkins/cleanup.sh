#!/usr/bin/env bash
# C11-LAB13 cleanup (controller side). Destroy the two VMs and Nexus yourself with your hypervisor.
set -euo pipefail
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab13}"
docker rm -f c11lab13-webhook c11lab13-agent-docker >/dev/null 2>&1 || true
rm -f "$LAB11/casc/20-lab13.yaml"
rm -rf "$LAB11/casc/keys"
rm -rf "$LAB_DIR"
if [ -f "$LAB11/.env" ]; then
  set -a; . "$LAB11/.env"; set +a
  for r in brewbase-lib orders-api; do
    curl -s -o /dev/null -X DELETE -u "brewadmin:$GITEA_PASSWORD" "http://localhost:3000/api/v1/repos/brewadmin/$r" || true
  done
fi
echo "cleaned: webhook container, overlay, deploy key and lab repositories removed. Restart Jenkins to drop the credentials; users alice and bob remain in casc/jenkins.yaml until you remove them."
