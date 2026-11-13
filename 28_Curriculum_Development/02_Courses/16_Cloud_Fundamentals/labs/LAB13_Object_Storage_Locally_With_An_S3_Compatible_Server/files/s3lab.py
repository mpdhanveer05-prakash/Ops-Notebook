#!/usr/bin/env python3
"""Helper for C16-LAB13. Run it with the lab's virtual-environment Python (it needs boto3).

  python s3lab.py solve    apply the reference solution (what the README steps do)
  python s3lab.py verify   print PASS/FAIL lines; exit 1 if anything fails
"""
import re
import sys
import time
import urllib.error
import urllib.request
from urllib.parse import parse_qs, urlsplit

import boto3
from botocore.config import Config

ENDPOINT = "http://127.0.0.1:5056"  # the expiry gateway; moto itself listens on 5055
BUCKET = "menu-images"
KEY = "latte.txt"
V1 = b"latte image v1 (the original photo)"
V2 = b"latte image v2 (the wrong photo)"


def client():
    return boto3.client(
        "s3", endpoint_url=ENDPOINT, region_name="eu-west-1",
        aws_access_key_id="test", aws_secret_access_key="test",  # dummy values: the mock never checks them
        config=Config(signature_version="s3v4", s3={"addressing_style": "path"}),
    )


def fetch(url):
    try:
        with urllib.request.urlopen(url, timeout=10) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def solve():
    s3 = client()
    names = [b["Name"] for b in s3.list_buckets()["Buckets"]]
    if BUCKET not in names:
        s3.create_bucket(Bucket=BUCKET, CreateBucketConfiguration={"LocationConstraint": "eu-west-1"})
    s3.put_bucket_versioning(Bucket=BUCKET, VersioningConfiguration={"Status": "Enabled"})
    v1 = s3.put_object(Bucket=BUCKET, Key=KEY, Body=V1)["VersionId"]
    s3.put_object(Bucket=BUCKET, Key=KEY, Body=V2)
    # restore: copy the old version over the key; this creates a NEW current version with the old content
    s3.copy_object(Bucket=BUCKET, Key=KEY, CopySource={"Bucket": BUCKET, "Key": KEY, "VersionId": v1})
    s3.put_bucket_lifecycle_configuration(Bucket=BUCKET, LifecycleConfiguration={"Rules": [
        {"ID": "expire-tmp", "Status": "Enabled", "Filter": {"Prefix": "tmp/"}, "Expiration": {"Days": 7}}]})
    url = s3.generate_presigned_url("get_object", Params={"Bucket": BUCKET, "Key": KEY}, ExpiresIn=5)
    open("presigned.txt", "w").write(url + "\n")
    print("solved; presigned URL written to presigned.txt (expires in 5 seconds)")


def verify():
    s3 = client()
    bad = 0

    def ok(cond, good, badmsg):
        nonlocal bad
        print(("PASS " + good) if cond else ("FAIL " + badmsg))
        bad += 0 if cond else 1

    try:
        s3.head_bucket(Bucket=BUCKET)
    except Exception as e:  # noqa: BLE001
        print(f"FAIL bucket {BUCKET} not reachable at {ENDPOINT}: {e}")
        return 1
    print(f"PASS bucket {BUCKET} exists")
    ok(s3.get_bucket_versioning(Bucket=BUCKET).get("Status") == "Enabled", "versioning is Enabled", "versioning is not Enabled")
    versions = [v for v in s3.list_object_versions(Bucket=BUCKET, Prefix=KEY).get("Versions", []) if v["Key"] == KEY]
    versions.sort(key=lambda v: v["LastModified"])
    ok(len(versions) >= 3, f"{KEY} has {len(versions)} versions (original, overwrite, restore)", f"{KEY} has {len(versions)} versions, expected at least 3")
    bodies = [s3.get_object(Bucket=BUCKET, Key=KEY, VersionId=v["VersionId"])["Body"].read() for v in versions]
    current = s3.get_object(Bucket=BUCKET, Key=KEY)["Body"].read()
    ok(bool(bodies) and bodies[0] == V1 and V2 in bodies, "the oldest version holds v1 and the overwrite (v2) is still in history", "history does not contain v1 then v2")
    ok(current == V1, "the current object is the restored original (v1)", f"the current object is {current!r}, expected the original v1")
    try:
        rules = s3.get_bucket_lifecycle_configuration(Bucket=BUCKET)["Rules"]
    except Exception:  # noqa: BLE001
        rules = []
    exp = [r for r in rules if r.get("Status") == "Enabled" and "Days" in r.get("Expiration", {})]
    ok(bool(exp), "an enabled lifecycle rule with an expiry in days exists", "no enabled lifecycle expiry rule")
    # live expiry test: presign for 2 seconds, fetch now (200), fetch after 3 seconds (403)
    url = s3.generate_presigned_url("get_object", Params={"Bucket": BUCKET, "Key": KEY}, ExpiresIn=2)
    status, body = fetch(url)
    ok(status == 200 and body == V1, "a fresh presigned URL returns the object (200)", f"fresh presigned URL gave {status}")
    time.sleep(3.2)
    status, body = fetch(url)
    ok(status == 403 and b"expired" in body.lower(), "the same URL is refused after it expires (403 Request has expired)", f"expired presigned URL gave {status}")
    # the learner's own URL
    try:
        mine = open("presigned.txt").read().strip()
    except OSError:
        mine = ""
    if mine:
        q = parse_qs(urlsplit(mine).query)
        secs = int(q.get("X-Amz-Expires", ["0"])[0])
        ok(1 <= secs <= 900 and bool(re.search(r"X-Amz-Signature=", mine)), f"presigned.txt holds a signed URL valid for {secs} s (1-900 allowed here)", "presigned.txt is not a SigV4 presigned URL with 1-900 s validity")
    else:
        print("FAIL presigned.txt is missing (save the presigned URL you generated)")
        bad += 1
    return 1 if bad else 0


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "solve":
        solve()
    elif cmd == "verify":
        sys.exit(verify())
    else:
        sys.exit(__doc__)
