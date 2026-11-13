---
id: C16-L13
course: C16
module: C16-M4
title: Block, file and object storage
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C16-L05]
environment: local-containers
cost: "Free"
tools: ["Python 3.9+ with venv and internet access once for pip (moto and boto3 are installed into a private virtual environment)", "AWS CLI v2 (optional; boto3 helper provided)", "curl"]
diagrams: [C16-D11]
labs: [C16-LAB13]
deprecations: [DEP-55]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Block, file and object storage

## 1. Lesson introduction

Brewbase has four kinds of data and they do not belong in the same place. The database files must be read and written in small pieces, thousands of times a second. The menu photos are uploaded once and downloaded millions of times. The application logs grow forever and are read rarely. The nightly database backups must survive almost anything, including the loss of the machine that made them.

A beginner often puts all four on the VM's disk, because that is where files live on a laptop. In the cloud that choice causes real problems: the disk is attached to one VM in one zone, grows only by manual resizing, costs the most per gigabyte, and disappears with the VM if you are careless. Clouds offer three different kinds of storage, each built for a different access pattern, and choosing among them is one of the most frequent architecture decisions you will make.

In this lesson you learn the three kinds (**block**, **file** and **object**), what each is good and bad at, and the vocabulary that sales pages blur: IOPS and throughput, durability and availability, storage classes, versioning, immutability, encryption at rest and presigned URLs. You then work with an S3-style object store on your own machine: create a bucket, turn on versioning, ruin an image by overwriting it, get the old one back, set an expiry rule, and create a download link that stops working by itself.

**The problem this lesson solves:** you need to decide where each Brewbase data type lives, what that choice costs and protects against, and how to use the object-storage API that almost every cloud and many other products copy.

## 2. Prerequisites

- C16-L05 completed: you know VM boot disks, data disks and ephemeral instance storage.
- Comfortable use of a Linux shell and `curl`. Python is used behind the scenes by the lab scripts; you do not need to write Python.
- Basic idea of an HTTP request (C04): method, URL, status code.

**Self-check.** Try these before reading on.

1. A VM is terminated. What usually happens to data on its **ephemeral** instance store, and to a data volume that was not marked "delete on termination"? (Answer: the ephemeral data is gone; the separate volume normally remains until you delete it.)
2. What status code means "you are not allowed to do that" and what code means "this thing does not exist"? (Answer: 403 and 404.)
3. If you copy a 1 GB file to a stranger's server and delete your copy, who has "backed it up"? (Answer: nobody has a backup you control; a backup needs a second copy that you can restore, in a separate failure domain.)

## 3. Learning objectives

After this lesson you will be able to:

1. Compare block, file and object storage by access pattern, latency, sharing and cost.
2. Explain the difference between durability and availability and interpret an "eleven nines" claim.
3. Configure versioning, lifecycle expiry and time-limited (presigned) access on an S3-compatible store.
4. Choose storage for each Brewbase data type (database files, menu images, logs, backups).

**How you will know:** you restore an overwritten object from a previous version, show a presigned link working and then refused, and fill in a table that assigns each Brewbase data type a storage type, a class, a protection and a rough monthly cost, with reasons.

## 4. Conceptual explanation

### 4.1 Three ways to store data

**Block storage** presents a raw disk (a "volume") to one VM. The VM formats it with a file system (ext4, XFS) and uses it like a local disk: small reads and writes at arbitrary positions. It has the lowest latency of the three and is what databases and boot disks need. It is network-attached behind the scenes, but it behaves like a local drive. Typically it is tied to one availability zone and attached to one VM at a time (some providers offer multi-attach for special cases). You pay for the **provisioned size** whether or not it is full, and often for provisioned performance too.

**File storage** presents a shared folder over a network file protocol: NFS (common on Linux) or SMB (common on Windows). Many VMs can mount the same share at once and see the same files, with directory structure and file permissions. It is what you reach for when several machines must read and write the same files through ordinary file paths and the application cannot be changed (a legacy upload folder, a shared content directory, home directories). It is slower and costlier than object storage per gigabyte and has more moving parts (mount targets, permissions, throughput modes).

