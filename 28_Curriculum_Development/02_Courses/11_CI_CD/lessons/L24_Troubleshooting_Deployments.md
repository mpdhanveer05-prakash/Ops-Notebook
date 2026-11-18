---
id: C11-L24
course: C11
module: C11-M7
title: Troubleshooting deployments
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L23]
environment: local-containers
cost: "Free. Docker Engine with Compose v2, public images (NGINX, Prometheus, registry), no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "NGINX (container)", "Prometheus (container)", "registry:2 (container)", "curl", "Python 3"]
diagrams: []
labs: [C11-LAB24]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Troubleshooting deployments

## 1. Lesson introduction

The pipeline is green. The release job printed "released". And customers are on the wrong version, or errors are rising, or the rollback you just ran made things worse. These are the most uncomfortable incidents in delivery, because the tool that is supposed to give you confidence is the thing reporting that everything is fine.

The failures are rarely exotic. A proxy configuration was written but never loaded. A long-lived connection never moved. An analysis query selected a label that does not exist, so it saw no errors, because it saw nothing. A rollback pulled a tag that someone had moved. A migration removed a column the previous version needed. Each one is a gap between what the pipeline **did** and what the system **is**, and each is found the same way: stop trusting the pipeline's report, and go and look at the system.

**The problem this lesson solves:** diagnosing deployments that look successful but are not, using evidence from the places that cannot lie (version endpoints, response headers, proxy logs, registry digests, metrics), and turning every fault into a guard that makes the pipeline catch it next time.

## 2. Prerequisites

- C11-L21 to C11-L23: rolling, blue-green and canary releases, and the lab scripts you wrote. The faults in this lesson corrupt that environment.
- C11-L10 (pipeline troubleshooting habits) helps; the method is summarised in section 4.1.

**Self-check:**

