# C16-L15 Troubleshooting: Brewbase cannot read or write its data: reference solution

Verification status: the three lab faults and the fourth fault in Part 2 were run on 2026-11-13 on Windows 11 (Git Bash, CPython 3.13, OpenSSL 3.5) against the lab's Python stand-ins; the quoted messages are real output of those stand-ins (not of PostgreSQL or an S3 service) and the wording of real products will differ. Not run on Ubuntu 24.04. Provider alert tool names are not included because they were not checked.

## Part 1: data-access-runbook.md (sample)

| Symptom (exact message) | Layer | Evidence | Likely cause | Fix | Alert |
|---|---|---|---|---|---|
| `FATAL: no pg_hba.conf entry for host "127.0.0.1", user "orders", database "brewbase", no encryption` | TLS | client startup line shows `sslmode=disable`; `run/db.log`: `refused ... no encryption` | Server requires TLS; client has no TLS | Set `DB_SSLMODE=require` (production: `verify-full` with the CA bundle) | Database login failures above 0 for 5 min after a deployment |
| `FATAL: password authentication failed for user "orders"` | Authentication | `run/db.log`: `bad password`; compare the secret version in the secret store with the one the app loaded | Wrong or rotated password | Load the current secret; rotate with overlap | Login failure rate; failed logins on new instance start |
| `FATAL: sorry, too many clients already` | Server capacity | Connection count near `max_connections`; instances x pool | Pools sum above the limit | Smaller pools, pooler | Connections in use over 80 percent of the limit |
| `timeout exceeded when trying to connect (pool size 1)` | Client pool | Pool size in the startup line; database sees 1 connection | Pool too small, `FAIL_DB_POOL_SIZE` set | Remove the switch; size the pool (10 in the lab) | Pool timeouts above 0; pool wait time above 1 s |
| `HTTP 403 AccessDenied` on `PUT receipts/order-N.txt` with `GET` working | Authorisation | `run/store.log`; `policy.json` has only `get` for worker | Worker lacks `put` | Allow `put` on `receipts/` only; test a forbidden write | Storage 4xx per principal above 1 percent for 10 min |
| `Request has expired` on a presigned URL | Signature / time | Decode `exp`; compare to the store's `Date` and the signer's clock | Short lifetime or skewed signer clock | NTP; correct lifetime | Clock offset above 1 s; expiry error rate |

## Part 2: sample fourth fault: a rotated database password

Injection: restart the database stand-in with a different password while the client keeps the old one.

```bash
kill $(cat run/db.pid)
nohup python3 minidb.py --cert run/cert.pem --key run/key.pem --require-tls --password rotated-password-2 > run/db.log 2>&1 &
python3 brewapp.py --config config.env --orders 50
```

Observed:

```text
level=error orders-api: database unavailable: FATAL: password authentication failed for user "orders"
RESULT placed=0 confirmed=0 pending=0 failed=50
```

and in `run/db.log`: `refused 127.0.0.1: bad password`. Diagnosis: the server spoke (`FATAL:`), the TLS step passed (otherwise the message would end in `no encryption`), and the authentication rule refused the password. The client's `DB_PASSWORD` is the old value. Fix: set `DB_PASSWORD=rotated-password-2` in `config.env` (in production, read the new version from the secret manager) and repeat; the observed result after the change was `RESULT placed=50 confirmed=50 pending=0 failed=0`. Extend `check.sh` with a line that fails if `run/db.log` contains `bad password` after the run.

## Part 3: incident note for the fourth fault (sample)

```markdown
# Incident: orders-api cannot log in to the database after a password rotation

## Symptom
All 50 test orders failed with FATAL password authentication failed for user "orders".

## Cause
The database credential was rotated on the server; the application still held the previous password in config.env.
Existing pooled connections would have kept working, which would have delayed the failure until the next restart or scale-out.

## Fix
Updated the client to the current secret and repeated the same test; 50 of 50 orders reached CONFIRMED.

## Prevention
Read the secret from the secrets manager at start-up and refresh it; rotate with an overlap period; alert on database login failures;
test a fresh instance start after every rotation.
```

## Part 4: monitoring plan (sample)

| Fault | Signal | Threshold | Data source |
|---|---|---|---|
| TLS refused | Database login failures | Above 0 for 5 minutes after a deployment | Database log or managed service metric |
| Rotated password | Login failures (authentication) | Above 0 for 5 minutes, page on any new-instance failure | Database log, instance start log |
| Pool or connection exhaustion | Pool wait time, pool timeouts, connections in use divided by the limit | Wait above 1 s, any timeouts; ratio above 0.8 | Application metrics, database metric |
| Object store 403 | 4xx divided by all requests per principal | Above 1 percent for 10 minutes | Storage access logs |
| Business effect | Age of the oldest PENDING order | Above 2 minutes | Application metric from the orders table |

## Marking notes

- Full marks need: a runbook with at least six rows built from exact messages; a fourth fault that is reproduced, diagnosed from messages and fixed without widening the worker policy; an incident note covering all four faults in Cause and Prevention; a monitoring plan with four distinct signals and numeric thresholds.
- Common errors: reading only the first half of a message; fixing a TLS refusal by loosening the server; setting the pool very large; attaching an admin policy to the worker; alerts with no threshold; a monitoring plan that lists the same signal four times.
- Accept any fourth fault that is reproduced and mapped to a layer.