**Object storage** presents a **bucket** that holds **objects**. An object is a whole blob of bytes, a **key** (its name, such as `menu/latte.jpg`) and **metadata**. You access it over HTTPS with simple verbs: put, get, delete, list. There are no real directories (a "folder" is just a shared key prefix), no in-place editing (you replace the whole object), and no file system semantics (no locking, no append to the middle). In exchange you get nearly unlimited size, the lowest price per gigabyte, very high durability, access from anywhere with an HTTP client, and rich built-in features: versioning, lifecycle rules, encryption, access policies and signed links. The API that Amazon S3 introduced has become a de facto standard: many other clouds and products implement an S3-compatible API, so the same client code and tools work against them (with differences in which features are supported).

Diagram C16-D11 sets the three side by side.

```mermaid
%% C16-D11 Block file and object storage compared
%% Used in: C16-L13. Alt text: Three storage types shown side by side with the Brewbase data each one holds. Block storage is a disk attached to one VM and holds PostgreSQL files; file storage is a shared network folder mounted by several VMs; object storage is a bucket of whole objects reached over HTTP and holds menu images, logs and backups.
flowchart LR
    subgraph BLK["Block storage (volume)"]
        B1["Looks like a raw disk to one VM<br/>read and write small pieces<br/>lowest latency, billed by size and IOPS"]
        B2["Brewbase: PostgreSQL data files,<br/>VM boot disk"]
        B1 --> B2
    end
    subgraph FIL["File storage (NFS or SMB share)"]
        F1["Folders and files shared by many VMs<br/>POSIX or Windows permissions<br/>billed by size or throughput"]
        F2["Brewbase: shared upload folder<br/>for legacy tools, only if needed"]
        F1 --> F2
    end
    subgraph OBJ["Object storage (bucket)"]
        O1["Whole objects with a key and metadata<br/>reached over HTTPS and the S3 API<br/>replace, do not edit; cheapest per GB"]
        O2["Brewbase: menu images, log archives,<br/>database backups, static site files"]
        O1 --> O2
    end
    VM1["VM A"] -->|"attached to one VM<br/>(one zone)"| BLK
    VM1 -->|"mount over the network"| FIL
    VM2["VM B"] -->|"mount over the network"| FIL
    APP["Any client or service"] -->|"HTTPS: PUT, GET, DELETE"| OBJ
```

*Figure 11. Block, file and object storage compared (C16-D11). Block is a disk for one VM; file is a shared folder for many; object is a bucket of whole objects reached over HTTPS.*

How to read it:

1. Block storage (left) belongs to one VM and holds data that needs many small, fast reads and writes: Brewbase's PostgreSQL files and the VM's boot disk.
2. File storage (middle) is mounted over the network by several VMs at once; it is for shared folders that applications access by path.
3. Object storage (right) is reached by any client over HTTPS; it holds whole files that are written once and read many times: menu images, log archives, backups and static site files.
4. The arrows show the attachment model: block is attached to one VM, file is mounted by many, object is called by anyone with permission.

**Alt text:** Three storage types shown side by side with the Brewbase data each one holds. Block storage is a disk attached to one VM and holds PostgreSQL files; file storage is a shared network folder mounted by several VMs; object storage is a bucket of whole objects reached over HTTP and holds menu images, logs and backups.

### 4.2 The comparison table

| | Block | File | Object |
|---|---|---|---|
| Access | Raw disk, small reads and writes anywhere | Paths, files, directories, locks | Whole objects by key over HTTPS |
| Typical latency | Lowest (sub-millisecond to a few ms) | Low to moderate | Highest per request (tens of ms), but very high total throughput |
| Sharing | One VM at a time (usually) | Many VMs at once | Any client with permission |
| Scope | One zone (usually) | Region or zone, by service | Region (or wider, by option) |
| Edit in place | Yes | Yes | No: replace the whole object |
| Growth | Provision a size, resize by hand | Elastic or provisioned | Unlimited, pay for what you store |
| Cost per GB | Highest | Middle to high | Lowest |
| Typical Brewbase use | PostgreSQL data, boot disks | A shared upload folder, only if needed | Menu images, logs, backups, static site |

