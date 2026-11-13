---
id: C16-L17
course: C16
module: C16-M5
title: "Securing a cloud workload"
level: intermediate
type: mixed
estimated_minutes: 135
prerequisites: [C16-L16, C16-L10, C16-L13]
environment: local
cost: "Free"
tools: ["Bash, Python 3 (standard library) and OpenSSL 3.x (any of Linux, macOS or Windows Git Bash)", "A text editor", "No cloud account: the deployment bundle is a set of provider-neutral files"]
diagrams: [C16-D14]
labs: [C16-LAB17]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Securing a cloud workload

## 1. Lesson introduction

Brewbase has been running in the cloud for a quarter. A new engineer joins, reads the deployment files and asks three questions. Why can the whole internet download last night's database dump? Why is the database password in the application repository? Why does nobody know who deleted a bucket last Tuesday?

None of these needed a sophisticated attacker. Each is a **misconfiguration**: a setting that was easy to leave in an unsafe state, or easy to set that way "temporarily". In a cloud, most serious incidents trace back to such settings, not to broken cryptography or novel exploits. The provider keeps the platform secure; as C16-L02 taught, *how you configure your side of the shared responsibility line* is yours.

This lesson gives you four tools for that side. First, a **catalogue** of the ten most common misconfigurations, so you can recognise them in a design and rank them by impact. Second, **encryption**: in transit and at rest, and how a key-management service lets you encrypt large data with a small, well-guarded master key (envelope encryption), which you will perform by hand with `openssl`. Third, **secrets handling**: where passwords and keys should live and where they must not. Fourth, **audit logs**: the record of who did what to your cloud, which turns an incident from a mystery into an investigation.

**The problem this lesson solves:** how to look at a cloud deployment, find what would hurt most if it were abused, and put in place the few controls (private by default, encrypted, no stored secrets, audited) that remove most of the risk.

## 2. Prerequisites

- C16-L16: you can read a policy and you know why a wildcard Allow is dangerous.
- C16-L10: you know public and private subnets and firewall rules (security groups and network ACLs); you can read "allow tcp 5432 from 0.0.0.0/0" and see the problem.
- C16-L13: you know object storage, buckets, versioning and encryption at rest at concept level.
- Bash, Python 3 and OpenSSL 3.x for the lab. No cloud account.

**Self-check.** Try these before reading on.

1. What does `0.0.0.0/0` mean in a firewall rule? (Answer: every IPv4 address, that is, the whole internet.)
2. Why should the database sit in a subnet with no route from the internet? (Answer: so that even a wrong firewall rule cannot expose it directly; there is no path.)
3. What is the difference between encrypting data and controlling access to it? (Answer: access control decides who may ask; encryption makes stolen bytes useless without the key. Both are needed.)

## 3. Learning objectives

After this lesson you will be able to:

1. Identify the ten most common cloud misconfigurations in a design and rank them by impact.
2. Explain envelope encryption with a key-management service and perform it locally with `openssl`.
3. Compare secrets managers with environment variables and configuration files for credentials.
4. Describe what control-plane audit logs record and how they support an investigation.

**How you will know:** you receive a deployment bundle with ten planted weaknesses and find and fix at least eight, and a backup file you encrypt with a data key wrapped by a master key decrypts back to the original byte for byte.

## 4. Conceptual explanation

### 4.1 Why misconfiguration, not magic

Cloud services are programmable and fast: a bucket can be public in one API call, a firewall can be opened in another. That speed is the product, and it is also the risk, because the default or the quick fix is sometimes the unsafe state, and because the person making the change may not see the whole picture. Three properties make cloud mistakes costly:

- **Reachability.** A resource misconfigured as public is reachable from everywhere within seconds; automated scanners look for exactly that.
- **Blast radius.** One over-privileged identity can read or delete everything in an account.
- **Invisibility.** Without audit logging, nothing records who changed what.

The defence is to make the safe state the default (private storage, closed ports, narrow roles), to **detect drift** from it automatically, and to **record** changes.

### 4.2 The misconfiguration catalogue

