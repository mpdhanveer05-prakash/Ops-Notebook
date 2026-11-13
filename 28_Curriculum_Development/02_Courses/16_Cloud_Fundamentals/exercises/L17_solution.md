# C16-L17 Securing a cloud workload: reference solution

The two scripts below were run on 2026-11-13 on the author's machine (Windows Git Bash, OpenSSL 3.5.9): a generated file of the numbers 1 to 5000 was encrypted and restored, the SHA-256 hashes of the original and restored files were identical, and `ls -A` after each run showed no `.dk.*` temporary key. They were not run on Ubuntu 24.04. The sample staging review is an example of the expected shape, not the only valid answer.

## Part 1: sample staging description with six weaknesses

```yaml
# staging (provider-neutral)
network:
  firewall_rules:
    - {name: web,   from: 0.0.0.0/0,       to: load-balancer, port: 443}
    - {name: ssh,   from: 0.0.0.0/0,       to: app-1,         port: 22}      # weakness A
    - {name: db,    from: 10.50.0.0/16,    to: postgres,      port: 5432}    # whole VPC, not only the app subnet
buckets:
  - {name: staging-uploads, access: public-read, encryption_at_rest: none}   # weakness B (receipts)
  - {name: staging-logs,    access: private,     encryption_at_rest: provider-managed}
app:
  env: {DB_PASSWORD: "example-not-real", DEBUG_PRINT_ENV: "true"}            # weakness C (secret + debug dump)
identity:
  ci_key: {type: long-lived access key, created: 2023-01-10, last_rotated: never}   # weakness D
  app_role: {actions: ["storage:*", "db:*"], resources: ["*"]}               # weakness E
logging:
  control_plane_audit_trail: disabled                                         # weakness F
```

## Part 2: findings table (ranked)

| Where | Weakness | Impact | Severity | Fix | Owner |
|---|---|---|---|---|---|
| `staging-uploads` | Public bucket, unencrypted, holds customer receipts | Anyone downloads customer files | Critical | Private bucket, block public access, serve through the app or signed URLs, encrypt with a managed key | Platform |
| `app.env` | Password in configuration plus debug dump of the environment | Secret readable by everyone with log or repository access | Critical | Move to a secrets manager, rotate the value, disable the env dump | App team |
| `ssh` rule | Admin port open to the internet | Constant brute-force; one weak key is a foothold | High | Restrict to a VPN range or use session-based access with no open port | Platform |
| `app_role` | Wildcard actions and resources | A bug becomes full takeover of staging | High | Replace with the specific actions and resources used | App team |
| `ci_key` | Long-lived, never rotated | A leak never expires | High | Federated short-lived credentials; delete the key | Platform |
| `logging` | Audit trail disabled | Changes cannot be investigated | Medium | Enable the trail to a protected bucket and alert on disable | Security |

(Also worth noting: the database rule allows the whole VPC; restrict to the app subnet. It would be a seventh finding.)

## Part 3: `envelope.sh`

```bash
#!/usr/bin/env bash
# Usage: envelope.sh FILE [MASTER_KEY_FILE]  ->  FILE.enc and FILE.key.enc (the plaintext data key is never left on disk)
set -euo pipefail
file=${1:?usage: envelope.sh FILE [MASTER_KEY_FILE]}
master=${2:-kms/master.key}
[[ -s $master ]] || { mkdir -p "$(dirname "$master")"; openssl rand -hex 32 > "$master"; }
dk=$(mktemp ./.dk.XXXXXX)
trap 'rm -f "$dk"' EXIT
openssl rand -hex 32 > "$dk"
openssl enc -aes-256-cbc -pbkdf2 -in "$file" -out "$file.enc" -pass "file:$dk"
openssl enc -aes-256-cbc -pbkdf2 -in "$dk" -out "$file.key.enc" -pass "file:$master"
echo "wrote $file.enc and $file.key.enc"
```

## Part 4: `decrypt.sh` and the test

```bash
#!/usr/bin/env bash
# Usage: decrypt.sh FILE.enc OUTFILE [MASTER_KEY_FILE]   (expects FILE.key.enc beside FILE.enc)
set -euo pipefail
enc=${1:?usage: decrypt.sh FILE.enc OUTFILE [MASTER_KEY_FILE]}
out=${2:?missing OUTFILE}
master=${3:-kms/master.key}
base=${enc%.enc}
dk=$(mktemp ./.dk.XXXXXX)
trap 'rm -f "$dk"' EXIT
openssl enc -d -aes-256-cbc -pbkdf2 -in "$base.key.enc" -out "$dk" -pass "file:$master"
openssl enc -d -aes-256-cbc -pbkdf2 -in "$enc" -out "$out" -pass "file:$dk"
echo "wrote $out"
```

```bash
seq 1 5000 > data.txt
bash envelope.sh data.txt
bash decrypt.sh data.txt.enc restored.txt
sha256sum data.txt restored.txt     # two identical hashes
ls -A                               # no .dk.* file left behind
```

Observed on the author's machine: both files hashed to `23f90f8b2c3a...` and the listing showed `data.txt`, `data.txt.enc`, `data.txt.key.enc`, `decrypt.sh`, `envelope.sh`, `kms`, `restored.txt`.

## Marking notes

- The six weaknesses must be distinct catalogue items and visible in the settings. Penalise vague findings ("security is weak").
- A fix such as "be careful" or "train the team" does not count; a concrete setting change does.
- Scripts: check for `set -euo pipefail`, quoted variables, cleanup by `trap`, and no plaintext key left. A solution that writes `data.key` and forgets to remove it fails the criterion.
- Reward an honest note that `openssl enc` lacks integrity protection and that production uses a KMS with authenticated encryption.
