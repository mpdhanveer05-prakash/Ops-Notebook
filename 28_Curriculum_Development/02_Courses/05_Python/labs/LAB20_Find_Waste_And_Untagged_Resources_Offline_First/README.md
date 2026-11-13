# C05-LAB20 Find waste and untagged resources (offline first)

> Lesson: [C05-L20 Cloud SDK basics with boto3, and Azure and Google equivalents](../../lessons/L20_Cloud_SDK_Basics_With_Boto3_And_Azure_And_Google_Equivalents.md) · Tier: `local` · Cost: free (moto mock); the optional stretch uses read-only calls: USD 0 · About 180 minutes · Status: draft

## Objective

Seed a local moto server (a fake AWS) with EC2 instances, EBS volumes and S3 buckets, then write a report of unattached volumes, stopped instances and resources missing an `Owner` tag, with a `--fix-tags` mode guarded by `--dry-run` and `--yes`. Success: the report matches the seeded ground truth, the tests run with no network access, and no key appears in your code. Stretch: run the read-only report against your own account with a read-only profile.

## Environment and cost

Any machine with Python 3.12 or newer, Bash and `curl`: Ubuntu 24.04 (native, VM or WSL2) is the reference; macOS and Windows with Git Bash also work. **No cloud account, no real credentials, no cost.** Everything talks to `127.0.0.1` with the fake credentials `testing`/`testing`. Internet access is needed once, for `pip install` in `setup.sh`.

## Prerequisites

C05-L20 read (especially sections 4.3 to 4.7); C05-L15 (exit codes), C05-L16 (pytest); `python3 -m venv` available (`sudo apt install python3-venv` on Ubuntu if `ensurepip` is missing).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | recorded with 3.13.17 |
| boto3 / botocore | 1.44.2 | pinned in `files/requirements.txt` |
| moto (server extra) | 5.2.5 | local fake of EC2, S3, STS |
| pytest, pytest-socket | 9.2.0, 0.8.1 | offline tests, `--disable-socket` |

## What you will build (sketch)

```text
~/c05-lab20/
  seed.py                    creates the known "account" in moto and writes truth.json
  work/cloudaudit.py         YOU: finders, report, guarded --fix-tags, main()   (clients, tag_map, find_instances given)
  work/tests/test_audit.py   YOU: at least 6 offline tests with moto in process
  .venv/                     boto3, moto, pytest
```

The seeded account (region `eu-west-1`) contains:

