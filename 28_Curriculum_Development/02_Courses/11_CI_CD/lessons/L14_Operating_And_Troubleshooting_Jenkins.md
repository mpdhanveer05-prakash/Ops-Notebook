---
id: C11-L14
course: C11
module: C11-M4
title: Operating and troubleshooting Jenkins
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L13]
environment: local-containers
cost: "Free. The C11-LAB11 stack on a Docker host; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with Compose v2", "Jenkins LTS (jdk21) from C11-LAB11", "curl, tar"]
diagrams: []
labs: [C11-LAB14]
deprecations: [DEP-39]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Operating and troubleshooting Jenkins

## 1. Lesson introduction

It is release day. The Brewbase team pushes the last commit and nothing happens. The Jenkins page loads, but the build sits in the queue with "waiting for next available executor". Both agents show offline. A banner says some plugins failed to load. A pipeline that worked yesterday now fails with `Scripts not permitted to use method`. Someone mentions the disk is almost full. And the job that builds the release is simply gone, because an admin deleted it while "cleaning up".

None of these problems is exotic. Together they are what operating a CI server looks like: upgrades that go wrong, state that must be protected, agents that drift, and growth that nobody watched. In this lesson you learn how to upgrade Jenkins and its plugins in a controlled way, how to back up and restore `JENKINS_HOME` and prove the restore works, how to diagnose the typical failures with a fixed method, and what to watch so that the next outage is a warning instead of an incident.

**The problem this lesson solves:** keeping a Jenkins installation healthy and recovering it quickly and calmly when it is not, with evidence, not guesswork.

## 2. Prerequisites

- C11-L13: the pipeline, library and approvals you now have to keep running; C11-L11: the container stack, volumes and JCasC; C11-L12: sandbox and credentials.
- C11-L07: the method for a failed build (first error, scope, recent change, reproduce, fix, prevent). Here the "build" is the CI system itself.
- Linux basics: `du`, `df`, `tar`, reading logs; Docker commands from C12.

**Self-check:**

