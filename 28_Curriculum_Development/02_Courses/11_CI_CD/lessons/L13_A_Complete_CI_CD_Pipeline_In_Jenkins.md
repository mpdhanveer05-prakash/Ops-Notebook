---
id: C11-L13
course: C11
module: C11-M4
title: A complete CI/CD pipeline in Jenkins
level: intermediate
type: hands-on
estimated_minutes: 240
prerequisites: [C11-L12, C11-L06]
environment: local-vm
cost: "Free. Jenkins stack in containers plus two Ubuntu 24.04 VMs as staging and production hosts; Nexus Repository CE from C11-LAB06."
tools: ["Jenkins LTS (jdk21) with the C11-LAB11 stack", "Jenkins shared library", "Nexus Repository Community Edition", "Trivy", "Docker Engine and Compose v2 on two Ubuntu 24.04 VMs", "SSH", "Python 3 (webhook receiver stand-in)"]
diagrams: [C11-D07]
labs: [C11-LAB13]
deprecations: [DEP-39]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# A complete CI/CD pipeline in Jenkins

## 1. Lesson introduction

The Brewbase team can now run tests on every branch. What they cannot yet do is ship. Releasing `orders-api` is still a Friday ritual: someone builds an image on a laptop, pushes it with a tag called `latest`, logs in to the staging server to pull it, tests by hand, and repeats the same steps on production with a *second* build "to be safe". Twice the production image has differed from the one that was tested.

A delivery pipeline removes the ritual. It builds **once**, publishes the result under an immutable identity, scans it, deploys that exact identity to staging, checks that it works, asks a named person to approve, deploys the identical identity to production, checks again, and records what happened. Nothing is rebuilt between environments, nobody logs in to servers by hand, and two releases cannot trample each other.

In this lesson you build that pipeline in Jenkins: a **shared library** that holds the logic every service needs, publishing to Nexus, an image scan with Trivy, SSH deployment to Docker Compose hosts, an approval step with restrictions, smoke tests, concurrency control and webhook notification.

**The problem this lesson solves:** getting one tested artifact from a commit to production repeatedly and safely, with a human decision where one is needed and an audit trail everywhere.

## 2. Prerequisites

- C11-L12: declarative Jenkinsfiles, credentials binding, multibranch builds.
- C11-L06: Nexus Repository CE running with npm and Docker repositories; immutable versions, and a user that can push.
- C11-L11: the Jenkins stack with agents; C12-L05 (images, tags and digests) and C12-L13 (Compose).
- C02: SSH keys and systemd or Docker on Ubuntu (you will create a deploy user on two VMs).
- C05-L14: a webhook receiver (a stand-in is provided in the lab).

**Self-check:**

1. Why deploy by digest rather than by tag? (A digest identifies exact content and cannot be moved; a tag can be re-pointed, so production may run something other than what was tested.)
2. What does `docker compose up -d --wait` wait for? (Health checks of the services to pass, if defined, or for them to be running.)
3. Why should a CI system's SSH key reach only the hosts it deploys to? (A stolen key then opens only those hosts, not the whole network.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Factor shared pipeline logic into a versioned shared library with `vars` and `src`.
2. Build a pipeline that tests, scans, publishes to Nexus, deploys to staging, waits for approval and deploys to production.
3. Deploy to remote hosts from Jenkins over SSH with scoped credentials and verify the deployment with smoke tests.
4. Notify on results through a webhook and record each deployment as a build artifact.

## 4. Conceptual explanation

### 4.1 Shared libraries

When two repositories carry the same 40 lines of Jenkinsfile, the lines drift apart. A **shared library** is a Git repository of Groovy code that pipelines load by name. Its layout:

| Folder | Contents |
|---|---|
| `vars/` | Global *steps*: `vars/deployToHost.groovy` defines `call(Map cfg)` and becomes the step `deployToHost(...)` in any Jenkinsfile. The most useful part for pipeline authors |
| `src/` | Ordinary Groovy classes in packages (`src/org/brewbase/ImageRef.groovy`), imported with `import org.brewbase.ImageRef` |
| `resources/` | Non-Groovy files (shell scripts, templates) read with `libraryResource('org/brewbase/deploy-compose.sh')` |