The latency and cost words are relative and provider-dependent; check each provider's current documentation and pricing page for numbers.

### 4.3 IOPS, throughput and snapshots (block storage vocabulary)

Two numbers describe block performance. **IOPS** (input/output operations per second) counts operations, which matters for small random reads and writes such as database page access. **Throughput** (MB/s or MiB/s) counts bytes, which matters for large sequential reads and writes such as backups. The relationship is roughly throughput = IOPS x I/O size: 3,000 operations per second of 16 KiB each is about 47 MiB/s, so a volume can hit its IOPS limit or its throughput limit first depending on the I/O size. Volume types differ in how they price these. For example, at the time of writing a general-purpose SSD type on AWS (gp3) starts with a baseline of 3,000 IOPS and 125 MiB/s that you can raise for extra money; other providers have comparable tiers. Verify current numbers before relying on them.

A **snapshot** is a point-in-time copy of a volume. Providers usually store snapshots in their object storage and make later snapshots **incremental** (only changed blocks), so frequent snapshots are cheaper than full copies. A snapshot is a crash-consistent copy unless you quiesce the application first, so for a database you also want the database's own backup method (C16-L14 and C16-L22). Snapshots can be copied to another zone or region, which is how a block volume is protected against the loss of its zone.

### 4.4 Durability is not availability

These two words are used loosely and they measure different things.

**Durability** is the probability that your data is **not lost or silently corrupted** over time. It is a statement about the storage system's design: how many copies, in how many places, and how failures are repaired. Object stores commonly advertise "eleven nines" (99.999999999 percent) of annual object durability. Interpret it carefully. 99.999999999 percent is a loss probability of 10^-11 per object per year. If you store 10 million objects, the expected number of objects lost per year is 10,000,000 x 10^-11 = 0.0001, which is one object about every 10,000 years. That is an engineering target for failure of the **storage hardware and software**, produced by redundancy across devices and facilities. It says nothing about:

- you deleting or overwriting the object (that is not loss from the system's point of view),
- an attacker or a buggy script with your credentials deleting everything,
- an account closed, locked or compromised,
- a regional disaster, if the data is stored only in one region,
- corruption introduced before upload.

**Availability** is the fraction of time you can **access** the data. A service with 99.99 percent availability is unavailable for up to 0.0001 x 365 x 24 x 60 = 52.56 minutes per year (and 99.9 percent allows 525.6 minutes, about 8.76 hours). Data can be perfectly durable and temporarily unreachable, for example during a regional service disruption. Providers publish availability targets or service-level agreements (SLAs) separately from durability, and they differ by storage class and redundancy option, so read the current terms. An SLA is also a financial promise (service credits), not a guarantee that no outage happens.

The practical consequence: durability protects against the provider losing your bytes; **versioning, immutability, separate-account backups and cross-region copies** protect against everything else, and those are your job.

### 4.5 Replication: zones and regions

Most object-storage options keep copies across **multiple availability zones** in one region by default (some cheaper tiers keep them in one zone only, so check). Surviving the loss of a whole region requires **cross-region replication** (or a second copy that you write there), which costs storage in the second region plus transfer charges. For block volumes the default is a single zone; protection comes from snapshots and from application-level replication (for example the database replica in C16-L14). Shared file storage is offered in zonal and multi-zone variants. The architecture rule from C16-L03 applies: decide which failure you are protecting against and pay only for that.

## 5. Architecture and working principles

### 5.1 How an object store organises data

A bucket is a named container in one region. Inside it, each object has a unique **key**, such as `menu/2026/latte.jpg`. The namespace is flat: the slashes are only characters, and "folders" in a console are a display convenience built on **prefixes**. `list` with a prefix returns keys that start with it. Consequences: renaming a "folder" means copying and deleting every object under the prefix, and there is no cheap "move".

Objects are written whole. To change one byte you upload a new object with the same key. Large uploads are split into parts (**multipart upload**), which also lets you resume and parallelise. Reads can fetch ranges of an object. Modern S3-style services return the latest data after a successful write (strong read-after-write consistency); older tutorials describe an "eventual consistency" model that no longer applies to the main services, but an S3-compatible product might behave differently, so check its documentation.

### 5.2 Versioning and delete markers

With **versioning** enabled, each overwrite creates a new version with its own **version ID**, and the old version is kept. A normal delete does not remove anything: it adds a **delete marker** as the newest version, and a plain read then returns "not found". The old versions are still there, and removing the delete marker (or reading a specific version ID) brings the data back. Only a delete that names a version ID removes that version for good.

```text
key latte.jpg:   v1 (original)  ->  v2 (wrong photo)  ->  [delete marker]
plain GET         returns v1        returns v2             404 (hidden by the marker)
GET versionId=v1  returns v1        returns v1             returns v1
```

**Restoring** an old version is a copy of that version over the key: a new current version with the old content. The mistake (v2) stays in history until a lifecycle rule or an explicit delete removes it. Versioning is the cheapest protection against overwrites and accidental deletes, and its cost is that every version is stored and billed: overwriting a 300 KB image four times keeps five copies (1,000 such images x 300 KB x 5 = 1.5 GB instead of 0.3 GB). Pair it with a lifecycle rule that expires old versions.

On most providers, once versioning is on you can suspend it but not return to "never versioned".

### 5.3 Lifecycle rules and storage classes

A **lifecycle rule** says "for objects matching this prefix or tag, after N days do X". Typical actions: delete (expire) the current version, delete **noncurrent** versions after N days, abort stale multipart uploads, and **transition** objects to a cheaper storage class. Providers evaluate rules in the background, commonly about once a day, so expiry is not exact to the second; the mock in the lab stores the rule but does not delete anything.

**Storage classes** (called tiers on some providers) trade price against access: a frequent-access class costs more per GB and nothing to read; infrequent-access and archive classes cost less per GB but charge a **retrieval fee**, may add a **minimum storage duration** (deleting early still bills the minimum) and archive classes may take minutes to hours to restore. Names and numbers differ per provider; check the current pricing page. The mistake to avoid: putting hot data in an archive class and paying more in retrievals than you saved.

### 5.4 Immutability: object lock

**Object lock** (called immutability policies or retention locks on some providers) makes a version unmodifiable and undeletable for a retention period, even by an administrator in "compliance" style modes. It is the defence against ransomware and against a compromised or careless account deleting backups, and it is often required for regulated records. It must be enabled deliberately (often only at bucket creation) and is hard to undo by design, so practise on test buckets. Governance-style modes allow privileged users with a special permission to override; compliance-style modes do not. Check the exact semantics per provider.

### 5.5 Encryption at rest and keys

Providers encrypt stored data on disk. The questions you control: **who holds the key**. With **provider-managed keys** the service creates and rotates keys for you; it is the simplest and is on by default for many services. With **customer-managed keys** you create a key in the provider's key management service (KMS, covered in C16-L16) and the service uses it: you control who can use it, can disable it, and get an audit trail, at some cost and complexity. Disabling or deleting a customer-managed key makes the data unreadable, which is a protection and a risk. Encryption at rest does not stop an authorised user or application from reading the data; it protects against stolen disks and lets you separate duties. Encryption in transit (TLS) is separate.

### 5.6 Presigned URLs: temporary access without sharing credentials

Suppose a barista app must let a customer download a receipt PDF stored in a private bucket. You do not want to make the bucket public or hand out credentials. A **presigned URL** is an ordinary object URL with extra query parameters that include the signer's identity, the time of signing, a **lifetime in seconds** and a cryptographic **signature** computed over the request with the signer's secret key. The service recomputes the signature and, if it matches and the lifetime has not passed, serves the request.

```text
https://ENDPOINT/menu-images/latte.txt
  ?X-Amz-Algorithm=AWS4-HMAC-SHA256
  &X-Amz-Credential=ACCESSKEY/20261113/eu-west-1/s3/aws4_request
  &X-Amz-Date=20261113T100000Z
  &X-Amz-Expires=300
  &X-Amz-SignedHeaders=host
  &X-Amz-Signature=...
```

Properties to remember: anyone holding the URL can use it until it expires (it is a bearer token); the permissions are those of the signer at the time of use, so a revoked signer's links stop working; the lifetime has a provider maximum (for AWS signature version 4 it is 7 days, 604,800 seconds, and it is shorter if the signer uses temporary credentials; check current documentation); and the service compares the signing time with **its own clock**, so a client with a wrong clock produces signatures the server rejects as "not yet valid" or "expired" (C16-L15 uses this). Keep lifetimes as short as the use case allows.

### 5.7 Why public buckets are dangerous

A public bucket lets anyone on the internet list or read objects with no signature. Many data leaks in the real world are a public bucket nobody noticed. Providers now block public access by default on new buckets (AWS, for example, enabled its block-public-access setting by default for new buckets in 2023) and offer account-level guards; check the current defaults for your provider and keep them on. Public static website hosting should go through a CDN with a restricted origin (C16-L10 and C16-L16), not through an open bucket.

### 5.8 Data transfer, request and retrieval charges

Storage cost has more parts than GB-months: **requests** (PUT, GET, LIST, billed per thousand), **retrieval** for colder classes, **replication** transfer, and **egress** (data leaving the provider or crossing regions). Ingress is usually free; egress is the line that surprises. Example method with illustrative prices only: serving 1 million downloads of a 200 kB image is 1,000,000 x 200 kB = 200 GB; at an example egress price of USD 0.09 per GB that is 200 x 0.09 = USD 18. A CDN (C16-L10) in front reduces the number of times the origin must serve the file. The price you use must come from the provider's pricing page on the day, with the date written down (C16-L24 and C27).

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**The database on a shared folder.** A team put PostgreSQL's data directory on a network file share so "any VM can use it". Latency and locking behaviour made the database slow and, after a network glitch, corrupt. Block storage per database VM, plus streaming replication, was the correct design (C16-L14).

**The leaky image bucket.** A marketing campaign needed images public, so someone made the whole bucket publicly listable. Months later an internal export file landed in the same bucket. A separate public bucket behind a CDN for marketing assets, and private buckets for everything else, with account-level public-access blocking, would have prevented it.

**The overwrite that nobody noticed.** A script uploaded a new menu image with the old name and no versioning was on. The previous image was lost and had to be recreated from a designer's laptop. With versioning on and a 30-day noncurrent-version rule, the restore takes one copy command.

**The backup in the same account.** Nightly backups went to a bucket in the production account. An attacker with production credentials deleted the database and the backups together. Copying backups to a separate account with object lock turned the same attack into an inconvenience.

**The archive that cost more.** Logs were moved to an archive class after one day. An analyst then queried them weekly, and retrieval fees plus early-deletion minimums exceeded what the cheaper class had saved. The fix was a lifecycle that kept 30 days in the frequent class and archived afterwards.

## 7. Technical demonstration

Commands run in a Linux shell against the lab's local S3 API at `http://127.0.0.1:5056` (see LAB13 for how it starts). With the AWS CLI installed they are `aws s3api ...`; the lab also provides a boto3 helper so the CLI is optional. The sample outputs show the shape of the answers and are written to match the API's documented behaviour; the AWS CLI commands themselves were not run by the authors (the CLI was not installed), while the same operations were run through boto3 and checked by `check.sh`.

### 7.1 Prepare the client

```bash
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=eu-west-1
aws configure set default.s3.signature_version s3v4
S3="aws --endpoint-url http://127.0.0.1:5056"
```

The two `test` values are dummy credentials the mock ignores. `--endpoint-url` redirects the CLI from the real provider to the local server: this is exactly what "S3-compatible" means in practice. The signature setting makes presigned URLs use Signature Version 4, which carries an expiry that the lab's gateway can enforce.

### 7.2 Bucket, versioning, overwrite

```bash
$S3 s3api create-bucket --bucket menu-images --create-bucket-configuration LocationConstraint=eu-west-1
$S3 s3api put-bucket-versioning --bucket menu-images --versioning-configuration Status=Enabled
echo "latte image v1 (the original photo)" > latte.txt
$S3 s3api put-object --bucket menu-images --key latte.txt --body latte.txt
echo "latte image v2 (the wrong photo)" > latte.txt
$S3 s3api put-object --bucket menu-images --key latte.txt --body latte.txt
$S3 s3api list-object-versions --bucket menu-images --prefix latte.txt --query 'Versions[].[VersionId,IsLatest]' --output text
```

```text
9d1f...b2    True
7c0a...e1    False
```

Each `put-object` prints an `ETag` and, with versioning enabled, a `VersionId`. The listing shows two versions; the one marked latest is the wrong photo. Write down the older version ID (the one with `False`).

### 7.3 Restore the old version

```bash
$S3 s3api copy-object --bucket menu-images --key latte.txt --copy-source "menu-images/latte.txt?versionId=7c0a...e1"
$S3 s3api get-object --bucket menu-images --key latte.txt out.txt && cat out.txt
```

```text
latte image v1 (the original photo)
```

A third version now exists. Run `list-object-versions` again to see three versions, with the restored copy newest. The wrong photo is still in history.

### 7.4 Lifecycle rule

```bash
echo '{"Rules":[{"ID":"expire-tmp","Status":"Enabled","Filter":{"Prefix":"tmp/"},"Expiration":{"Days":7}}]}' > lifecycle.json
$S3 s3api put-bucket-lifecycle-configuration --bucket menu-images --lifecycle-configuration file://lifecycle.json
$S3 s3api get-bucket-lifecycle-configuration --bucket menu-images
```

The rule says: objects whose key starts with `tmp/` expire seven days after creation. In a real service the object disappears after roughly that time (evaluated in the background). The local mock records the rule only; the point here is the configuration, which is what you will review in real accounts.

### 7.5 Presigned URL that expires

```bash
URL=$($S3 s3 presign s3://menu-images/latte.txt --expires-in 5)
echo "$URL"
curl -s "$URL"; echo
sleep 6
curl -s "$URL"
```

```text
http://127.0.0.1:5056/menu-images/latte.txt?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=test%2F...&X-Amz-Date=...&X-Amz-Expires=5&X-Amz-SignedHeaders=host&X-Amz-Signature=...
latte image v1 (the original photo)
<?xml version="1.0" encoding="UTF-8"?><Error><Code>AccessDenied</Code><Message>Request has expired</Message></Error>
```

The first request, inside five seconds, returns the object without any credentials in the `curl` command. After six seconds the same URL returns HTTP 403 with "Request has expired". The mock does not check signatures (a real service does); the gateway in the lab adds the expiry check, because the point of the exercise is the lifetime.

### 7.6 Choosing storage for each Brewbase data type

| Data | Storage type | Class and protection | Why | Rough size and cost (illustrative) |
|---|---|---|---|---|
| PostgreSQL data files | Block volume on the database VM (or the managed database's own storage) | Snapshots plus replication (C16-L14) | Small random reads and writes, low latency | 100 GB at a placeholder USD 0.08 per GB-month = USD 8.00 |
| Menu images | Object bucket, private, behind a CDN | Frequent-access class, versioning on, 30-day noncurrent expiry | Read often, replaced rarely, big | 50 GB at USD 0.023 = USD 1.15 |
| Application logs | Object bucket (shipped by an agent) | Frequent for 30 days, then infrequent or archive, then delete | Written once, read rarely, grows forever | 200 GB at USD 0.023 = USD 4.60 before lifecycle |
| Database backups | Object bucket in another account or region | Object lock, lifecycle to colder class | Must survive loss of the account or region | 100 GB at USD 0.023 = USD 2.30 plus a transfer charge |
| Shared upload folder (only if a legacy tool needs it) | File storage | Provider backups | Several VMs need the same paths | Often avoidable by moving to objects |

The prices in the last column are placeholders for the method, not current prices. Verify on the pricing page, write the date, and note that request, retrieval and egress charges are extra.

## 8. Hands-on lab

**Lab C16-LAB13: Object storage locally with an S3-compatible server** (about 120 minutes in total with this lesson; `full` automation; no cloud account). You will:

1. Run `setup.sh`: it creates a private virtual environment, installs the moto S3 mock and boto3, and starts the mock plus a small gateway that enforces presigned-URL expiry.
2. Create the `menu-images` bucket, enable versioning, upload `latte.txt`, overwrite it and restore the original.
3. Apply a lifecycle rule with a 7-day expiry for the `tmp/` prefix.
4. Generate a 5-second presigned URL and show it working and then refused.
5. Run `check.sh` (it fails first and passes at the end) and `cleanup.sh`.

The syllabus asks for a maintained open-source S3-compatible server; the MinIO community edition is archived (DEP-55), and the maintained alternatives differ in which S3 features they support. The lab therefore uses a mock of the API, which is appropriate to learn API behaviour but says nothing about durability or speed. Full instructions are in `labs/LAB13_Object_Storage_Locally_With_An_S3_Compatible_Server/README.md`. The scripted lab was run to completion on Windows under Git Bash; it has not yet been run on Ubuntu 24.04.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Treating "eleven nines" as "cannot lose data" | Durability covers storage failure, not deletes, overwrites, attackers or account loss | Add versioning, object lock, separate-account and cross-region copies |
| Confusing durability with availability | The words sound alike | Durability: not lost. Availability: reachable now. Read each one's own target |
| Mounting object storage like a disk and expecting file semantics | Objects cannot be edited in place; "folders" are prefixes | Use object APIs, or use file storage if you need paths and locks |
| Database files on a network file share | Latency and locking differ from a local disk | Use block storage (or a managed database) |
| Versioning on, no lifecycle rule | Every overwrite is kept and billed forever | Expire noncurrent versions after a set number of days |
| Delete seems to remove data, but storage still grows | With versioning, delete adds a delete marker | List versions; delete specific version IDs when you truly mean it |
| Public bucket "temporarily" | Forgotten, then found by scanners | Keep block-public-access on; use presigned URLs or a CDN with a private origin |
| Presigned URL "stopped working" | Lifetime passed, signer's permissions changed, or clocks differ | Check the expiry parameters, the signer's access and both clocks (C16-L15) |
| Presigned URL "never expires" in a test | The mock or a Signature Version 2 URL has no expiry enforcement | Use Signature Version 4 and a service that enforces it |
| Archive class for frequently read data | Retrieval fees and minimum durations | Match the class to the access pattern; transition after the hot period |
| Forgetting egress and request charges | Pricing pages lead with the GB-month price | Estimate requests and egress separately (section 5.8) |
| Backups only in the production account | One compromised credential removes both | Copy to a separate account with object lock |

## 10. Best practices

- **Choose by access pattern first**, then by price: small random IO is block, shared paths is file, whole blobs over HTTPS is object.
- **Turn on versioning** for buckets whose objects people can overwrite, and add a lifecycle rule for old versions.
- **Keep buckets private.** Use presigned URLs with short lifetimes, or a CDN with a restricted origin, for public delivery.
- **Write lifecycle rules** for logs, temporary files and incomplete multipart uploads.
- **Protect backups** with object lock and a second account or region; test restores (C16-L22).
- **Use customer-managed keys** only when you need control or audit of the key; understand that deleting the key destroys the data.
- **Tag buckets** with owner, environment and data classification so cost and access reviews work (C16-L04, C16-L24).
- **Estimate the full bill:** storage, requests, retrieval, replication and egress.
- **Treat a mock as a mock.** It teaches API behaviour; it does not test durability, performance or security controls.

## 11. Knowledge check

Answers are in `exercises/L13_answers.md`.

1. **Multiple choice.** Which storage type is the right default for PostgreSQL data files on a VM? (a) Object storage. (b) Block storage. (c) File storage over NFS. (d) An archive class.
2. **Multiple choice.** A provider states "99.999999999% durability" for an object class. What does that most directly describe? (a) The chance the service is reachable at any moment. (b) The annual probability that a stored object is not lost to storage failure. (c) The probability that nobody deletes it. (d) The speed of uploads.
3. **Conceptual.** You store 20 million objects in a class with 99.999999999% annual durability. Compute the expected number of objects lost per year and say what it does not cover.
4. **Scenario.** A teammate overwrote `latte.jpg` in a versioned bucket with the wrong picture. Describe the exact steps to put the original back, what the bucket looks like afterwards, and what a lifecycle rule should do about the bad version.
5. **Scenario.** A customer-facing page needs to offer a download of a private PDF for ten minutes. Explain how a presigned URL does this, what its security properties are and which two things can make it fail early.
6. **Practical.** Write the lifecycle rule (in words or JSON) that expires objects under `tmp/` after 7 days, and the second rule that deletes noncurrent versions after 30 days. Explain why a lifecycle rule might not delete exactly on day 7.
7. **Conceptual.** Compare an availability target of 99.9 percent and 99.99 percent in minutes of allowed unavailability per year (365-day year) and explain why neither tells you about durability.
8. **Scenario.** Fill in the storage choice, class and protection for: database files, menu images, logs and backups of Brewbase. For each give one reason.

## 12. Practical assignment

**Assignment: write and test the Brewbase storage plan.**

1. Run the lab environment and create **three** buckets with the S3 API: `brewbase-images` (versioning on, a rule that expires noncurrent versions after 30 days), `brewbase-logs` (a rule that expires current objects under `app/` after 90 days) and `brewbase-backups` (versioning on; object lock cannot be tested on the mock, so write down how you would enable it and why).
2. Upload at least five objects to `brewbase-images`, overwrite two of them, delete one, and then restore the deleted one (remove the delete marker) and one overwritten one (copy the old version).
3. Generate presigned URLs with lifetimes of 5 seconds and 300 seconds and show their behaviour; explain why the 300-second URL is a risk if it leaks.
4. Write `storage-plan.md`: a table that assigns every Brewbase data type to a storage type, class, protection and **estimated monthly cost** using prices you look up today (cite the URL and date) and the request and egress items you expect.

**Acceptance criteria (testable):**

- The three buckets exist; `list-object-versions` on `brewbase-images` shows the overwritten objects with at least two versions and shows the deleted object's delete marker removed after restore.
- `get-bucket-lifecycle-configuration` for each bucket shows the rules above.
- The presigned URL with `X-Amz-Expires=5` returns the object, then returns HTTP 403 after six seconds (curl output saved).
- `storage-plan.md` contains at least five data types, a source and date for every price, correct arithmetic, and one sentence on what each protection does not cover.
- No real credential appears in any file; only the lab's dummy keys.

Hints are in `exercises/L13_hints.md`; the reference solution is in `exercises/L13_solution.md`.

## 13. Lesson summary

- Block storage is a disk for one VM (low latency, zonal, billed by provisioned size and performance); file storage is a shared folder over NFS or SMB; object storage is a bucket of whole objects over HTTPS (cheapest, almost unlimited, replace not edit).
- IOPS count operations and throughput counts bytes; the limit you hit depends on the I/O size.
- Durability means data is not lost to storage failure; availability means it can be reached now. Eleven nines of durability still does not protect against deletes, overwrites, attackers or the loss of an account or region.
- Versioning keeps old versions and turns delete into a delete marker; restoring is a copy of an old version; lifecycle rules control the cost of history.
- Object lock and a separate account or region protect backups from the same failure that hits production.
- Presigned URLs give temporary access without sharing credentials; they are bearer tokens with a lifetime and depend on clocks.
- Public buckets are a common cause of leaks; keep public-access blocking on.
- Estimate the whole bill: storage, requests, retrieval, replication and egress.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): its reliability and security pillars cover durability, backup and data protection choices.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): guidance on storage options and disaster-recovery planning.
- [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) (Amazon Web Services): backup and restore strategies that apply to any cloud.
