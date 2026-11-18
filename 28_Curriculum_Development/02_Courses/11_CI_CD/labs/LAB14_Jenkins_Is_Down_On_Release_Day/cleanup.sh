#!/usr/bin/env bash
# C11-LAB14 cleanup: remove the fault leftovers and lab files. The LAB11 stack is left running (use LAB11's cleanup.sh).
set -euo pipefail
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab14}"
docker rm -f c11lab14-old-agent >/dev/null 2>&1 || true
if [ -d "$LAB11" ] && [ -f "$LAB11/.env" ]; then
  (cd "$LAB11" && docker compose exec -T -u root jenkins sh -c 'rm -rf /var/jenkins_home/old-workspaces /var/jenkins_home/plugins/broken-plugin.jpi /var/jenkins_home/plugins/broken-plugin /var/jenkins_home/jobs/release-notes' 2>/dev/null) || true
fi
rm -rf "$LAB_DIR"
echo "cleaned"
