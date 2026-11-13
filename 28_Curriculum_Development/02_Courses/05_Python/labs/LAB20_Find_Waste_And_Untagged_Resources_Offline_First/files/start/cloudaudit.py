#!/usr/bin/env python3
"""cloudaudit.py (STARTER): find waste and untagged resources in one AWS region (read-only by default).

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
    """TODO (step 3): use the describe_volumes paginator.

    Return one dict per volume: {"id", "size_gib", "attached" (bool: has Attachments), "owner" (Owner tag or None)}.
    """
    raise NotImplementedError


def bucket_tags(s3, name: str) -> dict | None:
    """TODO (step 4): return the bucket's tags as a dict, {} when it has none, None when we could not tell.

    get_bucket_tagging raises ClientError with Error.Code "NoSuchTagSet" for a bucket without tags: that means
    "no tags". Any other error code (AccessDenied, ...) means "unknown": never report it as "untagged".
    """
    raise NotImplementedError


def find_buckets(s3) -> list[dict]:
    """TODO (step 4): one dict per bucket: {"name", "owner", "tags_known", "tags"} (list_buckets paginator)."""
    raise NotImplementedError


def count_objects(s3, bucket: str, page_size: int = 1000) -> dict:
    """TODO (step 5): count objects with the list_objects_v2 paginator and PaginationConfig={"PageSize": page_size}.

    Return {"bucket": bucket, "objects": N, "pages": P}.
    """
    raise NotImplementedError


def build_report(instances, volumes, buckets, region: str, account: str) -> dict:
    """TODO (step 6): combine the findings into one dictionary with exactly these keys:

    account, region, stopped_instances (sorted ids), unattached_volumes (sorted ids), unattached_gib (sum of sizes),
    missing_owner {instances, volumes, buckets: sorted ids/names without an Owner tag; skip buckets whose tags are unknown},
    buckets_unreadable (sorted names whose tags are unknown).
    """
    raise NotImplementedError


def has_findings(report: dict) -> bool:
    raise NotImplementedError


def fix_tags(ec2, s3, report: dict, value: str, dry_run: bool) -> list[str]:
    """TODO (step 7): add Owner=<value> to everything in report["missing_owner"]; return one line per action.

    dry_run: change nothing (for EC2 you may call create_tags(..., DryRun=True) and treat the error code
    "DryRunOperation" as "allowed"). Real run: ec2.create_tags for instances and volumes; for buckets,
    put_bucket_tagging REPLACES the whole tag set, so read the existing tags first and add to them.
    """
    raise NotImplementedError


def main(argv: list[str] | None = None) -> int:
    """TODO (step 8): argparse with --region, --profile, --output table|json, --count-objects BUCKET,
    --fix-tags VALUE, --dry-run, --yes. Rules:
      --fix-tags without --dry-run or --yes -> message on stderr, exit 2 (also exit 2 for --dry-run together with --yes)
      NoCredentialsError, ClientError, BotoCoreError -> message with the error CODE only on stderr, exit 3
      report: exit 1 if there are findings, 0 if not; table or JSON on stdout
    """
    print("cloudaudit: not implemented yet", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
