---
id: C11-L22
course: C11
module: C11-M7
title: Blue-green deployment
level: advanced
type: hands-on
estimated_minutes: 180
prerequisites: [C11-L21]
environment: local-containers
cost: "Free. Docker Engine with Compose v2, public images, no accounts. The optional GitHub Actions wiring uses a free account and the self-hosted runner from C11-LAB18."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "NGINX (container)", "k6 (container)", "curl"]
diagrams: [C11-D12]
labs: [C11-LAB22]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Blue-green deployment

## 1. Lesson introduction

A rolling update (C11-L21) never has a moment when everyone is on the new version, which is its strength and its weakness. During the roll, two versions serve users at once, and if the new one is bad, some users have already met it. Rolling back means rolling again, which takes as long as the release did.

Blue-green turns the problem around. Instead of changing the running system in place, you build a **complete second copy** of it, put the new version there, test it with real requests while no customer can reach it, and then move all customers across with one small change at the router. If something is wrong, you move them back with the same change. The release stops being a long process with many intermediate states and becomes a single decision, taken after the evidence is in.

That sounds almost too good, and the cost is real: twice the capacity, a database that both copies share, and a handful of details (connections that outlive the switch, tests that write data, a "colour" that must be recorded somewhere) that cause most blue-green incidents.

**The problem this lesson solves:** releasing the whole service at once, safely, with an instant way back. You will build it for the Brewbase `orders-api` with Compose and NGINX, make the switch a pipeline stage that refuses to proceed when the idle copy fails its tests, and learn when the technique is not worth its cost.

## 2. Prerequisites

- C11-L21 (deployment strategies and safe database changes): readiness, draining, and expand and contract. The database rule is essential here because blue and green share one database.
- C04-L19 (NGINX as a reverse proxy and load balancer): `upstream`, `proxy_pass`, `nginx -t`, reload.
- C12-L13 (Compose services and ports).
- The C11-LAB18 workflow and runner are used only in an optional step.

**Self-check:**

