# C16-L13 Block, file and object storage: reference solution

Verification status: the script in Part 1 was run on 2026-11-13 on Windows 11 (Git Bash, CPython 3.13) against the LAB13 mock (moto 5.2.5 with the expiry gateway) using the lab's virtual environment, and produced the outputs shown. The equivalent AWS CLI commands were not run (the CLI was not installed). The mock does not delete objects on lifecycle schedules, does not enforce object lock and does not check signatures; those parts are answered in words. Prices in Part 2 are placeholders for a method.

## Part 1: the three buckets, overwrite, delete, restore and presigned tests (boto3; run with the lab's Python)

Save it as `assign.py` and run it after `bash setup.sh` with the lab's virtual-environment Python, passing the lab working folder (the one that holds `s3lab.py`): `~/c16-lab13/.venv/bin/python assign.py ~/c16-lab13`.

```python
import sys, time, urllib.request, urllib.error
sys.path.insert(0, sys.argv[1])
from s3lab import client, fetch
s3 = client()
for b in ("brewbase-images","brewbase-logs","brewbase-backups"):
    s3.create_bucket(Bucket=b, CreateBucketConfiguration={"LocationConstraint":"eu-west-1"})
for b in ("brewbase-images","brewbase-backups"):
    s3.put_bucket_versioning(Bucket=b, VersioningConfiguration={"Status":"Enabled"})
s3.put_bucket_lifecycle_configuration(Bucket="brewbase-images", LifecycleConfiguration={"Rules":[{"ID":"old-versions","Status":"Enabled","Filter":{"Prefix":""},"NoncurrentVersionExpiration":{"NoncurrentDays":30}}]})
s3.put_bucket_lifecycle_configuration(Bucket="brewbase-logs", LifecycleConfiguration={"Rules":[{"ID":"expire-app","Status":"Enabled","Filter":{"Prefix":"app/"},"Expiration":{"Days":90}}]})
print(s3.get_bucket_lifecycle_configuration(Bucket="brewbase-images")["Rules"])
print(s3.get_bucket_lifecycle_configuration(Bucket="brewbase-logs")["Rules"])
B="brewbase-images"
for i in range(5): s3.put_object(Bucket=B,Key=f"img{i}.txt",Body=f"orig{i}".encode())
vid={}
for i in (0,1): s3.put_object(Bucket=B,Key=f"img{i}.txt",Body=f"bad{i}".encode())
vs=s3.list_object_versions(Bucket=B,Prefix="img0.txt")["Versions"]; old=[v for v in vs if not v["IsLatest"]][0]["VersionId"]
s3.copy_object(Bucket=B,Key="img0.txt",CopySource={"Bucket":B,"Key":"img0.txt","VersionId":old})
print("img0 now:", s3.get_object(Bucket=B,Key="img0.txt")["Body"].read())
r=s3.delete_object(Bucket=B,Key="img4.txt"); print("delete marker", r.get("DeleteMarker"), r.get("VersionId"))
try: s3.get_object(Bucket=B,Key="img4.txt")
except Exception as e: print("after delete:", type(e).__name__)
dm=r["VersionId"]; s3.delete_object(Bucket=B,Key="img4.txt",VersionId=dm)
print("img4 restored:", s3.get_object(Bucket=B,Key="img4.txt")["Body"].read())
print(len(s3.list_object_versions(Bucket=B,Prefix="img1.txt")["Versions"]), "versions of img1")
u=s3.generate_presigned_url("get_object",Params={"Bucket":B,"Key":"img4.txt"},ExpiresIn=5)
print(fetch(u)[0]); time.sleep(6); print(fetch(u)[0])
```

Output observed:

```text
[{'ID': 'old-versions', 'Filter': {'Prefix': ''}, 'Status': 'Enabled', 'NoncurrentVersionExpiration': {'NoncurrentDays': 30}}]
[{'Expiration': {'Days': 90}, 'ID': 'expire-app', 'Filter': {'Prefix': 'app/'}, 'Status': 'Enabled'}]
img0 now: b'orig0'
delete marker True <version id>
after delete: NoSuchKey
img4 restored: b'orig4'
2 versions of img1
200
403
```

For `brewbase-backups`: versioning is enabled in the script; object lock (a retention mode and period, for example compliance mode for 30 days) is enabled on a real service **when the bucket is created** on most providers, together with versioning, and backups are copied from the production account into a bucket owned by a separate account. The mock cannot show this.

## Part 2: storage-plan.md (method)

| Data | Storage | Class and protection | Size | Placeholder price | Monthly cost | What the protection does not cover |
|---|---|---|---|---|---|---|
| PostgreSQL files | Block volume | Snapshots daily, replica in zone B | 100 GB | USD 0.08 per GB-month | 8.00 | Snapshots in the same account and region do not survive the loss of the account or region |
| Menu images | Private bucket plus CDN | Frequent class; versioning; noncurrent versions expire in 30 days | 50 GB | USD 0.023 per GB-month | 1.15 | Versioning does not help if the bucket or account is deleted |
| Logs | Bucket | 30 days frequent, then colder, delete at 90 days | 200 GB | USD 0.023 per GB-month (before lifecycle) | 4.60 | Not protected against an attacker with delete rights unless object lock or a separate account is used |
| Backups | Bucket in a separate account | Object lock 30 days; colder class | 100 GB | USD 0.023 per GB-month | 2.30 | Lock period ends; a bug in the backup job produces valid but wrong backups: test restores |
| Egress (images) | n/a | CDN in front | 200 GB for 1 million 200 kB downloads | USD 0.09 per GB | 18.00 | Request and CDN charges are extra |

Add the date and the pricing page URL for every price. The total here is 8.00 + 1.15 + 4.60 + 2.30 + 18.00 = USD 34.05 per month with these placeholders; a real plan replaces them with looked-up prices and adds request, retrieval and replication items.

## Marking notes

- Full marks need: all three buckets with the right rules; a restored overwritten object and a restored deleted object (marker removed); both presigned tests with their results; a plan with sources and dates and correct arithmetic; honest statements of what each protection does not cover.
- Common errors: deleting the delete marker's **key** instead of the marker's version ID; using Signature Version 2 presigned URLs and seeing no expiry; claiming object lock was tested on the mock; copying prices from this solution.
- A learner using a real S3-compatible server instead of the mock should note which features that server supports (versioning, lifecycle, object lock) and which they could not test.