1. What are the first three things you read when a build fails? (The first error in the log, what changed since the last good run, and whether the failure reproduces.)
2. What belongs in `JENKINS_HOME` that cannot be rebuilt from Git? (Build history, user records and API tokens, encrypted credentials and their keys.)
3. Why does a Jenkins agent need a Java version the controller supports? (The agent program runs on Java and exchanges serialised classes with the controller.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Upgrade Jenkins and its plugins safely using LTS releases, staged plugin updates and backups.
2. Back up and restore `JENKINS_HOME` and verify the restore.
3. Diagnose offline agents, plugin failures, sandbox rejections, stuck builds and disk exhaustion.
4. Monitor a Jenkins controller and plan agent scaling.

## 4. Conceptual explanation

### 4.1 Release cadence and how to read an upgrade

Jenkins ships a **weekly** release and, about every twelve weeks, designates an **LTS baseline** (for example 2.555.1). The following months bring point releases of that baseline (2.555.2, 2.555.3) containing selected fixes only. Production controllers follow LTS. The version in the container tag tells you where you are: `2.580.2-lts-jdk21` is the second point release of the 2.580 baseline, on Java 21.

Before any upgrade, **read**:

- the **changelog** for the LTS line (what changed) and its **upgrade guide** on jenkins.io (what you must do: Java requirements, removed features, changed defaults). Each LTS baseline has such a section; a jump across several baselines means reading each one;
- the **Java support policy** (DEP-39): a new baseline may drop a Java version. The 2026 change matters most: Java 17 support ended with LTS 2.541.3, so a 17-based controller or agent must move to 21 or 25 before the baseline after it;
- the **plugin compatibility**: Jenkins' plugin manager warns when a plugin is not compatible with the new core, and every plugin declares a minimum core version.

Upgrade order that works: (1) back up; (2) copy the setup to a **test instance** (same image, plugins and configuration, a copy of the backup); (3) upgrade the test instance's core, run the check script and a representative pipeline; (4) upgrade production in a quiet period; (5) keep the previous image tag available for rollback. In a container setup the core upgrade is changing the image tag in Git and recreating the container; the volume carries the data across.

### 4.2 Plugin upgrades: dependency chains and rollback

Plugins depend on each other and on a minimum core version. Failures come in three shapes:

- **Core too old:** the plugin needs a newer Jenkins than you run. At start-up the log and the Manage Jenkins page report the plugin as failed to load, with the required version.
- **Dependency mismatch:** plugin A needs plugin B version 2, you have version 1 (or a dependency was removed). The plugin installation manager refuses at build time; an in-place update through the UI may leave A disabled.
- **Behaviour change:** everything loads, but a step changed. The pipeline fails at run time.

Control it by changing plugins **in Git**: edit the pinned list (`plugins.lock.txt` from C11-L11), build a new image, test it, deploy it. The rollback is the previous image, which still contains the previous plugin set. Avoid "Update all" in the UI on a production controller: it changes dozens of plugins at once, outside version control, and leaves no clean way back except a restore. When you must update one plugin urgently (a security advisory), update only that plugin (and what it requires), note it in the list and the change record.

A failed plugin does not always stop Jenkins: it starts, with that plugin's features missing. That is why a green start-up is not proof of health: check the plugin manager's failed list as part of the post-upgrade check.

### 4.3 Backup and restore of JENKINS_HOME

What to back up (from C11-L11's table): job configuration and build history (`jobs/`), credentials with their keys (`credentials.xml` and `secrets/`), users and tokens (`users/`), global XML configuration. What not to back up: `plugins/` (rebuilt from the pinned list), `war/`, `workspace/`, `caches/`, `logs/`. A backup that includes workspaces can be many times larger than one that does not, and slows down restore for no benefit.

A consistent backup of a running controller is best-effort: files can change while you copy. For a nightly backup that is usually acceptable (Jenkins writes each XML file atomically), and a stronger option is to back up from a quiet period or a volume snapshot.

```bash
docker run --rm -v c11lab11_jenkins_home:/var/jenkins_home:ro -v "$PWD":/backup alpine \
  tar czf /backup/jenkins-home-$(date +%F).tgz \
  --exclude=./plugins --exclude=./war --exclude=./workspace --exclude=./caches --exclude=./logs \
  -C /var/jenkins_home .
```

The backup is sensitive: it contains the encrypted credentials **and** the keys to decrypt them. Store it encrypted, with restricted access, and treat its loss like a credential leak.

A backup that has never been restored is a hope. **Verify** by restoring into a *separate* container and checking: the controller starts, jobs and their history appear, credentials decrypt (a job that uses one runs), and users can log in. Do this on a schedule, and always before a risky upgrade. Restoring one deleted job is simple: stop the controller (or reload afterwards), extract only that job's folder from the archive into `jobs/`, fix ownership (the Jenkins user inside the container is UID 1000 in the official image), then reload from disk or restart.

### 4.4 Diagnosing offline agents

An agent shows offline for a small set of reasons. Check in this order:

1. **Is the agent process running?** `docker ps -a` and `docker logs <agent>` show whether the container exited and why.
2. **Can it reach the controller URL?** From inside the agent's network: `curl -fsS http://jenkins:8080/login`. A wrong URL (the agent used `localhost`), a changed hostname or a proxy that does not allow WebSocket upgrades all look like "connection refused" or hang.
3. **Is the secret and the name right?** A wrong secret or name shows `403` or "unauthorized" in the agent log. Secrets change if the controller's keys changed (for example after the volume was recreated).
4. **Is the Java version supported?** The agent log shows `UnsupportedClassVersionError` (the agent's Java is too old for the classes it receives) or a message that the Java version is not supported. Move the agent image to a supported Java (21 or 25).
5. **TCP versus WebSocket.** In TCP mode the agent connects to a fixed **inbound agent port** on the controller, which must be enabled and reachable; if a firewall or a changed port setting blocks it, agents fail to connect. WebSocket uses the normal HTTP port and avoids this.
6. **Workspace permissions.** An agent that connects but fails every build with "permission denied" often has a work directory owned by the wrong user (a volume created by root).

### 4.5 Script security and sandbox rejections

A sandboxed pipeline may call only allow-listed methods. A rejected call produces an error containing the exact signature, for example `Scripts not permitted to use new java.io.File java.lang.String`. Administrators can approve signatures under **Manage Jenkins, In-process Script Approval**.

Approving is a security decision. Before you click: (1) can the pipeline do this with a built-in step (`readFile`, `writeFile`, `sh`, `deleteDir`, `fileExists`)? Then change the pipeline; (2) if not, what does the signature allow, in the controller's process? File access, process execution and reflection signatures give code in any Jenkinsfile the power of the Jenkins user on the controller; (3) who can change this Jenkinsfile? Approve only the narrowest signature, never wildcard-like ones, and record why. Moving the logic into a reviewed **trusted shared library** (C11-L13) or into a script that runs on the agent is usually the safer answer. After an upgrade, a previously approved signature can be removed from the allow-list, so a pipeline that worked may start to fail: read the error before assuming the pipeline changed.

### 4.6 Stuck and zombie builds, and thread dumps

A **stuck build** runs far longer than usual, with no output. Causes: a step waiting for input that will never come, a hung process on the agent, a lock held by an abandoned build, a network call without a timeout. Escalate gently: look at the live console and the stage's step; check the agent (`docker top`, `ps`); abort from the UI; if abort does not respond, use the *terminate* and then *kill* actions (`/job/<name>/<n>/term/` and `/kill/`), which force the build to end. A **zombie** build remains displayed as running after its process is gone, often after a controller or agent restart mid-build; kill it the same way, and look for what interrupted it.

When the controller itself is slow or hung, take a **thread dump**: `http://jenkins/threadDump` (needs administrator rights) lists what each JVM thread is doing; take two or three dumps a few seconds apart. Threads blocked on the same lock, or hundreds of threads in the same plugin's code, point at the cause. Attach dumps to the incident record; they disappear on restart.

### 4.7 Disk usage

Jenkins grows: build logs, archived artifacts, test results, workspaces, plugin caches, Docker images on build agents. Disk exhaustion makes Jenkins fail in confusing ways (builds fail to write, XML files truncated, the controller refuses to start). Controls:

- a **build discarder** on every job (`buildDiscarder(logRotator(numToKeepStr: '20', artifactNumToKeepStr: '5'))`), set in the Jenkinsfile or by default for the organisation;
- **workspace cleanup**: `cleanWs()` in `post { cleanup }`, and scheduled cleanup of workspaces on agents;
- large artifacts in a repository manager (Nexus), not in Jenkins;
- agents' Docker data: `docker image prune` and `docker builder prune` on a schedule;
- **find** the hog: `du -xh --max-depth=2 /var/jenkins_home | sort -h | tail`, and `df -h` for the volume;
- an **alert** at 80% usage so you act before it is an outage.

### 4.8 Monitoring and capacity

Watch the controller as you would any service: CPU and memory of the JVM, disk, the number of queued builds and their wait time, executors in use against available, agent availability, build duration and failure rate. The **Prometheus metrics plugin** exposes these at `/prometheus/` for a Prometheus server to scrape (dashboards and alerts are C25's subject). A rising *queue wait time* with full executors means you need more agents; a rising wait with idle agents points to a lock, a label mismatch or an offline agent.

Scaling agents: permanent agents (as in the lab) are simple and wasteful at night; **ephemeral agents** (a fresh container or VM per build, created on demand) scale to the work and start clean, so builds do not poison one another. On Kubernetes this is the Kubernetes plugin with pod templates (C15); on clouds, cloud-agent plugins (C17, C19). Ephemeral agents move the effort to the images and templates: they must be as carefully pinned and updated as the controller.

## 5. Architecture and working principles

### 5.1 The diagnostic method for a CI system

The method from C11-L07 applies, with the CI system as the system under test:

1. **State the symptom precisely.** "Builds do not start" is not enough: "build #212 has been queued for 14 minutes with the reason *no agent with label node*".
2. **Find the first error.** Controller log, agent log, the page that shows the failure. Later errors are usually consequences.
3. **Scope it.** All jobs or one? All agents or one? Since when?
4. **What changed?** An upgrade, a plugin update, a configuration change, a disk filling, a certificate expiring. Version control and the Jenkins "System Log" and audit trail answer this.
5. **Reproduce or confirm** in the smallest way: connect the agent by hand, run the failing method in a scratch job, `du` the volume.
6. **Fix the cause with the smallest safe change**, verify, and write down what you saw.
7. **Prevent:** automation, an alert, a pinned version, a test in the upgrade check.

Several faults at once are normal after an upgrade: fix one, re-observe, then the next. Do not change two things between observations.

### 5.2 Where each symptom points

| Symptom | First place to look | Typical cause |
|---|---|---|
| Queue grows, "no agent with label" | Nodes page, agent container logs | Agent offline (Java, secret, URL) |
| Banner about failed plugins | Manage Jenkins, Plugins, Failed; controller log at start | Core too old for a plugin, missing dependency |
| `Scripts not permitted...` | The error text itself; In-process Script Approval | Sandbox rejection after a pipeline or upgrade change |
| Build running for hours | The console; the agent; the lock page | Hung process, waiting `input`, held lock |
| Random write failures, truncated XML | `df -h`, `du` on the volume | Disk exhausted |
| UI very slow | `/threadDump`, JVM memory, queue size | Thread contention, memory pressure, too many jobs |
| Jobs missing | `jobs/` folder, backup | Deleted, or the volume is a new one |
| 403 on API calls | Credentials, crumb, user permissions | Security change; script missing the crumb |

### 5.3 The safe upgrade pipeline

```text
Git change (image tag / plugins.lock.txt)  ->  build image  ->  start test instance with a copy of the backup
   ->  check script (agents online, plugins healthy, sample pipeline passes)  ->  upgrade production  ->  post-upgrade check
   ->  keep previous image tag for rollback until the next successful check
```

Treat the Jenkins stack like an application you ship: it has a pipeline, a test and a rollback. A team that upgrades Jenkins by hand on a Friday evening will eventually run the incident this lesson describes.

### 5.4 What the restore does and does not return

Restoring `jobs/orders-api-test` returns the job's configuration, its build records and its logs. It does not return the workspace (rebuilt on the next run), the plugin files (installed from the image), or anything created after the backup. The restored job needs the credentials it references: they come from `credentials.xml`, so a *job-only* restore into a controller with different keys would leave those credentials unusable. Therefore always restore into the same controller, or restore `credentials.xml` and `secrets/` together.

## 6. Real-world engineering examples

**The Friday "Update all".** An admin updated all plugins at 17:00. A new version of one plugin changed how it read a configuration key, JCasC failed to load a section, and security fell back to defaults that were more open than intended. The team found it Monday. Afterwards: plugins only change through the pinned list, the test instance runs the check script, and the check includes "anonymous access returns 403".

**A backup nobody had restored.** A team's nightly backup job had run for two years. During a disk failure they discovered the archive stopped at the first unreadable file and was truncated every night; the credentials folder was missing. After that they ran a restore test every month, in a container, with an automatic check that a known job and its last build exist.

**The agent image nobody owned.** The controller moved to Java 21, and the three static agents, built by a former colleague on Java 11, silently went offline one by one as they were restarted. The team's fix was cultural as well as technical: agent images are built from a repository, pinned and rebuilt weekly, and an alert fires when fewer than two agents are online.

**Approving the signature.** A developer asked for approval of `new java.io.File`. The reviewer asked what the file access was for, found it was reading a version number, and replaced it with `readFile`. A year later an audit found no broad signatures in the approval list.

## 7. Technical demonstration

Commands for Ubuntu 24.04 with the C11-LAB11 stack. None of the Docker or Jenkins commands were executed on the authoring machine (no Docker host); they are consistent with the lab scripts, which passed `bash -n`.

### 7.1 First look: is the controller healthy?

```bash
cd ~/c11-lab11 && set -a && . ./.env && set +a
docker compose ps
docker compose logs --tail 80 jenkins | grep -iE 'WARNING|SEVERE|failed|plugin'
curl -s -u "admin:$JENKINS_ADMIN_PASSWORD" 'http://localhost:8080/computer/api/json?tree=computer[displayName,offline,offlineCauseReason]'
```

```text
{"_class":"hudson.model.ComputerSet","computer":[{"displayName":"Built-In Node","offline":false},{"displayName":"agent-node","offline":true,"offlineCauseReason":"..."}, ...]}
```

(Shape only.) An offline node with an empty reason usually means the agent never connected; check the agent's own log next.

### 7.2 An agent on the wrong Java

```bash
docker logs c11lab14-old-agent 2>&1 | tail -5
```

```text
Exception in thread "main" java.lang.UnsupportedClassVersionError: ... has been compiled by a more recent version of the Java Runtime
```

(The exact wording varies by Java version.) Fix: use the agent image with `-jdk21` in its tag, rebuild, recreate the container: `docker compose --profile agents up -d --force-recreate agent-node`.

### 7.3 A plugin that needs a newer core

```bash
docker compose logs jenkins 2>&1 | grep -i 'broken-plugin'
docker compose exec jenkins ls /var/jenkins_home/plugins | head
```

The log says the plugin requires a Jenkins version higher than the running one, so it was not loaded. In a real case you either upgrade the core (to the baseline that satisfies it, if supported) or pin the plugin to a version that matches your core. In the lab the plugin file is an artificial stand-in: remove `/var/jenkins_home/plugins/broken-plugin.jpi` and restart.

### 7.4 The disk hog

```bash
docker compose exec jenkins sh -c 'df -h /var/jenkins_home; du -xh --max-depth=1 /var/jenkins_home | sort -h | tail -5'
```

```text
... 301M    /var/jenkins_home/old-workspaces
```

The largest directory is not a job: that is the lead. Check what it is, whether anything references it, then remove it (as the Jenkins user's volume owner) and add the controls from section 4.7 so it cannot return.

### 7.5 A sandbox rejection

Console output of the `release-notes` build:

```text
org.jenkinsci.plugins.scriptsecurity.sandbox.RejectedAccessException: Scripts not permitted to use new java.io.File java.lang.String
```

Do not approve. The code needs the machine's host name, so replace `new java.io.File('/etc/hostname').text` with `sh(script: 'hostname', returnStdout: true).trim()`. The shell runs on the agent, which is where the answer belongs.

### 7.6 Backup and a one-job restore

```bash
# backup (excludes what can be rebuilt)
docker run --rm -v c11lab11_jenkins_home:/var/jenkins_home:ro -v "$PWD":/backup alpine \
  tar czf /backup/jenkins-home.tgz --exclude=./plugins --exclude=./war --exclude=./workspace --exclude=./caches --exclude=./logs -C /var/jenkins_home .

# restore only one job
docker compose stop jenkins
docker run --rm -v c11lab11_jenkins_home:/var/jenkins_home -v "$PWD":/backup:ro alpine sh -c \
  'cd /var/jenkins_home && tar xzf /backup/jenkins-home.tgz ./jobs/orders-api-test && chown -R 1000:1000 jobs/orders-api-test'
docker compose up -d jenkins
```

Then verify: `curl -s -u admin:... 'http://localhost:8080/job/orders-api-test/api/json?tree=builds[number]'` lists the old builds. The volume name is `<project>_jenkins_home`; `docker volume ls` shows it. `tar x` of a single path restores only that folder, leaving everything else unchanged.

### 7.7 Stuck build escalation

```text
Abort (UI)  ->  http://localhost:8080/job/<name>/<n>/term/  ->  http://localhost:8080/job/<name>/<n>/kill/
```

Each step is more forceful; use the next only if the previous did not end the build, and then find why it hung. Take a `/threadDump` first if the controller itself is unresponsive.

### 7.8 Common errors while operating

- `docker compose exec` says the service is not running: the controller is down; start with `docker compose logs jenkins` on the stopped container.
- Restore finished but the job shows no builds: the controller still has the old view in memory; restart or reload from disk.
- Permission errors after restore: the archive was extracted as root; `chown -R 1000:1000` the restored folders.
- Upgrade fails with a plugin-core mismatch: align the plugin list with the target core before rebuilding the image.
- After an upgrade, anonymous access works: configuration did not load; read the JCasC log lines first.

## 8. Hands-on lab

**C11-LAB14: Jenkins is down on release day** (tier: local-containers, free, about 90 minutes; broken start). Full instructions: `labs/LAB14_Jenkins_Is_Down_On_Release_Day/README.md`.

Summary: on the C11-LAB11 stack, `setup.sh` builds some job history, takes a backup, and injects faults: an old-Java agent, a plugin that needs a newer core, a disk hog in `JENKINS_HOME`, a sandbox-rejected job and a deleted job. You diagnose each symptom with evidence, fix it with the smallest safe change, restore the deleted job and its history from the backup, and write an incident note.

**Honest status.** `lab.yaml`: `automation: partial`, `broken_start: true`. The scripts passed `bash -n` only; they have **not** been run against Docker. Two deliberate deviations from the syllabus are recorded in `lab.yaml`: the old agent uses Java 11 (certain to fail) rather than 17, and the disk problem is a 300 MB hog, not a full volume.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Upgrade breaks pipelines | Skipped the upgrade guide or the test instance | Read the changelog; roll back to the previous image; test first |
| "Update all" left half the plugins disabled | Dependency mismatch | Rebuild from the pinned list; do not update in place |
| Backup is huge | Workspaces and caches included | Exclude `plugins/`, `war/`, `workspace/`, `caches/`, `logs/` |
| Restore works but jobs cannot decrypt credentials | Keys not restored | Restore `credentials.xml` with `secrets/` together |
| Agent offline after controller recreate | New controller keys, old secret | Re-read the node secret; recreate the agent |
| Approving every signature "to get it working" | Pressure | Replace with steps or a trusted library; approve narrowly |
| Disk fills every month | No discarder or cleanup | `buildDiscarder`, `cleanWs()`, artifacts in Nexus, alert at 80% |
| Build "running" forever after a restart | Zombie | `term` then `kill`; find the interruption |
| Controller slow, nobody knows why | No metrics | Thread dumps, Prometheus plugin, queue wait time |

## 10. Best practices

- Run LTS, on a supported Java; read the changelog and upgrade guide for every baseline you cross.
- Change the controller and plugins only through Git: pinned image, pinned plugin list, test instance, check script, rollback tag.
- Back up `JENKINS_HOME` nightly (excluding rebuildable parts), store it encrypted, and **restore-test** monthly into a separate container.
- Make a post-upgrade check: agents online, no failed plugins, anonymous access refused, one sample pipeline passes.
- Keep agent images in a repository, pinned and rebuilt regularly; monitor the number of online agents.
- Apply build discarders and workspace cleanup everywhere; alert on disk usage.
- Treat sandbox approvals as security reviews with a recorded reason.
- Put timeouts on every pipeline and every `input`.
- Export metrics, alert on queue wait time and agent availability, and capture thread dumps when the controller is slow.
- After an incident write a short note: impact, causes, recovery, prevention.

## 11. Knowledge check

Answers are in `exercises/L14_answers.md`.

1. **(Multiple choice)** Which is the correct description of Jenkins LTS releases?
   a) A new LTS every week  b) A baseline chosen about every twelve weeks, followed by point releases with fixes  c) Only the newest weekly is supported  d) LTS is the same as the setup wizard

2. **(Multiple choice)** The controller log says a plugin requires a newer Jenkins core than the one running. What happens?
   a) Jenkins refuses to start  b) The plugin fails to load and its features are missing; Jenkins otherwise starts  c) The core is upgraded automatically  d) The plugin runs in compatibility mode

