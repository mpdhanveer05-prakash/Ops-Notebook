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


def test_stopped_and_untagged_instances(aws):
    ec2, s3 = aws
    running_owned = launch(ec2, owner="alice")
    stopped_untagged = launch(ec2, stop=True)
    report = report_for(ec2, s3)
    assert report["stopped_instances"] == [stopped_untagged]
    assert running_owned not in report["missing_owner"]["instances"]
    assert stopped_untagged in report["missing_owner"]["instances"]


def test_bucket_without_any_tags_counts_as_untagged(aws):
    ec2, s3 = aws
    s3.create_bucket(Bucket="no-tags", CreateBucketConfiguration={"LocationConstraint": REGION})
    s3.create_bucket(Bucket="owned", CreateBucketConfiguration={"LocationConstraint": REGION})
    s3.put_bucket_tagging(Bucket="owned", Tagging={"TagSet": [{"Key": "Owner", "Value": "dba"}]})
    assert report_for(ec2, s3)["missing_owner"]["buckets"] == ["no-tags"]


def test_access_denied_is_unreadable_not_untagged(aws, monkeypatch):
    ec2, s3 = aws
    s3.create_bucket(Bucket="locked", CreateBucketConfiguration={"LocationConstraint": REGION})

    def denied(**kwargs):
        raise ClientError({"Error": {"Code": "AccessDenied", "Message": "no"}}, "GetBucketTagging")

    monkeypatch.setattr(s3, "get_bucket_tagging", denied)
    report = report_for(ec2, s3)
    assert report["buckets_unreadable"] == ["locked"]
    assert report["missing_owner"]["buckets"] == []  # we do not guess


def test_fix_tags_dry_run_changes_nothing(aws):
    ec2, s3 = aws
    iid = launch(ec2)
    before = report_for(ec2, s3)
    actions = ca.fix_tags(ec2, s3, before, "unassigned", dry_run=True)
    assert any(iid in a and a.startswith("would tag") for a in actions)
    assert iid in report_for(ec2, s3)["missing_owner"]["instances"]


def test_fix_tags_keeps_existing_bucket_tags(aws):
    ec2, s3 = aws
    s3.create_bucket(Bucket="tmp", CreateBucketConfiguration={"LocationConstraint": REGION})
    s3.put_bucket_tagging(Bucket="tmp", Tagging={"TagSet": [{"Key": "Env", "Value": "dev"}]})
    ca.fix_tags(ec2, s3, report_for(ec2, s3), "unassigned", dry_run=False)
    assert ca.tag_map(s3.get_bucket_tagging(Bucket="tmp")["TagSet"]) == {"Env": "dev", "Owner": "unassigned"}


def test_count_objects_pages(aws):
    ec2, s3 = aws
    s3.create_bucket(Bucket="app-logs", CreateBucketConfiguration={"LocationConstraint": REGION})
    for i in range(7):
        s3.put_object(Bucket="app-logs", Key=f"k{i}", Body=b"x")
    assert ca.count_objects(s3, "app-logs", page_size=3) == {"bucket": "app-logs", "objects": 7, "pages": 3}


def test_main_refuses_fix_tags_without_dry_run_or_yes(aws, capsys):
    assert ca.main(["--fix-tags", "unassigned"]) == 2
    assert "--dry-run" in capsys.readouterr().err


def test_main_reports_findings_with_exit_1(aws, capsys):
    ec2, _ = aws
    ec2.create_volume(AvailabilityZone=f"{REGION}a", Size=1)
    assert ca.main(["--output", "json"]) == 1
    assert '"unattached_gib": 1' in capsys.readouterr().out
