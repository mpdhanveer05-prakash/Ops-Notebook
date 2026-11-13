#!/usr/bin/env python3
"""cloudaudit.py: find waste and untagged resources in one AWS region (read-only by default).

  python cloudaudit.py [--region R] [--profile P] [--output table|json]
  python cloudaudit.py --count-objects BUCKET
  python cloudaudit.py --fix-tags VALUE --dry-run        # show what would get Owner=VALUE
  python cloudaudit.py --fix-tags VALUE --yes            # really tag (adds Owner, never removes other tags)

Credentials come from the standard AWS provider chain (environment, shared config, SSO, roles); nothing is ever
passed in code. To point the tool at a local moto server set AWS_ENDPOINT_URL=http://127.0.0.1:PORT; no code change.
Exit codes: 0 nothing found, 1 findings, 2 bad input, 3 AWS error (unreachable, access denied, throttled out).
"""

import argparse
import json
import sys

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError, NoCredentialsError

OWNER = "Owner"
CONFIG = Config(retries={"mode": "standard", "max_attempts": 5}, connect_timeout=3, read_timeout=10)


class AwsFailure(Exception):
    """AWS could not be queried (exit code 3)."""


def tag_map(tags: list[dict] | None) -> dict:
    return {t["Key"]: t["Value"] for t in tags or []}


def make_clients(region: str | None = None, profile: str | None = None):
    session = boto3.Session(region_name=region, profile_name=profile)
    return session, session.client("ec2", config=CONFIG), session.client("s3", config=CONFIG)


def find_instances(ec2) -> list[dict]:
    found = []
    for page in ec2.get_paginator("describe_instances").paginate():
        for res in page["Reservations"]:
            for i in res["Instances"]:
                tg = tag_map(i.get("Tags"))
                found.append({"id": i["InstanceId"], "name": tg.get("Name"), "state": i["State"]["Name"], "owner": tg.get(OWNER)})
    return found


def find_volumes(ec2) -> list[dict]:
    found = []
    for page in ec2.get_paginator("describe_volumes").paginate():
        for v in page["Volumes"]:
            found.append(
                {
                    "id": v["VolumeId"],
                    "size_gib": v["Size"],
                    "attached": bool(v.get("Attachments")),
                    "owner": tag_map(v.get("Tags")).get(OWNER),
                }
            )
    return found


def bucket_tags(s3, name: str) -> dict | None:
    """Return the bucket's tags, {} when it has none; None when we could not tell (never guess 'untagged')."""
    try:
        return tag_map(s3.get_bucket_tagging(Bucket=name)["TagSet"])
    except ClientError as exc:
        if exc.response["Error"]["Code"] == "NoSuchTagSet":
            return {}
        return None


def find_buckets(s3) -> list[dict]:
    found = []
    for page in s3.get_paginator("list_buckets").paginate():
        for b in page["Buckets"]:
            tg = bucket_tags(s3, b["Name"])
            found.append({"name": b["Name"], "owner": None if tg is None else tg.get(OWNER), "tags_known": tg is not None, "tags": tg or {}})
    return found


def count_objects(s3, bucket: str, page_size: int = 1000) -> dict:
    pages = objects = 0
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=bucket, PaginationConfig={"PageSize": page_size}):
        pages += 1
        objects += len(page.get("Contents", []))
    return {"bucket": bucket, "objects": objects, "pages": pages}


def build_report(instances, volumes, buckets, region: str, account: str) -> dict:
    stopped = [i for i in instances if i["state"] == "stopped"]
    orphans = [v for v in volumes if not v["attached"]]
    missing = {
        "instances": sorted(i["id"] for i in instances if not i["owner"]),
        "volumes": sorted(v["id"] for v in volumes if not v["owner"]),
        "buckets": sorted(b["name"] for b in buckets if b["tags_known"] and not b["owner"]),
    }
    return {
        "account": account,
        "region": region,
        "stopped_instances": sorted(i["id"] for i in stopped),
        "unattached_volumes": sorted(v["id"] for v in orphans),
        "unattached_gib": sum(v["size_gib"] for v in orphans),
        "missing_owner": missing,
        "buckets_unreadable": sorted(b["name"] for b in buckets if not b["tags_known"]),
    }


def has_findings(report: dict) -> bool:
    return bool(report["stopped_instances"] or report["unattached_volumes"] or any(report["missing_owner"].values()))


