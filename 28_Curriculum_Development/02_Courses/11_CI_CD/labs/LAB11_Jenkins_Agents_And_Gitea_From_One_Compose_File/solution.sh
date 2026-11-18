#!/usr/bin/env bash
# C11-LAB11 reference solution: install the finished jenkins.yaml, start Jenkins, register two inbound agents, add the webhook.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab11}"
cp "$HERE/files/solution/jenkins.yaml" "$LAB_DIR/casc/jenkins.yaml"
cd "$LAB_DIR"
set -a; . ./.env; set +a
docker compose up -d --build jenkins
echo "waiting for Jenkins ..."
for _ in $(seq 1 90); do
  [ "$(docker compose ps --format '{{.Health}}' jenkins)" = healthy ] && break
  sleep 4
done
# Inbound agent secret: the first <argument> of the JNLP descriptor the controller serves for each node.
secret() {
  curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" "http://localhost:8080/computer/$1/jenkins-agent.jnlp" \
    | sed -n 's/.*<application-desc[^>]*><argument>\([0-9a-f]\{32,\}\)<.*/\1/p'
}
sed -i '/^AGENT_.*_SECRET=/d' .env
echo "AGENT_NODE_SECRET=$(secret agent-node)" >> .env
echo "AGENT_DOTNET_SECRET=$(secret agent-dotnet)" >> .env
set -a; . ./.env; set +a
docker compose --profile agents up -d --build agent-node agent-dotnet
# The Gitea webhook calls the job's remote-trigger URL with the admin credentials in an Authorization header.
AUTH="Basic $(printf 'admin:%s' "$JENKINS_ADMIN_PASSWORD" | base64 -w0)"
HOOKURL="http://jenkins:8080/job/orders-api-test/build?token=brewbase-lab"
curl -fsS -u "brewadmin:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
  -d "{\"type\":\"gitea\",\"active\":true,\"events\":[\"push\"],\"authorization_header\":\"$AUTH\",\"config\":{\"url\":\"$HOOKURL\",\"content_type\":\"json\"}}" \
  http://localhost:3000/api/v1/repos/brewadmin/orders-api/hooks >/dev/null
for _ in $(seq 1 30); do
  online=$(curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" 'http://localhost:8080/computer/api/json?tree=computer[displayName,offline]' | tr -d ' ' | grep -o '"offline":false' | wc -l)
  [ "$online" -ge 2 ] && break
  sleep 4
done
echo "solution applied"