The ten items below are the lab's planted weaknesses and also the most common patterns in practice. They are listed in the order a reviewer would usually rank them, highest impact first, with the fix in one line. Ranking depends on context (a public bucket of menu images is not the same as a public bucket of customer data), so always ask *what could an attacker do with this, and how easy is it?*

| # | Weakness | What it looks like | Impact | One-line fix |
|---|---|---|---|---|
| 1 | **Public bucket** | `access: public-read` on a bucket holding backups | Critical: anyone downloads customer data | Private by default; block public access; share with identities, not with the world |
| 2 | **Leaked secret** | A password or key committed to Git or baked into an image | Critical: the secret is permanent history | Remove, rotate, load from a secrets manager at runtime |
| 3 | **Open database port** | Firewall rule allowing `5432` from `0.0.0.0/0` | Critical: direct attack on the data store | Allow only from the application subnet; keep the database in a private subnet |
| 4 | **Over-privileged role** | A workload role with `*` on `*` | High: any bug becomes a full account takeover | Least privilege (C16-L16) |
| 5 | **Open admin port** | SSH or RDP open to the internet | High: constant brute-force and exploit attempts | Restrict to a VPN range, or use identity-based session access with no open port |
| 6 | **Unencrypted backup** | Dumps stored with no encryption at rest | High: a leaked copy is immediately readable | Encrypt with a managed key; envelope-encrypt before upload |
| 7 | **Stale long-lived access key** | A CI key created years ago, never rotated | High: a key that never expires will eventually leak | Federated short-lived credentials; rotate or delete the key |
| 8 | **Metadata service v1 / SSRF exposure** | Instance metadata service answers plain GET requests | Medium to high: an SSRF bug reads role credentials | Require session-token (v2-style) access; limit hop count |
| 9 | **Logging disabled** | Control-plane audit trail off | Medium: you cannot investigate or prove anything | Enable audit logging to a protected destination |
| 10 | **No TLS end to end** | Port 80 serves content with no redirect; plain HTTP behind the balancer | Medium: eavesdropping and tampering in transit | Redirect HTTP to HTTPS; encrypt the internal hop as well |

Notes on specific items:

- **Metadata SSRF (item 8).** Every cloud VM can ask a link-local address (`169.254.169.254` on the major providers) for information about itself, including temporary credentials for its role (C16-L05). A **server-side request forgery (SSRF)** bug makes the *application* fetch a URL chosen by an attacker. If the attacker points it at the metadata address and the service answers any plain request, the response contains the role's credentials. Token-based metadata access requires a prior request with a special header, which a typical SSRF bug cannot make, so it blocks the common attack. The setting names differ (AWS calls the stronger mode IMDSv2); check the current documentation for your provider.
- **Over-privilege and metadata combine.** Items 4 and 8 together are the classic chain: SSRF steals the role credentials, and the role can do everything.
- **Public does not always mean wrong.** The menu-image bucket in the lab is `public-read` and is a *deliberate* choice for content meant to be public; the finding is the backup bucket. A good review distinguishes intent from accident, and a better design serves menu images through a CDN or the web tier so that the bucket itself stays private.

### 4.3 Encryption in transit and at rest

**Encryption in transit** protects data on the move with TLS: browser to load balancer, load balancer to service, service to database. Public traffic always uses HTTPS. The internal hop is easy to forget; "it is inside our network" is no protection against a compromised host or a misrouted packet. Many providers offer managed certificates (C16-L12) that renew automatically.

**Encryption at rest** protects stored data (disks, databases, buckets, snapshots, backups) so that stolen media or a leaked copy is unreadable. Most services offer it with a **provider-managed key** (almost free to enable, often on by default; check each service's current defaults) or a **customer-managed key** (you control the key's policy, rotation and who may use it, and each use is logged). Encryption at rest does not stop an authorised-but-compromised application from reading plaintext; it protects against a different threat (lost or copied storage, a mis-shared snapshot) and gives you a revocation lever (disable the key).

### 4.4 Key management and envelope encryption

A **key management service (KMS)** stores master keys in hardware-backed or otherwise protected storage and performs cryptographic operations on request; the master key itself is not exported. Brewbase's application never holds the master key. Each use is authorised by a policy (C16-L16) and logged.