A Jenkinsfile loads it with the annotation:

```groovy
@Library('brewbase-lib@v1') _
```

The text after `@` is a Git **ref**: a tag, a branch or a commit. Pin it to a **tag** (`v1`, `v1.4.0`). If you load `@main`, a change to the library changes every pipeline that uses it, at once, without a review of those pipelines. With a tag, you release the library like software: change, test against one pipeline, tag, and upgrade pipelines one by one. The trailing `_` is a placeholder the annotation needs when no `import` follows it.

Libraries are configured by an administrator (Manage Jenkins, System, Global Trusted Pipeline Libraries; in the lab by JCasC). Two trust levels matter:

- **Global libraries** defined by an administrator run **trusted**: outside the Groovy sandbox, with full access to Jenkins internals. Only people who may merge into the library repository should be able to change them, because that is equivalent to administrative access.
- **Folder-level libraries** defined by a team run in the **sandbox**, with the same signature restrictions as a Jenkinsfile.

Put in the library what *every* service repeats (deploy, smoke test, notify, a standard `ciNode()` pipeline), not what is specific to one app. A library of clever abstractions that nobody can read is a different kind of technical debt: keep steps small, documented and tested on a real pipeline before tagging.

### 4.2 Build once, publish immutably

The central rule of delivery: **build the artifact once, promote it unchanged**. If staging and production each rebuild from the same commit, they can differ (a dependency changed, a base image moved), and the thing you tested is not the thing you ship.

- The **npm package** (the library code of the service, if it publishes one) and the **container image** are published to **Nexus** with an immutable version such as `1.0.${BUILD_NUMBER}`. Configure the hosted repositories so versions cannot be overwritten (C11-L06).
- After the push, record the image's **digest**, `sha256:...`, the content hash of the image manifest. Deployment uses `registry/repository@sha256:...`. A tag (`:1.0.57`) is a convenient name for humans and a good record in release notes; the digest is what *machines* deploy.
- Obtain the digest after the push: `docker inspect --format '{{index .RepoDigests 0}}' <image>` returns `registry/repo@sha256:...` for an image that has been pushed or pulled. The library class `ImageRef` parses this.
- Keep the version in one place (the `VERSION` environment variable) and stamp it into the image (`APP_VERSION`), so the running service can report it at `/version`.

### 4.3 The scan stage

Before publishing, scan the image for known vulnerabilities. This lesson uses a single scanner, **Trivy**, as a gate:

```bash
trivy image --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed registry/repo:tag
```

`--exit-code 1` makes the scan fail the stage when findings match; `--severity` limits which ones count; `--ignore-unfixed` ignores vulnerabilities for which no fixed version exists yet (you cannot act on those; track them separately). A gate that fails on every low-severity finding is turned off by annoyed teams within a month, so choose a threshold you will keep. The scan must run *before* the push so that nothing known-bad is published under the release version. Scanning in depth (SBOMs, policies, secrets, signing) is C21's subject.

### 4.4 Deploying over SSH

For a plain Docker Compose host (a VM that runs the service), a minimal and honest deployment is: copy a script or compose file, then `docker compose pull` and `up -d --wait` on the host. Jenkins reaches the host over SSH with the **SSH Agent** plugin:

```groovy
sshagent(['staging-ssh']) {
  sh 'ssh deploy@192.168.56.11 "bash /tmp/deploy-compose.sh orders-api $IMAGE 8081"'
}
```

`sshagent` loads the private key from a Jenkins credential into a temporary SSH agent for the duration of the block, so the key never touches the workspace.

Scope it tightly:

- A dedicated **`deploy` user** on each host, in the `docker` group only if the design requires it. Membership of the `docker` group is equivalent to root on that host, so the key is root-equivalent: treat it that way.
- **One key per environment** (`staging-ssh`, `prod-ssh`), stored in credentials that only the protected release stages can use. In the lab one key pair serves both for simplicity; do not do that in practice.
- Pin host keys. `StrictHostKeyChecking=accept-new` trusts the first key it sees (trust on first use); a record of the expected host keys in `known_hosts` prevents a man-in-the-middle on the first connection.
- The host pulls the image with a **pull-only** registry account. Deployment needs read access, not push.
- The remote script is a **reviewed file** in the library (`libraryResource`), not a string built from parameters. The parameters (app name, image, port) should be validated: the library step rejects an image that is not digest-pinned.

Agents are an alternative to SSH: install a Jenkins agent on each target host and run `deploy` stages on it by label. That reduces key handling at the cost of an always-on agent in production.

### 4.5 Approvals with the input step

`input` pauses the pipeline until a person answers:

```groovy
stage('Approve production') {
  agent none
  options { timeout(time: 30, unit: 'MINUTES') }
  input {
    message 'Deploy this exact image to production?'
    ok 'Deploy'
    submitter 'alice,prod-approvers'
    submitterParameter 'APPROVER'
    parameters { string(name: 'CHANGE_REF', defaultValue: '', description: 'Ticket or reference') }
  }
  steps {
    script { env.APPROVED_BY = env.APPROVER }
    echo "approved by ${env.APPROVED_BY}"
  }
}
```

- **`submitter`** is a comma-separated list of user IDs or group names allowed to approve. Anyone else, including the person who started the build, sees the prompt but cannot answer (the "separation of duties" control; whether the committer may approve their own change is a policy decision to write down).
- **`agent none`** on the stage stops Jenkins from holding an executor while a human thinks. Without it, a forgotten approval occupies an agent for hours.
- **`timeout`** aborts a prompt nobody answers, so the pipeline (and the lock, below) is released.
- **Parameters** on the input carry an audit value, such as a change ticket, into the record.
- **`submitterParameter 'APPROVER'`** stores the ID of the person who clicked the button in the variable `APPROVER`, which exists only inside that stage: copy it to `env.APPROVED_BY` in a `script` block so that later stages (and the deployment record) can read it.

### 4.6 Smoke tests and verification

After a deployment, verify cheaply but meaningfully. A **smoke test** answers "is the thing I deployed up and is it the thing I meant to deploy?": the health endpoint returns 200, and the version endpoint reports the digest (or version) the pipeline just deployed. A pipeline that only checks that `docker compose up` exited 0 will report success for a container that crashes five seconds later or for the old image still serving. Retry a few times with a short wait (services take time to start), but fail clearly when the retries are exhausted. Deeper tests (end-to-end flows, performance) are other lessons; the smoke test is the minimum gate before the next environment.

### 4.7 Locks and milestones: no overlapping deployments

Two commits arrive close together. Build 57 is waiting for approval for production when build 58 reaches staging. Without control, 58 might overwrite staging while 57's approver is looking at it, or 57 and 58 may both deploy to production in the wrong order.

- **`lock(resource: 'orders-api-deploy')`** (Lockable Resources plugin) lets only one build at a time hold the named resource; others wait in a queue. Place it around the whole release (staging, approval, production) so one build owns the environments from start to finish. The cost: while a build waits for approval it holds the lock, so every later build queues behind it, which is why the approval has a timeout.
- **`milestone(ordinal: 1)`** marks a point in the pipeline. When a newer build reaches a milestone, older builds that have not yet passed it are cancelled automatically. This prevents an old build from deploying after a newer one: the *latest* commit wins.

Used together: the milestone before staging cancels stale builds waiting for the lock, and a second milestone before production ensures only the newest approved build deploys.

### 4.8 Notifications and deployment records

People and systems need to learn what shipped. Two outputs per deployment:

1. A **record** archived with the build: a small JSON file with the application, environment, image digest, build URL, commit, result and approver. It is evidence for audits and for incident reviews ("what exactly was running at 14:05?"), and it survives as long as the build is kept.
2. A **webhook notification**: an HTTP POST of the same record to a receiver (the C05-L14 receiver in the course; a small stand-in in the lab). The receiver can post to chat, update a change record or mark a deployment on a dashboard (C25).

A notification failure must not turn a successful deployment into a failed build, so the library step ignores the exit status of the `curl`. The deployment record, however, must be written *always*.

