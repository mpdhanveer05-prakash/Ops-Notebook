---
id: C05-L20
course: C05
module: C05-M6
title: Cloud SDK basics with boto3, and Azure and Google equivalents
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C05-L19]
environment: local
cost: "Free (moto mock). Optional stretch against your own AWS account uses read-only Describe/List calls only: USD 0, no resources created."
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17)", "boto3 1.44.2 / botocore 1.44.2", "moto 5.2.5 (local AWS mock, in-process and server mode)", "pytest 9.2.0 with pytest-socket 0.8.1", "azure-identity 1.27.0 and google-auth 2.62.2 (credential examples only)"]
diagrams: [C05-D07]
labs: [C05-LAB20]
browser: null
deprecations: [DEP-17, DEP-18]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Cloud SDK basics with boto3, and Azure and Google equivalents

## 1. Lesson introduction

Finance sends the platform team a question: "Which of our cloud resources are costing money and belong to nobody?" The honest answer is buried across consoles: instances someone stopped last quarter and forgot (a stopped instance stops costing compute but its disks keep billing), disk volumes left behind when instances were deleted, storage buckets nobody tagged with an owner. You could click through every region, or you could write forty lines of Python that ask the cloud's API the same question and print a list.

A **cloud SDK** (software development kit) is a library that wraps a cloud provider's API: instead of building signed HTTP requests by hand, you call `ec2.describe_volumes()` and get Python dictionaries back. AWS's SDK for Python is **boto3**; Microsoft and Google have equivalents. Scripts written with an SDK are the glue of cloud operations: inventories, audits, scheduled clean-ups, event handlers.

Cloud automation is also where mistakes cost real money and cause real outages, and where leaked credentials are expensive. So this lesson teaches the safe path from the start: **credentials are never written in code** (the SDK finds them through a provider chain), **reading comes before writing** (a read-only report first, then a guarded fix mode with a dry run), and **everything is tested offline** with **moto**, a local fake of AWS, so you need no account and spend nothing.

**The problem this lesson solves:** scripting a cloud account safely: authenticating without secrets in code, listing large result sets completely, handling errors and throttling, and proving the code correct without touching a real account.

## 2. Prerequisites

- `brewctl`-style CLIs and exit codes (C05-L15), tests with pytest (C05-L16), packaging basics (C05-L18) and concurrency (C05-L19), the last mainly for the idea of caps and rate limits.
- Basic cloud vocabulary from C01-L17: a region, an instance (virtual machine), a block volume, an object storage bucket, a tag (a key and value label on a resource).
- Python 3.12 or newer and a virtual environment.
- **No cloud account is required.** The optional stretch at the end of the lab uses your own AWS account with read-only calls and creates nothing.

**Self-check:**
1. Why is `requests.get(url, headers={"Authorization": f"Bearer {TOKEN}"})` with `TOKEN = "abc123"` written in the source a problem, even in a private repository?
2. What does an HTTP 403 mean, as opposed to a 404?
3. What is the difference between an environment variable and a command-line argument for passing a secret to a process?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the credential provider chain and configure profiles without hard-coding keys.
2. **Use** boto3 clients, paginators, waiters and error codes to inventory and tag resources.
3. **Test** cloud automation locally with moto so no account or money is needed.
4. **Compare** the equivalent patterns in the Azure SDK for Python (azure-identity) and Google Cloud client libraries.

## 4. Conceptual explanation

### 4.1 SDK, CLI or infrastructure as code?

Three ways to automate a cloud, each right for a different job:

| Tool | Style | Best for | Not for |
|---|---|---|---|
| **CLI** (`aws`, `az`, `gcloud`) | Commands you type or put in shell scripts | Interactive exploring, one-liners, short shell scripts, quick `--query` filters | Logic with loops, error handling and tests |
| **SDK** (boto3, azure-*, google-cloud-*) | Python code calling the API | Inventories and audits, reports, glue between systems, event-driven functions, anything needing real logic and tests | Describing a whole environment that must exist in a known state |
| **Infrastructure as code** (Terraform, Bicep, CloudFormation; C13) | You *declare* the desired state; the tool computes and applies the difference | Creating and changing long-lived infrastructure repeatably, with review and a state record | Questions ("what is unused?") and one-off clean-ups |

A rule of thumb: **declare what should exist (IaC); script what you need to find out or do once (SDK).** If you find yourself writing a Python script that creates your VPC and servers, you are rebuilding a worse Terraform. If you find yourself running Terraform to ask "which volumes are unattached", you have the wrong tool. All three call the same cloud API underneath and use the same credentials.

### 4.2 boto3: sessions, clients, resources and regions

boto3 is built on **botocore**, the library that knows every AWS service's operations from data files. Three objects matter:

- A **session** (`boto3.Session()`) holds configuration: which credentials, which profile, which region. `boto3.client(...)` uses a default session behind the scenes; create an explicit one when you need a named profile or several regions.
- A **client** is a low-level object with one Python method per API operation, named in snake case: `ec2.describe_instances()`, `s3.list_buckets()`. Methods take keyword arguments and return plain dictionaries that mirror the API's JSON. Clients exist for every service and are the thing to learn.
- A **resource** (`boto3.resource("s3")`) is an object-oriented wrapper (`bucket.objects.all()`) for a few services. The resource interface is in maintenance mode: it receives no new features, so new code should prefer clients, and the lab uses clients only.

```python
import boto3

session = boto3.Session(profile_name="audit", region_name="eu-west-1")   # profile and region are optional
ec2 = session.client("ec2")
response = ec2.describe_instances()          # a dict: {"Reservations": [...], "ResponseMetadata": {...}}
```