def fix_tags(ec2, s3, report: dict, value: str, dry_run: bool) -> list[str]:
    """Add Owner=<value> to everything that lacks it. Returns one line per action. Never removes tags."""
    actions = []
    ids = report["missing_owner"]["instances"] + report["missing_owner"]["volumes"]
    for rid in ids:
        if dry_run:
            try:  # DryRun=True asks AWS "would this be allowed?" without doing it
                ec2.create_tags(Resources=[rid], Tags=[{"Key": OWNER, "Value": value}], DryRun=True)
            except ClientError as exc:
                if exc.response["Error"]["Code"] != "DryRunOperation":  # DryRunOperation means: allowed
                    raise
        else:
            ec2.create_tags(Resources=[rid], Tags=[{"Key": OWNER, "Value": value}])
        actions.append(f"{'would tag' if dry_run else 'tagged'} {rid} {OWNER}={value}")
    for name in report["missing_owner"]["buckets"]:
        if not dry_run:
            # put_bucket_tagging REPLACES the whole tag set: read the existing tags and add to them
            existing = bucket_tags(s3, name) or {}
            existing[OWNER] = value
            s3.put_bucket_tagging(Bucket=name, Tagging={"TagSet": [{"Key": k, "Value": v} for k, v in existing.items()]})
        actions.append(f"{'would tag' if dry_run else 'tagged'} bucket {name} {OWNER}={value}")
    return actions


def render_table(report: dict) -> str:
    m = report["missing_owner"]
    lines = [
        f"account {report['account']}  region {report['region']}",
        f"stopped instances    : {len(report['stopped_instances'])}  {' '.join(report['stopped_instances'])}",
        f"unattached volumes   : {len(report['unattached_volumes'])} ({report['unattached_gib']} GiB)  {' '.join(report['unattached_volumes'])}",
        f"missing Owner tag    : instances {len(m['instances'])}, volumes {len(m['volumes'])}, buckets {len(m['buckets'])}",
    ]
    if report["buckets_unreadable"]:
        lines.append(f"buckets unreadable   : {' '.join(report['buckets_unreadable'])}")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="cloudaudit", description="Find waste and untagged AWS resources (read-only by default).")
    p.add_argument("--region", help="AWS region (default: from the environment or profile)")
    p.add_argument("--profile", help="named profile from the shared AWS config (never keys on the command line)")
    p.add_argument("--output", choices=["table", "json"], default="table")
    p.add_argument("--count-objects", metavar="BUCKET", help="count objects in a bucket with a paginator and exit")
    p.add_argument("--fix-tags", metavar="VALUE", help="add Owner=VALUE to resources without an Owner tag")
    p.add_argument("--dry-run", action="store_true", help="with --fix-tags: show what would change, change nothing")
    p.add_argument("--yes", action="store_true", help="with --fix-tags: really apply the changes")
    args = p.parse_args(argv)
    if args.fix_tags and not (args.dry_run or args.yes):
        print("cloudaudit: --fix-tags changes resources; run with --dry-run first, then with --yes", file=sys.stderr)
        return 2
    if args.dry_run and args.yes:
        print("cloudaudit: use either --dry-run or --yes, not both", file=sys.stderr)
        return 2
    try:
        session, ec2, s3 = make_clients(args.region, args.profile)
        if args.count_objects:
            print(json.dumps(count_objects(s3, args.count_objects, page_size=3)))
            return 0
        account = session.client("sts", config=CONFIG).get_caller_identity()["Account"]
        report = build_report(find_instances(ec2), find_volumes(ec2), find_buckets(s3), session.region_name, account)
        if args.fix_tags:
            actions = fix_tags(ec2, s3, report, args.fix_tags, dry_run=args.dry_run)
            print("\n".join(actions) if actions else "nothing to tag")
            return 0
    except NoCredentialsError:
        print("cloudaudit: no AWS credentials found (environment, profile, SSO or role)", file=sys.stderr)
        return 3
    except (ClientError, BotoCoreError) as exc:
        code = exc.response["Error"]["Code"] if isinstance(exc, ClientError) else exc.__class__.__name__
        print(f"cloudaudit: AWS call failed: {code}", file=sys.stderr)
        return 3
    print(json.dumps(report, indent=2) if args.output == "json" else render_table(report))
    return 1 if has_findings(report) else 0


if __name__ == "__main__":
    sys.exit(main())