## 5. Architecture and working principles

### 5.1 The flow

```mermaid
%% C11-D07 Complete Jenkins CI/CD flow for orders-api
%% Used in: C11-L13. Alt text: A left-to-right flow of the orders-api Jenkins pipeline: a commit to main starts the build, tests run, the image is built, scanned by Trivy and pushed to Nexus where its digest is captured; the same digest is deployed to the staging VM over SSH and smoke tested, a named approver approves, the same digest is deployed to production and smoke tested, and a webhook receives a deployment record; a lock keeps two releases from overlapping and a failed scan or smoke test stops the flow.
flowchart LR
    commit["Commit to main in Gitea"] --> test["Test on agent-node"]
    test --> build["Build image once<br/>on agent-docker"]
    build --> scan{"Trivy scan<br/>HIGH or CRITICAL?"}
    scan -->|"findings"| stop1["Stop: nothing published"]
    scan -->|"clean"| push["Push to Nexus<br/>capture digest sha256"]
    push --> lockstart
    subgraph lock["lock: orders-api-deploy (one release at a time)"]
        lockstart(("start")) --> stg["Deploy digest to staging VM<br/>over SSH (sshagent)"]
        stg --> smoke1{"Smoke test:<br/>/version = digest?"}
        smoke1 -->|"no"| stop2["Stop: staging failed"]
        smoke1 -->|"yes"| appr["input: approval by alice<br/>timeout 30 min"]
        appr -->|"refused or timed out"| stop3["Stop: not released"]
        appr -->|"approved"| prod["Deploy the SAME digest<br/>to production VM"]
        prod --> smoke2{"Smoke test"}
    end
    smoke2 -->|"yes"| notify["Webhook: deployment record<br/>archived as an artifact"]
    smoke2 -->|"no"| stop4["Fail: redeploy previous digest"]
```

*Figure C11-D07. One commit, one image, one digest: promoted unchanged from staging to production behind a lock and an approval.*

How to read it:

1. A commit to `main` in Gitea triggers the multibranch job; the `Test` stage runs on `agent-node`.
2. `Build once` runs on `agent-docker`: build the image with a version tag, then scan it. Findings at HIGH or CRITICAL stop the flow here, before anything is published.
3. A clean image is pushed to Nexus; the pipeline captures its **digest** and uses only the digest from here on.
4. The `Release` stages run inside a **lock**: only one release can be between staging and production at a time. The library step deploys the digest to the staging VM over SSH, and the smoke test checks that `/version` reports that digest.
5. The pipeline then pauses at an `input` with `submitter`. A refusal or timeout stops the release; staging stays as is.
6. After approval the same digest is deployed to the production VM and smoke tested. Success writes a deployment record, archives it and posts it to the webhook receiver; a failed production smoke test fails the build and triggers the documented rollback to the previous digest.

*Alt text: A flow from a commit through test, build, a Trivy scan gate and a push to Nexus, then inside a lock the staging deploy, a smoke test, an approval by a named user, the production deploy of the same digest and a smoke test, ending in a webhook notification and an archived record; failed gates stop the flow.*

### 5.2 The library lifecycle

```text
brewbase-lib (Git)           tag v1          tag v1.1
   |  change step  ->  test on one pipeline  ->  tag  ->  update @Library ref in each Jenkinsfile (pull request)
```

A pipeline pinned to `@v1` keeps working when `v1.1` appears; upgrading is a pull request to that repository. Teams that want automatic upgrades within a major line can pin a branch `v1` that you move deliberately, accepting the trade-off.

### 5.3 What identifies the artifact at each point

| Point | Identity used | Why |
|---|---|---|
| Source | Git commit SHA | Exact source |
| After build | `registry/brewbase/orders-api:1.0.57` (tag) | Human-readable, immutable by policy |
| After push | `registry/brewbase/orders-api@sha256:...` (digest) | Machine identity of exact content |
| On the hosts | `IMAGE_REF` in the container environment and `/version` | Proves what runs |
| Record | The digest and the build URL | Audit trail |

