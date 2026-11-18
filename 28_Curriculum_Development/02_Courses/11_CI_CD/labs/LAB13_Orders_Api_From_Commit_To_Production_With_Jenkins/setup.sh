#!/usr/bin/env bash
# C11-LAB13 controller-side setup (the two VMs and Nexus are prepared by hand: see README).
# Needs the C11-LAB11 and C11-LAB12 stack. Creates: an SSH key pair for deployments, JCasC overlay (shared library, users, credentials),
# the brewbase-lib repository (tag v1) and the orders-api repository in Gitea, and a stand-in webhook receiver container.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab13}"
NEXUS_USER="${NEXUS_USER:-jenkins}"
[ -f "$LAB11/.env" ] || { echo "Run C11-LAB11 first"; exit 1; }
[ -n "${NEXUS_PASSWORD:-}" ] || { echo "Set NEXUS_PASSWORD to the password of the Nexus user '$NEXUS_USER' (from C11-LAB06) and re-run"; exit 1; }
mkdir -p "$LAB_DIR" "$LAB11/casc/keys"
set -a; . "$LAB11/.env"; set +a

if [ ! -f "$LAB11/casc/keys/deploy_key" ]; then
  ssh-keygen -q -t ed25519 -N '' -C 'jenkins-lab13' -f "$LAB11/casc/keys/deploy_key"
fi
for v in ALICE_PASSWORD BOB_PASSWORD; do
  grep -q "^$v=" "$LAB11/.env" || echo "$v=$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)" >> "$LAB11/.env"
done
sed -i '/^NEXUS_PASSWORD=/d' "$LAB11/.env"
echo "NEXUS_PASSWORD=$NEXUS_PASSWORD" >> "$LAB11/.env"

# Users alice (approver) and bob: added to the security realm of the LAB11 solution file once.
if ! grep -q 'id: alice' "$LAB11/casc/jenkins.yaml"; then
  USERS_BLOCK=$'        - id: alice\n          password: ${ALICE_PASSWORD}\n        - id: bob\n          password: ${BOB_PASSWORD}\n'
  awk -v b="$USERS_BLOCK" '{print} /password: \$\{JENKINS_ADMIN_PASSWORD\}/{printf "%s", b}' "$LAB11/casc/jenkins.yaml" > "$LAB11/casc/jenkins.yaml.new"
  mv "$LAB11/casc/jenkins.yaml.new" "$LAB11/casc/jenkins.yaml"
fi

cat > "$LAB11/casc/20-lab13.yaml" <<YAML
unclassified:
  globalLibraries:
    libraries:
      - name: brewbase-lib
        defaultVersion: v1
        implicit: false
        retriever:
          modernSCM:
            scm:
              git:
                remote: http://gitea:3000/brewadmin/brewbase-lib.git
                credentialsId: gitea-brewadmin
credentials:
  system:
    domainCredentials:
      - credentials:
          - usernamePassword:
              scope: GLOBAL
              id: nexus-docker
              username: $NEXUS_USER
              password: \${NEXUS_PASSWORD}
          - basicSSHUserPrivateKey:
              scope: GLOBAL
              id: staging-ssh
              username: deploy
              privateKeySource:
                directEntry:
                  privateKey: \${readFile:/var/jenkins_conf/casc/keys/deploy_key}
          - basicSSHUserPrivateKey:
              scope: GLOBAL
              id: prod-ssh
              username: deploy
              privateKeySource:
                directEntry:
                  privateKey: \${readFile:/var/jenkins_conf/casc/keys/deploy_key}
YAML

push_repo() {  # name, source folder, optional tag
  curl -fsS -u "brewadmin:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
    -d "{\"name\":\"$1\",\"default_branch\":\"main\"}" http://localhost:3000/api/v1/user/repos >/dev/null 2>&1 || true
  rm -rf "$LAB_DIR/$1"
  cp -r "$2" "$LAB_DIR/$1"
  (cd "$LAB_DIR/$1"
   git init -q -b main
   git -c user.name=lab -c user.email=lab@example.test add -A
   git -c user.name=lab -c user.email=lab@example.test commit -q -m "initial $1"
   if [ -n "${3:-}" ]; then git tag "$3"; fi
   git push -q -f "http://brewadmin:${GITEA_PASSWORD}@localhost:3000/brewadmin/$1.git" main --tags)
}
push_repo brewbase-lib "$HERE/files/brewbase-lib" v1
push_repo orders-api "$HERE/files/orders-api"

docker rm -f c11lab13-webhook >/dev/null 2>&1 || true
docker run -d --name c11lab13-webhook --network c11lab11_default --network-alias webhook \
  -p 127.0.0.1:9000:9000 -v "$HERE/files/webhook:/app:ro" python:3.13-slim python /app/receiver.py 9000 /tmp/events.jsonl >/dev/null

# Third agent, label docker: add the node to jenkins.yaml once, restart, read its secret, start the container.
if ! grep -q 'name: agent-docker' "$LAB11/casc/jenkins.yaml"; then
  NODE_BLOCK=$'    - permanent:\n        name: agent-docker\n        remoteFS: /home/jenkins/agent\n        labelString: docker\n        numExecutors: 1\n        launcher:\n          inbound:\n            webSocket: true\n'
  awk -v b="$NODE_BLOCK" '/^unclassified:/{printf "%s", b} {print}' "$LAB11/casc/jenkins.yaml" > "$LAB11/casc/jenkins.yaml.new"
  mv "$LAB11/casc/jenkins.yaml.new" "$LAB11/casc/jenkins.yaml"
fi
(cd "$LAB11" && docker compose up -d --force-recreate jenkins)
echo "waiting for Jenkins ..."
for _ in $(seq 1 90); do
  curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" http://localhost:8080/api/json >/dev/null 2>&1 && break
  sleep 4
done
SECRET="$(curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" http://localhost:8080/computer/agent-docker/jenkins-agent.jnlp | sed -n 's/.*<application-desc[^>]*><argument>\([0-9a-f]\{32,\}\)<.*/\1/p')"
docker build -q -t c11lab13-agent-docker -f "$HERE/files/agents/Dockerfile.docker" "$HERE/files/agents"
docker rm -f c11lab13-agent-docker >/dev/null 2>&1 || true
docker run -d --name c11lab13-agent-docker --network c11lab11_default   --group-add "$(stat -c %g /var/run/docker.sock)" -v /var/run/docker.sock:/var/run/docker.sock   -e JENKINS_URL=http://jenkins:8080 -e JENKINS_AGENT_NAME=agent-docker -e JENKINS_SECRET="$SECRET" -e JENKINS_WEB_SOCKET=true   c11lab13-agent-docker >/dev/null
echo
echo "Public key to install on BOTH VMs (prepare_vm.sh takes it as its first argument):"
cat "$LAB11/casc/keys/deploy_key.pub"
echo
echo "Next: README steps 2 to 5 (VMs, Nexus, docker agent, multibranch job)."
