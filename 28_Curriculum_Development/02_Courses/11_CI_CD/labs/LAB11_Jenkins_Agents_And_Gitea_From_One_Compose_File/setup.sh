#!/usr/bin/env bash
# C11-LAB11 setup: copy the starter files, generate lab-only passwords, start Gitea and seed the orders-api repository.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab11}"
mkdir -p "$LAB_DIR"
cp -r "$HERE/files/agents" "$HERE/files/jenkins" "$HERE/files/compose.yaml" "$LAB_DIR/"
rm -rf "$LAB_DIR/orders-api-src"
cp -r "$HERE/files/orders-api" "$LAB_DIR/orders-api-src"
mkdir -p "$LAB_DIR/casc"
[ -f "$LAB_DIR/casc/jenkins.yaml" ] || cp "$HERE/files/jenkins/casc/jenkins.yaml" "$LAB_DIR/casc/jenkins.yaml"
if [ ! -f "$LAB_DIR/.env" ]; then
  {
    echo "JENKINS_ADMIN_PASSWORD=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
    echo "GITEA_PASSWORD=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
  } > "$LAB_DIR/.env"
  chmod 600 "$LAB_DIR/.env"
fi
cd "$LAB_DIR"
set -a; . ./.env; set +a
docker compose up -d gitea
echo "waiting for Gitea ..."
for _ in $(seq 1 60); do
  [ "$(docker compose ps --format '{{.Health}}' gitea)" = healthy ] && break
  sleep 3
done
docker compose exec -T -u git gitea gitea admin user create --admin --username brewadmin \
  --password "$GITEA_PASSWORD" --email brewadmin@example.test --must-change-password=false 2>&1 | grep -v 'already exists' || true
curl -fsS -u "brewadmin:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
  -d '{"name":"orders-api","default_branch":"main"}' http://localhost:3000/api/v1/user/repos >/dev/null 2>&1 || echo "repo already exists"
rm -rf "$LAB_DIR/orders-api-work"
cp -r "$LAB_DIR/orders-api-src" "$LAB_DIR/orders-api-work"
cd "$LAB_DIR/orders-api-work"
git init -q -b main
git -c user.name=lab -c user.email=lab@example.test add -A
git -c user.name=lab -c user.email=lab@example.test commit -q -m "orders-api stand-in with Jenkinsfile"
git push -q -f "http://brewadmin:${GITEA_PASSWORD}@localhost:3000/brewadmin/orders-api.git" main
echo "Gitea is up at http://localhost:3000 (user brewadmin; password in $LAB_DIR/.env)."
echo "Next: complete $LAB_DIR/casc/jenkins.yaml, then 'docker compose up -d --build jenkins'. Or run solution.sh."
