# C05-L20 Cloud SDK basics with boto3, and Azure and Google equivalents: knowledge check answers

1. **b) the environment variables.** The provider chain is ordered, and environment variables come before shared files, container roles and the instance role; the first provider that answers wins and the others are never consulted. (a) would be right only if no variables were set. The chain does not compare ages (c) and two available sources are not an error (d). This is also how a CI system overrides a machine's default role: by exporting variables.

2. **Any two of:** (a) keys on the command line are visible to other users in the process list, saved in shell history and echoed in CI logs; (b) the chain lets the same script run unchanged with an SSO profile on a laptop, workload identity in CI and an instance role on a server, with no secret in the command; (c) the chain supports *temporary* credentials that expire by themselves, while pasted keys tend to be long-lived and need rotation; (d) accepting keys encourages storing them in scripts, tickets and repositories; (e) the tool becomes simpler and safer because it never handles a secret.

3. **Missing paginators.** A single `describe_volumes()` call returns only the first page, so the report is complete in a small test account and silently partial in a large one. Fix: iterate with `ec2.get_paginator("describe_volumes").paginate()` and collect every page (check with `ec2.can_paginate(name)` that an operation has a paginator). Add a test whose data exceeds one page where the fake supports it (S3 object listing in moto does), and keep using the paginator everywhere even when your test data fits in one page.

4. **`NoSuchTagSet` means "this bucket has no tags": it belongs in the untagged list. `AccessDenied` means "unknown": you were not allowed to look.** Putting an unreadable bucket in the untagged list would make the fix mode try to tag buckets you cannot read, and would report false findings. The lab's tool keeps a separate `buckets_unreadable` list and never counts them as untagged.

5. **`bucket_owner`.**

   ```python
   from botocore.exceptions import ClientError

   def bucket_owner(s3, name):
       try:
           tags = s3.get_bucket_tagging(Bucket=name)["TagSet"]
       except ClientError as exc:
           if exc.response["Error"]["Code"] == "NoSuchTagSet":
               return None
           raise
       return {t["Key"]: t["Value"] for t in tags}.get("Owner")
   ```

   Only the expected code is handled; every other error propagates so that the caller can decide (report it as unknown, exit 3, and so on). Note that a bucket with tags but no `Owner` also returns `None`.

6. **`put_bucket_tagging` replaces the whole tag set.** Sending a list with only `Owner` deleted the `Environment` tag. Fix: read the current tags with `get_bucket_tagging` (treat `NoSuchTagSet` as an empty set), add or change `Owner` in that dictionary, and write the merged list back. Add a test, as the lab does, that creates a bucket with `Env=dev`, tags it with `Owner` and asserts that both tags exist. (`ec2.create_tags` is different: it adds or updates only the tags you name.)

7. **A moto test for unattached volumes.**

   ```python
   import boto3
   from moto import mock_aws
   import cloudaudit as ca

   @mock_aws
   def test_exactly_one_volume_is_unattached():
       ec2 = boto3.client("ec2", region_name="eu-west-1")
       ami = ec2.describe_images(Owners=["amazon"])["Images"][0]["ImageId"]
       iid = ec2.run_instances(ImageId=ami, MinCount=1, MaxCount=1)["Instances"][0]["InstanceId"]
       attached = ec2.create_volume(AvailabilityZone="eu-west-1a", Size=8)["VolumeId"]
       ec2.attach_volume(VolumeId=attached, InstanceId=iid, Device="/dev/sdf")
       orphan = ec2.create_volume(AvailabilityZone="eu-west-1a", Size=8)["VolumeId"]
       volumes = ca.find_volumes(ec2)
       assert [v["id"] for v in volumes if not v["attached"]] == [orphan]
   ```

   The instance's own root volume is attached too, so it does not appear in the unattached list; fake credentials (`AWS_ACCESS_KEY_ID=testing`...) are supplied by `mock_aws` or a fixture, and `--disable-socket` proves no network use. (The lesson's lab tests add `monkeypatch.setenv` fixtures to be explicit.)

8. **(a) CLI:** `aws ec2 describe-instances --query ...` is the fastest way to look once; no program is needed. **(b) IaC (Terraform or similar):** production networks and clusters are desired state that must be reviewable, repeatable and tracked in a state file; a script that creates them has no plan, no drift detection and no clean destroy. **(c) SDK:** a scheduled audit needs loops, pagination, error handling, tests and output formats, which a shell pipeline handles poorly and Terraform does not do at all.

9. **`DryRun=True` asks AWS to check permissions and parameters without performing the change.** The call always raises `ClientError`: with code **`DryRunOperation`** when the call *would have* succeeded, and `UnauthorizedOperation` when you are not allowed to do it. Most other services, S3 included, have no equivalent parameter, so a tool that supports several services needs its own dry-run path that skips the call and prints what it would do. Even for EC2 the tool's `--dry-run` is the uniform interface for the user.

10. **Azure:** `azure-identity`'s `DefaultAzureCredential` (environment, workload identity, managed identity, developer tools such as the Azure CLI) and a service client whose list call returns a lazy iterator, for example `ComputeManagementClient(...).virtual_machines.list_all()`; the identity platform is Microsoft Entra ID. **Google:** Application Default Credentials through `google-auth` (`GOOGLE_APPLICATION_CREDENTIALS`, the gcloud ADC file, the metadata server) and a client such as `compute_v1.InstancesClient().aggregated_list(project=...)`, also lazy. **Shared safety controls (any one):** no secrets in code via a credential chain; read-only identities for audits; a dry run or a `--dry-run` flag before writes; testing against a fake or emulator before a real account.
