---
id: C11-L21
course: C11
module: C11-M7
title: Deployment strategies and safe database changes
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L20, C04-L19]
environment: local-containers
cost: "Free. Docker Engine with Compose v2, public images, no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "NGINX (container)", "k6 (container)", "curl", "Python 3"]
diagrams: [C11-D11]
labs: [C11-LAB21]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Deployment strategies and safe database changes

## 1. Lesson introduction

On Friday afternoon the Brewbase team merges a small change to `orders-api`. The pipeline from the last module is green: it built one image, tested it, scanned it and promoted it by digest. Then someone runs the deploy script, which does what many first deploy scripts do: it stops the running container and starts the new one. For eleven seconds, every customer who taps "Order" gets a connection error. Two of those customers were in the middle of paying.

Nothing was wrong with the code. What was wrong is that the pipeline had a good answer to "is this build correct?" and no answer to "how do we put it in front of customers without hurting them?" Those are different questions. A **deployment strategy** is the answer to the second one: the plan for moving traffic from the old version to the new one, what is checked on the way, and how to get back.

Two more problems hide behind that Friday. If the new version had needed a database change, the old and new versions would have had to share one database for a while, and a careless change would have broken whichever version was not expecting it. And if the new version had been bad, the team had no decided rule for whether to go back or to push a fix forward.

**The problem this lesson solves:** changing a running service without an outage, in a way that can be undone, including the database underneath it. You will compare the main strategies, implement the simplest zero-downtime one (a rolling update behind a load balancer that checks readiness), learn the expand and contract pattern for schema changes, and decide between rollback and roll-forward.

## 2. Prerequisites

- C11-L20 (release management): versioning, release notes and feature flags. This lesson uses feature flags as one of the strategies.
- [C04-L19](../../04_Networking/lessons/L19_NGINX_As_A_Reverse_Proxy_And_Load_Balancer.md) (and C04-L18): reverse proxies and load balancing with NGINX. The refresher in section 4.3 is enough if the details have faded.
- [C12-L13](../../12_Docker/lessons/L13_Compose_V2_Fundamentals_The_Brewbase_Stack_In_One_File.md): Compose services, ports and `docker compose up`.
- Basic SQL: `CREATE TABLE`, `ALTER TABLE`, `INSERT`, `SELECT`.

**Self-check:**