3. **(Conceptual)** List what you would and would not include in a `JENKINS_HOME` backup, and why the backup file must be protected like a credential.

4. **(Scenario)** All agents went offline after an upgrade to a new LTS baseline. One agent log shows `UnsupportedClassVersionError`. Give the cause, the fix and the preventive measure.

5. **(Scenario)** A pipeline now fails with `Scripts not permitted to use new java.io.File`. List the questions you ask before approving, and a safer alternative.

6. **(Practical)** Write the command sequence that restores only the job `orders-api-test` from `jenkins-home.tgz` into the volume `c11lab11_jenkins_home`, including the ownership fix.

7. **(Conceptual)** Why is a green start-up not proof that an upgrade succeeded? Name three items in a post-upgrade check.

8. **(Scenario)** The controller volume is at 98%. Describe how you find the cause without deleting anything useful, and three permanent controls.

9. **(Conceptual)** Compare TCP and WebSocket inbound agents when diagnosing "agent will not connect".

10. **(Scenario)** A build has shown "running" for nine hours and Abort does nothing. Give the escalation and what to capture before restarting anything.

11. **(Conceptual)** Which two metrics tell you whether to add agents or to look for another cause, and how do you interpret each combination?

## 12. Practical assignment

**Scenario.** After the release-day outage the team wants a runbook and a rehearsed recovery. Deliver both.