**Regions.** Most AWS services are regional: an EC2 client created for `eu-west-1` sees only instances there. A script that must cover all regions loops over region names (`ec2.describe_regions()` lists the enabled ones) and creates one client per region. The region comes from, in order: the `region_name` argument, the `AWS_DEFAULT_REGION` environment variable, or the `region` of the chosen profile in `~/.aws/config`; if none exists, boto3 raises `NoRegionError`. S3 bucket *names* are global, but each bucket lives in one region.

**Endpoints.** Every client talks to a service endpoint URL that boto3 derives from the service and region. The environment variable `AWS_ENDPOINT_URL` (and the `endpoint_url` argument) overrides it. That single setting is how the lab points unchanged code at a local fake: your script contains no test-only branches.

### 4.3 The credential provider chain

When you create a client with no keys, boto3 searches for credentials in a fixed order called the **credential provider chain** and uses the first provider that answers. Diagram C05-D07 shows it. The order recorded from botocore 1.44.2 on the lesson machine, simplified:

1. Keys passed explicitly to the client or session (never do this in real code).
2. **Environment variables:** `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` (and `AWS_SESSION_TOKEN` for temporary credentials).
3. **Assume role:** a profile in `~/.aws/config` with `role_arn` and a source profile.
4. **Web identity:** a token file named in `AWS_WEB_IDENTITY_TOKEN_FILE`, used by Kubernetes service accounts and CI systems that sign jobs with OIDC (C11, C15).
5. **IAM Identity Center (SSO):** a profile configured with `aws configure sso`; you log in with a browser (`aws sso login --profile NAME`) and get short-lived credentials cached on disk.
6. **Shared credentials file:** `~/.aws/credentials`, with `[profile]` sections.
7. **Credential process** and the **shared config file** (`~/.aws/config`) keys.
8. **Container role:** the temporary credentials of an ECS task.
9. **Instance role:** credentials fetched from the EC2 **instance metadata service** (IMDS) for the instance's attached role.

Why this matters in practice:

- **Your code never mentions a key.** The same script runs on your laptop (SSO profile), in CI (web identity or environment variables injected by the CI system) and on a server (instance role) without edits. It is the main reason not to pass keys in code.
- **Prefer temporary credentials** (SSO, assumed roles, instance and workload roles) to long-lived access keys: they expire on their own, so a leaked one stops working within hours. A long-lived key in a file is a liability that someone must rotate.
- **Know which source won.** `boto3.Session().get_credentials().method` tells you (section 7.2). "It works on my machine, fails in CI" is nearly always a different link of the chain answering. `sts.get_caller_identity()` returns the account and the identity you are acting as, and is the first call to make when something is denied.
- **Profiles select a named set of settings:** `AWS_PROFILE=audit` or `boto3.Session(profile_name="audit")`. Never commit `~/.aws/credentials`, and never print credentials to logs.

**What changed (DEP-17).** Older tutorials assume a 12-month AWS Free Tier for every new account. For accounts created since July 2025 AWS offers a credit-based plan: a free plan lasting up to 6 months with a credit allowance, after which the account must be upgraded to a paid plan to keep running. Whatever you read, set a budget alert, delete what you create, and note that this lesson's lab needs no AWS account at all because moto is local.

### 4.4 Paginators and waiters

**Paginators.** AWS list and describe calls return results in pages (a limited number of items plus a token for the next page). Calling `describe_volumes()` once looks fine in a test account and silently returns a partial list in a big one. A paginator loops for you:

```python
volumes = []
for page in ec2.get_paginator("describe_volumes").paginate():
    volumes.extend(page["Volumes"])
```

`paginate()` accepts the operation's own filters (`Filters=[...]`) and a `PaginationConfig={"PageSize": 100, "MaxItems": 1000}`. Use a paginator for every list operation that has one (`ec2.can_paginate("describe_volumes")` tells you), even when your test data fits in one page.

**Waiters.** Some operations are asynchronous: after `run_instances`, the instance exists but is not yet running. A **waiter** polls until a condition is true:

```python
ec2.get_waiter("instance_running").wait(InstanceIds=ids)                       # polls every 15 s, up to 40 times
ec2.get_waiter("volume_available").wait(VolumeIds=[vid], WaiterConfig={"Delay": 5, "MaxAttempts": 24})
```

A waiter that runs out of attempts raises `WaiterError`, so a script never proceeds on an assumption. Use waiters instead of `time.sleep(30)`: they finish as soon as the condition holds and they fail loudly.

### 4.5 Errors, throttling and retries

Every API failure from the service becomes a **`botocore.exceptions.ClientError`**. The useful part is the error **code**:

```python
from botocore.exceptions import ClientError

try:
    tags = s3.get_bucket_tagging(Bucket=name)["TagSet"]
except ClientError as exc:
    code = exc.response["Error"]["Code"]            # e.g. "NoSuchTagSet", "AccessDenied", "NoSuchBucket"
    status = exc.response["ResponseMetadata"]["HTTPStatusCode"]
    if code == "NoSuchTagSet":
        tags = []                                    # an expected answer: the bucket simply has no tags
    else:
        raise
```

Rules for handling errors:

- **Branch on the code, not the message text,** which can change.
- **An error is not "nothing".** `NoSuchTagSet` means "no tags". `AccessDenied` means "you may not know". A report that treats every exception as "untagged" would tag or delete the wrong things. The lab's tool lists unreadable buckets separately.
- **Errors that are not responses** (no credentials, no network, DNS failure, timeouts) are `BotoCoreError` subclasses such as `NoCredentialsError`, `EndpointConnectionError`, `ConnectTimeoutError`. Catch both families at the edge of your program and map them to exit codes (C05-L15): here 3.
- **Throttling.** AWS limits the rate of API calls per account and region and answers with codes such as `Throttling`, `ThrottlingException` or `RequestLimitExceeded`. boto3 **retries** throttled and transient errors automatically with exponential backoff and jitter. Configure it per client:

```python
from botocore.config import Config

cfg = Config(retries={"mode": "standard", "max_attempts": 5}, connect_timeout=3, read_timeout=10)
ec2 = boto3.client("ec2", config=cfg)
```

`mode` is `standard` (the current default; 3 attempts in total by default), `adaptive` (also slows the client down when it sees throttling; useful for bulk jobs, experimental), or the older `legacy`. Set explicit connect and read **timeouts** as you did for HTTP clients in C05-L19. Retries are a loop you did not write: remember them when you reason about how long a call can take and how much load your script creates.

### 4.6 Read-only first: dry runs and least privilege

Cloud calls come in two families: **read** (`Describe*`, `List*`, `Get*`) and **write** (`Create*`, `Put*`, `Delete*`, `Terminate*`, `Tag*`). A new script should be built and run read-only first, and a write mode must be a deliberate, guarded addition:

- **Separate the report from the fix.** The report computes findings from read calls. The fix mode takes the report as input and does only what the report lists.
- **`--dry-run` as a real code path.** Print exactly what would change; change nothing. For EC2 write calls, AWS offers a `DryRun=True` parameter: the call checks your permissions and parameters and always raises an error whose code is `DryRunOperation` if the call *would have* succeeded (and `UnauthorizedOperation` if it would not). Most other services, including S3, have no such parameter, so your own dry run must skip the call.
- **Know each API's write semantics.** `ec2.create_tags` adds or updates the tags you name. S3's `put_bucket_tagging` **replaces the entire tag set**: tagging a bucket by sending only `Owner` silently deletes its other tags. Read, merge, write.
- **Require explicit consent for writes** (`--yes`), as in C05-L15, and make the safe path the default.
- **Least privilege.** The identity running an audit should be able to read and nothing else. A policy for the report in this lesson needs only `ec2:DescribeInstances`, `ec2:DescribeVolumes`, `s3:ListAllMyBuckets`, `s3:GetBucketTagging` and `sts:GetCallerIdentity`; the fix mode additionally needs `ec2:CreateTags` and `s3:PutBucketTagging`. Writing IAM policies properly is covered in C17; here the point is that **the report's role should be unable to run the fix**, which turns a bug into a denied call instead of an incident.

### 4.7 Testing with moto, offline

**moto** is a library that emulates many AWS services in memory. It runs in two modes:

- **In-process:** decorate a test or use a `with mock_aws():` block. While it is active, moto intercepts boto3 calls inside your Python process: no server, no sockets. Tests create fake resources through boto3 itself (`ec2.run_instances(...)`), run your code, and assert. Setup per test is a few hundred milliseconds.
- **Server mode:** `python -m moto.server -p 5199` starts a local HTTP server that speaks the AWS API. You point any client at it with `AWS_ENDPOINT_URL=http://127.0.0.1:5199`, including the AWS CLI, other languages and your finished script run as a subprocess. Server mode is how the lab seeds a known "account" and runs the tool end to end.

Rules that keep fake-cloud testing safe and honest:

- **Fake credentials only.** botocore refuses to sign requests without credentials, so tests set `AWS_ACCESS_KEY_ID=testing` and `AWS_SECRET_ACCESS_KEY=testing`. They are not secrets, and they are useless against the real AWS: that is the safety net if a test escapes the mock. Also point `AWS_CONFIG_FILE` and `AWS_SHARED_CREDENTIALS_FILE` at non-existent files in tests so that your real profile can never answer the chain.
- **Block the network in tests** (`pytest --disable-socket`, C05-L16) so an escaped call fails loudly instead of reaching a real service.
- **Moto proves your logic, not the cloud.** It does not enforce IAM permissions, quotas, throttling or every paging detail (in the version used here `describe_instances` and `describe_volumes` ignore `MaxResults`, so they return a single page, while S3 object listing pages correctly). Use it for decisions, parsing and error paths; then run read-only against a real account to see real data shapes.
- **Seed a known world and compute the expected answer independently,** then compare. The lab's `seed.py` records a ground truth file while it creates resources; the report must match it exactly.

### 4.8 Azure and Google equivalents

The patterns are the same in every cloud: find credentials without keys in code, call a service client, iterate lazily over paged results, handle typed errors. Only the names change.

| Pattern | AWS (boto3) | Azure (Python SDK) | Google Cloud |
|---|---|---|---|
| Authentication library | botocore credential chain | `azure-identity`: `DefaultAzureCredential` | `google-auth`: Application Default Credentials (ADC) |
| Where it looks | env, assumed role, web identity, SSO, shared files, container, instance role | env, workload identity, managed identity, shared token cache, VS Code, `az` CLI, Azure PowerShell, `azd` (see 7.7) | `GOOGLE_APPLICATION_CREDENTIALS`, the file from `gcloud auth application-default login`, the metadata server on Compute Engine, GKE, Cloud Run |
| Identity naming | IAM users and roles | **Microsoft Entra ID** (formerly Azure Active Directory) service principals and managed identities | service accounts, workload identity |
| Client | `boto3.client("ec2")` | `ComputeManagementClient(credential, subscription_id)` from `azure-mgmt-compute` | `compute_v1.InstancesClient()` from `google-cloud-compute` |
| List instances | `describe_instances` paginator | `client.virtual_machines.list_all()` (a lazy iterator) | `client.aggregated_list(project=...)` (lazy iterator) |
| Scope of a call | account and region | subscription and resource group | project and zone |
| Dry run for writes | `DryRun=True` on some EC2 calls | none in general; use `what-if` in Bicep or ARM, or a read-only role | none in general; use a read-only service account |
| Local fake | moto | Azurite for storage; few full mocks | emulators for some products (Pub/Sub, Firestore); few full mocks |

