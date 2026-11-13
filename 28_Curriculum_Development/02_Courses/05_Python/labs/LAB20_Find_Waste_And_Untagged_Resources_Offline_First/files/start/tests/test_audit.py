"""Offline tests for cloudaudit.py: moto fakes AWS inside the test process, so no network and no account are needed."""

import boto3
import cloudaudit as ca
import pytest
from botocore.exceptions import ClientError
from moto import mock_aws

REGION = "eu-west-1"


@pytest.fixture(autouse=True)
def fake_aws_env(monkeypatch, tmp_path):
    """Fake credentials, no real config files, no leftover endpoint override from the shell."""
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("AWS_DEFAULT_REGION", REGION)
    monkeypatch.setenv("AWS_CONFIG_FILE", str(tmp_path / "no-config"))
    monkeypatch.setenv("AWS_SHARED_CREDENTIALS_FILE", str(tmp_path / "no-credentials"))
    monkeypatch.delenv("AWS_ENDPOINT_URL", raising=False)
    monkeypatch.delenv("AWS_PROFILE", raising=False)


@pytest.fixture
def aws():
    with mock_aws():
        yield boto3.client("ec2", region_name=REGION), boto3.client("s3", region_name=REGION)


def launch(ec2, owner=None, stop=False):
    ami = ec2.describe_images(Owners=["amazon"])["Images"][0]["ImageId"]
    kw = {"TagSpecifications": [{"ResourceType": "instance", "Tags": [{"Key": "Owner", "Value": owner}]}]} if owner else {}
    iid = ec2.run_instances(ImageId=ami, MinCount=1, MaxCount=1, **kw)["Instances"][0]["InstanceId"]
    if stop:
        ec2.stop_instances(InstanceIds=[iid])
    return iid


def report_for(ec2, s3):
    return ca.build_report(ca.find_instances(ec2), ca.find_volumes(ec2), ca.find_buckets(s3), REGION, "123456789012")


def test_unattached_volume_is_reported_with_its_size(aws):
    ec2, s3 = aws
    vid = ec2.create_volume(AvailabilityZone=f"{REGION}a", Size=42)["VolumeId"]
    report = report_for(ec2, s3)
    assert report["unattached_volumes"] == [vid]
    assert report["unattached_gib"] == 42


# TODO (step 9): add tests for the stopped/untagged instances, a bucket without tags (NoSuchTagSet), AccessDenied
# on get_bucket_tagging (must be "unreadable", not "untagged"), --dry-run changing nothing, --fix-tags keeping the
# existing bucket tags, count_objects paging (7 objects, page size 3 -> 3 pages) and main() exit codes.
# Every test must run with: python -m pytest --disable-socket
