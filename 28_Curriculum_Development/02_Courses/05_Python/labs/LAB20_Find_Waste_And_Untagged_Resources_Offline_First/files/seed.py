#!/usr/bin/env python3
"""Seed a local moto server with a small, fully known "AWS account" and write the ground truth (C05-LAB20).

  AWS_ENDPOINT_URL=http://127.0.0.1:5199 python seed.py truth.json

Requires fake credentials in the environment (AWS_ACCESS_KEY_ID=testing, AWS_SECRET_ACCESS_KEY=testing) and a
region (AWS_DEFAULT_REGION=eu-west-1). Refuses to run unless the endpoint is a loopback address, so it can never
create anything in a real account.
"""

import json
import os
import sys
import urllib.parse
import urllib.request

import boto3

REGION = os.environ.get("AWS_DEFAULT_REGION", "eu-west-1")
AZ = f"{REGION}a"


def tags(**kw) -> list[dict]:
    return [{"Key": k, "Value": v} for k, v in kw.items()]


def main() -> int:
    endpoint = os.environ.get("AWS_ENDPOINT_URL", "")
    host = urllib.parse.urlparse(endpoint).hostname
    if host not in ("127.0.0.1", "localhost", "::1"):
        print("seed.py: AWS_ENDPOINT_URL must point at a local moto server (127.0.0.1); refusing to continue", file=sys.stderr)
        return 2
    urllib.request.urlopen(urllib.request.Request(endpoint.rstrip("/") + "/moto-api/reset", method="POST"), timeout=10).read()

    ec2 = boto3.client("ec2", region_name=REGION)
    s3 = boto3.client("s3", region_name=REGION)
    ami = ec2.describe_images(Owners=["amazon"])["Images"][0]["ImageId"]

    # name, state to end in, tags
    instance_specs = [
        ("web-1", "running", {"Name": "web-1", "Owner": "alice"}),
        ("web-2", "running", {"Name": "web-2"}),
        ("batch-1", "stopped", {"Name": "batch-1", "Owner": "bob"}),
        ("batch-2", "stopped", {}),
        ("api-1", "running", {"Name": "api-1", "Owner": "carol"}),
        ("old-bastion", "stopped", {"Name": "old-bastion"}),
    ]
    inst = {}  # name -> {"id", "owner", "stopped"}
    for name, state, tg in instance_specs:
        kwargs = {"TagSpecifications": [{"ResourceType": "instance", "Tags": tags(**tg)}]} if tg else {}
        iid = ec2.run_instances(ImageId=ami, MinCount=1, MaxCount=1, InstanceType="t3.micro", **kwargs)["Instances"][0]["InstanceId"]
        inst[name] = {"id": iid, "owner": tg.get("Owner"), "stopped": state == "stopped", "name": tg.get("Name")}
    ec2.get_waiter("instance_running").wait(InstanceIds=[v["id"] for v in inst.values()])
    to_stop = [v["id"] for v in inst.values() if v["stopped"]]
    ec2.stop_instances(InstanceIds=to_stop)
    ec2.get_waiter("instance_stopped").wait(InstanceIds=to_stop)

    volumes = []  # dicts: id, size_gib, owner, attached
    # root volumes: they carry the owner of their instance, as a tagging policy would have applied it
    for v in ec2.describe_volumes()["Volumes"]:
        att = v["Attachments"]
        owner = next((i["owner"] for i in inst.values() if att and i["id"] == att[0]["InstanceId"]), None)
        if owner:
            ec2.create_tags(Resources=[v["VolumeId"]], Tags=tags(Owner=owner))
        volumes.append({"id": v["VolumeId"], "size_gib": v["Size"], "owner": owner, "attached": bool(att)})

    def new_volume(size, attach_to=None, **tg):
        kw = {"TagSpecifications": [{"ResourceType": "volume", "Tags": tags(**tg)}]} if tg else {}
        vid = ec2.create_volume(AvailabilityZone=AZ, Size=size, **kw)["VolumeId"]
        if attach_to:
            ec2.get_waiter("volume_available").wait(VolumeIds=[vid])
            ec2.attach_volume(VolumeId=vid, InstanceId=inst[attach_to]["id"], Device="/dev/sdf")
        volumes.append({"id": vid, "size_gib": size, "owner": tg.get("Owner"), "attached": bool(attach_to)})

    new_volume(50, attach_to="web-1", Owner="alice")  # attached, tagged
    new_volume(30, attach_to="api-1")  # attached, untagged
    new_volume(10, Owner="alice")  # unattached, tagged
    new_volume(20)  # unattached, untagged
    new_volume(100)  # unattached, untagged

    buckets = {  # name -> tag dict (None = no tag set at all)
        "brewbase-logs": {"Owner": "platform"},
        "brewbase-assets": None,
        "brewbase-backups": {"Owner": "dba"},
        "brewbase-tmp": {"Env": "dev"},
    }
    for name, tg in buckets.items():
        s3.create_bucket(Bucket=name, CreateBucketConfiguration={"LocationConstraint": REGION})
        if tg:
            s3.put_bucket_tagging(Bucket=name, Tagging={"TagSet": tags(**tg)})
    for i in range(7):
        s3.put_object(Bucket="brewbase-logs", Key=f"access/2026-11-12/part-{i}.log", Body=b"x")

    truth = {
        "region": REGION,
        "stopped_instances": sorted(v["id"] for v in inst.values() if v["stopped"]),
        "unattached_volumes": sorted(v["id"] for v in volumes if not v["attached"]),
        "unattached_gib": sum(v["size_gib"] for v in volumes if not v["attached"]),
        "missing_owner": {
            "instances": sorted(v["id"] for v in inst.values() if not v["owner"]),
            "volumes": sorted(v["id"] for v in volumes if not v["owner"]),
            "buckets": sorted(n for n, tg in buckets.items() if not (tg and "Owner" in tg)),
        },
        "log_objects": 7,
        "tmp_bucket_keeps": {"Env": "dev"},
    }
    with open(sys.argv[1] if len(sys.argv) > 1 else "truth.json", "w", encoding="utf-8") as fh:
        json.dump(truth, fh, indent=2)
    print(f"seeded {len(inst)} instances, {len(volumes)} volumes, {len(buckets)} buckets in {REGION}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