A KMS is built for small inputs, not for gigabytes of dump files: direct encrypt calls accept only a small payload (a few kilobytes on common providers; check the current limit) and sending large data to a remote service would be slow. The standard answer is **envelope encryption**:

1. Ask the KMS for a fresh **data key**. It returns the key in plaintext *and* the same key **wrapped** (encrypted) under the master key.
2. Encrypt the large data locally with the plaintext data key.
3. Store the ciphertext and the wrapped data key together; **discard the plaintext data key**.
4. To decrypt, send the wrapped key to the KMS, which unwraps it if the policy allows; then decrypt locally.

```mermaid
%% C16-D14 Envelope encryption with a key management service
%% Used in: C16-L17. Alt text: A sequence diagram. The application asks the key management service for a data key; the service returns the data key in plaintext and the same key wrapped by a master key that never leaves the service. The application encrypts the backup with the plaintext data key, stores the ciphertext and the wrapped key together, and discards the plaintext key. To decrypt, the application sends the wrapped key to the service, which unwraps it only if the caller is authorised and the call is written to the audit log.
sequenceDiagram
    participant App as Backup job
    participant KMS as Key management service<br/>(master key stays inside)
    participant Store as Object storage
    participant Audit as Audit log
    App->>KMS: 1. GenerateDataKey(master key id)
    KMS->>Audit: record call and caller
    KMS-->>App: 2. data key (plaintext) + data key wrapped by master key
    App->>App: 3. encrypt backup.dump with the plaintext data key
    App->>Store: 4. store backup.dump.enc + wrapped data key
    App->>App: 5. erase the plaintext data key from memory
    Note over App,Store: Later, to restore
    App->>Store: 6. read backup.dump.enc + wrapped data key
    App->>KMS: 7. Decrypt(wrapped data key)
    KMS->>Audit: record call and caller
    KMS-->>App: 8. plaintext data key (only if the policy allows)
    App->>App: 9. decrypt backup.dump.enc, then erase the key
```

*Figure C16-D14. Envelope encryption with a key management service.*

1. The backup job requests a data key under a named master key; the call is authorised and logged.
2. The service returns the data key twice: in plaintext and wrapped by the master key.
3. The job encrypts the dump locally with the plaintext key.
4. The ciphertext and the wrapped key are stored together; the plaintext key is erased.
5. To restore, the wrapped key goes back to the service, which unwraps it only for an authorised caller, again logging the call.
6. The plaintext key then decrypts the dump locally and is erased again.

Alt text: a sequence diagram of envelope encryption. A data key is generated and returned wrapped and unwrapped, the data is encrypted locally, only the wrapped key is stored beside the ciphertext, and decryption needs an authorised, logged call to the key service.

Why this design is good:

- **The master key never leaves the KMS**, so there is little to steal.
- **Each object can have its own data key**, so one leaked data key exposes one object.
- **Rotation is cheap.** Rotating the master key means re-wrapping the small data keys, not re-encrypting terabytes. (Providers offer automatic rotation of the master key with different semantics; check what happens to old versions in your provider.)
- **Revocation is one switch.** Deny or disable the master key and every wrapped data key becomes unusable, which is why a customer-managed key gives you an emergency lever.

### 4.5 Secrets: where credentials live

A **secret** is any value that grants access: a database password, an API token, a private key. The question is where Brewbase keeps them and how the application obtains them.

| Option | Strengths | Weaknesses | Verdict |
|---|---|---|---|
| Hard-coded in source or committed config file | Trivial | Lives forever in Git history, copied to every clone and build; found by scanners | Never |
| Baked into an image | Works at start-up | Anyone who can pull the image can read it; hard to rotate | Never |
| Environment variable set by the platform | Simple; not in the repository | Visible to anyone who can read the process environment or the deployment configuration; shows up in crash dumps and debug output; rotation needs a restart | Acceptable for low-risk values, weak for important ones |
| **Secrets manager or parameter store** | Encrypted at rest with a KMS key; access controlled by policy; every read logged; rotation can be automated; fetched at runtime | Adds a dependency and a call at start-up; needs a policy per workload | Preferred |