### 5.4 Where the credentials sit

- `nexus-docker`: username and password for the push (used only in `Build once`, scoped to `main`).
- `staging-ssh`, `prod-ssh`: SSH private keys, used only in `sshagent` blocks.
- The hosts hold a **pull-only** registry credential, set up when the VM was prepared; it is not a Jenkins credential.
- The webhook URL carries no secret in the lab; a real receiver is authenticated (a bearer token bound with `withCredentials`).

## 6. Real-world engineering examples

**Two builds, two images.** A team's old pipeline built the image in the staging job and again in the production job. A base image tag moved between the two; production ran a different OpenSSL than the one that passed testing. After switching to build-once-promote-digest, `/version` on both hosts reported the same digest and the question "is production what we tested?" became a one-line check.

**The forgotten approval.** A prompt without a timeout waited over a weekend and held the deployment lock. Monday's urgent fix queued behind it for an hour before someone noticed. The team added a 30-minute timeout and a notification when an approval is pending.

**Library drift avoided.** Three services copied a deploy function. A security fix to quoting was made in one and forgotten in two. Moving the function into `deployToHost` with a unit-tested `ImageRef` helper and a tagged release made the fix a single pull request plus three version bumps.

**A scan that never fails is a scan that is not there.** A pipeline ran the scanner with `|| true` "to avoid blocking". Months later a critical vulnerability in the base image shipped. The team made the stage a gate with a threshold they could honour, and added a documented exception list with expiry dates for findings that cannot yet be fixed.

## 7. Technical demonstration

Commands run on the Jenkins host or the VMs (Ubuntu 24.04). The Jenkins, Nexus, Docker and VM steps were **not executed** during authoring (no Docker or VM host); what was run locally is stated in 7.7.

### 7.1 The shared library, step by step

`vars/deployToHost.groovy` (shortened):

```groovy
def call(Map cfg) {
  ['host', 'user', 'credentialsId', 'app', 'image', 'port'].each { k ->
    if (!cfg[k]) { error "deployToHost: missing '${k}'" }
  }
  if (!cfg.image.contains('@sha256:')) {
    error "deployToHost: refusing to deploy a tag; pass a digest reference (got ${cfg.image})"
  }
  writeFile file: 'deploy-compose.sh', text: libraryResource('org/brewbase/deploy-compose.sh')
  sshagent([cfg.credentialsId]) {
    sh """
      scp -o StrictHostKeyChecking=accept-new deploy-compose.sh ${cfg.user}@${cfg.host}:/tmp/deploy-compose.sh
      ssh -o StrictHostKeyChecking=accept-new ${cfg.user}@${cfg.host} 'bash /tmp/deploy-compose.sh ${cfg.app} ${cfg.image} ${cfg.port}'
    """
  }
}
```

Observe: the step **refuses tags**, so no pipeline can use it to deploy a movable name; the remote logic is a reviewed resource file; the double-quoted `sh` interpolates only non-secret values (host, user, image, port), while the key stays inside `sshagent`.

The class `src/org/brewbase/ImageRef.groovy` turns `nexus.lab.test:8082/brewbase/orders-api@sha256:ab...` into a registry, a repository and a digest, and throws on anything that is not a digest reference.

### 7.2 The remote deploy script

```bash
#!/usr/bin/env bash
set -euo pipefail
APP="$1"; IMAGE="$2"; PORT="$3"
DIR="/opt/$APP"; mkdir -p "$DIR"
if [ -f "$DIR/current.txt" ]; then cp "$DIR/current.txt" "$DIR/previous.txt"; fi
cat > "$DIR/compose.yaml" <<YAML
name: $APP
services:
  $APP:
    image: $IMAGE
    restart: unless-stopped
    environment: { PORT: "3000", IMAGE_REF: "$IMAGE" }
    ports: ["$PORT:3000"]
YAML
docker compose -f "$DIR/compose.yaml" pull
docker compose -f "$DIR/compose.yaml" up -d --wait
echo "$IMAGE" > "$DIR/current.txt"
```

