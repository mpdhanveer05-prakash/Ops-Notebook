# C16-LAB15 Repair Brewbase data access

> Lesson: [C16-L15 Troubleshooting: Brewbase cannot read or write its data](../../lessons/L15_Troubleshooting_Brewbase_Cannot_Read_Or_Write_Its_Data.md) · Tier: `local-containers` (runs without containers, see below) · Cost: free · About 90 minutes · Status: draft · Starts from a broken environment

## Objective

Starting from the symptom "orders stay PENDING and menu images return 403", find and fix three injected faults in the data path: a database that requires TLS while the client does not use it, a connection pool of one under load, and an object-store policy that lets the worker read but not write. Record each in an incident note and propose a monitoring signal for each.

## Why stand-ins, and what that means

The syllabus describes a Compose environment with PostgreSQL and an S3-compatible store. To make the lab free, offline and runnable without Docker or image downloads, the lab uses two small Python programs that reproduce the same **failure classes** with error text modelled on the real wording:

- `files/minidb.py` plays the database: it can require TLS (the client must send an SSL request first, then speak TLS), limits connections, and checks the password. It is not PostgreSQL; real wording and options vary by version.
- `files/minis3.py` plays the object store: access keys map to principals, a `policy.json` (re-read on every request) decides which principal may `get` or `put` which key prefix, and presigned URLs expire. It is not S3 and checks no real signatures.
- `files/brewapp.py` plays orders-api plus the worker: it places orders through a connection pool, uploads a receipt object for each, and confirms the order.

Skills transfer (reading messages, layering, least privilege); product behaviour does not.

## Environment and cost

Free. Python 3.9 or newer, `openssl`, Bash and `curl`. No cloud account, no real secret (every credential in the lab is a lab-only value), nothing leaves `127.0.0.1`. On Windows Git Bash, set `MSYS_NO_PATHCONV=1` when you pass URL paths starting with `/` to commands (Git Bash would otherwise rewrite them).

## Prerequisites

C16-L15 read; C16-L11 (the layered method) and C16-L13 and C16-L14 (object storage and databases).

## Steps

### Step 1: start the broken environment

```bash
cd ~/c16-labs/LAB15_Repair_Brewbase_Data_Access      # wherever the lab folder lives
bash setup.sh
bash check.sh                                        # must FAIL now
```

Expected: `Environment ready in ~/c16-lab15 ...` and several `FAIL` lines from `check.sh`.

### Step 2: reproduce the symptom and read it precisely

```bash
cd ~/c16-lab15
python3 brewapp.py --config config.env --orders 50
```

Expected (first run), shape only:

```text
level=info orders-api starting: db=127.0.0.1:54320 sslmode=disable pool_size=1 store=...
level=error orders-api: database unavailable: FATAL: no pg_hba.conf entry for host "127.0.0.1", user "orders", database "brewbase", no encryption
RESULT placed=0 confirmed=0 pending=0 failed=50
```

Write down, before changing anything: which component printed it, what the server said (copy the exact words), and which layer the words point at (network, TLS, authentication, authorisation, capacity).

### Step 3: fix one fault, repeat the same test, read the new symptom

Use the server's log (`run/db.log`, `run/store.log`) as well as the client's. Work in this order and repeat the identical command after every change:

1. The first message names the rule that refused you. Find the client setting that controls it in `config.env` and change it. Do not touch the server.
2. The second symptom is **not** an error from the database. Compare the client's message with the database's log: how many connections did the database see? What does the number tell you about where the requests waited? Find the setting, remembering that `FAIL_DB_POOL_SIZE` is a failure switch of the Brewbase app (it overrides `DB_POOL_SIZE`). Choose a size below the database limit of 20 with headroom, and explain your number.
3. The third symptom is HTTP 403 from the object store for the worker. Read `run/store.log` and `policy.json`. The fix is a policy change that grants exactly what the worker needs and nothing more. The check script verifies that the worker still cannot write outside the receipts prefix.

### Step 4: stretch (optional): expired presigned URL and clock skew

```bash
python3 presign.py /receipts-bucket/receipts/order-1.txt --ttl 60
python3 presign.py /receipts-bucket/receipts/order-1.txt --ttl 60 --offset-s -4000
```

Use each printed URL with `curl -s -w ' [%{http_code}]\n' "URL"` (do this after step 3 so that the receipt exists; the presigned URL itself needs no key). The first returns the receipt (200); the second is already expired because the signer's clock is 4,000 seconds slow (403, "Request has expired"). Explain why the store, not the client, decides.

### Step 5: write the incident note

Create `~/c16-lab15/incident-note.md` with four second-level headings: `## Symptom`, `## Cause`, `## Fix` and `## Prevention`. For each of the three faults give, in the prevention section, one monitoring signal that would have detected it earlier (for example connection count against the limit, the rate of login failures, pool wait time, the 4xx rate of the object store).

### Step 6: validate

```bash
bash check.sh
```

Expected when everything is fixed:

```text
PASS 50 orders reached CONFIRMED
PASS database client uses TLS (sslmode=require)
PASS no failure switch left in config
PASS pool size 10 is above 1 and below the database limit of 20 with headroom
PASS least privilege kept: the worker still cannot write outside receipts/
PASS incident note has 'Symptom'
PASS incident note has 'Cause'
PASS incident note has 'Fix'
PASS incident note has 'Prevention'
```

## Validation

`check.sh` runs the real flow for 50 concurrent orders, requires that all 50 reach `CONFIRMED`, inspects the config for the TLS and pool settings, tries a forbidden write to prove the policy was not simply opened up, and checks the incident note headings. It exits non-zero on any `FAIL`.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `openssl is required` | install it (`sudo apt-get install openssl`) |
| `Address already in use` in `run/db.log` or `run/store.log` | a previous run is still listening; run `bash cleanup.sh` and `setup.sh` again |
| Everything fails with `ECONNREFUSED` from the very start | the stand-ins did not start; read `run/db.log` |
| `check.sh` fails only the pool line after you set 1 | the pool must be at least 2; choose a size and justify it |
| Policy edit has no effect | check the JSON is valid (the store treats an unreadable policy as deny-all) |

## Cleanup

```bash
bash cleanup.sh        # stops both servers and deletes ~/c16-lab15
```

## Stretch goals

- Rotate the database password on the server side only (restart `minidb.py` with a different `--password`) and read the new error. Which signal would catch rotation without a client update?
- Add a Prometheus-style counter to `brewapp.py` for pool timeouts and for HTTP 4xx responses from the store.
- Write a policy that lets the worker put objects only under `receipts/` **and** only up to a given content length, and say why the stand-in cannot enforce it.