Two practical rules follow. **First, the application's identity is the key to the vault:** the workload identity (C16-L16) is allowed to read exactly its own secrets (`secret/inventory-db` for inventory-api), so no credential has to be handed to the program in advance. **Second, a leaked secret is not fixed by deleting it from Git:** the value remains in history and in every clone, so the only fix is to **rotate** it (issue a new one, update consumers, revoke the old).

Provider names (for orientation, verify current names): AWS Secrets Manager and Systems Manager Parameter Store, Azure Key Vault, Google Secret Manager.

### 4.6 Audit logs: control plane and data plane

Two different kinds of log answer two different questions.

- **Control-plane audit logs** record API calls that *manage* resources: who created a VM, changed a firewall rule, attached a policy, disabled a trail, used a key. They are the record of changes to your cloud, and the first thing an investigator opens. Typical content: the time, the calling identity, the source address, the API name, the target resource, the parameters and whether the call succeeded. Names: AWS CloudTrail, Azure Activity Log, Google Cloud Audit Logs (check how each splits management events from data events and which are on by default).
- **Data-plane logs** record access to the *data itself*: object reads from a bucket, database queries, load balancer requests. They are far larger and are often off by default or charged separately, so you turn them on for the sensitive stores.

Control-plane logs are only useful if they are **enabled, centralised, protected from deletion and actually looked at.** A trail that the attacker can switch off tells you nothing; send logs to a separate account or project that production credentials cannot modify, and alert on "audit logging disabled". An investigation walks from a known event outward, for example: "the backup bucket became public at 14:02; which identity called the policy change; from which address; what else did that identity do in the next hour?"

### 4.7 Posture management and scanners (concept)

You cannot review every setting by hand every day. **Cloud security posture management (CSPM)** tools read your configuration through the provider's APIs and compare it with rules ("no bucket is public", "no database port open to the world", "audit logging on"), reporting findings with severities. Providers offer built-in services of this kind, vendors sell commercial ones, and open-source scanners exist (for example Prowler and ScoutSuite for live accounts, Checkov and similar tools for infrastructure-as-code files before deployment; check each project's current status). The idea matters more than the product: **scan the plan before deployment, scan the account continuously after it, and treat a finding like a bug with an owner.** This course returns to scanning in the DevSecOps courses.

### 4.8 Zero Trust, briefly

**Zero Trust** is the principle that being "inside the network" grants nothing: every request is authenticated, authorised against policy using identity and context, and encrypted. In cloud terms this is everything in C16-L16 and this lesson combined: workload identities, narrow policies with conditions, private networks as an additional layer and not the only one, TLS on every hop, and logging of every decision. NIST SP 800-207 defines the architecture formally. Depth is in C21; here, use it as a sanity check: *if an attacker got a foothold on one Brewbase host, what else could they reach, and would anyone know?*

### 4.9 Compliance frameworks

Standards such as ISO/IEC 27001, SOC 2, PCI DSS and the EU's GDPR list expectations about access control, encryption, logging and incident handling. They are **an input to design and evidence of operation, not a substitute for design**: a deployment can satisfy a checklist and still contain an open database port, and a secure deployment still needs evidence to show an auditor. Use the framework to learn what must be controlled, and use the technical controls in this lesson to do it. Which framework applies to Brewbase depends on what it stores (for example, card payments bring PCI DSS into scope; check with the relevant professionals, because this course gives no legal advice).

## 5. Architecture and working principles

### 5.1 The review method

A security review of a deployment is a repeatable walk, not an inspiration. Use the same order every time.

1. **Draw the data flows.** Who talks to whom, on which ports, with what credentials, and where is data stored? A diagram exposes what the files hide (the lab bundle includes one).
2. **Walk each trust boundary,** from the internet inwards: the load balancer, the application tier, the database, storage, the admin path, the pipeline.
3. **For each component ask five questions:** Is it reachable by more than it needs? Is its identity narrow? Is the data encrypted in transit and at rest? Where are its secrets? Would a change to it be logged?
4. **Write each finding** as a row: where, what, severity, fix.
5. **Rank by impact and ease.** Fix the critical items first; schedule the rest with owners.