Two details matter. `previous.txt` keeps the last known-good reference, which a rollback stage (or an operator at 3 a.m.) can redeploy with the same script. And `IMAGE_REF` makes the running container able to report which image it was started from.

### 7.3 The Jenkinsfile: the release part

```groovy
stage('Release') {
  when { branch 'main' }
  options { lock(resource: 'orders-api-deploy') }
  stages {
    stage('Deploy staging') {
      agent { label 'node' }
      steps {
        milestone(ordinal: 1, label: 'before staging')
        deployToHost(host: '192.168.56.11', user: 'deploy', credentialsId: 'staging-ssh',
                     app: 'orders-api', image: env.IMAGE_PINNED, port: 8081)
        smokeTest(url: env.STAGING_URL, expectDigest: env.IMAGE_DIGEST)
        notifyDeployment(env: 'staging', image: env.IMAGE_PINNED, result: 'success', webhookUrl: env.WEBHOOK_URL)
      }
    }
    stage('Approve production') { /* input, as in section 4.5 */ }
    stage('Deploy production') { /* same step, prod-ssh, PROD_URL, milestone 2 */ }
  }
}
```

Note: `IMAGE_PINNED` and `IMAGE_DIGEST` are environment variables set once, in the build stage, from the Nexus digest; the staging and production stages read the same variables. That is *how* "production runs exactly what staging ran" is guaranteed in code, and why the check script can verify it from outside.

### 7.4 Running it and what to expect

After the build reaches the approval, the console shows (shape):

```text
[Pipeline] stage (Test)           ... npm test ... pass 2
[Pipeline] stage (Build once)     ... Successfully built ... Total: 0 (HIGH: 0, CRITICAL: 0) ... published nexus.lab.test:8082/brewbase/orders-api@sha256:<64 hex>
[Pipeline] stage (Release)        Trying to acquire lock on [orders-api-deploy]  -> Lock acquired
[Pipeline] stage (Deploy staging) deployed nexus.lab.test:8082/brewbase/orders-api@sha256:<64 hex>
                                  version endpoint answered: {"version":"1.0.57","image":"nexus.lab.test:8082/brewbase/orders-api@sha256:<64 hex>"}
[Pipeline] stage (Approve production)  Deploy this exact image to production?  [waiting for alice]
```

(The scan summary line is of the form Trivy prints; counts depend on the image.) Pressing Deploy as `bob` is refused; as `alice` the build continues, production is deployed, and the same digest appears in both `/version` answers.

### 7.5 Verifying from outside

```bash
curl -fsS http://192.168.56.11:8081/version
curl -fsS http://192.168.56.12:8081/version
bash check.sh        # PASS lines compare the two digests and check the webhook records
```

### 7.6 The notification receiver

```bash
python3 files/webhook/receiver.py 9000 events.jsonl &     # POST /hook appends one JSON line; GET /events returns them
curl -s -X POST -d '{"environment":"staging","result":"success"}' http://localhost:9000/hook
curl -s http://localhost:9000/events
```

```text
ok
{"environment": "staging", "result": "success"}
```

This was run during authoring (Python 3, Windows): it answers 200 for valid JSON, 400 for invalid, and appends events.

### 7.7 What was and was not run

Run locally: `bash -n` on every script, the webhook receiver with `curl`, the `awk` edits that `setup.sh` applies to `jenkins.yaml` (checked by parsing the result as YAML). **Not run:** Jenkins, shared-library loading, Nexus, Trivy, SSH to VMs, the `input` and `lock` steps. The Groovy is unverified syntax against a live Jenkins; the first real run is part of the lab.

### 7.8 Common errors

- `Library brewbase-lib not found` or `No such library version`: the library is not configured, or the tag does not exist.
- `unable to resolve class org.brewbase.ImageRef`: missing `import` in the Jenkinsfile, or the library is not at the pinned ref.
- `server gave HTTP response to HTTPS client`: the lab registry is plain HTTP; the Docker daemon on the agent host and on the VMs needs `insecure-registries` (lab only).
- `Permission denied (publickey)`: the public key is not in `/home/deploy/.ssh/authorized_keys`.
- `denied: requested access to the resource is denied` on push: the Nexus user lacks permission on the Docker repository, or you are logged in to the wrong host.
- `Scanner exited with code 1`: the gate worked; read the findings.
- A build waits for `orders-api-deploy`: another build holds the lock, probably at the approval prompt.

