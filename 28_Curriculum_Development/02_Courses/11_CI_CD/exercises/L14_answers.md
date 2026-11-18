# C11-L14 Operating and troubleshooting Jenkins: knowledge check answers

1. **b.** A weekly release every week, an LTS baseline chosen about every twelve weeks, then point releases of that baseline with selected fixes. The setup wizard is unrelated.

2. **b.** The plugin is not loaded and its features are unavailable, while Jenkins itself starts. The failure is shown in the log and in the plugin manager. This is why a successful start is not proof of a healthy upgrade.

3. Include: `jobs/` (configuration, build history), `credentials.xml` with `secrets/`, `users/` (accounts and API tokens), and the global XML configuration. Exclude: `plugins/` (rebuilt from the pinned list), `war/`, `workspace/`, `caches/`, `logs/` (rebuildable or low value, and they make backups huge). The archive contains encrypted credentials and the keys that decrypt them, so whoever holds it can recover every secret: store it encrypted with restricted access.

4. Cause: the agent runs on a Java version the controller baseline no longer supports (the agent log shows the class-version error); Java 11 or 17 agents fail after the move to Java 21 or 25. Fix: rebuild the agent image on `-jdk21` (or 25) and recreate the agent. Prevention: build and pin agent images from a repository together with the controller, test an upgrade on a copy first, and alert when fewer than the expected number of agents are online.

5. Questions: can the pipeline use a built-in step instead (`readFile`, `sh`, `fileExists`)? What exactly does this signature allow on the controller (file access, process execution)? Who can change this Jenkinsfile? Is there a narrower signature? Could the logic live in a trusted shared library or a script on the agent? Record why if approved. Safer alternative: replace `new java.io.File(...)` by `readFile` or `sh` (which runs on the agent).

6. ```bash
   docker compose stop jenkins
   docker run --rm -v c11lab11_jenkins_home:/var/jenkins_home -v "$PWD":/backup:ro alpine sh -c \
     'cd /var/jenkins_home && tar xzf /backup/jenkins-home.tgz ./jobs/orders-api-test && chown -R 1000:1000 jobs/orders-api-test'
   docker compose up -d jenkins
   ```
   Only that job's folder is extracted; the ownership fix is needed because Alpine extracts as root and the Jenkins user is UID 1000.

7. Because Jenkins starts even when plugins fail to load or configuration sections are skipped. A post-upgrade check: no failed plugins in the plugin manager; all expected agents online; anonymous access is refused (JCasC security applied); a sample pipeline (with a credential and a test report) passes; the version reported is the expected one.

8. Find the cause: `df -h` for the volume, then `du -xh --max-depth=2 /var/jenkins_home | sort -h | tail`, compare job sizes, look for workspaces, archived artifacts, old builds, caches. Do not delete job folders blindly. Permanent controls: build discarders on every job; `cleanWs()` and scheduled workspace cleanup; large artifacts moved to Nexus; an alert at 80% usage; pruning on build agents.

9. TCP: the agent connects to a dedicated inbound agent port on the controller, which must be enabled and reachable through the firewall; a changed or blocked port makes every agent fail at once. WebSocket: the agent uses the normal HTTP(S) URL, so check that the URL is correct from the agent's network and that any reverse proxy permits WebSocket upgrades. WebSocket removes one failure class (the extra port).

10. Escalate: look at the console and the agent process; Abort in the UI; then `.../term/`; then `.../kill/`. Before restarting anything capture: the console log, `/threadDump` (a few, seconds apart), the agent's process list and log, which lock or `input` it was waiting for, and timestamps. After ending it find why it hung and add a timeout.

11. Queue wait time and executor utilisation (or agents online). Long waits with all executors busy: add capacity (more or ephemeral agents). Long waits with idle executors: not a capacity problem; look for a label mismatch, an offline agent, a lock or a throttle. Short waits with high utilisation: you are at the edge, watch the trend.