### 5.2 Mapping the lab bundle to the questions

The lab bundle is a Brewbase production deployment described in six provider-neutral files. The table shows which question each file answers, not the findings themselves (finding them is the lab).

| File | Answers | Look for |
|---|---|---|
| `network.yaml` | Reachability | Sources of `0.0.0.0/0`; which ports; which subnet each tier sits in |
| `storage.yaml` | Reachability and encryption at rest | `access` values; `encryption_at_rest`; what each bucket contains |
| `iam.yaml` | Identity | Wildcard actions and resources; credential type and age |
| `compute.yaml` | Platform hardening | Metadata service version and token requirement; SSH settings |
| `load_balancer.yaml` | Encryption in transit | HTTP listeners, redirects, the backend hop |
| `logging.yaml` | Detection | Whether the audit trail is on; retention |
| `app.env` | Secrets | Anything that looks like a credential in a committed file |

Before opening the files, read `architecture.md`: it shows a long-lived key from CI to the application and a nightly `pg_dump` uploaded to a bucket, which already hint at two findings.

### 5.3 Envelope encryption on a laptop

You will use `openssl enc` to perform exactly the steps in Figure C16-D14, with a file standing in for the KMS master key. The mapping:

| In the cloud | In the lab |
|---|---|
| Master key inside the KMS | `kms/master.key` (a file; in real life it never leaves the service) |
| `GenerateDataKey` | `openssl rand -hex 32 > data.key` |
| Encrypt data with the data key | `openssl enc -aes-256-cbc -pbkdf2 ... -pass file:data.key` |
| Wrap the data key | The same command with `-pass file:kms/master.key`, output `data.key.enc` |
| Discard the plaintext data key | `rm data.key` |
| `Decrypt` the wrapped key | `openssl enc -d ... -pass file:kms/master.key` |

**An honest note on the model.** `openssl enc` with a password file derives a key from the file contents (here with PBKDF2) and uses AES-256 in CBC mode, which gives confidentiality but **no integrity check**: if someone alters the ciphertext, decryption may succeed with garbage or fail with a padding error, but it will not reliably tell you the data was tampered with. Real KMS-backed designs use authenticated encryption (for example AES-GCM) for both the data and the key wrapping, usually through a library. The lab uses `openssl enc` only because it is available everywhere and makes the *structure* of envelope encryption visible. Do not copy this recipe into production.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The public snapshot.** A team shares a database snapshot with a contractor by marking it public "for an hour". It is forgotten. The snapshot is unencrypted, so anyone can copy and read it. Controls that would have caught it: a guardrail forbidding public snapshots, encryption with a customer-managed key (a copy without access to the key is useless), and a CSPM rule that alerts within minutes.

**The SSRF that read the role.** An image-resizing endpoint accepts a URL and fetches it. A tester supplies the metadata address and receives temporary credentials in the response. With metadata v1 and a wildcard role, that tester owns the account; with token-required metadata and a role limited to the image bucket, the same bug exposes almost nothing. Two controls, each worth having alone, together turn a critical issue into a minor one.

**The audit trail that was off.** After unexplained deletions, the team finds that the control-plane trail was disabled "to save cost" and the only evidence is application logs that the attacker also cleared. Re-enabling the trail helps from today on, but the investigation cannot answer who did it. The cost of the trail is a few storage fees; the cost of not having it was the whole incident report.

**The environment variable in the crash report.** A service prints its environment on start-up when debug mode is enabled, and the log aggregation system stores it for a year. Every engineer with log access can now read the database password. A secrets manager with per-read logging, plus a rule that debug output never includes the environment, would have prevented both the exposure and the argument about who saw it.

## 7. Technical demonstration

All commands are for Linux, macOS or Windows Git Bash with OpenSSL 3.x and Python 3. Outputs shown come from running the lab files on Windows Git Bash with OpenSSL 3.5.9; sizes and random values will differ on your machine. Use `PYTHON=python` where `python3` is not your interpreter.