## 8. Hands-on lab

**C11-LAB13: orders-api from commit to production with Jenkins** (tier: local-vm, free, about 3 to 4 hours). Full instructions: `labs/LAB13_Orders_Api_From_Commit_To_Production_With_Jenkins/README.md`.

Summary: `setup.sh` prepares the controller side (users `alice` and `bob`, credentials, an SSH key, the `brewbase-lib` library at tag `v1`, a `docker`-labelled agent and a webhook receiver). You prepare two Ubuntu 24.04 VMs with `prepare_vm.sh`, run the pipeline, try to approve as `bob` (refused) and as `alice` (accepted), start a second build to watch the lock, and prove with `check.sh` that both hosts run the same digest and that the webhook received both records.

**Honest status.** `lab.yaml` declares `automation: manual` because it needs two VMs, Nexus and a Docker-socket agent. The helper scripts passed `bash -n` and the webhook receiver was exercised locally; the Jenkins pipeline, library, Nexus, Trivy and SSH steps have **not** been run.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Production runs a different image than staging | Rebuild between environments, or deployment by tag | Deploy only `env.IMAGE_PINNED` (a digest); compare `/version` on both |
| Pipeline succeeds but the old version still answers | `up -d` did not recreate, or the smoke test only checks health | Smoke test must compare the version/digest; `docker compose ps` on the host |
| Everyone can approve | No `submitter`, or `submitter` lists a group everyone belongs to | Set `submitter` to explicit users or a small group; check the user ID |
| An approval blocks all other builds | The lock is held while waiting | Add a `timeout`; notify on pending approvals; keep the approval inside the lock only if you want to serialise releases |
| A stale build deploys after a newer one | No milestones | `milestone` before each environment |
| Library change breaks all pipelines | Pipelines load `@main` | Pin tags; release the library like software |
| SSH key is world-readable in the workspace | Key written to a file | Use `sshagent` with a credential, never `writeFile` a key |
| Scan always green | `\|\| true` or severity too high | Gate with `--exit-code 1`; record exceptions with expiry |
| Notification failure fails the deploy | `curl` exit status not handled | `returnStatus: true` for the webhook; always archive the record |
| Docker agent runs out of disk | Images from every build stay on the agent | `docker image prune` in a scheduled job; build discarder (C11-L14) |
| `docker login` credentials left on the agent | The login writes `~/.docker/config.json` | Use `--password-stdin`, log out in `post`, or a per-build `DOCKER_CONFIG` directory |

## 10. Best practices

- Build once; publish an immutable version; deploy and verify by digest.
- Pin the library to a tag and release it with tests and a changelog; keep global libraries to what every service needs.
- Gate on scans with a threshold the team will keep, and treat exceptions as expiring records.
- Give each environment its own credentials and its own deploy user; make SSH keys root-equivalent in your threat model; pin host keys.
- Use a pull-only registry account on the hosts.
- Approvals: named submitters, a timeout, `agent none`, a change reference in the record; document whether self-approval is allowed.
- Verify after every deployment: health and version, with retries and a clear failure.
- Prevent overlap with `lock` and `milestone`; keep the locked section as short as the policy allows.
- Write a deployment record every time; notify through a webhook, and never let the notification decide the result.
- Prefer rollback by redeploying the previous digest (kept in `previous.txt` or the record) over a hurried rebuild.

## 11. Knowledge check

Answers are in `exercises/L13_answers.md`.

1. **(Multiple choice)** Which folder of a shared library defines a global step callable as `deployToHost(...)`?
   a) `src/`  b) `resources/`  c) `vars/`  d) `lib/`

2. **(Multiple choice)** What does `@Library('brewbase-lib@v1') _` pin?
   a) The Jenkins version  b) The Git ref of the library repository  c) The Node.js version  d) The agent label

