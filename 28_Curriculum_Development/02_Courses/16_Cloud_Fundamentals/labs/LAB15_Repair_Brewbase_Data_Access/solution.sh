#!/usr/bin/env bash
# C16-LAB15 solution: applies the three fixes and writes a sample incident note.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab15}"
cd "$LAB_DIR"
sed -i 's/^DB_SSLMODE=.*/DB_SSLMODE=require/' config.env                      # fault 1: the server requires TLS
sed -i 's/^FAIL_DB_POOL_SIZE=.*/DB_POOL_SIZE=10/' config.env                    # fault 2: pool of one connection under load
cat > policy.json <<'P'
{"rules": [
  {"principal": "worker", "actions": ["get"], "prefix": ""},
  {"principal": "worker", "actions": ["put"], "prefix": "receipts/"},
  {"principal": "admin",  "actions": ["get", "put"], "prefix": ""}
]}
P
cat > incident-note.md <<'N'
# Incident: orders stay PENDING and images return 403

## Symptom
Orders failed to save with FATAL no pg_hba.conf entry ... no encryption; after that most orders timed out waiting for a database connection; after that every order stayed PENDING and the worker logged HTTP 403 AccessDenied on receipt uploads.

## Cause
Three independent faults: 1) the client used sslmode=disable but the database requires TLS; 2) FAIL_DB_POOL_SIZE=1 gave the API one connection for 50 concurrent requests, so requests timed out in the pool queue while the database was idle; 3) the bucket policy let the worker identity read but not write, so the receipt upload was refused.

## Fix
Set sslmode=require; set the pool to 10 (below the database limit of 20 with headroom for the worker and other instances); added a policy rule that lets the worker put objects only under receipts/.

## Prevention
Alert on database login failures and connection count versus limit, on pool wait time and pool timeouts, and on object store 4xx rate; test the deployment config against the real server requirements in staging; review policy changes as code with a test that proves what the worker may not write; never leave a failure switch such as FAIL_DB_POOL_SIZE set outside a drill.
N
echo "solution applied"
