#!/usr/bin/env bash
# C11-LAB14 reference solution: remove the broken plugin and the disk hog, replace the Java 11 agent, fix the rejected job,
# restore the deleted job from the backup, and write the incident note.
set -euo pipefail
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab14}"
VOL="${JENKINS_VOLUME:-c11lab11_jenkins_home}"
set -a; . "$LAB11/.env"; set +a
cd "$LAB11"
J() { curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" "http://localhost:8080/$1"; }

# Disk and plugin: remove the hog and the incompatible plugin.
docker compose exec -T -u root jenkins sh -c 'rm -rf /var/jenkins_home/old-workspaces /var/jenkins_home/plugins/broken-plugin.jpi /var/jenkins_home/plugins/broken-plugin'

# Restore one job (config and build history) from the backup, without touching anything else.
docker compose stop jenkins >/dev/null
docker run --rm -v "$VOL:/var/jenkins_home" -v "$LAB_DIR:/backup:ro" alpine sh -c \
  'cd /var/jenkins_home && tar xzf /backup/jenkins-home.tgz ./jobs/orders-api-test && chown -R 1000:1000 jobs/orders-api-test'
docker compose up -d jenkins >/dev/null
for _ in $(seq 1 90); do J "api/json" >/dev/null 2>&1 && break; sleep 4; done

# Agent: replace the Java 11 container by the real jdk21 agent from the Compose project.
docker rm -f c11lab14-old-agent >/dev/null 2>&1 || true
S=$(J "computer/agent-node/jenkins-agent.jnlp" | sed -n 's/.*<application-desc[^>]*><argument>\([0-9a-f]\{32,\}\)<.*/\1/p')
sed -i '/^AGENT_NODE_SECRET=/d' .env
echo "AGENT_NODE_SECRET=$S" >> .env
set -a; . ./.env; set +a
docker compose --profile agents up -d --force-recreate agent-node >/dev/null

# Sandbox: replace the rejected call with a step that is allowed (readFile on the agent's workspace via sh).
cat > "$LAB_DIR/release-notes-fixed.xml" <<'XML'
<flow-definition plugin="workflow-job">
  <definition class="org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition" plugin="workflow-cps">
    <script>node('node') {
  stage('Notes') {
    def host = sh(script: 'hostname', returnStdout: true).trim()
    echo "building release notes on ${host}"
  }
}</script>
    <sandbox>true</sandbox>
  </definition>
</flow-definition>
XML
CJ="$LAB_DIR/cookies.txt"
crumb=$(curl -fsS -c "$CJ" -u "admin:$JENKINS_ADMIN_PASSWORD" 'http://localhost:8080/crumbIssuer/api/json' | sed -n 's/.*"crumb":"\([^"]*\)".*/\1/p')
curl -fsS -b "$CJ" -u "admin:$JENKINS_ADMIN_PASSWORD" -H "Jenkins-Crumb: $crumb" -H 'Content-Type: application/xml' \
  --data-binary @"$LAB_DIR/release-notes-fixed.xml" "http://localhost:8080/job/release-notes/config.xml" >/dev/null
for _ in $(seq 1 30); do
  J "computer/api/json?tree=computer[displayName,offline]" | tr -d ' ' | grep -q '"displayName":"agent-node","offline":false' && break
  sleep 4
done
curl -fsS -b "$CJ" -u "admin:$JENKINS_ADMIN_PASSWORD" -H "Jenkins-Crumb: $crumb" -X POST "http://localhost:8080/job/release-notes/build" >/dev/null || true
for _ in $(seq 1 30); do J "job/release-notes/lastSuccessfulBuild/api/json" >/dev/null 2>&1 && break; sleep 5; done

cat > "$LAB_DIR/INCIDENT.md" <<'MD'
# Incident note: Jenkins down on release day

## Impact
Builds queued and did not run; one job was missing; the controller reported a failed plugin.

## Causes found
1. agent-node ran on an old Java (11); the agent program needs a Java the controller supports (21 or 25).
2. A plugin required a newer Jenkins core than the controller runs, so it failed to load.
3. A 300 MB directory of old workspaces sat in JENKINS_HOME.
4. The release-notes job used a method the Groovy sandbox rejects (java.io.File).
5. The orders-api-test job was deleted.

## Recovery
Replaced the agent with the jdk21 image, removed the incompatible plugin, removed the disk hog, rewrote the job step with `sh`, restored the job and its history from the backup.

## Prevention
- Pin agent and controller images together and test an upgrade in a copy first.
- Update plugins one at a time from a pinned list; read the core requirement before upgrading.
- Set build discarders and workspace cleanup; alert on JENKINS_HOME usage.
- Do not approve sandbox signatures to make a job pass; use steps and agent shell scripts.
- Back up JENKINS_HOME nightly and rehearse a single-job restore.
MD
echo "solution applied"