The shape of the code is the same:

```python
# Azure (shown, not run in this lesson: it needs a subscription)
from azure.identity import DefaultAzureCredential
from azure.mgmt.compute import ComputeManagementClient

credential = DefaultAzureCredential()                      # no secrets in code
compute = ComputeManagementClient(credential, subscription_id)
for vm in compute.virtual_machines.list_all():             # pages are fetched lazily as you iterate
    print(vm.name, (vm.tags or {}).get("Owner"))
```

```python
# Google Cloud (shown, not run in this lesson: it needs a project)
from google.cloud import compute_v1

client = compute_v1.InstancesClient()                      # uses Application Default Credentials
for zone, scoped in client.aggregated_list(project=project_id):
    for instance in scoped.instances:
        print(zone, instance.name, instance.labels.get("owner"))
```

**What changed (DEP-18).** Azure Active Directory was renamed **Microsoft Entra ID** in 2023. SDK documentation, portal screens and error messages now say Entra ID; the older `AzureAD` and `MSOnline` PowerShell modules are retired, and the Python `azure-identity` library is the supported way to authenticate. If you see `adal`, the old Azure Active Directory Authentication Library for Python, in an older tutorial, replace it with `azure-identity`. Google calls tags on most resources **labels** (and uses "tags" for a different network and policy feature), another reminder to read each cloud's vocabulary.

## 5. Architecture and working principles

The lab's tool, `cloudaudit.py`, follows the same layering as `brewctl`: small functions that take clients as arguments (so tests can pass a client made inside `mock_aws()`), one place that builds clients, and a thin `main`. Which credentials it uses is decided by the SDK's chain, shown in the diagram:

```mermaid
%% C05-D07 Credential provider chain (where the SDK looks for credentials)
%% Used in: C05-L20. Alt text: A flowchart of how a cloud SDK finds credentials without keys in code: boto3 tries each provider in order (explicit arguments, environment variables, assumed role, web identity, SSO, shared credentials file, credential process, config file, container role, instance role) and uses the first that returns credentials; Azure's DefaultAzureCredential and Google's application default credentials follow the same idea with their own ordered lists, and if nothing answers the call fails with a no-credentials error.
flowchart TD
    CALL["Your code: boto3.client('ec2')<br/>(no keys in the code)"] --> ARGS{"Keys passed<br/>explicitly?"}
    ARGS -->|"yes (avoid)"| USE["Use those credentials<br/>and sign the request"]
    ARGS -->|"no"| ENV{"1. Environment variables<br/>AWS_ACCESS_KEY_ID + AWS_SECRET_ACCESS_KEY"}
    ENV -->|"found"| USE
    ENV -->|"not set"| ROLE{"2. Profile with role_arn<br/>(assume role)"}
    ROLE -->|"found"| USE
    ROLE -->|"no"| WEB{"3. Web identity token<br/>AWS_WEB_IDENTITY_TOKEN_FILE<br/>(Kubernetes, CI OIDC)"}
    WEB -->|"found"| USE
    WEB -->|"no"| SSO{"4. IAM Identity Center (SSO)<br/>profile + cached login"}
    SSO -->|"found"| USE
    SSO -->|"no"| SHARED{"5. Shared credentials file<br/>~/.aws/credentials [profile]"}
    SHARED -->|"found"| USE
    SHARED -->|"no"| PROC{"6. credential_process<br/>and config file keys<br/>~/.aws/config"}
    PROC -->|"found"| USE
    PROC -->|"no"| CONT{"7. Container role<br/>(ECS task role endpoint)"}
    CONT -->|"found"| USE
    CONT -->|"no"| IMDS{"8. Instance role<br/>EC2 metadata service"}
    IMDS -->|"found"| USE
    IMDS -->|"no"| FAIL["NoCredentialsError<br/>(exit 3 in cloudaudit)"]
    USE --> REQ["Signed request to the endpoint<br/>real AWS, or AWS_ENDPOINT_URL=127.0.0.1 (moto)"]
    AZ["Azure: DefaultAzureCredential<br/>environment, workload identity, managed identity,<br/>shared token cache, VS Code, az CLI, Azure PowerShell, azd"] -.->|"same idea, own order"| ENV
    GCP["Google: Application Default Credentials<br/>GOOGLE_APPLICATION_CREDENTIALS, gcloud ADC file,<br/>metadata server (Compute, GKE, Cloud Run)"] -.->|"same idea, own order"| ENV
```

*Figure C05-D07: where the SDK looks for credentials, in order, and what happens when nothing answers.*

1. **Your code asks for a client and names no key.** `boto3.client("ec2")` starts a search; passing keys explicitly is the escape hatch you avoid.
2. **Environment variables are checked first,** so a CI system or a test can override everything else by exporting two variables.
3. **Role-based and token-based providers come next:** assumed roles from the config file, web identity tokens (Kubernetes service accounts and CI OIDC logins), then IAM Identity Center (SSO) with its cached short-lived login.
4. **File-based credentials follow:** the shared credentials file and config file, selected by `AWS_PROFILE` or `profile_name`.
5. **Compute-attached roles are last:** the ECS task role endpoint and the EC2 instance metadata service, which is why a script on a server with a role needs no configuration at all.
6. **The first provider that answers wins;** if none does, `NoCredentialsError` is raised, which `cloudaudit` maps to exit code 3. Azure's `DefaultAzureCredential` and Google's Application Default Credentials implement the same idea with their own lists (dotted arrows).
7. **The signed request goes to the endpoint:** real AWS by default, or a local moto server when `AWS_ENDPOINT_URL` is set. Nothing else in the script changes.