**Requirements.** Complete **C11-LAB14** and in addition:

1. `INCIDENT.md` covering impact, each of the five causes with the evidence you used (log lines or command output), the recovery steps in the order you took them, and at least three prevention steps.
2. `RUNBOOK.md` (under 600 words) with: the upgrade procedure with test instance and rollback; the backup command and what it excludes; the restore-test procedure; the offline-agent checklist; the disk-usage checklist.
3. A script `restore_test.sh` that restores the backup into a **separate** container (not the running controller), starts it, and checks that `orders-api-test` and its history exist. Run `bash -n` on it and show its output.
4. `bash check.sh` prints PASS for every check.
5. One paragraph on what you would monitor, with the metric names or pages you would use.

Acceptance: all checks pass; every cause in `INCIDENT.md` is tied to evidence; the restore test runs against a separate container; the runbook is usable by someone who was not in the lab. Hints: `exercises/L14_hints.md`. Reference solution: `exercises/L14_solution.md`.

## 13. Lesson summary

- Follow **LTS**; read the changelog and upgrade guide; mind the **Java baseline** (21 or 25; Java 17 support ended with 2.541.3).
- Change the controller and plugins through Git: pinned image, pinned plugin list, a test instance, a check script, a rollback tag. Avoid in-place "Update all".
- Plugin failures: core too old, dependency mismatch, behaviour change. A started controller may still have failed plugins.
- Back up `jobs/`, credentials with `secrets/`, `users/`, global XML; exclude `plugins/`, `war/`, `workspace/`, `caches/`, `logs/`. Protect the backup. **Restore-test** regularly.
- Offline agents: process, URL reachability, name and secret, Java version, TCP versus WebSocket, workspace permissions.
- Sandbox rejections: prefer steps or a trusted library; approve narrowly and record why.
- Stuck builds: abort, terminate, kill; take thread dumps for a hung controller.
- Disk: build discarders, workspace cleanup, artifacts in a repository manager, `du` to find the hog, an 80% alert.
- Monitor queue wait time, executors, agents online and disk; scale with ephemeral agents (C15, C17).

**Next:** module C11-M5 moves to Azure DevOps. C11-L15 sets up Azure Pipelines with a local agent.

## 14. Further learning

All optional.

- **Jenkins User Documentation** (Jenkins project, CD Foundation): the upgrade guide, the Java support policy, system administration (backup, monitoring, script security). https://www.jenkins.io/doc/
- **OWASP Top 10 CI/CD Security Risks** (OWASP Foundation): why plugin hygiene, approvals and credential handling matter for the CI system itself. https://owasp.org/projects/top-10-cicd-security-risks
- **Jenkins Zero to Hero** (Abhishek Veeramalla, community): practice material; verify its Java and plugin versions against section 4.1. https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero
