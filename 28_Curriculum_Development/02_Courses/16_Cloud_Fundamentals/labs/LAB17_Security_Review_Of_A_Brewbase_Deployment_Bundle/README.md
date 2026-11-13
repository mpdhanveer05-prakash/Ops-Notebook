# C16-LAB17 Security review of a Brewbase deployment bundle

> Lesson: [C16-L17 Securing a cloud workload](../../lessons/L17_Securing_A_Cloud_Workload.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft · Automation: full

## Objective

Review a provider-neutral Brewbase deployment bundle that contains ten deliberate weaknesses, find and rank them and propose fixes, then protect a database backup with envelope encryption using `openssl` (a data key encrypted by a master key). Success: at least eight weaknesses found with the right file, a severity and a plausible fix, and the decrypted backup matches the original.

## Environment and cost

- Needs Bash (Linux, macOS, or Git Bash on Windows), Python 3.9 or newer (standard library only) and OpenSSL 3.x on the `PATH` (`openssl version`).
- If your interpreter is called `python` and not `python3`, run `export PYTHON=python` first.
- Cost: none. No cloud account, network access or real credential is used. The "passwords" and "keys" in `app.env` are made-up values created for this course.
- The master key here is a local file standing in for a key management service. In real systems it never leaves the KMS. `openssl enc` provides no integrity check; production uses authenticated encryption (lesson section 5.3).

## Prerequisites

The lesson text of C16-L17.

## What you will have at the end

```text
~/c16-lab17/
  bundle/                 the deployment bundle (read it, do not edit it)
  backup.dump             created by setup.sh (the solution deletes it after encrypting)
  findings.csv            you write: file,weakness,severity,fix
  backup.dump.enc         ciphertext
  data.key.enc            the data key wrapped by the master key
  kms/master.key          stand-in for the KMS master key
```

## Steps

### 1. Create the lab folder

```bash
bash setup.sh
cd ~/c16-lab17
```

Expected:

```text
Lab folder ready: /home/you/c16-lab17
Review /home/you/c16-lab17/bundle, write findings.csv, then protect backup.dump with envelope encryption (see README).
```

Run `bash check.sh` from the lab source folder. It must **fail** now.

### 2. Review the bundle

Read `bundle/architecture.md` first, then each file. Use the five questions of lesson section 5.1 for every component. A first pass with `grep` is allowed:

```bash
grep -n "0.0.0.0/0" bundle/network.yaml
grep -n "public-read\|encryption_at_rest: none" bundle/storage.yaml
```

### 3. Write `findings.csv`

Header exactly `file,weakness,severity,fix`, one row per weakness. Use one of these ten labels in the `weakness` column (they are what the checker scores):

`public-bucket`, `unencrypted-backup`, `leaked-secret`, `open-db-port`, `open-admin-port`, `over-privileged-role`, `stale-access-key`, `metadata-v1`, `logging-disabled`, `no-tls`.

`file` is the bundle file name (for example `storage.yaml`), `severity` is `critical`, `high`, `medium` or `low`, and `fix` is a sentence of at least 15 characters describing the concrete change. Wrap a fix that contains a comma in double quotes. Example row:

```text
network.yaml,open-db-port,critical,Restrict port 5432 to the private subnet 10.30.1.0/24 only
```

Rank the file with the most severe findings first. Be careful: one weakness can be tempting but benign (the menu-image bucket is public on purpose); the label list has one `public-bucket` finding, and it is in a different bucket.

### 4. Envelope-encrypt the backup

```bash
mkdir -p kms
openssl rand -hex 32 > kms/master.key
openssl rand -hex 32 > data.key
openssl enc -aes-256-cbc -pbkdf2 -in backup.dump -out backup.dump.enc -pass file:data.key
openssl enc -aes-256-cbc -pbkdf2 -in data.key -out data.key.enc -pass file:kms/master.key
```

Before you delete `backup.dump` and `data.key`, restore to a different name to prove the round trip:

```bash
openssl enc -d -aes-256-cbc -pbkdf2 -in data.key.enc -out data.key.check -pass file:kms/master.key
openssl enc -d -aes-256-cbc -pbkdf2 -in backup.dump.enc -out restored.dump -pass file:data.key.check
cmp backup.dump restored.dump && echo SAME
```

Expected: `SAME`. Then remove the plaintexts so that only the ciphertext and the wrapped key remain:

```bash
rm -f data.key data.key.check backup.dump restored.dump
```

(The checker reads the original's hash from a file created at set-up, so deleting `backup.dump` is safe.)

## Validation

From the lab source folder:

```bash
bash check.sh
```

Expected when finished:

```text
PASS findings.csv: 10 of 10 weaknesses found with the right file, a severity and a plausible fix
PASS backup.dump.enc exists
PASS data.key.enc exists
PASS kms/master.key exists
PASS no plaintext data key on disk
PASS ciphertext contains no plaintext marker
PASS unwrap data key with master key, decrypt: matches the original backup
```

At least eight of ten findings are needed for a pass.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `openssl: command not found` | OpenSSL is not installed or not on the `PATH` | Install it (`sudo apt install openssl` on Ubuntu; Git for Windows includes it) |
| `bad decrypt` | Wrong key file, or different flags on encrypt and decrypt | Use `-pbkdf2` and the same cipher on both sides; unwrap `data.key` from `data.key.enc` first |
| `only N of 10 weaknesses correct` | A label is misspelled, the `file` column is wrong or the fix is too short | Use the exact labels and file names; write a full-sentence fix |
| `plaintext data.key is still on disk` | The cleanup step was skipped | `rm -f data.key` |
| OpenSSL cannot read a `/tmp/...` path (Windows Git Bash) | Windows OpenSSL does not understand MSYS paths | Keep files in your home or lab folder, not `/tmp` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes `~/c16-lab17`. Nothing else was created.

## Stretch goals

1. Write the corrected version of each bundle file (private bucket, narrowed firewall rule, role without wildcards) and say which fix also needs a process change, not only a setting.
2. Rotate the master key: create `kms/master2.key`, re-wrap `data.key.enc` under it (unwrap with the old key, wrap with the new), and show that the large ciphertext file did not change.
3. Add a one-line integrity check to the scheme (a SHA-256 of the ciphertext stored beside it) and explain which tampering it detects and which it does not.

*Verification status:* the scripted flow (setup, check before, solution, check after, cleanup) was run on Windows Git Bash with CPython 3.13 and OpenSSL 3.5.9 on 2026-11-13; it was not run on Ubuntu 24.04.