**Alt text:** A flowchart of how a cloud SDK finds credentials without keys in code: boto3 tries each provider in order (explicit arguments, environment variables, assumed role, web identity, SSO, shared credentials file, credential process, config file, container role, instance role) and uses the first that returns credentials; Azure's DefaultAzureCredential and Google's application default credentials follow the same idea with their own ordered lists, and if nothing answers the call fails with a no-credentials error.

How `cloudaudit.py` turns the API into a report:

| Step | Calls (all read-only) | Result |
|---|---|---|
| Who am I | `sts.get_caller_identity` | account id, printed in the report |
| Instances | `describe_instances` paginator | id, state, `Name` and `Owner` tags |
| Volumes | `describe_volumes` paginator | id, size, attached or not, `Owner` tag |
| Buckets | `list_buckets` paginator, then `get_bucket_tagging` for each | `Owner` tag, or "unknown" if the tags cannot be read |
| Report | pure Python | stopped instances, unattached volumes with total GiB, resources missing `Owner` |
| Fix (optional) | `create_tags` (dry run first), `put_bucket_tagging` with merged tags | only with `--dry-run` or `--yes` |

Exit codes follow the contract from C05-L15: 0 nothing found, 1 findings, 2 bad input (including `--fix-tags` without `--dry-run` or `--yes`), 3 an AWS error.

## 6. Real-world engineering examples

- **The forgotten disks.** A team deleted a set of test instances but kept the volumes (the "delete on termination" flag was off). Months later a scheduled report listed 14 unattached volumes totalling 2 TiB. A weekly script like the lab's report catches this class of leak without anyone opening a console. (Illustrative figures.)
- **Tag-or-quarantine policy.** A company requires an `Owner` tag on every resource. A scheduled job lists everything without it, posts the list to the owning team's channel and, after a grace period, runs the guarded fix mode to stop unowned instances. The dry run is part of the review: the proposed changes are printed in the pipeline before anyone approves.
- **The `put_bucket_tagging` overwrite.** A one-line "add the cost-centre tag to all buckets" script replaced each bucket's whole tag set, deleting the `Environment` and `Backup` tags that other automation depended on, and a backup job silently stopped. Reading the existing tags and merging fixed it; the test that now guards it is in the lab.
- **The CI job that used the wrong identity.** A pipeline passed locally and failed with `AccessDenied` in CI. Printing `sts.get_caller_identity()` at the start of the job showed it was running as the runner's instance role, not the intended deployment role, because an environment variable was missing. The credential chain answered with the next link.
- **Throttled at scale.** A script made one `describe_instances` call per instance ID for 3,000 instances and hit `RequestLimitExceeded`. One paginated call with filters returned everything in a handful of requests. Fewer, larger calls plus the SDK's retries beat parallelism against an API quota (the cap and rate-limit ideas of C05-L19 apply here too).

## 7. Technical demonstration

Recorded on Windows 11 with Git Bash and CPython 3.13.17, using boto3 and botocore 1.44.2, moto 5.2.5, pytest 9.2.0, azure-identity 1.27.0 and google-auth 2.62.2. Every command uses **fake credentials and a local moto endpoint**; nothing reached AWS. The commands are the same on Ubuntu 24.04. The fake-AWS environment used in a shell (Bash):

```bash
export AWS_ENDPOINT_URL=http://127.0.0.1:5199 AWS_ACCESS_KEY_ID=testing AWS_SECRET_ACCESS_KEY=testing AWS_DEFAULT_REGION=eu-west-1
```

### 7.1 The provider chain, as botocore implements it

```bash
python - <<'EOF'
import botocore.session
from botocore import credentials
resolver = credentials.create_credential_resolver(botocore.session.get_session())
print([type(p).__name__ + ":" + p.METHOD for p in resolver.providers])
EOF
```

```text
['EnvProvider:env', 'AssumeRoleProvider:assume-role', 'AssumeRoleWithWebIdentityProvider:assume-role-with-web-identity', 'SSOProvider:sso', 'SharedCredentialProvider:shared-credentials-file', 'LoginProvider:login', 'ProcessProvider:custom-process', 'ConfigProvider:config-file', 'OriginalEC2Provider:ec2-credentials-file', 'BotoProvider:boto-config', 'ContainerProvider:container-role', 'InstanceMetadataProvider:iam-role']
```

This list is data from the installed library, so it is the authority for your version; new providers appear over time (this one has a `login` provider for console sign-in credentials, which older tutorials do not mention), and legacy ones remain at the end.

### 7.2 Which provider answered, and what profiles do

Two temporary files with obviously fake keys stand in for `~/.aws/credentials` and `~/.aws/config`, selected with `AWS_SHARED_CREDENTIALS_FILE` and `AWS_CONFIG_FILE`:

```text
# credentials:  [default] aws_access_key_id=fake-key-default   [lab] aws_access_key_id=fake-key-lab
# config:       [default] region=eu-west-1                     [profile lab] region=eu-central-1
files only                   method=shared-credentials-file  key=fake-key-default   region=eu-west-1
AWS_PROFILE=lab              method=shared-credentials-file  key=fake-key-lab       region=eu-central-1
plus AWS_ACCESS_KEY_ID       method=env                      key=fake-key-env       region=eu-central-1
```

and with no variables and no files at all:

```text
boto3.Session().get_credentials()  ->  None     (a client call would raise NoCredentialsError)
```

Three lessons: the profile selects both keys and region; environment variables beat the files (the last line still has the region of the `lab` profile but the keys from the environment); and `get_credentials().method` is how you find out who answered. (`AWS_EC2_METADATA_DISABLED=true` was set so the last check did not wait for the instance metadata service.)

### 7.3 A moto test, in process, with the network disabled

