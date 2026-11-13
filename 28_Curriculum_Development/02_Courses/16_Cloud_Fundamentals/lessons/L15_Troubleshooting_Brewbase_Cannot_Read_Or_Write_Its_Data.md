---
id: C16-L15
course: C16
module: C16-M4
title: "Troubleshooting: Brewbase cannot read or write its data"
level: intermediate
type: hands-on
estimated_minutes: 90
prerequisites: [C16-L14, C16-L13]
environment: local-containers
cost: "Free"
tools: ["Bash, Python 3.9+, openssl and curl (the lab's database and object-store stand-ins are small Python programs; no Docker or cloud account)"]
diagrams: []
labs: [C16-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Troubleshooting: Brewbase cannot read or write its data

## 1. Lesson introduction

It is lunchtime. Customers place orders and the confirmation never arrives: every order sits in `PENDING`. The barista board is empty. At the same time, the new menu photos show broken-image icons, and the browser's network tab says `403`. The network is fine, the VMs are up, and the database and the object store both show "healthy" in the dashboard. So why can Brewbase not read or write its data?

The answer is almost never "the database is down". It is one of a short list of **access problems**: the server insists on an encrypted connection and the client does not use one; the credentials are wrong, expired or rotated; the application has run out of connections, either because its own pool is too small or because the server's limit was reached; the identity the application uses is not allowed to do what it is trying to do; or a signed link has expired because of time. In C16-L11 you learned to find the hop where packets stop. Here the packets arrive, and the server answers, and the answer is "no". The skill is to **read the answer exactly**, because the words in an error message usually name the layer and often the fix.

In this lesson you learn to read database driver errors and object-storage errors precisely, to separate "the server said no" from "the client never asked", to recognise the three classic failure families (TLS, credentials and connections; permissions and signatures), and to choose the monitoring signal that would have caught each one before customers did. The lab injects three faults at once and you repair them one at a time.

**The problem this lesson solves:** the data tier is reachable and running but the application still cannot use it, and you need a method that goes from a vague symptom ("orders stay PENDING") to precise causes and to alerts that prevent a repeat.

## 2. Prerequisites

- C16-L14 completed: you know connection limits, pooling and what a managed database does and does not do.
- C16-L13 completed: you know buckets, keys, policies at a basic level, and presigned URLs.
- C16-L11 completed: the layered method and the habit of repeating the same test after each change.

**Self-check.** Try these before reading on.

1. In which order do you check: the server's log, or the client's message? (Answer: start with the client's exact message because it is the symptom you can reproduce; then read the server's log, which usually states the server's side of the same event more precisely.)
2. What does it mean that a pool has "size 1" under 50 concurrent requests? (Answer: 49 requests wait in a queue for the single connection; if the wait exceeds the pool's timeout they fail even though the database is idle.)
3. What is the difference between HTTP 401 and 403? (Answer: 401 means authentication is missing or invalid, 403 means the caller is identified but not allowed; object stores often use 403 for both.)

## 3. Learning objectives

After this lesson you will be able to:

1. Diagnose database connection failures caused by TLS requirements, credentials and connection exhaustion.
2. Diagnose object-storage access failures caused by bucket policy and expired presigned URLs.
3. Fix each fault and propose a monitoring signal that would have detected it earlier.

**How you will know:** after the lab, 50 orders reach `CONFIRMED`, the worker still cannot write outside its own prefix, and your incident note names, for each of three faults, the exact error text, the cause, the fix and one alert.

## 4. Conceptual explanation

### 4.1 Anatomy of an error message

A good error message has four parts, and learning to separate them is half of troubleshooting.

| Part | Example | What it tells you |
|---|---|---|
| Who said it | `FATAL:` from the server, or `Error: connect ECONNREFUSED` from the client library | Whether the packet reached a server and was refused (server speaking) or never connected (client or network speaking) |
| A code | PostgreSQL `SQLSTATE 28P01`, an HTTP status, an object-store code such as `AccessDenied` | A stable identifier you can search for and match in code |
| The reason | `password authentication failed for user "orders"` | The specific rule that refused you |
| A hint or detail | `HINT: ...`, `no encryption` at the end of a line | Often the one word that points at the fix |

The most common troubleshooting error is to read the first half of a message and guess the rest. Copy the entire message, including the trailing words, and read the server's log for the same moment.

### 4.2 Database failures: the connection sequence

A database client goes through steps, and each failure family belongs to one step. For PostgreSQL the order is:

1. **TCP connect** to the host and port. Failure here is a network problem (C16-L11).
2. **TLS negotiation** (if requested or required). The client sends a special request, the server agrees, and both switch to an encrypted stream.
3. **Startup and authentication.** The client names the user and database; the server checks which rule applies (in PostgreSQL, a line in `pg_hba.conf`, which matches on connection type, database, user, source address and whether the connection is encrypted) and verifies the password or another method.
4. **Admission.** The server checks that it has a free connection slot.
5. **Queries.** Permissions on tables and schemas (SQL `GRANT`), then the work itself.

| Step | Typical wording (PostgreSQL; wording varies by version and driver) | Meaning |
|---|---|---|
| 2 or 3 | `FATAL: no pg_hba.conf entry for host "10.0.2.4", user "orders", database "brewbase", no encryption` | The server has no rule that admits this client **without encryption**; it requires TLS |
| 3 | `FATAL: password authentication failed for user "orders"` | The user or password is wrong (the same message for both, on purpose, so attackers learn nothing) |
| 4 | `FATAL: sorry, too many clients already` or `remaining connection slots are reserved for non-replication superuser connections` | The server's connection limit is reached |
| 5 | `ERROR: permission denied for table orders` | The user is authenticated but lacks a privilege |

Remember that a **client-side pool** adds failures of its own, such as `timeout exceeded when trying to connect` from a Node.js pool. That message does not come from the database. It means the application waited for a free pooled connection and gave up. The database may be idle at that moment.

### 4.3 TLS requirements and `sslmode`

Managed database services frequently require encrypted connections, or make it the default, and many security policies require it everywhere. The client chooses a mode, and PostgreSQL's client library (libpq) names them:

| `sslmode` | Meaning |
|---|---|
| `disable` | Never use TLS |
| `allow` / `prefer` | Try without, or with, TLS first and fall back; `prefer` is the libpq default |
| `require` | Use TLS; do **not** verify the server's certificate (encrypts, but does not authenticate the server, so it does not stop a man-in-the-middle) |
| `verify-ca` | Use TLS and verify that the certificate was issued by a trusted CA |
| `verify-full` | Verify the CA and that the certificate's name matches the host: the mode you want in production |

The trap: **drivers differ in their defaults**. The same connection string that works from `psql` (which defaults to `prefer`) can fail from an application driver that defaults to no TLS unless told otherwise. When the server requires TLS and the client does not use it, the refusal looks like an authentication problem, but the wording ends in `no encryption`. The fix belongs on the client: set the mode (and, for `verify-full`, provide the CA bundle the provider documents), not on the server by loosening the rule.

### 4.4 Credentials: wrong, expired or rotated secrets

`password authentication failed` has a short list of causes: a typo or the wrong environment's secret; a password rotated in the secret store while the application still holds the old one; a connection string cached in an environment variable or image; a user that does not exist in this database; and, with token-based authentication, an expired token. Two behaviours make this treacherous:

- **Pools hide rotation.** A running application keeps old connections open, which stay valid; new connections fail only when the pool opens them. The failure appears hours later, at the next scale-out or restart, far from the change that caused it.
- **The message is intentionally vague.** Verify the secret **from the source** (the secret manager's current version, a fresh `psql` login with it) and check the user name exactly. Never paste a secret into a ticket or chat; compare lengths, last-changed timestamps or versions instead.

The durable solution is to read secrets from a secrets manager at start-up and on a schedule, rotate with an overlap period in which both old and new work, and alert on login failures.

### 4.5 Connection exhaustion, from both sides

There are two limits and they produce different messages.

- **The pool's limit** (inside each application instance). With a pool of size 1 and 50 concurrent requests, 49 requests wait. If the pool's acquire timeout is 2 seconds and each query takes 100 ms, requests beyond the first 20 (2 s / 0.1 s) in the queue time out. The database sees **one** connection and shows no stress. Evidence: the application's pool metrics or log lines, and the database's connection count staying at 1.
- **The server's limit** (`max_connections` or the managed service's limit). Instances x pool size must stay below it, with headroom for the other clients (the worker, migrations, admin sessions, replication). Example: 10 API instances x pool 10 = 100 connections against a limit of 100 leaves no room for anything else; 10 x 8 = 80 is a safer plan. Evidence: `too many clients` errors in the application and a connection count near the limit in the database.

Brewbase has a switch for rehearsing this: the environment variable `FAIL_DB_POOL_SIZE` forces a tiny pool. It exists for drills; finding it set in a real deployment is itself a finding.

Fixes: right-size the pool, add a pooler (PgBouncer or a managed proxy), shorten transactions, scale the database, and set sane acquire timeouts so that failures are fast and visible.

### 4.6 Object storage 403: who may do what to which key

An object-store `403 AccessDenied` means "the caller is known (or is anonymous) and the decision is deny". A request is allowed only if some policy **allows** it and nothing **explicitly denies** it; if nothing allows it, the default is deny (an implicit deny). The usual causes:

| Cause | How it shows | Fix |
|---|---|---|
| The identity has no `put` permission (read-only role or policy) | `403` on write, reads work | Add an allow for exactly that action and prefix |
| The permission is on the wrong resource (bucket-level versus object-level) | Policy exists but does not match the key | Grant object actions on the object resource (the key pattern), and listing on the bucket |
| The key prefix does not match | `403` for `menu/x` but not `receipts/x` | Fix the prefix in the policy, not by widening it to everything |
| An explicit deny elsewhere (another policy, a boundary, an organisation rule) | Allow exists but the request is still refused | Find the deny; explicit deny wins |
| The wrong credential or an expired session | `InvalidAccessKeyId`, `ExpiredToken` | Use the identity's current credential |
| Encryption key permission missing (customer-managed key) | `403` or a key error on objects using that key | Allow the identity to use the key |
| Block-public-access or network path rules (private endpoint policies) | Request from the wrong network is denied | Use the intended network path (C16-L10) |
| Missing list permission | A missing object can look like `403` instead of `404` | Know that the status can hide non-existence |

**Least privilege** is the rule for the fix: the worker needed to write receipts, so it gets `put` on `receipts/`, not on the whole bucket and not an admin key.

### 4.7 Signed URLs, expiry and clock skew

A presigned URL carries a signing time, a lifetime and a signature. The store accepts it only if the signature matches **and** its own clock says the lifetime has not passed. Therefore:

- A URL generated with a short lifetime and shared slowly simply expires: `403` with "Request has expired".
- A signer whose clock is wrong (a VM without time synchronisation, a container with a frozen clock, a laptop with the wrong time zone applied) produces URLs that are already expired, or not yet valid. Some stores return a distinct code for a request time too far from the server's time (AWS-style stores use `RequestTimeTooSkewed` for signed API requests).
- Signing with temporary credentials caps the effective lifetime at the credentials' own expiry.

Diagnosis: decode the URL's `X-Amz-Date` and `X-Amz-Expires` (or the equivalent fields), compute the expiry time, and compare it with the server's `Date` response header. Fix: synchronise clocks (NTP, `chrony`; cloud VMs normally get this by default, which is a reason to suspect containers or laptops), and choose lifetimes that suit the use case.

### 4.8 What to alert on

Every fault in this lesson was a **silent** failure until a customer noticed. The signal that would have caught each one:

| Fault | Signal | Example alert |
|---|---|---|
| TLS or credential refusals | Rate of database login failures (server log or managed service metric) and client error rate | Login failures above 0 for 5 minutes after a deployment |
| Connection exhaustion (server) | Connections in use divided by the limit | Above 80 percent for 5 minutes |
| Pool exhaustion (client) | Pool wait time and pool timeouts per instance | Any pool timeouts, or wait time above one second |
| Object store 403 | Rate of 4xx per principal from storage access logs | 4xx rate above 1 percent for 10 minutes |
| Expired or skewed signatures | Rate of `Request has expired` or clock-skew errors; clock offset on hosts | Any sustained occurrences; host clock offset above one second |
| The business effect | Age of the oldest `PENDING` order | Oldest pending order older than 2 minutes |

The last row matters most: a business-level symptom catches faults that no technical alert anticipated.

## 5. Architecture and working principles

### 5.1 The data path of one order

In Brewbase, one order touches both data stores, and each hop can refuse:

```text
web -> orders-api -> [pool] -> database (TLS, login, slot) -> order row PENDING
                      worker -> object store (policy) -> receipt object saved
                      worker -> [pool] -> database -> order row CONFIRMED
```

The order only becomes `CONFIRMED` when **all** of these succeed. That is why a single refusal anywhere leaves orders stuck in `PENDING` and why the symptom ("orders stay PENDING") says nothing about which hop failed. The first job is to turn the business symptom into a technical one by finding the component that logged an error, and then the exact error.

### 5.2 How a connection pool queues

A pool holds at most N connections. A request that needs one takes an idle connection, opens a new one if fewer than N exist, or **waits in a queue** if all N are busy. A wait timeout turns a long queue into errors. The mathematics is simple and worth doing: if each query holds a connection for `t` seconds, a pool of N serves N / t queries per second. With N = 1 and t = 0.1 s that is 10 per second. If 50 requests arrive together and the acquire timeout is 2 seconds, the pool serves 2 / 0.1 = 20 of them before the rest time out, so about 30 fail while the database sits idle. With N = 10 it serves 100 per second, and the same 50 requests finish in 0.5 seconds. The lab shows exactly this: with `FAIL_DB_POOL_SIZE=1` between 21 and 29 of 50 requests fail (the exact split varies by timing), and with a pool of 10 none do.

### 5.3 How a policy decides

Simplified, an object store evaluates a request like this:

1. Identify the caller from the access key or session (the **principal**).
2. Collect every policy that applies: the caller's identity policies, the bucket's policy and any organisation-level guard rails.
3. If any applicable statement **explicitly denies** the action on this resource, the answer is deny.
4. Otherwise, if some statement **allows** it, the answer is allow.
5. Otherwise the answer is deny (the default, called an implicit deny).

The lab's stand-in implements steps 1, 4 and 5 with a single `policy.json` of allow rules and a default deny. C16-L16 teaches the full model with explicit deny, conditions and permission boundaries.

### 5.4 Where TLS fits in the startup

For PostgreSQL the TLS decision happens before authentication, in the very first message. The client sends a special SSL request; a server that supports TLS answers "yes" and both sides perform a TLS handshake; the normal startup and authentication then happen **inside** the encrypted stream. A server that requires encryption (through a `hostssl`-only rule, or a managed service setting) refuses an unencrypted startup. The refusal is reported by the authentication machinery, which is why the message reads like a permissions problem and ends with `no encryption`. The lab's database stand-in follows the same order: `SSLREQUEST`, then TLS, then `STARTUP`.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**The migration to a managed database.** A team moved from a self-hosted PostgreSQL that accepted plain connections to a managed one that required TLS. `psql` worked from every laptop (its default is `prefer`). The application's driver defaulted to no TLS, and every request failed at startup with a message ending in `no encryption`. One setting on the client fixed it. A staging environment with the same TLS rule as production would have found it in a pipeline.

**The rotated password.** A security job rotated the database password on the first of the month. The running API instances kept working on their existing connections. Two days later an autoscaling event started new instances; they could not log in, and the site lost capacity exactly when it needed it. The team added an overlap window for rotation, a login-failure alert and a secret read at start-up rather than baked into images.

**The pool of ten times thirty.** An API with a pool of 10 scaled from 3 to 30 instances under load and requested 300 connections from a database that allows 100. New orders failed with "too many clients", and operators first suspected the database was overloaded. CPU was low. The fix was a pooler, a per-instance pool of 3, and an alert on connections in use above 80 percent of the limit.

**The read-only role.** A worker was deployed with a storage role that allowed reads and listing only, copied from a reporting service. Uploads failed with `AccessDenied` on write. Someone proposed attaching the administrator policy "to see if it works". The right change was a policy that allowed writes to the worker's own prefix only, tested by trying a forbidden write.

**The container with a frozen clock.** A signing service running in a container used a fake time source from a test setup. Every presigned URL it produced was already expired when the browser used it. Time synchronisation and an alert on clock offset ended the problem.

## 7. Technical demonstration

All outputs below come from the lab's stand-ins (a database and object-store stand-in written in Python for this course, not PostgreSQL or S3). The commands were run by the authors on Windows 11 under Git Bash with CPython 3.13, on 2026-11-13; they have not yet been run on Ubuntu 24.04. Timestamps and exact counts vary between runs.

### 7.1 Start from the symptom and read the exact message

```bash
cd ~/c16-lab15
python3 brewapp.py --config config.env --orders 50
```

```text
level=info orders-api starting: db=127.0.0.1:54320 sslmode=disable pool_size=1 store=http://127.0.0.1:9100/receipts-bucket
level=error orders-api: database unavailable: FATAL: no pg_hba.conf entry for host "127.0.0.1", user "orders", database "brewbase", no encryption
RESULT placed=0 confirmed=0 pending=0 failed=50
```

Read the whole message. The speaker is the **server** (`FATAL:`), so the network is fine and the connection reached the database. The words "no pg_hba.conf entry" say that no access rule admitted this connection, and the last two words say why: it is **not encrypted**. The client's own startup line shows `sslmode=disable`. Check the server's log for the same moment:

```text
refused 127.0.0.1: no encryption
```

Two sources, one story. Fix on the client: `DB_SSLMODE=require` (in a real deployment, `verify-full` with the provider's CA bundle).

### 7.2 Fix one thing, repeat the identical test

```bash
sed -i 's/^DB_SSLMODE=.*/DB_SSLMODE=require/' config.env
python3 brewapp.py --config config.env --orders 50
```

```text
level=error orders-api: 29 orders failed: timeout exceeded when trying to connect (pool size 1)
level=error worker: PUT receipts/order-1.txt -> HTTP 403 AccessDenied (order stays PENDING)
...
RESULT placed=21 confirmed=0 pending=21 failed=29
```

The symptom changed: the database now accepts the client, and there are **two new** messages. The first does not come from the database; it is the client pool giving up (`pool size 1`). The numbers agree with section 5.2: about 20 of the 50 requests were served within the 2-second timeout and about 30 failed. The second message is about the object store: for the orders that did get placed, the worker's upload was refused.

Evidence for the pool: what did the database see? The lab's database log shows requests served one at a time and no "too many clients" line, because a pool of one never asks for a second connection. Fix: remove the failure switch and set a sensible size.

```bash
sed -i 's/^FAIL_DB_POOL_SIZE=.*/DB_POOL_SIZE=10/' config.env
python3 brewapp.py --config config.env --orders 50
```

```text
level=error worker: PUT receipts/order-1.txt -> HTTP 403 AccessDenied (order stays PENDING)
level=error worker: ... 50 orders stayed PENDING in total because the receipt upload was refused or failed
RESULT placed=50 confirmed=0 pending=50 failed=0
```

All 50 orders are placed (database path fixed). Why 10 and not 100? The database allows 20 connections in the lab; a pool of 10 leaves headroom for other clients, and 50 requests at 0.1 s each across 10 connections take about 0.5 s.

### 7.3 Read the policy, not the status code

```bash
cat run/store.log | tail -3
cat policy.json
```

```text
PUT /receipts-bucket/receipts/order-1.txt HTTP/1.1" 403 -
{"rules": [
  {"principal": "worker", "actions": ["get"], "prefix": ""},
  {"principal": "admin",  "actions": ["get", "put"], "prefix": ""}
]}
```

The store's log names the request and the status; the policy shows that the `worker` principal may `get` anything and may not `put` anything. The error body from the store says `Access Denied: principal worker may not put receipts/order-1.txt`. The fix grants exactly one more permission:

```json
{"principal": "worker", "actions": ["put"], "prefix": "receipts/"}
```

Not the administrator key; not `put` on every prefix. After the change:

```bash
python3 brewapp.py --config config.env --orders 50
```

```text
RESULT placed=50 confirmed=50 pending=0 failed=0
```

### 7.4 Prove you did not open too much

```bash
bash check.sh
```

The check script also tries a forbidden write (`menu/not-allowed.png` as the worker) and expects `403`; the line `PASS least privilege kept: the worker still cannot write outside receipts/` is the proof. A fix that "works" by widening the policy to everything fails this check, as it should.

### 7.5 A presigned URL with a skewed clock (stretch)

```bash
python3 presign.py /receipts-bucket/receipts/order-1.txt --ttl 60
python3 presign.py /receipts-bucket/receipts/order-1.txt --ttl 60 --offset-s -4000
```

```text
receipt for order-1 [200]
<Error><Code>AccessDenied</Code><Message>Request has expired</Message></Error> [403]
```

(Output of fetching each URL with `curl -s -w ' [%{http_code}]\n'`.) The second URL was signed by a clock that is 4,000 seconds slow, so its expiry time was already in the past from the store's point of view. In a real store you would see the same family of errors. To diagnose, decode the URL's date and lifetime fields, compute the expiry and compare it with the store's response `Date` header; to fix, synchronise the signer's clock.

## 8. Hands-on lab

**Lab C16-LAB15: Repair Brewbase data access** (about 90 minutes, `full` automation, no cloud account, no Docker). It starts from a broken environment: `setup.sh` starts a TLS-only database stand-in and an object-store stand-in with a deny-by-default policy and writes a broken `config.env`. You will:

1. Reproduce the symptom with `brewapp.py` and write down the exact message and which layer it points to.
2. Fix the three faults one at a time (TLS, the pool, the bucket policy), repeating the same command after each fix.
3. Prove that the worker cannot write outside `receipts/`.
4. Optionally reproduce an expired presigned URL with a skewed clock.
5. Write `incident-note.md` with a monitoring signal for each fault, then run `check.sh` (fails first, passes at the end) and `cleanup.sh`.

The syllabus describes a Compose environment with PostgreSQL and an S3-compatible store; this lab uses two small Python stand-ins instead so that it needs no containers. The failure classes and the reading skills are the same; product behaviour and exact messages are not. Full instructions are in `labs/LAB15_Repair_Brewbase_Data_Access/README.md`. The scripted lab was run to completion on Windows under Git Bash; it has not yet been run on Ubuntu 24.04.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Reading only the first words of an error | The decisive word ("no encryption", "expired") is at the end | Copy the whole message and read the server's log for the same time |
| Treating a pool timeout as a database error | The message comes from the client library | Check pool settings and the database's own connection count |
| "It works with psql, so the database is fine" | `psql` and the application driver have different defaults (TLS mode, timeouts) | Test with the application's own driver and settings |
| Loosening the server's TLS rule to make the client work | Removes a security control to fix a client setting | Fix the client; use `verify-full` in production |
| Setting the pool to a huge number | Instances x pool then exceeds the server limit | Compute the budget: instances x pool below about 80 percent of the limit |
| Raising `max_connections` as the first fix | Each connection costs memory; hides the real sizing problem | Right-size pools, add a pooler, then adjust the limit if needed |
| Attaching an administrator policy "to test" | Works, and stays in place | Grant the one action on the one prefix and prove the denial of everything else |
| Policy on the bucket but not on the objects | Object actions need the object resource pattern | Match the resource to the key pattern and the action |
| Ignoring an explicit deny | Deny wins over any allow | Look for denies in boundaries, organisation rules and the bucket policy |
| Pasting secrets into chats or tickets | Leaks | Compare versions, timestamps and lengths; rotate if exposed |
| Blaming the store for expired links | The signer's clock or lifetime is the cause | Decode the URL, compare times, fix NTP and lifetimes |
| No alert on the business symptom | Technical alerts miss unforeseen faults | Alert on the age of the oldest `PENDING` order |

## 10. Best practices

- **Read, then repeat.** Capture the exact message, change one thing, repeat the same command, read the new message.
- **Always read both sides:** the client's error and the server's log.
- **Use encrypted connections with verification** (`verify-full`) in production, and the same mode in staging.
- **Read secrets at start-up from a secrets manager**, rotate with an overlap, never bake them into images, and alert on login failures.
- **Budget connections:** instances x pool size below about 80 percent of the server limit, with a pooler where instance counts vary.
- **Set pool timeouts and log pool wait time** so that exhaustion is visible, not mysterious.
- **Apply least privilege and test the denials**: every access fix is paired with a check that something forbidden is still forbidden.
- **Keep clocks synchronised** and monitor clock offset on anything that signs requests.
- **Alert on symptoms customers feel** (age of the oldest pending order) as well as on causes.
- **Keep failure switches such as `FAIL_DB_POOL_SIZE` out of production configuration**; scan for them in review.
- **Write the incident note**, including the monitoring signal that would have caught it earlier.

## 11. Knowledge check

Answers are in `exercises/L15_answers.md`.

1. **Multiple choice.** The application logs `FATAL: no pg_hba.conf entry for host "10.0.2.4", user "orders", database "brewbase", no encryption`. What is the most likely cause and fix? (a) The database is down; restart it. (b) The server requires TLS and the client connects without it; configure the client to use TLS. (c) The password is wrong; rotate it. (d) The pool is too small; increase it.
2. **Multiple choice.** The log shows `timeout exceeded when trying to connect` and the database's connection count is 1. Where is the problem? (a) The database CPU. (b) The client's connection pool size or queue. (c) The server's `max_connections`. (d) DNS.
3. **Conceptual.** Explain why `sslmode=require` is better than `disable` but still weaker than `verify-full`.
4. **Scenario.** The password was rotated at 09:00. The API worked all day and failed at 22:00 when a new instance started. Explain why the failure appeared late and give two changes that prevent a repeat.
5. **Scenario.** A pool of 12 per instance, 9 instances, and a server limit of 100. Compute the demand and say what happens; propose a new pool size and justify it.
6. **Scenario.** The worker gets `403 AccessDenied` on `PUT receipts/order-7.txt` but `GET` works. Describe how you find the cause and write the narrowest fix. How do you prove you did not over-grant?
7. **Practical.** A presigned URL was valid for 300 seconds but fails immediately with "Request has expired". Give two possible causes, how you tell them apart, and the fix for each.
8. **Conceptual.** For each of the three lab faults name one monitoring signal and an example alert threshold, and explain why "age of the oldest PENDING order" is also worth alerting on.

## 12. Practical assignment

**Assignment: write an access-failure runbook and extend the lab with a fourth fault.**

1. Write `data-access-runbook.md` for the Brewbase on-call engineer: a table with columns Symptom (exact message), Layer, Evidence to collect, Likely cause, Fix and Alert. It must cover at least six rows: TLS refused, password failed, too many clients, pool timeout, object store 403 on write, expired presigned URL.
2. Extend the lab with a **fourth fault of your choice** that is not one of the three (for example a rotated database password on the server, a pool timeout that is too short, a policy with an explicit deny, or a presigned URL signer with a skewed clock). Describe how you injected it (a change to `config.env`, `policy.json` or a server flag) and reproduce the symptom.
3. Diagnose your fault using only the client message and the server logs, fix it, and write an incident note.
4. Write the monitoring plan: for each of the four faults, the signal, the threshold and where the data would come from (application log, database metric, storage access log).

**Acceptance criteria (testable):**

- The runbook has at least six rows, each with an exact error text, a layer, an evidence command or file, a cause, a fix and an alert.
- After your fourth fault is injected, `check.sh` fails; after your fix, `bash check.sh` prints only `PASS` lines (adapt or add a check for your fault if needed and show it).
- The incident note has the four headings and each of the four faults appears in Cause and Prevention.
- The monitoring plan names four distinct signals with numeric thresholds.
- No fix widens the worker policy beyond the `receipts/` prefix, and no real secret appears in any file.

Hints are in `exercises/L15_hints.md`; the reference solution is in `exercises/L15_solution.md`.

## 13. Lesson summary

- "Healthy" dashboards do not mean the application can use the data; the failures are in access: TLS, credentials, connection capacity, permissions and signatures.
- An error message has a speaker, a code, a reason and often a decisive last word; read all of it and read the server's log.
- A server that requires TLS refuses an unencrypted client with a message ending in `no encryption`; fix the client, and use `verify-full` in production.
- Wrong or rotated credentials fail late because pools keep old connections alive; rotate with overlap and alert on login failures.
- A client pool and the server's limit are different limits; a tiny pool makes requests time out while the database is idle, and instances x pool must fit under the server limit.
- An object-store 403 is a policy decision: find what allows, what denies, and fix with the narrowest allow, then prove the denials still hold.
- Presigned URLs expire by the store's clock; skewed signer clocks and short lifetimes make them fail.
- For every fault, choose the signal that would have found it earlier, including a business signal such as the age of the oldest pending order.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the security and operational excellence pillars cover least privilege, secrets and monitoring.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): guidance on secure database access and observability.
- [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) (Amazon Web Services): articles on timeouts, retries and operating systems under load, relevant to pools and failure handling.