1. What is the difference between a tag and a digest? (A tag is a movable name; a digest is a hash of the exact content.)
2. What does `nginx -t` do? (Tests the configuration without applying it.)
3. What does an empty result from a PromQL query mean? (No series matched: it is not zero.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose deployments that report success but serve the wrong version or the wrong traffic split.
2. Diagnose rollbacks that fail because the artifact or the schema changed underneath them.
3. Use proxy logs, version endpoints, registry digests and metrics as evidence.
4. Write an incident note with a prevention item for each fault.

## 4. Conceptual explanation

### 4.1 Verify, do not trust

A deployment has three layers of truth.

| Layer | Question | Cheap way to ask |
|---|---|---|
| What the pipeline says | Did every step exit 0? | The job log (weakest evidence) |
| What the configuration says | What should be running? | Compose or manifests, the router config **as the running process sees it** |
| What the system does | What are users getting? | `/version`, `X-Version` and `X-Served-By` headers, access logs, metrics |

When they disagree, the last layer wins, and the bug is in the gap. The working method is: **symptom, scope, change, evidence, hypothesis, test, fix, prevent** (the same loop as the troubleshooting lessons elsewhere in this course). For deployments the first evidence is always the same three commands: ask the public address which version answers; ask each backend directly; read what the router believes (`nginx -T`, not the file on your laptop).

A deployment script should make this unnecessary by doing it itself: after every switch, ask the public port, 20 times on fresh connections, and fail if any answer is not the version you meant. That one step catches most of the faults below.

### 4.2 Fault 1: the proxy configuration was written but not applied

Symptoms: the release succeeded, `/version` still reports the old version, the file on the host shows the new upstream.

Causes, in the order to check them:

- **The reload never ran or failed silently.** Scripts that end commands with `|| true`, or that never check `nginx -t`, report success although NGINX rejected the file and kept the old configuration. Run `docker compose exec nginx nginx -t` and read the error.
- **Reload versus restart.** `nginx -s reload` swaps configuration gracefully and rejects a bad file without harm; a restart drops connections and, with a bad file, leaves the service down. Use reload, and test first.
- **The container does not see the file you changed.** A **single file** bind-mounted into a container is tied to the file's identity. Tools that write a new file and rename it over the old one (`mv`, and `sed -i`, which does the same internally) replace the file, and the container keeps the old one. Compare `cat file` on the host with `docker compose exec nginx cat /etc/nginx/file` in the container. The fix is to mount the **directory** that contains the file.
- **Names resolved once.** NGINX resolves upstream hostnames when it loads its configuration; a container that was recreated with a new address is not seen until a reload.

Guards: fail the step if `nginx -t` fails and restore the previous file; verify from the public port after every switch.

### 4.3 Fault 2: connections pinned to the old version

Symptoms: after a switch most users are on the new version, but some stay on the old one for minutes or hours.

Short requests move at once, because a reload lets old workers finish their request and then close. **Long-lived connections do not:** server-sent event streams, WebSockets, large downloads. They stay on the old worker process and so on the old backend until they end. Evidence: `docker compose exec nginx ps` shows processes whose title says "worker process is shutting down", and `ss -tn` shows the open connections. Layers in front of the router (a CDN, a browser, a second proxy, an L4 load balancer) can hold connections of their own.

Fixes: set `worker_shutdown_timeout` so old workers close what remains after a bounded time; make clients reconnect (the server can end the stream when its version changes, with a jittered retry delay on the client); keep the old colour running until the old workers are gone; never conclude "the switch is complete" from the router reload alone.

### 4.4 Fault 3: the analysis that always passes

Symptoms: the canary analysis is green, and errors rise afterwards. The root cause is nearly always that the analysis saw **no data** and read it as "no problems":

- The selector names a label value that does not exist (`job="orders"` when the target is `orders-api`). The query returns an empty result.
- A helper treats an empty result as `0`, or divides by zero and prints `0`.
- The target was down, or the canary received no requests.
- The minimum sample size was never enforced.

Evidence: run the same query in the Prometheus UI without the suspicious label, read the labels that really exist, and check `up`. Fixes: **no data is a failure**; enforce a minimum sample; test the analysis stage with a deliberately bad build and a deliberately wrong label, and keep those as permanent tests of the pipeline.

### 4.5 Fault 4: the rollback that restores the wrong thing

Two different mechanisms cause this.

**A mutable tag was overwritten.** A rollback that redeploys "the stable image" or `latest` pulls whatever the tag points at now. If a later build pushed the same tag, the rollback restores the broken build. Evidence: compare the digest behind the tag now with the digest recorded when the release was known good (`curl -I` on the registry manifest, `docker inspect --format '{{.RepoDigests}}'`). Fixes: **tags are immutable** (the publish step refuses an existing tag), floating tags are not used for deployment, every release records its **digest**, and rollback deploys that digest.

**The schema changed underneath it.** The previous version no longer works with the database because a contract migration (dropping or renaming a column) ran, so the "rollback" crashes on start or fails requests. Evidence: the previous version's startup log and database errors; the migration history table. Fixes: keep contract migrations out of the release that needs a rollback; run the previous version's checks against the migrated schema in CI (C11-L21); roll forward when a contract step has run.

### 4.6 Evidence collection and the timeline

Collect evidence **before** fixing, because fixes destroy it: save the router config as loaded (`nginx -T`), the responses of `/version` from each backend and the public port, the relevant log lines with timestamps, the registry digests, and the metric queries with their results. Then write a **timeline**: when the release ran, when symptoms began, when detected, what was done, when resolved. A timeline shows how long customers were affected and which detection was missing.

### 4.7 The incident note

A good note is short and has five parts: **symptom** (what was seen, by whom, when), **evidence** (the commands and what they showed), **cause** (the mechanism, in one or two sentences), **fix** (what restored service), **prevention** (the guard that catches it next time, owned by a named role, with a date). Prevention items must be *checks in the pipeline*, not reminders to be careful. Notes are blameless: they describe how the system allowed the error, not who made it.

## 5. Architecture and working principles

### 5.1 Where each fault lives

```text
 pipeline job  -->  registry (tags, digests)  -->  backends (blue, green)  <-- Prometheus (labels, series)
      |                                                  ^
      +--> router config file --(mount, reload)--> nginx process --> users and long-lived streams
```

Every arrow is a place where "the step succeeded" and "the effect happened" can come apart:

| Arrow | What can break | Evidence that cannot lie |
|---|---|---|
| job to router file | wrong colour written | the file |
| file to nginx process | single-file mount, failed test ignored, no reload | `nginx -T` in the container |
| nginx to users | long-lived connections on old workers | `ps` in the container, response headers |
| registry to backend | moved tag, pulled the wrong thing | digest of the running image vs the recorded one |
| backend to Prometheus | wrong labels, target down, no traffic | `up`, the label set of the real series |
| Prometheus to the analysis | empty result read as zero | the query run by hand |

### 5.2 Guards, not fixes

Fixing the broken environment ends the incident; a **guard** stops a replay. The lab checks guards by replaying each fault: an invalid configuration is injected, a tag is overwritten behind the pipeline's back, a query with a wrong label is run. The pipeline must catch each one by failing, loudly, without human help. A fault without a guard will return.

| Fault | Fix (this time) | Guard (every time) |
|---|---|---|
| Stale configuration | mount the directory | `nginx -t` gate with restore; verify from the public port |
| Pinned connections | `worker_shutdown_timeout` | wait for old workers before retiring the old colour; client reconnect |
| Analysis passes blindly | correct the label | no data fails; minimum sample; a test with a bad build and a wrong label |
| Rollback restores a bad build | redeploy known-good | immutable tags; digest recorded and used for rollback |

## 6. Real-world engineering examples

These are illustrative scenarios.

**The single-file mount.** A team edited a proxy file with `sed -i` on the host. Containers that mounted the single file kept running the old rules for weeks, until a restart picked up the new file and activated half-forgotten changes at 2 a.m. The fix was a directory mount and a pipeline step that compared a hash of the file on the host with a hash of what the container sees.

**The streaming dashboard.** An operations screen used one stream that stayed open all day. After every release it showed old numbers until the browser was refreshed. The team made the server close streams when its version changed, and the client reconnect after a random delay of a few seconds.

**Three weeks of green canaries.** A canary analysis used a job label that had been renamed in the monitoring migration. For three weeks every canary "passed". The first signal was an incident, not the pipeline. After that, the analysis step fails with no data, and a nightly job runs the canary stage against a build that is known to be bad and expects a failure.

**The rollback to the wrong build.** A team rolled back by redeploying the `stable` tag. A CI job had moved `stable` to the new, broken build when it merged. The rollback restored the incident. They moved to digests recorded at release time, and to immutable tags.

## 7. Technical demonstration

All commands run in the LAB24 environment on Ubuntu 24.04 with Docker; output is illustrative because the authoring environment had no Docker.

### 7.1 Is the router really on the new version?

```bash
curl -si http://127.0.0.1:8080/version | grep -i '^x-'
cat nginx/active.conf
docker compose exec nginx cat /etc/nginx/active.conf
```

```text
X-Version: v1
X-Served-By: blue
upstream orders {
    server green:3000;
    keepalive 16;
}
upstream orders {
    server blue:3000;
    keepalive 16;
}
```

The host file says green; the container still sees blue. That is the single-file mount fault, found in three commands.

### 7.2 What did the reload say?

```bash
docker compose exec nginx nginx -t
```

```text
nginx: [emerg] unknown directive "this_is_not_a_directive" in /etc/nginx/conf.d/zz-broken.conf:1
nginx: configuration file /etc/nginx/main/nginx.conf test failed
```

A script that ends with `nginx -t ... || true` reports success while this is the real state.

### 7.3 Pinned connections

```bash
docker compose exec nginx ps
```

```text
PID   USER     COMMAND
    1 root     nginx: master process nginx -c /etc/nginx/main/nginx.conf -g daemon off;
   31 nginx    nginx: worker process is shutting down
   44 nginx    nginx: worker process
   45 nginx    nginx: worker process
```

An old worker marked "shutting down" is still holding a connection (here the dashboard stream). With `worker_shutdown_timeout 20s;` it disappears about 20 seconds after the reload.

### 7.4 The analysis that sees nothing

In the Prometheus UI, `http_requests_total{job="orders",track="canary"}` returns nothing, while `http_requests_total{track="canary"}` returns series labelled `job="orders-api"`. The faulty script converts "nothing" to `0.0`:

```python
return float(result[0]["value"][1]) if result else 0.0     # no data silently becomes zero
```

The fixed `analyze.py` returns `None` for no data and the verdict is FAIL.

### 7.5 Which tag points at what?

```bash
for t in v1 v2 stable; do
  printf '%s ' "$t"; curl -sI -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
    "http://localhost:5000/v2/orders-api/manifests/$t" | tr -d '\r' | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}'
done
```

```text
v1 sha256:1111...
v2 sha256:2222...
stable sha256:9999...
```

(Digests shortened and invented for illustration.) If `stable` equals the digest of the broken build, the rollback that pulled `stable` restored the broken build. Compare with the digest recorded in `state/releases.log` when v1 was released.

### 7.6 A replay that the pipeline must catch

```bash
printf 'this_is_not_a_directive;\n' > nginx/conf.d/zz-broken.conf
./pipeline/release-bluegreen.sh v3; echo "exit status $?"
```

```text
SWITCH FAIL: nginx -t rejected the new configuration; restoring the old one
exit status 1
```

Remove the file afterwards. A non-zero exit and an unchanged `/version` are what a guard looks like.

## 8. Hands-on lab

**C11-LAB24: Green pipeline, broken production** ([lab folder](../labs/LAB24_Green_Pipeline_Broken_Production/README.md)). Automation: full; a broken-start lab (`check.sh` fails after `setup.sh` and passes after the fixes). About 150 minutes.

A fault script corrupts the environment of the previous two labs. You are told only the symptoms: half the users still on the old version after a successful switch, a canary that passed while errors rose, and a rollback that restored a broken build. You find the stale configuration, the pinned connections, the analysis query with the wrong label and the reused mutable tag, fix each, add a guard to the pipeline, and write an incident note. A replay of the faults must be caught by the pipeline.

**In-browser practice (SIM-PIPE, coming):** the website will offer guided scenarios in which you diagnose failed deployments from logs, version endpoints and metrics shown in the browser. Use them before the lab to rehearse the method.

Check your work with `bash check.sh` in the lab folder.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Release green, version unchanged | Config not applied (mount, failed test, no reload) | Compare host file, container file and `nginx -T`; gate on `nginx -t`; verify from outside |
| Some users on the old version | Long-lived connections; layers in front | `worker_shutdown_timeout`; reconnect logic; check CDN and clients |
| Canary green, errors high | Empty query result read as zero | No data fails; minimum sample; test with a bad build |
| Rollback restored the incident | Tag moved | Digests recorded at release; immutable tags |
| Rollback crashes on start | Contract migration removed something it needs | Roll forward; separate contract migrations; test the previous version against the new schema |
| Fix made, symptom unchanged | Fixed the wrong layer, or cached state elsewhere | Re-run the three evidence commands after each change |
| Evidence lost | Restarted before collecting | Save `nginx -T`, version responses and digests first |
| Replay passes in staging only | Staging differs (directory mount, different NGINX) | Make environments identical in the parts that matter |

**Debugging approach:** ask the public address, ask each backend, read what the router, the registry and Prometheus actually hold; the layer where the answers first disagree contains the fault.

## 10. Best practices

- Verify the effect of every deploy step from the customer's side; do not accept exit codes alone.
- Never swallow failures in deployment scripts (`|| true`); gate reloads on `nginx -t`; restore on failure.
- Mount configuration directories, not single files.
- Bound long-lived connections and plan their migration.
- Treat no data as failure; enforce minimum samples; keep a permanent test that a bad canary is rejected.
- Immutable tags; deploy and roll back by digest; record digests in the release record.
- Keep contract migrations out of releases that may need a rollback.
- Collect evidence before fixing; write a timeline; make every prevention item a pipeline check.

## 11. Knowledge check

1. **(Multiple choice)** A single configuration file is bind-mounted into a container. A script replaces it with `mv new old`. What does the container see? (a) The new file, (b) The old file, (c) An empty file, (d) An error.
2. **(Multiple choice)** Which command shows what NGINX is actually using? (a) `cat conf.d/active.conf` on the host, (b) `git diff`, (c) `docker compose exec nginx nginx -T`, (d) `docker compose ps`.
3. **(Conceptual)** Why does `nginx -t ... || true` hide a real problem, and what should the script do instead?
4. **(Conceptual)** Explain why a canary analysis that returns an empty result must fail, and give two other causes of an empty result besides a wrong label.
5. **(Scenario)** After a blue-green switch 10 percent of users still see the old version. Give the three commands you run first and what each result would mean.
6. **(Scenario)** The rollback job redeploys `orders-api:stable` and the incident gets worse. List two checks that prove the tag was moved and two changes that prevent it.
7. **(Scenario)** A rollback fails because the old version crashes with "no such column". What happened, and should you retry the rollback?
8. **(Practical)** Write a shell snippet that fails if any of 20 fresh requests to `http://127.0.0.1:8080/version` does not report `v2`.
9. **(Conceptual)** What are the five parts of an incident note, and what makes a prevention item acceptable?

Answers are in `exercises/L24_answers.md`.

## 12. Practical assignment

**Incident notes and guards.** For the LAB24 environment deliver:

1. The four fixes and four guards, so `check.sh` passes.
2. One incident note per fault in the five-part format, each with at least two commands you ran and what they showed.
3. A single **timeline** for the combined incident, with times taken from your logs.
4. A fifth guard of your own: after every release the pipeline compares the live colour in `state/active` with what the router actually serves, and fails on disagreement; show it catching a deliberately wrong `state/active`.

Acceptance criteria: (1) `bash check.sh` passes; (2) each note names evidence, cause and a prevention that is a pipeline check, with an owner; (3) the timeline has at least six timestamped events; (4) the fifth guard fails a release when the record is wrong. Hints in `exercises/L24_hints.md`; reference solution in `exercises/L24_solution.md`.

## 13. Lesson summary

- A green pipeline proves the steps ran, not that the system changed; verify at the layer the customer sees.
- Stale configuration, pinned connections, blind analysis and moved tags are four gaps between "done" and "true", each with cheap evidence.
- Single-file mounts, ignored `nginx -t` failures and long-lived connections explain most "switched but not switched" incidents; no data read as zero explains most always-green canaries; tags that move explain restored incidents.
- Fixes end the incident; guards stop the replay. Test guards by replaying the fault.
- Collect evidence first, write a timeline, and write notes whose prevention items are pipeline checks.
- Next, module M8 turns to securing the pipeline itself (C11-L25).

## 14. Further learning

Optional:

- **NGINX documentation**, nginx.org (F5): `worker_shutdown_timeout`, control signals and `-T`.
- **Prometheus documentation**, Prometheus project (CNCF): querying and the meaning of empty results.
- **Site Reliability Engineering (Google SRE book)**, sre.google: the postmortem culture chapters.