```python
# t_inproc.py
import boto3
from moto import mock_aws

@mock_aws
def test_orphan_volume_found():
    ec2 = boto3.client("ec2", region_name="eu-west-1")
    vid = ec2.create_volume(AvailabilityZone="eu-west-1a", Size=20)["VolumeId"]
    pages = ec2.get_paginator("describe_volumes").paginate()
    free = [v["VolumeId"] for p in pages for v in p["Volumes"] if not v["Attachments"]]
    assert free == [vid]
```

```bash
python -m pytest -q --disable-socket t_inproc.py
```

```text
.                                                                        [100%]
1 passed in 3.57s
```

`mock_aws` supplies fake credentials and intercepts the calls inside the process, so the test passes even though `--disable-socket` forbids network access. The first moto test in a process takes seconds because the fake EC2 loads its image catalogue (about 1,300 images); later tests are faster.

### 7.4 Server mode: seed a known account, report, dry run, fix

```bash
python -m moto.server -H 127.0.0.1 -p 5199 &
python seed.py truth.json
python cloudaudit.py; echo "exit $?"
```

```text
seeded 6 instances, 11 volumes, 4 buckets in eu-west-1
account 123456789012  region eu-west-1
stopped instances    : 3  i-13f10d2115257d3ce i-936cfbfb32ce4f71c i-957c92223d0e01741
unattached volumes   : 3 (130 GiB)  vol-3fc0e9cc1050f486b vol-956063b24107a77c7 vol-a158e7d684fd95cc3
missing Owner tag    : instances 3, volumes 6, buckets 2
exit 1
```

(Resource IDs differ on every seeding.) `account 123456789012` is moto's fixed fake account. The seed script computed the expected answer independently while creating the resources: 3 stopped instances, 3 unattached volumes of 10, 20 and 100 GiB, and 3 instances, 6 volumes and 2 buckets without an `Owner` tag; the lab's `check.sh` compares the JSON report with that ground truth. Now the guard rails:

```bash
python cloudaudit.py --fix-tags unassigned; echo "exit $?"
python cloudaudit.py --fix-tags unassigned --dry-run | head -3
python cloudaudit.py --fix-tags unassigned --yes | tail -2
python cloudaudit.py --count-objects brewbase-logs
```

```text
cloudaudit: --fix-tags changes resources; run with --dry-run first, then with --yes
exit 2
would tag i-13f10d2115257d3ce Owner=unassigned
would tag i-22cc65a1b62c61235 Owner=unassigned
would tag i-936cfbfb32ce4f71c Owner=unassigned
tagged bucket brewbase-assets Owner=unassigned
tagged bucket brewbase-tmp Owner=unassigned
{"bucket": "brewbase-logs", "objects": 7, "pages": 3}
```

The tool refused to change anything without `--dry-run` or `--yes`; the dry run listed 11 would-be changes (3 instances, 6 volumes and 2 buckets); the real run applied them; and a re-run of the report then showed `missing Owner tag : instances 0, volumes 0, buckets 0`, still with exit code 1 because stopped instances and unattached volumes remain findings. The bucket `brewbase-tmp` had one tag (`Env=dev`) before the fix, and afterwards:

```text
[{'Key': 'Env', 'Value': 'dev'}, {'Key': 'Owner', 'Value': 'unassigned'}]
```

The existing tag survived because the tool read the tags and merged `Owner` into them before calling `put_bucket_tagging`. The last command shows a paginator at work: 7 objects with a page size of 3 arrive as 3 pages (3, 3 and 1).

### 7.5 Error codes you will meet

```text
get_bucket_tagging, no tags    code=NoSuchTagSet         http=404
head_bucket, missing bucket    code=404                  http=404
describe_volumes, bad id       code=InvalidVolume.NotFound http=400
create_tags DryRun=True        code=DryRunOperation      http=412
can_paginate("describe_volumes") True    can_paginate("create_tags") False
```

Observations: the same HTTP status (404) can carry very different meanings, so branch on the code; a `HEAD` request has no response body, so botocore reports the status as the code (`404`); and `DryRunOperation` is an *error code that means success* for a dry run. (These were produced by moto, which imitates but does not replicate every AWS behaviour.)

### 7.6 Waiters and retry defaults

```python
ec2.get_waiter("instance_running").config.delay        # 15
ec2.get_waiter("instance_running").config.max_attempts # 40
botocore.retries.standard.DEFAULT_MAX_ATTEMPTS         # 3
```

A default waiter polls every 15 seconds up to 40 times (a 10-minute budget) and the default retry mode is `standard` with 3 attempts in total. Against moto the first poll succeeds, so the seed script returns at once; against real AWS an instance takes tens of seconds to reach `running`.

### 7.7 Azure and Google credential chains, offline

```python
from azure.identity import DefaultAzureCredential
print([type(c).__name__ for c in DefaultAzureCredential().credentials])
```

```text
['EnvironmentCredential', 'FailedDACCredential', 'ManagedIdentityCredential', 'SharedTokenCacheCredential', 'VisualStudioCodeCredential', 'AzureCliCredential', 'AzurePowerShellCredential', 'AzureDeveloperCliCredential', 'BrokerCredential']
```

Creating the credential makes no network call; it only builds the ordered list that is tried at the first request (`FailedDACCredential` is a placeholder here for the workload identity entry, which is only configured when its environment variables are present). On Google's side, with nothing configured and the metadata server unreachable (the variable `GCE_METADATA_HOST` pointed at a closed local port so the lookup fails at once):

```python
import google.auth
google.auth.default()
```

```text
DefaultCredentialsError: Your default credentials were not found. To set up Application Default Credentials, see https://cloud.google.com/docs/authentication/external/set-up-adc for more information.
```

That is Google's counterpart of `NoCredentialsError`. The Azure and Google *service* clients in section 4.8 were not run, because they need a subscription or a project.

