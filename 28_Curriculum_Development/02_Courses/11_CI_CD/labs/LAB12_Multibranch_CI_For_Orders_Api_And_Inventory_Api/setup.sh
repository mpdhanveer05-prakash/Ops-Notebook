#!/usr/bin/env bash
# C11-LAB12 setup: needs the C11-LAB11 stack (solution applied). Adds the deploy-token credential through JCasC,
# creates the inventory-api repository in Gitea and pushes both repositories WITHOUT Jenkinsfiles (the learner writes them).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab12}"
[ -f "$LAB11/.env" ] || { echo "Run C11-LAB11 first (expected $LAB11)"; exit 1; }
mkdir -p "$LAB_DIR"
set -a; . "$LAB11/.env"; set +a
if ! grep -q '^DEPLOY_TOKEN=' "$LAB11/.env"; then
  echo "DEPLOY_TOKEN=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)" >> "$LAB11/.env"
  set -a; . "$LAB11/.env"; set +a
fi
cat > "$LAB11/casc/10-lab12.yaml" <<'YAML'
credentials:
  system:
    domainCredentials:
      - credentials:
          - string:
              scope: GLOBAL
              id: deploy-token
              description: "Lab-only token used to demonstrate credential binding and masking"
              secret: ${DEPLOY_TOKEN}
YAML
(cd "$LAB11" && docker compose up -d --force-recreate jenkins)
echo "waiting for Jenkins to restart ..."
for _ in $(seq 1 90); do
  curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" http://localhost:8080/api/json >/dev/null 2>&1 && break
  sleep 4
done
push_repo() {  # name, source folder
  curl -fsS -u "brewadmin:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
    -d "{\"name\":\"$1\",\"default_branch\":\"main\"}" http://localhost:3000/api/v1/user/repos >/dev/null 2>&1 || true
  rm -rf "$LAB_DIR/$1"
  cp -r "$2" "$LAB_DIR/$1"
  (cd "$LAB_DIR/$1"
   git init -q -b main
   git -c user.name=lab -c user.email=lab@example.test add -A
   git -c user.name=lab -c user.email=lab@example.test commit -q -m "initial $1 without a Jenkinsfile"
   git push -q -f "http://brewadmin:${GITEA_PASSWORD}@localhost:3000/brewadmin/$1.git" main)
}
push_repo orders-api "$HERE/files/orders-api"
push_repo inventory-api "$HERE/files/inventory-api"
echo "Both repositories are in Gitea without Jenkinsfiles. Working copies: $LAB_DIR/orders-api and $LAB_DIR/inventory-api"
echo "Next: write the Jenkinsfiles, create the Gitea organisation folder (README step 3), push branches and a pull request."