3. **(Conceptual)** Explain "build once, promote the same artifact" and what could go wrong if production rebuilds from the same commit.

4. **(Scenario)** The staging deployment script exits 0, but the pipeline later shows production running an older version. List three things a smoke test should have verified.

5. **(Practical)** Write the `input` directive that lets only `alice` or members of `prod-approvers` approve, times out after 30 minutes without holding an executor, and records the approver's name.

6. **(Scenario)** Build 57 is waiting for approval. Build 58 starts on the same branch. Describe what `lock` and `milestone` each do in this situation.

7. **(Conceptual)** Why does `deployToHost` refuse a tag, and why is deploying by digest still safe if the tag is later moved?

8. **(Scenario)** A security engineer says the `staging-ssh` key can read production because the same key is installed on both VMs. Evaluate, and say what you change.

9. **(Practical)** Write the Trivy command for a gate that fails on HIGH and CRITICAL findings that have a fix. Explain each flag you use.

10. **(Conceptual)** A webhook receiver is down during a successful production deployment. What should the build result be, and what evidence of the deployment still exists?

11. **(Scenario)** `docker push` fails with `http: server gave HTTP response to HTTPS client`. Cause, lab fix, and why the fix is not acceptable on a shared network.

## 12. Practical assignment

**Scenario.** The Brewbase release manager wants `orders-api` to reach production only through a pipeline that she can audit. Deliver it.

**Requirements.** Complete **C11-LAB13** and in addition:

1. The pipeline uses the shared library for deploy, smoke test and notification; the library is pinned by tag in the Jenkinsfile.
2. One build log shows Test, Build once, scan, push, staging deploy, smoke test, approval, production deploy, smoke test and notification. Attach it (or a screenshot of the stage view).
3. `bash check.sh` prints PASS: both hosts run the same digest, and the webhook has both records.
4. Show that `bob` cannot approve and `alice` can (screenshots of both prompts or the audit entries).
5. Start a second build while the first waits for approval and describe, with evidence, what the lock and milestones did.
6. Make the Trivy gate fail once (a vulnerable base image tag or an injected finding) and show that nothing was published to Nexus for that build.
7. Write `RELEASE.md` (under 300 words): the identity used at each step (commit, tag, digest), the rollback procedure with the exact commands, and two risks of the SSH-key design with a mitigation for each.

Acceptance: all checks pass; every claim in `RELEASE.md` is backed by evidence from your run; no secret appears in the repository or any log. Hints: `exercises/L13_hints.md`. Reference solution: `exercises/L13_solution.md`.

## 13. Lesson summary

- A **shared library** (`vars`, `src`, `resources`) holds logic every pipeline needs; pin it by **tag** with `@Library('name@tag') _`; global libraries are trusted code.
- **Build once**, publish an immutable version, record the **digest**, and deploy only by digest.
- Scan before publishing with a gate you will keep (Trivy: `--exit-code`, `--severity`, `--ignore-unfixed`); depth is C21.
- Deploy over SSH with `sshagent`, a dedicated deploy user, per-environment keys, pinned host keys and a pull-only registry account; the docker group is root-equivalent.
- `input` with `submitter`, `timeout` and `agent none` makes a safe approval; carry a change reference and the approver into the record.
- Verify with smoke tests that check health **and** version.
- `lock` serialises releases; `milestone` cancels stale builds so the newest commit wins.
- Write a deployment record every time and notify by webhook; a failed notification must not fail a finished deployment.
- Rollback means redeploying the previous digest.

**Next:** C11-L14 operates and troubleshoots this Jenkins: upgrades, backups, offline agents, sandbox rejections, stuck builds and disk usage.

## 14. Further learning

All optional.

- **Jenkins User Documentation** (Jenkins project, CD Foundation): shared libraries, the `input` step, Pipeline syntax and the Lockable Resources and SSH Agent plugin pages. https://www.jenkins.io/doc/
- **Trivy documentation** (Aqua Security, open source): image scanning options, severities and exit codes used in the gate. https://trivy.dev/
- **Continuous Delivery** (Jez Humble): the deployment pipeline and "build once, deploy many". https://continuousdelivery.com/