## 8. Hands-on lab

The full lab is in [`../labs/LAB20_Find_Waste_And_Untagged_Resources_Offline_First/README.md`](../labs/LAB20_Find_Waste_And_Untagged_Resources_Offline_First/README.md). Summary:

- **Starting state:** `setup.sh` creates `~/c05-lab20` with a virtual environment (pinned boto3, moto, pytest, pytest-socket), a starter `work/cloudaudit.py` (clients, tag helper and the instance finder are given; the rest are stubs) and a `seed.py` that fills a local moto server with a known account: 6 instances (3 stopped), 11 volumes (3 unattached), 4 buckets, and a ground-truth file.
- **Your task:** implement the volume and bucket finders (with paginators and `NoSuchTagSet` handling), a paginated `--count-objects`, the report, the guarded `--fix-tags` mode with `--dry-run` and `--yes`, and at least six offline tests with moto.
- **Validation:** `bash check.sh` starts moto, seeds the account, runs your tool and compares its JSON report with the ground truth, verifies the `--fix-tags` guard, the dry run (nothing changes), the real fix (everything tagged, the existing bucket tag preserved), that no keys appear in your code, and that your tests pass with the network disabled.
- **Stretch (manual, optional):** run the read-only report against your own AWS account with a read-only profile. It creates nothing and costs nothing; never use `--fix-tags` there.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `botocore.exceptions.NoCredentialsError: Unable to locate credentials` | Nothing in the provider chain answered | Export the fake keys in a test; locally run `aws sso login --profile X` and set `AWS_PROFILE`; on a server attach a role |
| `botocore.exceptions.NoRegionError: You must specify a region` | No `region_name`, `AWS_DEFAULT_REGION` or profile region | Pass `region_name`, export `AWS_DEFAULT_REGION`, or add `region` to the profile |
| `EndpointConnectionError: Could not connect to the endpoint URL` | `AWS_ENDPOINT_URL` points at a moto server that is not running, or a firewall blocks the real endpoint | Start moto (`python -m moto.server -p 5199`); check the URL and port |
| Report is complete in a tiny test and incomplete in a real account | A list call without a paginator returned the first page only | Use `get_paginator(...)` for every list/describe call |
| `ClientError: UnauthorizedOperation` or `AccessDenied` | The identity lacks the permission | `sts.get_caller_identity()` to see who you are; ask for the minimal policy; do not "fix" it by using an admin key |
| A bucket shows as untagged but is not | `AccessDenied` or a wrong-region error was treated as "no tags" | Treat only `NoSuchTagSet` as "no tags"; report others as unknown |
| After `--fix-tags` buckets lost their tags | `put_bucket_tagging` replaces the whole set | Read, merge, then write |
| `WaiterError: Max attempts exceeded` | The condition never became true (wrong ID, a failure state) | Read the last response in the error; raise `MaxAttempts` only if the operation is legitimately slow |
| `RequestLimitExceeded` or `Throttling` | Too many calls | Use fewer, larger calls and paginators; set `retries={"mode": "adaptive"}`; add caps from C05-L19 |
| Tests pass locally and call the real AWS in CI | `AWS_ENDPOINT_URL` or a real profile leaked in | Fake keys, non-existent `AWS_CONFIG_FILE`/`AWS_SHARED_CREDENTIALS_FILE`, `--disable-socket` |
| `create_bucket` fails with 404 against moto for a bucket named `logs` | Observed with moto 5.2.5: the name probably collides with an AWS service host (`logs.<region>.amazonaws.com`) | Use a more specific name such as `brewbase-logs` |
| `IllegalLocationConstraintException` creating a bucket | A bucket outside `us-east-1` needs `CreateBucketConfiguration={"LocationConstraint": region}` | Add it |
| Old tutorial code fails: `import adal`, "Azure AD" screens | Renamed and replaced (Microsoft Entra ID, `azure-identity`) | Use the current library and terms |

**Debugging cloud scripts:** print `sts.get_caller_identity()` first; print `session.get_credentials().method` and `session.region_name`; set `boto3.set_stream_logger("botocore", logging.DEBUG)` to see every request (the log can contain sensitive data: never paste it into tickets unredacted); log `exc.response["Error"]` for failed calls; reproduce with moto and a seeded account before touching the real one.

**Security notes:** never write access keys in code, in a repository, in a Dockerfile or in a notebook; use SSO, assumed roles and workload roles so credentials are short-lived; rotate any key that was ever committed (removing it from the file is not enough: it stays in the history); give audit identities read-only policies; keep the fix mode behind `--dry-run` and `--yes`, and run it with a different, narrower-scoped role than the report; treat `AWS_ENDPOINT_URL` and `--profile` as safety controls: print which account and endpoint you are acting on before changing anything. Do not publish the output of an audit without checking it for account IDs, bucket names and resource names that you consider sensitive.

## 10. Best practices

- **Declare with IaC, script with the SDK:** use Terraform (C13) for desired state; use Python for questions, audits and one-off operations.
- **No keys in code,** ever: rely on the credential chain and prefer temporary credentials (SSO, roles, workload identity).
- **Read first.** Ship the report before the fixer; the fixer consumes the report, runs `--dry-run` first and needs an explicit `--yes`.
- **Use paginators for every list call** and waiters for every asynchronous operation; never `sleep` and hope.
- **Branch on error codes,** treat only the expected code as an expected answer, and never turn "unknown" into "none".
- **Configure retries and timeouts** (`Config`), and cap your own concurrency and call volume.
- **Test offline:** fake credentials, moto (in process for unit tests, server mode for end-to-end runs), `--disable-socket`, and a seeded world with an independent ground truth.
- **Know the write semantics** of each API (add, replace, delete) and test that existing data survives.
- **Print the account and region** you act on; keep audit and fix identities separate; keep outputs free of secrets.
- **Treat vendors alike:** the same patterns (credential chain, lazy paging, typed errors, dry runs) apply to Azure and Google; learn the vocabulary of each.

