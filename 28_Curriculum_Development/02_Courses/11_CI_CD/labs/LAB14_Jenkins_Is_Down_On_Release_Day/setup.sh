#!/usr/bin/env bash
# C11-LAB14 setup: needs the C11-LAB11 stack with its solution applied. Takes a backup, then injects four faults:
# a Java 11 agent, a plugin that needs a newer core, a disk hog in JENKINS_HOME, a sandbox-rejected job; and deletes a job.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab14}"
VOL="${JENKINS_VOLUME:-c11lab11_jenkins_home}"
[ -f "$LAB11/.env" ] || { echo "Run C11-LAB11 first"; exit 1; }
mkdir -p "$LAB_DIR"
set -a; . "$LAB11/.env"; set +a
J() { curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" "http://localhost:8080/$1"; }
CJ="$LAB_DIR/cookies.txt"
post() {  # POST with a crumb from the same session
  local crumb
  crumb=$(curl -fsS -c "$CJ" -u "admin:$JENKINS_ADMIN_PASSWORD" 'http://localhost:8080/crumbIssuer/api/json' | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')
  curl -fsS -b "$CJ" -u "admin:$JENKINS_ADMIN_PASSWORD" -H "Jenkins-Crumb: $crumb" -X POST "$@"
}

# 1. Make sure the job has history, then take the backup that the learner will restore from.
if ! J "job/orders-api-test/api/json?tree=lastBuild[number]" | grep -q '"number"'; then
  post "http://localhost:8080/job/orders-api-test/build?token=brewbase-lab" >/dev/null
  for _ in $(seq 1 40); do J "job/orders-api-test/api/json?tree=lastBuild[number]" | grep -q '"number"' && break; sleep 5; done
fi
docker run --rm -v "$VOL:/var/jenkins_home:ro" -v "$LAB_DIR:/backup" alpine \
  tar czf /backup/jenkins-home.tgz --exclude=./plugins --exclude=./war --exclude=./workspace --exclude=./caches --exclude=./logs -C /var/jenkins_home .
echo "backup written: $LAB_DIR/jenkins-home.tgz"

# 2. Fault: a job that the sandbox rejects.
cat > "$LAB_DIR/release-notes.xml" <<'XML'
<flow-definition plugin="workflow-job">
  <definition class="org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition" plugin="workflow-cps">
    <script>node('node') {
  stage('Notes') {
    def host = new java.io.File('/etc/hostname').text
    echo "building release notes on ${host}"
  }
}</script>
    <sandbox>true</sandbox>
  </definition>
</flow-definition>
XML
post -H 'Content-Type: application/xml' --data-binary @"$LAB_DIR/release-notes.xml" "http://localhost:8080/createItem?name=release-notes" >/dev/null || echo "release-notes already exists"

# 3. Fault: a plugin that requires a core that does not exist yet.
python3 - "$LAB_DIR/broken-plugin.jpi" <<'PY'
import sys, zipfile
manifest = "Manifest-Version: 1.0\nShort-Name: broken-plugin\nPlugin-Version: 1.0\nLong-Name: Broken Plugin\nJenkins-Version: 99.0\nGroup-Id: lab\n"
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("META-INF/MANIFEST.MF", manifest)
PY
cd "$LAB11"
docker compose cp "$LAB_DIR/broken-plugin.jpi" jenkins:/var/jenkins_home/plugins/broken-plugin.jpi

# 4. Fault: a disk hog (300 MB of old workspaces).
docker compose exec -T -u root jenkins sh -c 'mkdir -p /var/jenkins_home/old-workspaces && head -c 314572800 /dev/zero > /var/jenkins_home/old-workspaces/archive.bin && chown -R jenkins:jenkins /var/jenkins_home/old-workspaces'

# 5. Fault: delete the job the learner must restore.
post "http://localhost:8080/job/orders-api-test/doDelete" >/dev/null || true

# 6. Fault: agent-node comes back on Java 11 (the stand-in for 'an agent image nobody upgraded').
docker compose --profile agents stop agent-node >/dev/null
docker compose --profile agents rm -f agent-node >/dev/null
SECRET=$(J "computer/agent-node/jenkins-agent.jnlp" | sed -n 's/.*<application-desc[^>]*><argument>\([0-9a-f]\{32,\}\)<.*/\1/p')
docker rm -f c11lab14-old-agent >/dev/null 2>&1 || true
docker run -d --name c11lab14-old-agent --network c11lab11_default eclipse-temurin:11-jre sh -c \
  "curl -fsS -o /tmp/agent.jar http://jenkins:8080/jnlpJars/agent.jar && java -jar /tmp/agent.jar -url http://jenkins:8080/ -name agent-node -secret $SECRET -webSocket -workDir /tmp/work" >/dev/null
# 7. Queue builds that will pile up.
post "http://localhost:8080/job/release-notes/build" >/dev/null || true
echo "fault injected. Jenkins is 'up' but plugins failed, agent-node is offline, the disk hog exists, orders-api-test is gone, release-notes is rejected."
echo "Your tools: docker compose logs, Manage Jenkins, $LAB_DIR/jenkins-home.tgz. Write $LAB_DIR/INCIDENT.md when done."