### 7.1 Search a bundle for the usual suspects

After `bash setup.sh` the bundle is in `~/c16-lab17/bundle`. A reviewer's first pass is a search, not a read:

```bash
cd ~/c16-lab17/bundle
grep -n "0.0.0.0/0" network.yaml
grep -n "public-read\|encryption_at_rest: none" storage.yaml
grep -n -i "password\|secret\|key" app.env
grep -n 'actions: \["\*"\]' iam.yaml
```

Each command prints the lines that match; for example the first one lists the two firewall rules that accept traffic from anywhere. Searches find candidates; reading the surrounding lines decides which are findings (port 443 open to the world on a load balancer is normal; port 5432 on a database is not).

### 7.2 Make a data key and a master key

```bash
cd ~/c16-lab17
mkdir -p kms
openssl rand -hex 32 > kms/master.key     # stands in for the KMS master key
openssl rand -hex 32 > data.key           # one data key for this backup
wc -c kms/master.key
```

```text
65 kms/master.key
```

`openssl rand -hex 32` prints 32 random bytes as 64 hexadecimal characters plus a newline (65 bytes; some platforms count 66 when the file has carriage-return line endings, as Windows Git Bash may). Real data keys come from the KMS or a cryptographic library, never from a hand-typed string.

### 7.3 Encrypt the backup and wrap the data key

```bash
openssl enc -aes-256-cbc -pbkdf2 -in backup.dump -out backup.dump.enc -pass file:data.key
openssl enc -aes-256-cbc -pbkdf2 -in data.key -out data.key.enc -pass file:kms/master.key
rm data.key
ls -l backup.dump.enc data.key.enc
```

```text
-rw-r--r-- 1 you you 13456 Nov 13 13:23 backup.dump.enc
-rw-r--r--  1 you you    96 Nov 13 13:23 data.key.enc
```