## 11. Knowledge check

1. **(Multiple choice)** A CI job sets `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`, and the runner also has an instance role. Which credentials does a boto3 client use? a) the instance role b) the environment variables c) whichever is newer d) it raises an error because there are two
2. **(Conceptual)** Give two reasons why a script should rely on the credential provider chain instead of accepting `--access-key` and `--secret-key` arguments.
3. **(Scenario)** Your report lists 100 volumes in the test account but you suspect a production account has thousands. What code defect would make the report silently incomplete, and how do you fix it?
4. **(Output interpretation)** `s3.get_bucket_tagging(Bucket="b")` raises `ClientError` with code `NoSuchTagSet`; another bucket raises `AccessDenied`. What does each mean for an "untagged buckets" report?
5. **(Practical)** Write a function `bucket_owner(s3, name)` that returns the `Owner` tag, `None` if the bucket has no tags, and lets other errors propagate.
6. **(Scenario)** A script tags a bucket with `s3.put_bucket_tagging(Bucket=b, Tagging={"TagSet": [{"Key": "Owner", "Value": "dba"}]})`, and afterwards the bucket's `Environment` tag is gone. Explain and fix.
7. **(Practical)** Write a pytest test, using moto in process, that creates two volumes (one attached to a new instance, one not) and asserts that your `find_volumes` marks exactly one as unattached.
8. **(Decision)** For each task choose CLI, SDK or IaC and say why: (a) one-off look at the instances in a region, (b) create the networks and clusters for production, (c) a weekly audit that mails the list of unowned resources.
9. **(Conceptual)** What does `create_tags(..., DryRun=True)` do, what error code means "this would have worked", and why does your own `--dry-run` still need its own code path for S3?
10. **(Comparison)** Name the Azure and Google equivalents of the credential chain and of a lazily paged list call, and one safety control that is the same in all three clouds.

Answers with explanations: [`../exercises/L20_answers.md`](../exercises/L20_answers.md)

## 12. Practical assignment

**Add an "open SSH to the world" finding to cloudaudit.** Extend your finished `cloudaudit.py` with a new read-only check: list the EC2 security groups that allow SSH (TCP port 22) from anywhere (`0.0.0.0/0` or `::/0`).

**Acceptance criteria:**

- A function `find_open_ssh(ec2)` uses the `describe_security_groups` paginator and returns the sorted group names (or IDs; document which) that have an ingress rule open to `0.0.0.0/0` or `::/0` **and** covering port 22: a TCP rule whose port range includes 22 (for example 22-22 or 0-1024) or a rule for all protocols (`IpProtocol` of `-1`).
- Rules restricted to a private or office CIDR, rules for other ports (443) and groups without rules are not reported.
- The report gains a key `open_ssh` (a list); the table output shows a line for it; `has_findings` includes it (so exit code 1 when any exists).
- No new write calls anywhere. Your README or docstring lists the extra IAM permission needed (`ec2:DescribeSecurityGroups`).
- At least four new offline tests with moto in process (open IPv4, open IPv6, restricted CIDR, all-traffic rule, port range), passing with `--disable-socket`.
- The seed for `check.sh` is unchanged, so on the seeded account `open_ssh` is `[]` and the existing checks still pass.

Hints (open only after a real attempt): [`../exercises/L20_hints.md`](../exercises/L20_hints.md) · Reference solution (open last): [`../exercises/L20_solution.md`](../exercises/L20_solution.md)

## 13. Lesson summary

- Use the **SDK** for questions, audits and glue, **IaC** (C13) for desired state, the **CLI** for interactive work; all use the same credentials and API.
- boto3: **sessions** hold configuration, **clients** map one-to-one onto API operations and return dictionaries, **resources** are in maintenance mode; most services are **regional**; `AWS_ENDPOINT_URL` redirects a client without code changes.
- **Credential provider chain:** environment, assumed role, web identity, SSO, shared files, credential process, container role, instance role: the first answer wins. **Never put keys in code;** prefer temporary credentials; use `sts.get_caller_identity()` and `get_credentials().method` to find out who you are.
- **Paginators** for every list call, **waiters** for asynchronous operations (`WaiterError` when they give up).
- **`ClientError` carries a code:** branch on it; "unknown" is not "none". `BotoCoreError` covers credentials, network and timeouts. **Retries** are automatic (`standard` mode, 3 attempts by default); configure them with `Config`, with timeouts.
- **Read first, write second:** report, then a fix mode guarded by `--dry-run` and `--yes`; know write semantics (`put_bucket_tagging` replaces the tag set); least privilege and separate roles.
- **moto** fakes AWS in process or as a local server; fake credentials, `--disable-socket`, a seeded world with an independent ground truth; it proves logic, not permissions or quotas.
- **Azure** (`azure-identity`, `DefaultAzureCredential`, Microsoft Entra ID) and **Google** (ADC, `google-auth`) use the same patterns with their own names. DEP-17 and DEP-18: current free-tier terms and the Entra ID rename.

## 14. Further learning

Optional. This lesson is complete without these.

- [Boto3 (AWS SDK for Python) documentation](https://docs.aws.amazon.com/boto3/latest/) (Amazon Web Services): the reference for clients, paginators, waiters, the credentials guide and the configuration reference, including retries.
- [jq Manual](https://jqlang.org/manual/) (jq project): the lab's report is JSON; jq is the everyday tool for slicing the same output of the AWS, Azure and Google CLIs.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Security and Cryptography" lecture explains why keys and tokens deserve careful handling.