1. Why is `nginx -s reload` safe for in-flight requests? (Old workers finish their requests before exiting.)
2. What is the difference between readiness and a smoke test? (Readiness says the process can serve; a smoke test exercises real behaviour end to end.)
3. Why does a migration have to suit both the old and the new version? (They share the database during the transition and a rollback must still work.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Implement a blue-green release with two identical stacks and an atomic traffic switch at the proxy.
2. Run smoke tests against the idle colour before switching and verify the switch from outside.
3. Roll back by switching back, and explain what makes that rollback safe or unsafe.
4. Evaluate the cost and data-consistency trade-offs of blue-green for a given service.

## 4. Conceptual explanation

### 4.1 Two environments, one router

Blue-green has three moving parts.

- Two identical environments, conventionally called **blue** and **green**. Identical means the same configuration, the same capacity, the same dependencies; they differ only in which version runs in them. (The names carry no meaning; you could call them 1 and 2. The point of names that are not versions is that the colour that is live changes from release to release, so "production" is never a fixed machine.)
- One **router** in front of both, which decides where customers go. Here it is NGINX; it could equally be a cloud load balancer, a DNS record, HAProxy, or a Kubernetes Service selector.
- A **state** that says which colour is live. Whether you store it in a file, a tag, a parameter or the router configuration itself, it must be written down and readable by the next pipeline run, because the next release needs to know which colour is idle.

At any time one colour is **live** and receives customer traffic; the other is **idle**. A release always targets the idle colour. When it has passed its tests, the router switches, and the colours exchange roles: the old live colour is now idle, still running the previous version, ready to be switched back to.

### 4.2 The switch, and why it must be atomic

The router has to change from "everything to blue" to "everything to green" in one step. If it were done in two steps (add green, then remove blue), there would be a window in which traffic reaches both, which is a canary by accident. If it were done by stopping blue, there would be a window with no live colour at all.

With NGINX the live colour is the one named in an `upstream` block:

```nginx
upstream orders {
    server green:3000;
    keepalive 16;
}
```

The switch writes this file with the new colour, tests the whole configuration, and reloads:

```bash
printf 'upstream orders {\n    server %s:3000;\n    keepalive 16;\n}\n' "$to" > nginx/conf.d/active.conf.tmp
mv nginx/conf.d/active.conf.tmp nginx/conf.d/active.conf
docker compose exec -T nginx sh -c 'nginx -t && nginx -s reload'
```

Two details are what make this "atomic". First, the file is written under another name and then **renamed**; a rename within a directory is atomic, so NGINX never reads a half-written file. Second, `nginx -t && nginx -s reload` tests the new configuration before applying it and swaps worker processes gracefully, so at no instant is there a worker without a configuration. After the reload, requests already in progress on old workers complete against the old colour; every new request goes to the new one.

One trap deserves its own warning here and a full treatment in C11-L24. If the configuration file is bind-mounted into the container as a **single file** and you replace it with a rename, the container keeps seeing the old file (the mount follows the old file's identity), and the reload "succeeds" with stale configuration. Mount the **directory**, as the lab does.

### 4.3 Smoke tests on the idle colour

The great advantage of blue-green is that the new version can be tested **in production conditions with no customers**: same machines, same network, same database, same configuration. Give the idle colour a private way in (a private port, an internal hostname, or a header-based route that only the pipeline uses) and run a **smoke test** there before any switch.

A smoke test is short and checks that the main paths work:

1. Readiness: `/readyz` answers 200.
2. Identity: `/version` reports the version you deployed (not the previous one).
3. A **synthetic transaction**: do something a customer does. In Brewbase, create an order and list orders.

The third check is the one that catches real problems. The lab's `v3-bad` build starts, is alive and reports ready, but every order request fails because of a missing configuration key. A smoke test that only checks `/readyz` passes it; one that creates an order refuses it.

Synthetic transactions write data, and in blue-green that data lands in the **shared production database**. Mark test records (a test customer, a tag, a header the application honours) so they can be excluded from reports and deleted, and never make a synthetic transaction do something irreversible such as charging a real card or sending a real email. If a path cannot be tested safely, say so in the runbook, and consider shadow traffic or a canary instead.

### 4.4 The switch as a pipeline stage

Treat the release as stages with explicit dependencies, each able to fail the pipeline:

```text
publish image by digest
   -> deploy to idle colour
   -> smoke test idle colour        (fails: stop here, users never saw it)
   -> switch router                 (fails: nothing changed, router rejected config)
   -> verify from outside           (fails: switch back, then investigate)
   -> record the new active colour
   -> bake, then optionally retire the old colour
```

Three properties make this trustworthy. The smoke test is a **gate**: the switch step does not run if it failed, and the script exits non-zero (a pipeline that carries on after a failed smoke test has a test but no gate). **Verification from outside** means asking the public address, not the idle colour: new connections to the public port must report the new version, because the point is what customers see. And **recording the colour** gives the next run its starting point and gives people an audit trail; the lab appends a line to `state/history.log` for every switch (time, from, to, version).

Concurrency is a hazard: two pipeline runs switching at once can leave the state file and the router disagreeing. Allow only one switch at a time (a `concurrency` group in GitHub Actions, a lock in a script).

### 4.5 Long-lived connections, keep-alive and in-flight requests

The router can change in an instant; the connections that already exist do not. Four cases are worth knowing.

- **Short requests in flight** finish on the old colour; the graceful reload guarantees that. Nothing to do.
- **Keep-alive connections** between the client and NGINX stay open for further requests. With NGINX, workers that are shutting down close idle keep-alive connections, and the next request opens a new connection to a new worker, which goes to the new colour. The behaviour of other routers differs, so verify yours.
- **Long-lived connections** (WebSocket sessions, server-sent event streams, large downloads) stay on the old workers, and therefore the old colour, until the client or server closes them. Old NGINX worker processes remain, marked as shutting down, until their last connection ends. Consequences: do not stop the old colour immediately after the switch, because you would cut those users off; and set `worker_shutdown_timeout` if you need a bound on how long old workers may linger.
- **Connections from NGINX to the backend** (`keepalive 16` in the upstream) belong to the worker; a new worker builds a new pool for the new colour.

A good habit is to ask of any blue-green design: "Which connections outlive a switch, who owns them, and what does the user see when they end?"

### 4.6 Shared database and schema compatibility

Blue and green normally share one database, because copying a production database for every release is slow and loses data written in between. That makes everything in C11-L21 about expand and contract mandatory:

- The schema must work with **both** versions at the moment of the switch, and for as long as you keep the ability to switch back.
- Run expand migrations **before** deploying to the idle colour; run contract migrations only after the old colour is retired and a rollback to it is no longer needed.
- The idle colour runs against production data during its smoke test. A new version with a bug that corrupts data can do harm **before** the switch; the smoke test must therefore be read-heavy, and write only marked synthetic records.

The alternative of giving each colour its own database is possible for stateless or read-mostly services, and it forces you to solve replication and data written during the switch. Most teams share the database and manage the schema carefully.

### 4.7 Rollback by switching back

Rollback is the same operation as the release, in reverse: smoke-test the previous colour (it should still be healthy, but check), then switch the router back. It takes the time of a reload, which is why teams that cannot afford slow rollbacks choose blue-green.

Whether it is **safe** depends on facts you must check, not assume:

- **The old colour must still be running and unchanged.** If a later deploy overwrote it, or a cost-saving job stopped it, there is nothing to switch to. This is "keeping the old colour warm". The lab's `deploy` always targets the idle colour, so the second release destroys the ability to roll back to the first: rollback is available only for the most recent release.
- **The schema must still suit it.** Roll back after a contract migration and the old colour may not even start.
- **Data written by the new version must make sense to the old one.** A new field the old version ignores is fine; a changed meaning of an existing field is not.
- **Side effects already happened.** Emails sent, payments taken and messages published do not come back.

### 4.8 Cost, and when not to use blue-green

Blue-green needs capacity for two full environments during the release. If `orders-api` normally runs on three replicas, the idle colour needs three more, for at least as long as the smoke test and the bake time. That is a cost of roughly double for those minutes (or for as long as you keep the old colour warm).

Ways to manage that cost: run the idle colour only during releases (create it, test, switch, then tear the old one down after the bake time, accepting that rollback is available only until then); give staging blue-green and production a canary; use smaller smoke-test capacity and scale up just before the switch (the scale-up is then part of the risk); or on Kubernetes use a controller that keeps the old ReplicaSet scaled down but ready. Blue-green is a poor fit when the service is very expensive to duplicate (a large stateful system, a licence per instance), when the database cannot be shared safely, or when most users hold long-lived connections.

Compared with the alternatives from C11-L21: a **rolling** update uses little extra capacity but has no instant rollback; a **canary** exposes only a few users first and learns from real traffic, whereas blue-green tests only with synthetic traffic and then sends everyone at once; **feature flags** change behaviour inside a version and are complementary. C11-L23 compares them again.

## 5. Architecture and working principles

### 5.1 The states of a blue-green release

```mermaid
%% C11-D12 Blue-green switch and rollback states
%% Used in: C11-L22. Alt text: A state diagram of a blue-green release. Blue is live and green is idle. Deploying puts the new version on green, a smoke test decides whether to switch, a switch makes green live while blue stays warm, and a rollback switches back to blue. A failed smoke test refuses the release and leaves blue live. After bake time the old colour is retired and the next release repeats the cycle with the colours swapped.
stateDiagram-v2
    [*] --> BlueLive
    BlueLive: Blue live v1, green idle
    BlueLive --> GreenDeployed: deploy v2 to idle green
    GreenDeployed: Green has v2, no user traffic
    GreenDeployed --> GreenVerified: smoke tests pass on private port
    GreenDeployed --> Refused: smoke tests fail
    Refused: Release refused, blue still live
    Refused --> BlueLive: fix and redeploy
    GreenVerified: Green verified, ready to switch
    GreenVerified --> GreenLive: atomic switch, nginx -t, reload
    GreenLive: Green live v2, blue warm v1
    GreenLive --> BlueLive: rollback by switching back
    GreenLive --> Retired: bake time over
    Retired: Old colour stopped or reused
    Retired --> [*]: next release swaps the colours
```

*Figure: the lifecycle of one blue-green release. The diagram shows blue as live; after a successful release the roles are swapped and the same states apply with green and blue exchanged.*

1. **Blue live.** Customers reach blue (v1). Green is idle, running whatever it ran last.
2. **Green deployed.** The pipeline starts v2 on green. No customer can reach it; only the private port can.
3. **Smoke tests.** If they pass, the release is **verified**; if they fail, the release is **refused**, blue stays live, and the only cost has been some idle capacity and a failed pipeline run.
4. **Switch.** The router is changed atomically. Green is now live and blue is **warm**, still running v1.
5. **Rollback.** At any point while blue is warm, switching back returns to the state in step 1.
6. **Retired.** After the bake time without problems, blue can be stopped or reused as the target of the next release.

Alt text: a state diagram in which blue is live and green idle; deploying and smoke tests lead either to a refused release or to a verified green; an atomic switch makes green live with blue warm; rollback switches back, and after bake time the old colour is retired and the cycle repeats with colours swapped.

### 5.2 The lab layout

```text
                 clients
                    |
              nginx :8080  ----- conf.d/active.conf  (names the live colour)
               /        \
        blue :3000    green :3000      (same image repository, different tags)
          |   private port 3201   private port 3202   <- smoke tests use these
          \________  shared database (in production)  ________/
```

The router listens on the public port. The two colours are published only on `127.0.0.1` ports, which stand in for "reachable by the pipeline, not by customers". The state directory (`state/active`, `state/blue`, `state/green`, `state/history.log`) is the pipeline's memory.

### 5.3 What the pipeline's script guarantees

Three invariants hold throughout `bluegreen.sh release TAG`, and each is a design decision.

1. **A release only ever touches the idle colour.** `deploy` computes the idle colour from `state/active`, so a mistaken tag cannot change what customers are using.
2. **A failed smoke test exits non-zero before the switch is attempted.** The `release` function is `deploy`, then `smoke || exit`, then `switch`. There is no path to the switch that skips the test.
3. **After a switch, the script asks the public port**, 20 times on fresh connections, and fails if any answer reports an unexpected version. A switch the router accepted but did not apply (stale configuration) is therefore caught in the same run.

### 5.4 Where the colour is recorded

A state file works for a single machine. In larger setups the same idea appears as a pipeline variable, a tag on a cloud resource, a deployment label in a registry, or the Kubernetes Service selector itself. Two rules apply wherever it lives. It is written **after** the router changes and **before** the verification, so a crash between them is detectable by comparing the router with the record. And it is read from the **router**, not only from the file, whenever the cost of being wrong is high: the next release can fetch `/version` from the public port and the private ports and compute which colour is live, instead of trusting a file. C11-L24 returns to this.

## 6. Real-world engineering examples

These are illustrative scenarios.

**A payments-adjacent API.** A team releases an order API during business hours. Their smoke test creates a test order for a dedicated test customer, reads it back, then cancels it. After one release, the synthetic order failed on the idle colour because a new required header was missing from the test client; the team learned about it with zero customer impact. The same team found that their first smoke test, a simple health check, had passed a release that could not write to the database.

**An expensive duplicate.** A service licenced per instance made a second full environment costly. The team kept a single-instance idle colour for the smoke test, scaled it up to full size just before the switch, and accepted a short warm-up in which the new colour was slightly slower. They also shortened the bake time to 15 minutes, after which the old colour was scaled down. The design traded rollback duration for cost deliberately, and the runbook said so.

**The stuck dashboard.** A dashboard used server-sent events with streams lasting hours. After a switch, a minority of users kept seeing old data for the rest of their session, because their streams were still attached to the old colour. The fix was in the application (the server tells clients to reconnect when its version changes, with a random delay so they do not all reconnect at once), not in the router.

**The rollback that was not.** After a bad release, a team switched back and found the old colour had been recreated by an automatic job that redeployed "the latest tag" to both colours every night. Their prevention action: deploy by digest, never touch the live colour from a scheduled job, and have the release record state which digest each colour is running.

## 7. Technical demonstration

All commands run on Ubuntu 24.04 with Docker Engine and Compose v2, in the lab folder created by `setup.sh`. Output shown is illustrative: container IDs, times and wording of Docker messages vary. The scripts were checked for shell syntax only in the authoring environment, which had no Docker.

### 7.1 The router and the state

```bash
./bluegreen.sh status
curl -si http://127.0.0.1:8080/version | grep -i '^x-'
```

```text
active=blue blue=v1 green=v1
X-Version: v1
X-Served-By: blue
```

The stand-in application puts its version and instance name in response headers, so every response says which colour served it. This is the cheapest way to make a deployment observable: verify with the response, not with the pipeline log.

### 7.2 Deploy to the idle colour and test it

```bash
./bluegreen.sh deploy v2
./bluegreen.sh smoke green v2
curl -s http://127.0.0.1:8080/version
```

```text
deployed v2 to idle colour green
smoke ok on green (v2)
{"version": "v1", "instance": "blue"}
```

The smoke test passed on the private port while the public port still serves v1. That is the whole value of the idle colour: you have evidence about v2 and nobody has used it.

The smoke test itself is four `curl` calls (`-f` makes HTTP errors fail the command):

```bash
curl -fs  http://127.0.0.1:3202/readyz
curl -fs  http://127.0.0.1:3202/version | grep -q '"v2"'
curl -fs -X POST -d '{"item":"smoke test"}' http://127.0.0.1:3202/orders
curl -fs  http://127.0.0.1:3202/orders
```

### 7.3 The switch and the proof

```bash
./bluegreen.sh switch green
cat nginx/conf.d/active.conf
cat state/history.log
```

```text
verified from outside: 20 of 20 requests report v2
upstream orders {
    server green:3000;
    keepalive 16;
}
2026-11-17T10:42:07Z switch blue -> green (v2)
```

(The timestamp is an example.) The history line gives the audit trail; the verification line is evidence from the customer's side.

### 7.4 A rollback, and a refused release

```bash
./bluegreen.sh rollback
./bluegreen.sh release v3-bad
echo "exit status: $?"
```

```text
smoke ok on blue (v1)
verified from outside: 20 of 20 requests report v1
deployed v3-bad to idle colour green
SMOKE FAIL: cannot create an order on green
REFUSING to switch: the smoke test failed on green
exit status: 1
```

The bad build passed readiness and failed the first synthetic transaction. Users never saw it, and the live colour is unchanged. Compare this with a rolling update of the same build, which would have passed a readiness gate and been served to a third of users first.

### 7.5 What the load test shows

Run `./run-k6.sh 60s` while releasing and rolling back. The k6 output ends with a summary in which the threshold line for `http_req_failed` is marked as passed, and the command exits 0. If you replace `nginx -s reload` with `docker compose restart nginx` in `cmd_switch`, k6 reports failures during the restart, which shows why the graceful reload matters. The lab's `check.sh` uses the exit status of k6, not the text of its output, so it works across k6 versions.

### 7.6 Long-lived connections

```bash
curl -s "http://127.0.0.1:8080/events?n=30" &       # a 15-second stream
./bluegreen.sh release v2                           # switch while it runs
```

The stream's lines keep reporting the version of the colour it started on until it ends, while `curl localhost:8080/version` already reports the new one. Inside the NGINX container, `ps` shows an old worker marked "shutting down" until the stream ends. Your runbook should say how long you wait before stopping the old colour for that reason.

## 8. Hands-on lab

**C11-LAB22: Blue-green release of orders-api** ([lab folder](../labs/LAB22_Blue_Green_Release_Of_Orders_API/README.md)). Automation: partial (the scripted release, switch, rollback and checks run unattended; the optional wiring into a GitHub Actions workflow on the C11-LAB18 runner needs a GitHub account and is manual). About 120 minutes.

You complete `bluegreen.sh` (the verify, switch and rollback functions), release v2 to the idle colour, smoke-test it on a private port, switch NGINX atomically and verify `/version` from outside, roll back, and show that a build that passes readiness but fails a synthetic transaction is refused. k6 must report no failed requests across the switch and the rollback.

**In-browser practice (SIM-PIPE, coming):** the website will offer a simulation where you switch traffic between blue and green and roll back, with the same state diagram as section 5, so you can practise the sequence and see what happens when you skip the smoke test.

Check your work with `bash check.sh` in the lab folder.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Switch "succeeds" but customers still see the old version | Reload rejected or never run; or a single-file bind mount holds the old file | `nginx -t` inside the container; mount the directory; verify from outside after every switch |
| A short burst of errors at the switch | Restart instead of reload; or old colour stopped immediately | Use `nginx -s reload`; keep the old colour running for the bake time |
| Smoke test passes, release breaks | Smoke test checks only liveness or readiness | Add a synthetic transaction on the real path |
| Smoke test breaks production data | Test writes untagged data into the shared database | Use marked test records and clean up; keep tests read-heavy |
| Rollback impossible | Old colour overwritten by the next deploy, scaled down, or incompatible with the schema | Keep it warm for a stated time; separate contract migrations; record what each colour runs |
| Both colours run the new version | A deploy targeted the live colour, or a scheduled job redeployed "latest" | Compute the idle colour from the router or state; deploy by digest; no jobs that touch the live colour |
| Some users stay on the old version | Long-lived connections, or a layer in front (CDN, client cache) holds the old one | Check `worker_shutdown_timeout`; make clients reconnect on version change; inspect the other layers |
| Two pipelines switch at the same time | No concurrency control | One switch at a time (concurrency group or lock) |
| `host not found in upstream` | The colour named in the upstream is not running | Deploy first; the live upstream must name a running service |
| Colour record and router disagree | Crash between switch and record, or a manual change | Derive the live colour from the router and compare it with the record |

**Debugging approach:** ask the public address which version answers (headers), ask each colour on its private port, then compare with what the router configuration says (`docker compose exec nginx nginx -T | grep -A3 upstream`) and with the record. The disagreement tells you which layer is wrong.

## 10. Best practices

- Make the switch one atomic, tested, graceful operation: write, rename, `nginx -t`, reload.
- Always test the idle colour on a private path with a synthetic transaction, and make the switch conditional on it.
- Verify from the customer's side after every switch, using headers that identify the version and the colour.
- Record the active colour and every switch with time and version; derive the colour from the router when it matters.
- Keep the old colour warm and unchanged for a defined bake time; deploy by digest.
- Allow one switch at a time.
- Treat the database as shared: expand before deploy, contract after the rollback window closes.
- Know your long-lived connections and decide how they will move.
- Decide cost on purpose: keep the second environment only as long as it buys safety, and write the rollback consequence of shorter windows into the runbook.

## 11. Knowledge check

1. **(Multiple choice)** In a blue-green release, which colour does a new version get deployed to? (a) The live colour, during low traffic; (b) The idle colour; (c) Both at once; (d) A third environment.
2. **(Multiple choice)** Why is the new `active.conf` written to a temporary file and then renamed? (a) To keep a backup; (b) A rename inside a directory is atomic, so NGINX never reads a half-written file; (c) NGINX only reads files ending in `.tmp`; (d) To make the reload faster.
3. **(Conceptual)** List three checks a smoke test on the idle colour should make and explain which of them would catch a build that starts but cannot create orders.
4. **(Conceptual)** Explain why blue-green still needs expand and contract migrations although each colour is a "complete copy".
5. **(Scenario)** After a switch, 5 percent of users still see the old version for the next hour. Name two possible causes and how you would tell them apart.
6. **(Scenario)** A rollback job runs and the old colour reports "connection refused". List three reasons this might happen and a prevention for each.
7. **(Scenario)** A service costs a lot to run twice. Propose a way to keep most of the safety of blue-green at lower cost, and state what you give up.
8. **(Practical)** Write the commands that verify from outside that 20 fresh requests all report version `v2`, failing if any does not.
9. **(Conceptual)** What is the difference between blue-green and a canary in what you learn before the first customer is affected?

Answers are in `exercises/L22_answers.md`.

## 12. Practical assignment

**Blue-green for the Brewbase orders-api, with evidence.** Starting from the lab environment, deliver:

1. A working `bluegreen.sh` (release, switch, rollback) in which the smoke test makes a synthetic order **marked** as a test (for example item name `smoke test`) and the script records every switch in `state/history.log`.
2. A **second gate** of your own choosing on the idle colour (for example, `/orders` must answer within 300 ms, or the response must carry the expected `X-Version` header), demonstrated by a build that fails it and is refused.
3. A **concurrency guard**: two simultaneous `release` runs must not both switch (use `flock` or a lock directory), shown by starting two at once.
4. A one-page **runbook**: how to release, how to roll back, what to check if the public version does not change, how long the old colour is kept warm and why, and what cannot be rolled back.

Acceptance criteria: (1) k6 reports no failed requests during a release and a rollback; (2) `release v3-bad` exits non-zero before any switch; (3) your extra gate fails on a build you create to violate it; (4) a second concurrent `release` exits with a clear "another release is running" message and the router ends on a single consistent colour; (5) the runbook covers the five items above. Hints in `exercises/L22_hints.md`; reference solution in `exercises/L22_solution.md`.

## 13. Lesson summary

- Blue-green runs the new version on an idle, identical environment, tests it with no customers, then switches the router in one atomic step; rollback is the same step in reverse.
- The switch must be atomic and graceful: write a temporary file, rename, `nginx -t`, reload; mount the directory, not a single file.
- The smoke test is the gate. It must include a synthetic transaction, and the pipeline must refuse to switch when it fails.
- Verify from the customer's side after every switch, record the active colour, and allow only one switch at a time.
- Long-lived connections outlive the switch; the old colour must stay up long enough, and clients may need to reconnect.
- The database is shared, so expand and contract still apply, and a rollback is only safe while the old colour is warm, unchanged and compatible with the schema.
- Blue-green costs a second environment; choose it when instant rollback is worth that cost. Next, C11-L23 shows canary releases that learn from real traffic.

## 14. Further learning

Optional:

- **BlueGreenDeployment (Martin Fowler bliki)**, martinfowler.com: the original short description, including the database caveat.
- **NGINX documentation**, nginx.org (F5): the `nginx` command-line control signals and `worker_shutdown_timeout`.
- **Continuous Delivery (Jez Humble)**, continuousdelivery.com: the deployment pipeline and release patterns in depth.