| Resource | What is there |
|---|---|
| Instances (6) | `web-1` running, Owner alice; `web-2` running, no Owner; `batch-1` stopped, Owner bob; `batch-2` stopped, no tags; `api-1` running, Owner carol; `old-bastion` stopped, Name only |
| Volumes (11) | one root volume per instance (tagged with the instance's owner when it has one); `data-1` 50 GiB attached to web-1, Owner alice; a 30 GiB volume attached to api-1 with no Owner; unattached: 10 GiB (Owner alice), 20 GiB and 100 GiB (both without Owner) |
| Buckets (4) | `brewbase-logs` (Owner platform, 7 objects), `brewbase-assets` (no tags), `brewbase-backups` (Owner dba), `brewbase-tmp` (only `Env=dev`) |

`seed.py` writes `truth.json` with the expected answer, computed while it creates the resources. Your report must match it.

## Steps

### Step 1: set up, start moto and look at the data

```bash
cd ~/c05-labs/LAB20_Find_Waste_And_Untagged_Resources_Offline_First   # wherever you keep the lab folder
bash setup.sh
export AWS_ENDPOINT_URL=http://127.0.0.1:5199 AWS_ACCESS_KEY_ID=testing AWS_SECRET_ACCESS_KEY=testing AWS_DEFAULT_REGION=eu-west-1
export AWS_CONFIG_FILE=$HOME/c05-lab20/no-config AWS_SHARED_CREDENTIALS_FILE=$HOME/c05-lab20/no-credentials AWS_EC2_METADATA_DISABLED=true
cd ~/c05-lab20 && source .venv/bin/activate                  # Git Bash on Windows: .venv/Scripts/activate
python -m moto.server -H 127.0.0.1 -p 5199 &
echo $! > moto.pid
python seed.py truth.json
```

```text
seeded 6 instances, 11 volumes, 4 buckets in eu-west-1
```

The two `AWS_*_FILE` variables point at files that do not exist, so that a real profile on your machine can never answer the credential chain. `seed.py` refuses to run unless the endpoint is on `127.0.0.1`. Look around with a few lines of Python:

```bash
python - <<'EOF'
import boto3
print(boto3.client("sts").get_caller_identity()["Account"])
print(boto3.Session().get_credentials().method)
ec2 = boto3.client("ec2")
print(len(ec2.describe_instances()["Reservations"]), "reservations")
EOF
```

```text
123456789012
env
6 reservations
```

`env` tells you the credentials came from the environment variables; `123456789012` is moto's fixed fake account. Read `truth.json`: it is the answer you are aiming for.

### Step 2: read the starter

Open `work/cloudaudit.py`. `make_clients` builds clients with a retry configuration and timeouts; `find_instances` shows the paginator pattern; the other functions are stubs with instructions in their docstrings. The tool has no endpoint or credential code on purpose: `AWS_ENDPOINT_URL` and the credential chain do that work.

### Step 3: volumes

Implement `find_volumes(ec2)` with the `describe_volumes` paginator. Try it:

```bash
cd work
python - <<'EOF'
import cloudaudit as ca, boto3
vols = ca.find_volumes(boto3.client("ec2"))
print(len(vols), sum(1 for v in vols if not v["attached"]), "unattached")
EOF
```

```text
11 3 unattached
```

### Step 4: buckets

Implement `bucket_tags` and `find_buckets`. `get_bucket_tagging` raises `ClientError` with code `NoSuchTagSet` for `brewbase-assets`: that means "no tags". Any other code means you could not tell, and must not be reported as untagged.

### Step 5: pagination you can see

Implement `count_objects(s3, bucket, page_size)` with the `list_objects_v2` paginator and `PaginationConfig={"PageSize": page_size}`. For `brewbase-logs` (7 objects) with page size 3 you should get 3 pages:

```text
{"bucket": "brewbase-logs", "objects": 7, "pages": 3}
```

### Step 6: the report

Implement `build_report` and `has_findings`, then the first version of `main` (argparse, `--output table|json`, exit code 1 on findings). With the seeded account:

```bash
python cloudaudit.py; echo "exit $?"
```

```text
account 123456789012  region eu-west-1
stopped instances    : 3  i-... i-... i-...
unattached volumes   : 3 (130 GiB)  vol-... vol-... vol-...
missing Owner tag    : instances 3, volumes 6, buckets 2
exit 1
```

(IDs differ per seeding.) Compare with `truth.json`; `python cloudaudit.py --output json` gives the full lists.

### Step 7: the guarded fix mode

Implement `fix_tags` and the rules in `main`: `--fix-tags VALUE` alone exits 2 with a message; `--dry-run` prints `would tag ...` lines and changes nothing; `--yes` applies. Two traps are built into the data: `brewbase-tmp` already has an `Env=dev` tag (`put_bucket_tagging` **replaces** the tag set, so merge), and `--dry-run` for EC2 may use `create_tags(DryRun=True)`, where the error code `DryRunOperation` means "allowed".

```bash
python cloudaudit.py --fix-tags unassigned; echo "exit $?"
python cloudaudit.py --fix-tags unassigned --dry-run | wc -l
python cloudaudit.py --fix-tags unassigned --yes | tail -2
python cloudaudit.py | tail -1
```

```text
cloudaudit: --fix-tags changes resources; run with --dry-run first, then with --yes
exit 2
11
tagged bucket brewbase-assets Owner=unassigned
tagged bucket brewbase-tmp Owner=unassigned
missing Owner tag    : instances 0, volumes 0, buckets 0
```

Restart moto and reseed (`kill $(cat ~/c05-lab20/moto.pid)`, start it again, `python seed.py truth.json`) if you want to repeat the experiment: the fix changes the fake account.

### Step 8: tests with moto, in process

Write at least six tests in `work/tests/test_audit.py` (the starter has fixtures and one example): stopped and untagged instances; a bucket without tags; `AccessDenied` on `get_bucket_tagging` giving "unreadable, not untagged" (replace `s3.get_bucket_tagging` with a function that raises `ClientError`); `--dry-run` changing nothing; `--fix-tags` preserving `Env=dev`; `count_objects` paging; `main` exit codes. Run them without any network:

```bash
cd ~/c05-lab20/work
unset AWS_ENDPOINT_URL        # the in-process tests must not depend on the server
python -m pytest -q --disable-socket
```

```text
.........                                                                [100%]
9 passed in 13s
```

(The first test is slow because moto loads its image catalogue.)

### Step 9: validate

```bash
kill $(cat ~/c05-lab20/moto.pid)      # check.sh starts its own server on the same port
bash ~/c05-labs/LAB20_Find_Waste_And_Untagged_Resources_Offline_First/check.sh
```

## Validation

`check.sh` exports the fake-AWS environment itself, starts moto on port 5199 (set `C05_LAB20_PORT` to change it), seeds the account and then checks: the report exits 1 and matches the ground truth (stopped instances, unattached volumes and GiB total, resources without `Owner`); `--count-objects brewbase-logs` gives 7 objects in 3 pages; `--fix-tags` without `--dry-run` or `--yes` exits 2; `--dry-run` lists 11 would-be changes and leaves the report identical; `--yes` tags everything and `brewbase-tmp` keeps `Env=dev`; `cloudaudit.py` contains no access key; and your tests pass with `--disable-socket` (at least 6). It prints `PASS`/`FAIL` lines and exits non-zero on any failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `EndpointConnectionError ... 127.0.0.1:5199` | moto server not running, or `AWS_ENDPOINT_URL` points elsewhere | Start it (step 1); check the port |
| `NoCredentialsError` | The fake keys are not exported in this shell | Repeat the exports of step 1 |
| `NoRegionError` | `AWS_DEFAULT_REGION` missing | `export AWS_DEFAULT_REGION=eu-west-1` |
| `seed.py: AWS_ENDPOINT_URL must point at a local moto server` | The variable is unset or not loopback | Export it as in step 1; this guard is deliberate |
| Your report has 1 or 2 fewer findings than `truth.json` | A list call without a paginator, or a bucket error treated as "no tags" | Paginators everywhere; only `NoSuchTagSet` means no tags |
| A bucket you cannot read appears in `missing_owner` | `AccessDenied` handled like `NoSuchTagSet` | Return `None` ("unknown") and list it under `buckets_unreadable` |
| `brewbase-tmp` lost `Env=dev` | You wrote only `Owner` with `put_bucket_tagging` | Read the existing tags, merge, write |
| `check.sh`: moto did not start | Port in use, or `moto[server]` missing | `C05_LAB20_PORT=5299 bash check.sh`; rerun `setup.sh` |
| Tests pass alone, fail in `check.sh` | Your test relied on `AWS_ENDPOINT_URL` or a real profile | Use the fixtures: fake keys, missing config files, `delenv("AWS_ENDPOINT_URL")` |
| `pytest-socket` blocks a test (`SocketBlockedError`) | A client left the mock (created outside `mock_aws()`) | Create clients inside the `with mock_aws():` block or fixture |

## Cleanup

```bash
bash cleanup.sh        # stops a moto server started with moto.pid and removes ~/c05-lab20
bash check.sh --cleaned
```

Also remove the exports from your shell (`unset AWS_ENDPOINT_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_CONFIG_FILE AWS_SHARED_CREDENTIALS_FILE`) so that they cannot hide a real profile later.

## Stretch goals

- **A real account, read-only (manual, optional, USD 0).** Use an account you own, with a profile whose permissions are read-only (the five permissions in the lesson's section 4.6 are enough). Log in (`aws sso login --profile audit-readonly`, if you use IAM Identity Center), then **unset** `AWS_ENDPOINT_URL` and the fake keys, and run `AWS_PROFILE=audit-readonly python cloudaudit.py`. This creates nothing. Never run `--fix-tags` against a real account while experimenting, and check the printed account ID first. The lab's automated check never does this.
- Add the lesson's open-SSH finding, and a `--region` loop that runs the report in every region returned by `ec2.describe_regions()` (create more fake regions' data with moto by seeding them).
- Print estimated monthly cost for the unattached volumes from a price table you pass in as a file (do not hard-code prices) and explain why such numbers need a date and a source.
- Compare with Azure: write the same orphaned-disk report outline with `azure-mgmt-compute` (disks whose `managed_by` is empty) as a plan, without running it.