Flags: `enc -aes-256-cbc` selects the cipher (see the honest note in section 5.3); `-pbkdf2` derives the actual key from the password file with PBKDF2 (without it OpenSSL 3 warns about a deprecated derivation); `-pass file:PATH` reads the password from a file so that it does not appear in the process list; `-in` and `-out` name the input and output. The ciphertext starts with the bytes `Salted__` (OpenSSL's header followed by a random salt), which you can see with `head -c 16 backup.dump.enc | xxd`. The ciphertext is a little bigger than the original (13,431 bytes to 13,456) because of the header and padding.

At this point, **the only things on disk are the ciphertext and the wrapped data key**. To read the backup you need `kms/master.key`; in a real system that means an authorised, logged call to the KMS.

### 7.4 Restore, and prove it matches

```bash
cp backup.dump orig.dump                       # keep a copy to compare (lab: the solution script removes backup.dump)
openssl enc -d -aes-256-cbc -pbkdf2 -in data.key.enc -out data.key -pass file:kms/master.key
openssl enc -d -aes-256-cbc -pbkdf2 -in backup.dump.enc -out restored.dump -pass file:data.key
cmp orig.dump restored.dump && echo SAME
```

```text
SAME
```

`-d` decrypts; `cmp` compares byte by byte and prints nothing when the files are identical (the `&& echo` supplies the message). The lab's check does the same with a SHA-256 hash recorded at set-up.

### 7.5 What a wrong key looks like

```bash
echo wrongkey > bad.key
openssl enc -d -aes-256-cbc -pbkdf2 -in backup.dump.enc -out /dev/null -pass file:bad.key
```

```text
error:1C800064:Provider routines:ossl_cipher_unpadblock:bad decrypt:...
```

`bad decrypt` is the usual symptom of a wrong key or a damaged file. It is not guaranteed: with CBC and no integrity check, a wrong key will sometimes decrypt to garbage without an error, which is another reason real systems use authenticated encryption.

### 7.6 Common errors in this demonstration

| Symptom | Cause | Fix |
|---|---|---|
| `WARNING: deprecated key derivation used` | `-pbkdf2` omitted | Add `-pbkdf2` to both the encrypt and the decrypt command (they must match) |
| `bad decrypt` on the restore | Wrong key file, or encrypt and decrypt used different options | Check you unwrapped `data.key` from `data.key.enc` with `kms/master.key`; keep the same flags |
| `Can't open ...: No such file or directory` | You removed the plaintext data key before the restore step | Recreate it by unwrapping `data.key.enc`; that is exactly what envelope decryption does |
| Hash mismatch after restore (Windows) | A tool converted line endings | Compare with `cmp`, and avoid opening or saving binary files in a text editor |

## 8. Hands-on lab

**Lab C16-LAB17: Security review of a Brewbase deployment bundle** (about 90 minutes, `full` automation: runs offline with Bash, Python 3 and OpenSSL).

1. `bash setup.sh` creates `~/c16-lab17` with the bundle (six configuration files, `app.env` and `architecture.md`) and a sample `backup.dump`.
2. Review the bundle with the method of section 5.1. Write `findings.csv` with the header `file,weakness,severity,fix` and one row per weakness. For `weakness`, use exactly one of these labels so the check can score you: `public-bucket`, `unencrypted-backup`, `leaked-secret`, `open-db-port`, `open-admin-port`, `over-privileged-role`, `stale-access-key`, `metadata-v1`, `logging-disabled`, `no-tls`. `severity` is `critical`, `high`, `medium` or `low`; `fix` is a sentence with the concrete change.
3. Protect `backup.dump` with envelope encryption as in section 7, leaving only `backup.dump.enc`, `data.key.enc` and `kms/master.key`.
4. Restore it to a different filename and confirm it matches the original.
5. `bash check.sh` fails at the start and passes at the end (at least eight of ten weaknesses correct and the encryption verified). `bash cleanup.sh` removes everything.

Full steps, expected output and cleanup are in `labs/LAB17_Security_Review_Of_A_Brewbase_Deployment_Bundle/README.md`. The "secrets" in the bundle are made-up values created for this course; no real credential is involved.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Deleting a leaked secret from Git and calling it fixed | The value stays in history and clones | Rotate the secret; revoke the old value; then clean history if required |
| "It is in a private subnet, so no firewall rule is needed" | Network position is mistaken for access control | Keep both: private placement and narrow rules, plus authentication |
| Encrypting and storing the data key next to the master key | The key to the key is reachable by the same thief | The master key must live apart, inside a KMS, with its own policy and logging |
| Keeping the plaintext data key "just in case" | Convenience | Erase it; recover it by unwrapping when needed |
| Turning off logging to save money | Audit logs look like pure cost | Send them to cheap storage with retention rules; the cost is small compared with an unprovable incident |
| Assuming "encrypted at rest" means "safe" | It protects against lost media, not a compromised application | Combine with access control, least privilege and monitoring |
| Treating the provider's default as a guarantee | Defaults change and differ by service | Check current defaults and enforce your required state with policy |
| Fixing the findings once and never scanning again | Drift returns with the next change | Scan plans before deployment and the account continuously |
| Copying the lab's `openssl enc` recipe to production | It is a teaching model | Use the KMS and an authenticated-encryption library |

## 10. Best practices

- **Private by default.** Buckets, databases, snapshots and queues start private; public exposure is an explicit, reviewed exception.
- **Narrow ports and sources.** No admin ports open to the internet; databases reachable only from the application tier.
- **One identity per workload, least privilege,** and no long-lived keys where federation or workload identity can replace them.
- **Secrets live in a secrets manager** and are fetched at runtime under the workload's identity; rotate regularly and after any suspected exposure.
- **Encrypt in transit everywhere,** including the internal hop, and at rest with managed or customer-managed keys; use envelope encryption for bulk data.
- **Enforce metadata token access** and cap its reach so SSRF cannot read role credentials.
- **Audit logging on, centralised and protected,** with an alert when it is disabled; enable data-plane logs for the sensitive stores.
- **Scan continuously,** treat findings as tickets with owners and deadlines, and re-run the review after major changes.
- **Use compliance frameworks to learn what to control,** not as a replacement for looking at the configuration.
- **Test recovery of encrypted data** (including restoring the key path) before you need it in an emergency.

## 11. Knowledge check

Answers are in `exercises/L17_answers.md`.

1. **Multiple choice.** Which combination turns a small SSRF bug into a full account compromise? (a) Metadata v2-only and a narrow role. (b) Metadata v1 and a role with a wildcard policy. (c) TLS 1.2 and a managed certificate. (d) A private subnet and a closed database port.
2. **Multiple choice.** In envelope encryption, what is stored next to the ciphertext? (a) The plaintext data key. (b) The master key. (c) The data key wrapped by the master key. (d) A hash of the master key.
3. **Conceptual.** Why is rotating a master key cheap under envelope encryption but expensive if the master key encrypted all data directly?
4. **Scenario.** A review finds the backup bucket is `public-read`, unencrypted, and has no data-plane logging. Rank those three issues by impact, justify, and give a fix for each.
5. **Scenario.** A developer committed `DB_PASSWORD=...` to the repository, then removed it in the next commit. The developer says it is fixed. Respond, with the exact steps you would take.
6. **Practical.** Write the two `openssl` commands that (a) encrypt `report.csv` with a data key in `data.key` and (b) wrap that data key with `master.key`. State where each key file must live in a real design.
7. **Conceptual.** What is the difference between control-plane and data-plane audit logs? Give one example question each can answer.
8. **Scenario.** A compliance checklist is green, yet the database port is open to the internet. Explain how both can be true and what you would change in the process.

## 12. Practical assignment

**Assignment: review a second Brewbase design and close the gaps.**

1. Write `review.md` for the Brewbase *staging* environment, which you describe yourself in a one-page diagram and a short list of settings (network rules, buckets, identities, secrets, logging, TLS). Introduce **six** deliberate weaknesses drawn from the catalogue (you must not repeat the lab's exact files).
2. Add a findings table (`where, weakness, impact, severity, fix, owner`) ranked by severity, then a corrected version of the settings.
3. Write `envelope.sh`, a Bash script that envelope-encrypts a file given on the command line and a matching `decrypt.sh`, using the pattern from section 7; the scripts must leave no plaintext data key on disk.
4. Prove it with a test: encrypt a generated file, decrypt it to another name, compare hashes.

**Acceptance criteria (testable):**

- `review.md` contains at least six distinct weaknesses from the catalogue, each with impact and severity, ranked.
- Each weakness has a concrete fix (a setting or a policy change, not "be careful").
- `envelope.sh` and `decrypt.sh` run with `set -euo pipefail`, take file arguments, and `ls` after a run shows no plaintext key file.
- The comparison shows identical SHA-256 hashes for the original and restored file.
- No real secrets appear; sample values are obviously fake.

Hints are in `exercises/L17_hints.md`; the reference solution is in `exercises/L17_solution.md`.

## 13. Lesson summary

- Most serious cloud incidents come from misconfiguration: reachability, blast radius and missing visibility.
- Ten patterns recur: public buckets, leaked secrets, open database ports, over-privileged roles, open admin ports, unencrypted backups, stale long-lived keys, metadata v1, disabled logging and missing TLS.
- Encrypt in transit (TLS, including the internal hop) and at rest (managed or customer-managed keys).
- Envelope encryption keeps a master key inside the KMS, encrypts data locally with a data key, and stores only the wrapped data key beside the ciphertext; rotation and revocation then touch only small keys.
- Secrets belong in a secrets manager read under the workload's identity; a leaked secret must be rotated, not just deleted.
- Control-plane audit logs record changes to your cloud; they must be enabled, protected and watched. Data-plane logs record data access and are enabled for sensitive stores.
- CSPM and scanners detect drift; Zero Trust and compliance frameworks guide design but do not replace configuration review.
- The lab's `openssl enc` model shows the structure of envelope encryption; production uses a KMS and authenticated encryption.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the security pillar covers data protection, detection and incident response.
- [NIST SP 800-207: Zero Trust Architecture](https://csrc.nist.gov/pubs/sp/800/207/final) (NIST): the formal definition behind section 4.8.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): security foundations and reference architectures.
