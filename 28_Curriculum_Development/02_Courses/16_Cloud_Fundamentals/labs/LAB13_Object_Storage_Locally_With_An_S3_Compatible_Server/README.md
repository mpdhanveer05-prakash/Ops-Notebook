# C16-LAB13 Object storage locally with an S3-compatible server

> Lesson: [C16-L13 Block, file and object storage](../../lessons/L13_Block_File_And_Object_Storage.md) · Tier: `local-containers` (runs without containers, see below) · Cost: free · About 120 minutes · Status: draft

## Objective

Use the S3 API against a local server. Create a `menu-images` bucket, turn on versioning, upload an object, overwrite it by mistake, restore the old version, add a lifecycle expiry rule, and generate a presigned URL that stops working after its lifetime. Then prove it with a validation script.

## Why a mock, and what that means

The syllabus asks for a maintained open-source S3-compatible server. The MinIO community edition is archived (DEP-55), and the maintained alternatives differ in which S3 features they support (versioning and lifecycle support in particular vary, so check each one's documentation). To keep the lab free, offline and identical for every learner, it uses **moto**, a maintained open-source mock of AWS service APIs, started in server mode, plus a small gateway (`files/s3_expiry_gateway.py`) that adds the one behaviour moto lacks: refusing presigned URLs after they expire. This is a **mock of the API**: it teaches how the API behaves, and says nothing about durability, replication or speed. If you prefer a real S3-compatible store, start one of your choice and point the commands below at its endpoint and credentials (not covered or verified here).

## Environment and cost

Free. Needs Python 3.9 or newer with `venv`, internet access once (to `pip install moto[server]==5.2.5 boto3==1.44.2` into a private virtual environment) and about 300 MB of disk. Optional: the AWS CLI v2 for the `aws s3api` commands in steps 2 to 5; without it, `bash solution.sh` performs the same steps with boto3. The credentials are dummies (`test` / `test`); nothing here uses an account or a secret.

## Prerequisites

C16-L13 read; C16-L05 (you can run commands in a Linux shell).

## Steps

### Step 1: start the mock

```bash
cd ~/c16-labs/LAB13_Object_Storage_Locally_With_An_S3_Compatible_Server     # wherever the lab folder lives
bash setup.sh
bash check.sh        # must FAIL now: no bucket yet
```

Expected: `S3 mock ready: gateway http://127.0.0.1:5056 -> moto http://127.0.0.1:5055` and then `FAIL bucket menu-images not reachable ...`.

### Step 2: set up the CLI environment

```bash
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=eu-west-1
aws configure set default.s3.signature_version s3v4        # presigned URLs must use Signature Version 4
S3="aws --endpoint-url http://127.0.0.1:5056"
```

### Step 3: bucket, versioning, overwrite, restore

```bash
$S3 s3api create-bucket --bucket menu-images --create-bucket-configuration LocationConstraint=eu-west-1
$S3 s3api put-bucket-versioning --bucket menu-images --versioning-configuration Status=Enabled
echo "latte image v1 (the original photo)" > latte.txt
$S3 s3api put-object --bucket menu-images --key latte.txt --body latte.txt        # note the VersionId it prints
echo "latte image v2 (the wrong photo)"    > latte.txt
$S3 s3api put-object --bucket menu-images --key latte.txt --body latte.txt
$S3 s3api list-object-versions --bucket menu-images --prefix latte.txt
```

Expected: two versions of `latte.txt`; the newest has `"IsLatest": true`. Now restore the first one. **A restore in S3 is a copy of the old version over the key, which creates a third version**; it does not delete the newer one.

```bash
$S3 s3api copy-object --bucket menu-images --key latte.txt --copy-source "menu-images/latte.txt?versionId=OLD_VERSION_ID"
$S3 s3api get-object --bucket menu-images --key latte.txt out.txt && cat out.txt
```

Expected: `latte image v1 (the original photo)`. (The `--copy-source` form is `bucket/key?versionId=ID`; check `aws s3api copy-object help` if your CLI version differs.)

### Step 4: lifecycle expiry rule

```bash
echo '{"Rules":[{"ID":"expire-tmp","Status":"Enabled","Filter":{"Prefix":"tmp/"},"Expiration":{"Days":7}}]}' > lifecycle.json
$S3 s3api put-bucket-lifecycle-configuration --bucket menu-images --lifecycle-configuration file://lifecycle.json
$S3 s3api get-bucket-lifecycle-configuration --bucket menu-images
```

Expected: the rule is echoed back. The mock stores the rule; it does **not** delete objects after 7 days. Real services evaluate lifecycle rules in the background (commonly about once a day), so expiry is neither immediate nor to-the-second.

### Step 5: presigned URL

```bash
URL=$($S3 s3 presign s3://menu-images/latte.txt --expires-in 5)
echo "$URL" > presigned.txt
curl -s "$URL"; echo      # within 5 seconds: the object
sleep 6; curl -s "$URL"   # after expiry: an XML error "Request has expired"
```

The checker looks for `presigned.txt` in the lab working folder (`~/c16-lab13`); copy it there if you ran the commands elsewhere.

### Step 6: validate

```bash
bash check.sh
```

Expected (all lines):

```text
PASS bucket menu-images exists
PASS versioning is Enabled
PASS latte.txt has 3 versions (original, overwrite, restore)
PASS the oldest version holds v1 and the overwrite (v2) is still in history
PASS the current object is the restored original (v1)
PASS an enabled lifecycle rule with an expiry in days exists
PASS a fresh presigned URL returns the object (200)
PASS the same URL is refused after it expires (403 Request has expired)
PASS presigned.txt holds a signed URL valid for 5 s (1-900 allowed here)
```

## Validation

`check.sh` calls `s3lab.py verify`, which connects to the endpoint with boto3, checks each state, and performs a live expiry test of its own (a 2-second presigned URL fetched now and again after 3.2 seconds). It exits non-zero on any `FAIL`.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `setup.sh` fails at `pip install` | no internet or an old pip; install the two packages yourself in the virtual environment |
| `Connection refused` on port 5056 | servers not running; run `setup.sh` again (it is idempotent) and read `moto.log` and `gateway.log` in the lab folder |
| `BucketAlreadyOwnedByYou` | the bucket exists from an earlier step; continue, or run `cleanup.sh` and start again (the mock keeps data in memory only) |
| The presigned URL still works after it should expire | the URL was made with Signature Version 2 (no `X-Amz-Expires`); set `default.s3.signature_version s3v4` and generate it again |
| `SignatureDoesNotMatch` | not produced by the mock (it does not verify signatures); on a real service check the clock, region and endpoint |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned       # PASS lines: folder gone, nothing listens on port 5056
```

## Stretch goals

- Add objects under `tmp/` and a second rule that expires **noncurrent versions** (`NoncurrentVersionExpiration`), then explain what it saves and what it risks.
- Write a bucket policy that denies requests not using TLS, and say why the local mock cannot enforce it.
- Compute the egress cost of serving 1 million menu-image downloads of 200 kB from a provider whose price you look up today (state the date and the source).