1. What is the difference between deploying a version and releasing it? (Deploying puts it on servers; releasing exposes it to users. A feature flag separates the two.)
2. What does a reverse proxy do with a request? (Accepts it from the client and forwards it to a backend, then returns the response.)
3. Why should production deploy an image by digest and not by a tag like `latest`? (A tag can move; a digest names exact content.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare recreate, rolling, blue-green, canary, shadow and feature-flag releases by risk, cost, speed and rollback.
2. Implement a rolling update behind a load balancer that gates on readiness checks.
3. Plan database schema changes with the expand and contract pattern so old and new versions run together.
4. Decide between rollback and roll-forward for a given failure.

## 4. Conceptual explanation

### 4.1 The vocabulary

A **release strategy** has three parts. The first is the **traffic plan**: which users or requests reach which version, and when. The second is the **gate**: the check that must pass before the plan moves on. The third is the **exit**: what happens when a gate fails. A pipeline that has a traffic plan and no gate is only a fast outage; a gate with no exit leaves you watching a failure.

Six strategies cover almost everything you will meet.

| Strategy | Traffic plan | Extra capacity | Speed | Rollback | Main risk |
|---|---|---|---|---|---|
| **Recreate** | Stop all of v1, then start v2 | None | Fast | Redeploy v1 (another outage) | Downtime; all users hit v2 at once |
| **Rolling** | Replace instances one by one; both versions serve during the roll | One spare instance (or none) | Medium | Roll the other way (slow) | Two versions live together; shared data must suit both |
| **Blue-green** | Build v2 beside v1, switch all traffic at one point | A full second environment | Switch is instant | Switch back (instant, if v1 is still warm) | Cost; all users move at once; shared database |
| **Canary** | Send a small share to v2, grow in steps while checking | A little | Slow on purpose | Set the share to zero | Too little traffic to see a problem |
| **Shadow (dark traffic)** | Copy real requests to v2; users only see v1's answers | A full copy of v2's load | Slow | Nothing to roll back; users never saw v2 | Side effects: v2 must not write real data or send real emails |
| **Feature flag** | Both code paths ship in one version; a runtime switch decides who sees the new one | None | Instant per flag | Turn the flag off | Flag debt; untested flag combinations |

Two related words. **A/B testing** also splits traffic between versions, but its goal is to measure which of two behaviours users prefer, not to check that a build is safe; it is a product experiment that can use the same plumbing. A **progressive delivery** pipeline combines these: it starts with a flag or a canary and widens exposure as evidence arrives.

The strategies are not exclusive. A common production arrangement is: roll out to staging with blue-green, canary in production, and use flags for the risky behaviour change inside the release. The point is to pick on purpose, not by habit.

### 4.2 How the four traffic plans differ over time

The diagram in section 5 shows them together. Read it left to right: recreate has an empty box in the middle, which is the outage; rolling never drops below two serving instances; blue-green changes in one step; canary changes in steps that each have a decision.

### 4.3 Refresher: a load balancer in front of replicas

A **replica** is one running copy of a service. A **load balancer** or reverse proxy such as NGINX accepts requests and passes each to one replica. In NGINX the replicas are listed in an `upstream` block:

```nginx
upstream orders {
    server api1:3000;
    server api2:3000;
    server api3:3000;
    keepalive 16;
}
```

Three details matter for deployments.

1. **NGINX resolves the names in `upstream` when it loads its configuration**, not on every request. If `api1` is replaced and gets a new address, NGINX keeps sending to the old one until the configuration is reloaded. If a name cannot be resolved at all while the configuration is tested, NGINX refuses to load it with an `[emerg] host not found in upstream` error.
2. **A reload is graceful.** `nginx -s reload` starts new worker processes with the new configuration and tells the old ones to finish their current requests and then exit. A reload does not drop requests, and an invalid configuration is rejected without changing anything. `nginx -t` tests a configuration without applying it.
3. **The open-source NGINX only does passive health checking.** It notices a failing replica when real requests fail (`max_fails`, `proxy_next_upstream`); it does not poll a health endpoint. Active health checks are a feature of NGINX Plus and of HAProxy. That is why a deployment script must do the polling itself, as you will see.

### 4.4 Readiness versus liveness

A deployment needs two different questions answered about a running process.

- **Liveness** (`/healthz` in Brewbase): "is the process alive and not stuck?" If this fails, the right response is to restart it.
- **Readiness** (`/readyz`): "can it serve traffic right now?" A process that is still warming a cache, connecting to the database or draining on its way out is alive but not ready. If this fails, the right response is to stop sending it requests and wait, not to restart it.

A rolling update must be gated on **readiness**. If a deployment script waits only for liveness, it will put a replica into rotation while it is still starting, and the first customers get errors. Conversely, a restart loop triggered by a readiness failure can turn a slow database into an outage. The two checks answer different questions, so keep them separate endpoints. Kubernetes uses the same two ideas, as readiness and liveness probes (and a startup probe), which C15 teaches.

A good readiness check is cheap, reflects what is needed to serve a request (for example, can it reach its database), and does not call slow external dependencies on every probe. A weak one (always returns 200) makes every gate that depends on it meaningless.

### 4.5 Graceful shutdown and connection draining

Replacing a replica means stopping it, and stopping a process while a request is in flight breaks that request. The cure has two halves that must cooperate.

- **The proxy stops sending new requests** to the replica (remove it from the upstream, or the readiness check turns it out).
- **The replica finishes what it already has**, then exits. Container runtimes send `SIGTERM` first and `SIGKILL` after a grace period (10 seconds by default in Docker, which is why the lab sets `stop_grace_period`). A well-behaved service catches `SIGTERM`, reports itself not ready, finishes in-flight requests, closes connections and exits.

This is **connection draining**. The Brewbase stand-in does it: on `SIGTERM` its `/readyz` starts answering 503, it waits `DRAIN_S` seconds, stops accepting connections and waits for requests in progress. If your service ignores `SIGTERM` (a shell script as PID 1 is the classic cause, see C12-L04), the runtime kills it after the grace period and every in-flight request fails.

### 4.6 Sessions, caches and queues during a deployment

Two versions run at once in a rolling or canary release, so anything shared between requests has to survive that.

- **Sessions stored in memory** of one instance are lost when the instance is replaced. Store sessions in a shared store (a database or Redis) or use signed tokens.
- **Caches** may hold data in the old format. If v2 changes what it stores under a key, v1 may read v2's data and fail. Version the cache keys, or give v2 its own prefix.
- **Queues** carry messages written by one version and read by the other. A consumer must tolerate messages in both formats, and a producer must not change the format until all consumers can read the new one. This is the same expand and contract idea as the database below.
- **Long-lived connections** (WebSockets, server-sent events) stay on the old instance until they end, so draining must wait for them or force a reconnect.

### 4.7 Database migrations: expand and contract

The database is the hard part because it is shared. With any strategy except recreate, v1 and v2 run against the same database at the same time, and a schema is a contract both must keep.

Consider a rename. The `orders` table has a column `item_name`. The new version wants it called `item`. The obvious migration is `ALTER TABLE orders RENAME COLUMN item_name TO item`. Run it just before the deploy and, for the minutes while v1 is still serving, every v1 query fails, because the column it expects is gone. Run it after the deploy and v2 fails instead. There is no moment at which a rename is safe for both.

The pattern that fixes this is **expand and contract** (also called parallel change). It splits one breaking change into several compatible ones, each released separately.

1. **Expand.** Add the new column `item`, nullable, without touching the old one. Copy existing data across. v1 never reads `item`, so it keeps working. This migration is safe to run before any deploy.
2. **Migrate the code.** Release v2, which writes to **both** columns (dual write) and reads `item`, falling back to `item_name`. v1 and v2 can run together. If v2 must be rolled back, v1 still works against the expanded schema.
3. **Contract.** Only once no running version uses `item_name` (v1 is gone, no rollback to it is planned, and a release that writes only `item` has shipped), drop the old column. This step is destructive and cannot be undone by redeploying code.

The rules of thumb that fall out of this:

- A migration that **adds** a nullable column, a new table, or a new index is backward compatible. A migration that **removes, renames, or changes the type or nullability** of something an older version uses is not.
- **Every migration must be compatible with the version before it and the version after it.** That is the property that lets rolling, canary and rollback all work.
- **Migrate before deploy for expand steps, after deploy for contract steps.** The order is not a preference; it follows from who needs what.
- Large data backfills run in batches outside the migration transaction, so they do not lock the table for the duration of a deploy.
- Never edit a migration that has been applied anywhere. Tools record a checksum for that reason (the lab's `migrate.py` does the same).

**Migration tooling in pipelines.** A migration tool (Flyway, Liquibase, Alembic, Entity Framework migrations, `node-pg-migrate` and many others) keeps a table of applied versions and applies the pending ones in order. In a pipeline, run it as a **separate, explicit stage** before the application deploy for expand steps, run it **once** (not once per replica, or two replicas race), and treat "migration failed halfway" as a deployment failure with its own runbook. The lab uses a 70-line runner so you can see the mechanism; real projects use one of the tools above.

### 4.8 Rollback versus roll-forward

When a release goes wrong you have two exits.

- **Rollback**: put the previous version back. It is fast and well understood *if* the previous version still works with the current data and its artifact still exists.
- **Roll-forward**: ship a fix as a new release. It is the only option when a rollback is impossible, and the better one when the fix is tiny and the pipeline is fast.

Decide with four questions. Is the previous version still compatible with the data (did a contract migration or an irreversible data change happen)? Is the previous artifact still available and identical (immutable digest, not a moved tag)? Is the fault in the code, or in the data or configuration that a rollback would not change? How long would each path take compared with the damage per minute?

Some things **cannot be rolled back**: emails and payments already sent, messages already consumed, data deleted or rewritten by a contract migration, external systems already told about the change. The only protection is to design for it: expand and contract, idempotent operations, flags that gate the irreversible step, and a decision recorded in advance. In the Brewbase pipeline the default is rollback to the last known-good digest for any code-only fault, and roll-forward once a contract migration has run.

### 4.9 Beyond containers on one host

Kubernetes automates the rolling update (a `Deployment` with `maxSurge` and `maxUnavailable`) and, with controllers such as Argo Rollouts, canary and blue-green with automated metric analysis. C15-L05 teaches the `Deployment` rolling update and C15-L31 teaches Argo Rollouts. The concepts above (readiness, draining, expand and contract) are identical there; only the mechanism that moves traffic differs. This course teaches the mechanism by hand first so that you know what the controller is doing for you.

## 5. Architecture and working principles

### 5.1 The strategies on one picture

```mermaid
%% C11-D11 Deployment strategies compared (traffic over time)
%% Used in: C11-L21. Alt text: Four rows show how traffic moves from the old version v1 to the new version v2 over time. Recreate stops v1 and then starts v2 with a gap of no service. Rolling replaces replicas one at a time so both versions serve for a while. Blue-green runs v2 beside v1 with no traffic and then switches all traffic at once. Canary sends a small and growing share of traffic to v2 with analysis between steps.
flowchart LR
    subgraph RE["Recreate"]
        direction LR
        R1["100% v1"] --> R2["0% (outage)"] --> R3["100% v2"]
    end
    subgraph RO["Rolling"]
        direction LR
        O1["3 x v1"] --> O2["2 x v1 + 1 x v2"] --> O3["1 x v1 + 2 x v2"] --> O4["3 x v2"]
    end
    subgraph BG["Blue-green"]
        direction LR
        B1["100% v1, v2 idle and smoke-tested"] --> B2["switch: 100% v2, v1 kept warm"] --> B3["v1 retired or rolled back to"]
    end
    subgraph CA["Canary"]
        direction LR
        C1["95% v1 / 5% v2"] --> C2{"analysis passes?"}
        C2 -- yes --> C3["75 / 25, then 50 / 50, then 0 / 100"]
        C2 -- no --> C4["back to 100% v1"]
    end
    classDef bad fill:#fecaca,stroke:#b91c1c,color:#1c1917
    classDef gate fill:#fde68a,stroke:#92400e,color:#1c1917
    class R2,C4 bad
    class C2 gate
```

*Figure: how traffic moves from v1 to v2 over time for four strategies. The red boxes are the outage (recreate) and the safe landing (canary abort); the yellow diamond is the analysis gate.*

1. **Recreate** goes from all v1 to nothing to all v2. The middle state is an outage, however short.
2. **Rolling** replaces three v1 instances with v2 instances one at a time. In the middle two states, both versions serve users, so the database and every cache must suit both.
3. **Blue-green** keeps v1 serving while v2 is built and tested next to it with no user traffic. One switch moves everyone; v1 stays warm so the switch can be reversed.
4. **Canary** starts with a small share on v2 and asks, after each step, whether the evidence looks good. A "no" returns all traffic to v1; a "yes" widens the share.

Alt text: four rows compare traffic moving from v1 to v2 over time; recreate shows an outage between versions, rolling replaces instances one at a time, blue-green switches all traffic at once from an idle copy, and canary grows a small share in steps with an analysis gate that can send traffic back.

### 5.2 One rolling update, step by step

The lab's rolling update has three replicas behind NGINX. For each replica the pipeline performs the same five-step cycle, and the order of the steps is the whole design.

1. **Leave rotation.** Regenerate the upstream block without this replica; test and reload NGINX. New requests now go to the other two.
2. **Drain.** Wait a few seconds so requests already sent to this replica complete.
3. **Replace.** Stop the old container (`SIGTERM`, the stand-in reports not ready, finishes in-flight work and exits) and start the new one.
4. **Gate.** Poll the new replica **directly** (not through NGINX) for `/readyz` and for the expected `/version`. Do not continue until both pass or a timeout expires.
5. **Return.** Add it back to the upstream; test and reload NGINX.

If step 4 times out, the pipeline restores the old version on that replica, puts it back, **stops**, and exits non-zero. Two replicas have never been touched, so the service never lost more than one third of its capacity, and no user saw the bad version except through a replica that failed readiness (which, being out of rotation, received no traffic).

Why poll `/version` as well as `/readyz`? A readiness check proves the replica is ready, not that it is the version you meant to deploy. Checking both catches a replica that is "ready" on the wrong image because a tag was not updated. This theme returns in C11-L24 as "verify, do not trust".

### 5.3 Capacity during a roll

Taking one of three replicas out leaves two to carry the full load, so each now handles 3/2 = 1.5 times its usual share, which is a 50 percent increase. That is acceptable if each replica normally runs below about 60 percent of its capacity; otherwise the rollout itself causes slowness. The two knobs, which Kubernetes names `maxUnavailable` (how many may be down) and `maxSurge` (how many extra may be added), trade speed against capacity: add a fourth temporary replica first (surge) and capacity never dips, at the cost of one extra instance for a few minutes. With only a few replicas, surge is usually the better trade.

### 5.4 Where the gate lives

A gate is only trustworthy if it cannot be passed by accident. In the lab it is a loop in the deployment script with a timeout and a non-zero exit. In a GitHub Actions pipeline it is the same script called from a job step; in Kubernetes it is the readiness probe plus `kubectl rollout status` with a deadline. In every case the deploy job's **exit status** is what makes the pipeline stop, which is why scripts here use `set -euo pipefail` and why `|| true` appended to a deployment step is a red flag in review.

### 5.5 Migration timing in the pipeline

```text
build image -> test -> publish by digest
              -> [migrate: expand]      (compatible with v1 and v2; runs once)
              -> [deploy v2: rolling / blue-green / canary]
              -> [verify]
   later, separate release:
              -> [migrate: contract]    (only when nothing reads the old shape)
```

The expand stage sits **before** the deploy because v2 needs the new column; the contract stage sits in a later pipeline run, usually weeks later, because it must wait for the point of no return on rollback.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**A checkout service that must not drop requests.** A retailer's order service runs six replicas. The team moved from recreate to rolling after a deploy during a sale dropped a few hundred orders. The change that mattered most was not the strategy but the readiness endpoint: the old one always returned 200, so the load balancer sent traffic to replicas that were still connecting to the database. Once readiness checked the database connection pool, the same rolling update stopped producing errors.

**A column rename that took three releases.** A team needed to rename `item_name` to `item`. Release one added the nullable `item` column and a dual-write in the code; release two switched reads to `item` and stopped writing the old column; release three, a week later, dropped `item_name` after a check that no query in the logs referenced it. A rollback was possible at every step except after the last, so the team treated the last step as a separate change with its own approval.

**A rollback that did not work.** A team rolled back a bad release, only for the previous version to crash on startup. The bad release had included a migration that dropped a column the previous version still read. They rolled forward with a hotfix 40 minutes later. The prevention item was a pipeline check, shown in the lab, that runs the previous version's queries against the migrated schema before the migration is allowed to reach production.

**A batch job nobody remembered.** A nightly job connected directly to the database and used the old column. The canary looked fine because the job only ran at 02:00. Contract migrations need an inventory of every consumer of the schema, including jobs, reports and other teams' services, not just the service being released.

## 7. Technical demonstration

You can run section 7.1 and 7.2 on any machine with Python 3 (the files are in the lab's `files/` folder). Section 7.3 needs Docker and is the lab itself.

### 7.1 Expand and contract against a real database (Python, any OS)

`migrate.py` applies numbered SQL files to a SQLite database and records them; `compat_test.py` runs the SQL of three application versions against the schema: the **old** version (uses only `item_name`), the **new** version (writes both columns), and a **final** version (uses only `item`).

```bash
python3 migrate.py demo.db --upto 1
python3 compat_test.py demo.db
```

```text
applying 001_create_orders.sql
pending  002_expand_add_item.sql
pending  003_contract_drop_item_name.sql
PASS old version works against this schema
FAIL new version: table orders has no column named item
FAIL final version: table orders has no column named item
```

The new version fails because its migration has not run: this is why expand steps run **before** the deploy. Apply the expand step:

```bash
python3 migrate.py demo.db --upto 2
python3 compat_test.py demo.db
```

```text
applied  001_create_orders.sql
applying 002_expand_add_item.sql
pending  003_contract_drop_item_name.sql
PASS old version works against this schema
PASS new version works against this schema
FAIL final version: NOT NULL constraint failed: orders.item_name
```

Old and new both work, so a rolling update between them is safe. The final version does not: it never writes `item_name`, which is still `NOT NULL`. That is expected, and it is why the final version ships only after the contract step. Now try the contract step without saying you mean it:

```bash
python3 migrate.py demo.db
echo "exit status $?"
```

```text
applied  001_create_orders.sql
applied  002_expand_add_item.sql
REFUSED  003_contract_drop_item_name.sql is a contract migration (use --allow-contract after the old version is gone)
exit status 2
```

Run with `--allow-contract` and the check from the old and new versions turns to `FAIL ... no column named item_name`, while only the final version passes. Those are the exact failures that would reach customers if the migration ran while v1 or v2 were still serving.

(The output above comes from running the lab files with Python 3.13 and SQLite 3.50. `ALTER TABLE ... DROP COLUMN` needs SQLite 3.35 or newer.)

### 7.2 What a pipeline gate on the migration looks like

A stage that protects the contract step can be this small:

```bash
# fail the release if the previous version cannot work with the migrated schema
python3 migrate.py ci.db --upto "$CURRENT_PROD_SCHEMA_VERSION" >/dev/null
python3 migrate.py ci.db --allow-contract                      # apply the candidate migration
python3 compat_test.py ci.db | tee compat.txt
! grep -q '^FAIL old' compat.txt                               # the OLD version must still pass
```

The idea, not the script, is what carries over to Flyway or Alembic: restore a copy of the production schema in CI, apply the candidate migration, run the previous version's tests against it.

### 7.3 A rolling update with `rollout.sh` (Docker, Ubuntu 24.04)

The lab's script prints one line per phase. Illustrative output of a good rollout (times and image IDs will differ):

```text
== api1: v1 -> v2
   api1 is ready on v2
== api2: v1 -> v2
   api2 is ready on v2
== api3: v1 -> v2
   api3 is ready on v2
rollout of v2 complete
```

and of a rollout whose first replica never becomes ready:

```text
== api1: v2 -> v3-bad
   FAIL: api1 not ready on v3-bad within 20s; restoring v2 and stopping the rollout
exit status 1
```

Alongside, `k6` generates 20 requests per second through NGINX and fails the run if even one request errors. Its exit status is non-zero when a threshold is crossed (the script sets `http_req_failed` to `rate==0`), so the same command works as a pipeline step.

The script's core is short. The two fragments that carry the idea are the generated upstream and the readiness gate:

```bash
render() {   # only the replicas that should receive traffic
  { echo "upstream orders {"; for r in "$@"; do echo "    server $r:3000;"; done
    echo "    keepalive 16;"; echo "}"; } > nginx/conf.d/upstream.conf.tmp
  mv nginx/conf.d/upstream.conf.tmp nginx/conf.d/upstream.conf
  docker compose exec -T nginx sh -c 'nginx -t 2>/dev/null && nginx -s reload'
}
wait_ready() {
  for _ in $(seq 1 "$READY_TIMEOUT"); do
    curl -fs -o /dev/null "http://127.0.0.1:$PORT/readyz" &&
      curl -fs "http://127.0.0.1:$PORT/version" | grep -q "\"$1\"" && return 0
    sleep 1
  done
  return 1
}
```

Important flags: `curl -f` makes HTTP errors fail the command, `-s` silences progress, `-o /dev/null` drops the body. `nginx -t && nginx -s reload` makes a broken configuration fail the step instead of silently leaving the old one running.

## 8. Hands-on lab

**C11-LAB21: Rolling update with health gating** ([lab folder](../labs/LAB21_Rolling_Update_With_Health_Gating/README.md)). Automation: full. About 90 minutes.

You will run three `orders-api` replicas behind NGINX with Compose, write `rollout.sh`, and prove two things with k6 and the script's exit status: a good rollout produces zero failed requests, and a version whose readiness never passes stops the rollout after the first replica. You then apply an expand-only migration and show with `compat_test.py` that old and new versions both work.

**In-browser practice (SIM-PIPE, coming):** the website will offer a simulation in which you run the same failing build through rolling, blue-green and canary releases and compare how many users it reaches and how long rollback takes. It is a companion to this lab, not a replacement: the lab is where you write the script.

Check your work with `bash check.sh` in the lab folder.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| A few errors at the start of every replica swap | Replica put into rotation on liveness, or no readiness gate at all | Gate on `/readyz` and the expected `/version` before adding it back |
| Errors in the seconds after a replica is replaced | The proxy still sends to the old address (NGINX resolved names at load time) | Reload NGINX after every replacement; do not rely on DNS changes |
| In-flight requests fail when a replica stops | The service ignores `SIGTERM`, or the grace period is shorter than the longest request | Handle `SIGTERM` (report not ready, finish work); raise `stop_grace_period`; run the app as PID 1 directly or use an init |
| `[emerg] host not found in upstream` on reload | A replica listed in the upstream does not exist at that moment | Remove the replica from the upstream before replacing it, or resolve at request time with a `resolver` and variables |
| Rollout "succeeds" but one replica serves the old version | The script checked readiness, not `/version`, or a tag was not updated | Verify the version, not just health |
| Deployment stalls forever | No timeout on the readiness loop | Always bound waiting; a gate with no deadline is a hang |
| Rollback fails with schema errors | A contract migration ran while the old version was still needed | Separate expand and contract; test the previous version against the migrated schema in CI |
| Migration applied twice on a rollout | Each replica ran the migration at start-up | Run migrations once, as a pipeline stage, with a lock |
| Users logged out during a deploy | Sessions held in replica memory | Shared session store or signed tokens |
| `Connection refused` from NGINX after a stop | Passive checks only: NGINX learned about the failure from a real request | That request is retried only if `proxy_next_upstream` allows it and the method is idempotent; take replicas out of the upstream first |

**Debugging approach:** reproduce under load (k6 first, then the deploy), read the proxy's error log and each replica's JSON access log with `docker compose logs`, and compare `X-Version` and `X-Served-By` response headers to see which replica answered.

## 10. Best practices

- Choose the strategy from the failure you fear: downtime (rolling or blue-green), a bad build reaching everyone (canary), a risky behaviour (flag), unknown behaviour under real load (shadow).
- Make readiness honest and cheap, and keep it separate from liveness.
- Gate every step on evidence the script collects itself, with a timeout, and let a failed gate stop the pipeline and exit non-zero.
- Verify the version that is actually serving, not the version you asked for.
- Keep every migration compatible with the version before and the version after it; ship contract steps separately, later.
- Deploy by immutable digest or unique tag so that a rollback means the same bytes.
- Decide rollback versus roll-forward in advance and write it in the runbook, including what cannot be rolled back.
- Never let a deploy step end with `|| true`.

## 11. Knowledge check

1. **(Multiple choice)** A service must never drop a request during a release, has three replicas and no spare capacity for a second environment. Which strategy fits best? (a) Recreate, (b) Rolling update with readiness gating, (c) Blue-green, (d) Shadow traffic.
2. **(Multiple choice)** Which migration is backward compatible with the version currently in production? (a) Rename a column the old version reads, (b) Add a nullable column, (c) Change a column's type, (d) Drop a column the old version no longer uses but that was read yesterday.
3. **(Conceptual)** Explain the difference between a liveness check and a readiness check, and say what a deployment should do when each fails.
4. **(Conceptual)** Why does `nginx -t && nginx -s reload` appear in the deployment script rather than only `nginx -s reload`? What happens to existing requests during a reload?
5. **(Scenario)** v2 of `orders-api` needs the column `item` instead of `item_name`. Put these steps in a safe order and mark which run before the deploy and which later: drop `item_name`; add nullable `item` and copy data; release v2 that writes both columns; release v3 that uses only `item`.
6. **(Scenario)** A rolling update stopped after the first replica reported not ready. The old version is running on that replica again. What would you check before deciding to retry the rollout?
7. **(Scenario)** A release ran a contract migration and then fails in production. Should you roll back or roll forward? Give two facts that would change your answer.
8. **(Practical)** Write the shell loop that waits up to 30 seconds for `http://127.0.0.1:3101/readyz` to return success and returns non-zero otherwise.
9. **(Conceptual)** Name three kinds of state, other than the database, that can break during a rolling update, and one mitigation for each.

Answers are in `exercises/L21_answers.md`.

## 12. Practical assignment

**Brewbase safe-release plan.** The team will release `orders-api` v2.4, which (a) renames `orders.status_text` to `orders.status`, (b) adds an index, and (c) changes the readiness endpoint to also check the database. Using the lab environment:

1. Write the three migrations as separate files in the lab's format and mark each as expand or contract.
2. Show with `compat_test.py`-style checks (extend it for this change) that the previous version passes after the expand steps, and fails if the contract step runs too early.
3. Adapt `rollout.sh` so the pipeline can call it as `./rollout.sh <tag>`; it must stop at the first failing replica and exit non-zero.
4. Produce a one-page release plan with: the strategy and why, the order of stages (migrate, deploy, verify), the rollback rule (when to roll back, when to roll forward), and what cannot be rolled back.

Acceptance criteria: (1) k6 reports zero failed requests during a good rollout; (2) a build with `DROP_READINESS=true` stops the rollout after the first replica and the other two replicas keep their container IDs; (3) the previous version passes against the schema after the expand migrations; (4) the plan names an owner for the contract migration and the earliest date it may run. Hints in `exercises/L21_hints.md`; reference solution in `exercises/L21_solution.md`.

## 13. Lesson summary

- A strategy is a traffic plan, a gate and an exit. Recreate causes downtime; rolling keeps service up but runs two versions together; blue-green switches at once and needs double capacity; canary widens exposure with analysis; shadow tests with copies; flags decouple deploy from release.
- Rolling updates need honest readiness checks, connection draining and a per-step gate with a deadline. The script's exit status is what stops the pipeline.
- NGINX resolves upstream names at load time and reloads gracefully; open-source NGINX has only passive health checks, so the deploy script polls.
- Expand and contract makes a breaking schema change safe: expand before deploy, contract much later. Every migration must suit the version before and the version after.
- Rollback is quick when the previous version and artifact still work; roll forward when a contract step or irreversible side effect has happened. Decide in advance.
- Next, C11-L22 builds blue-green on the same stand-in and adds an atomic switch and rollback.

## 14. Further learning

Optional:

- **BlueGreenDeployment and CanaryRelease (Martin Fowler bliki)**, martinfowler.com: short, clear descriptions of two strategies and the database caveat.
- **NGINX documentation**, nginx.org (F5): the `upstream`, `proxy_next_upstream` and control (`-s reload`) pages.
- **Grafana k6 documentation**, Grafana Labs: thresholds and scenarios used by the lab's load script.
- **Argo Rollouts documentation**, Argo Project (CNCF): how the same strategies are automated on Kubernetes, taught in C15-L31.
