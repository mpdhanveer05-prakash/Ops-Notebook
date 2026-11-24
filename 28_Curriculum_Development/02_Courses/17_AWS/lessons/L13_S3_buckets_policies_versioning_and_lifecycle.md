---
id: C17-L13
title: "S3 for Brewbase assets, logs and backups"
course: C17
module: C17-M3
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Amazon S3 (Simple Storage Service) is object storage with 11 nines of durability (99.999999999%). Unlike EBS (block storage tied to an EC2 instance) or EFS (file storage), S3 is accessed via HTTPS API and scales to unlimited objects without provisioning. For Brewbase, S3 stores static frontend assets, order receipts, database backups, CloudTrail logs, and VPC Flow Logs.

This lesson covers bucket creation, access control via bucket policies, versioning, lifecycle rules, and cross-region replication for DR.

## 2. Prerequisites

- Completed C17-L04 (S3 basics for CloudTrail storage)
- Completed C17-L07 (S3 Gateway VPC Endpoint for private access)

## 3. Learning objectives

- Create a private S3 bucket with block public access and SSE-S3 encryption
- Write bucket policies using the principal/action/resource/condition pattern
- Enable versioning and understand how it protects against accidental deletion
- Configure lifecycle rules to transition objects to cheaper storage classes and expire old versions
- Configure cross-region replication (CRR) for disaster recovery

## 4. Conceptual explanation

### Bucket fundamentals

S3 stores objects (key + value + metadata) in buckets. Key properties:
- **Global namespace**: bucket names are globally unique across all AWS accounts
- **Region-specific**: data is stored in one region (unless replicated)
- **Flat structure**: the key `frontend/assets/logo.png` looks like a path but is a single string key with no real folder hierarchy
- **Object size**: up to 5 TB per object (Multipart Upload required above 5 GB)

### Access control

S3 access is evaluated in this order: SCP → explicit deny → bucket policy → VPC endpoint policy → identity policy (see C17-D07).

**Block Public Access**: a bucket-level (and account-level) setting with four toggles. The key setting to always leave ON is `BlockPublicAcls` and `BlockPublicPolicy` — these prevent any bucket policy or ACL from accidentally making data public. For Brewbase, all buckets have `BlockPublicAccess` fully enabled.

**Bucket policies**: JSON policies attached to the bucket (resource-based). They can:
- Allow or deny cross-account access
- Restrict access to specific VPC endpoints: `aws:SourceVpc` or `aws:SourceVpce`
- Enforce HTTPS only: `aws:SecureTransport: false` → Deny
- Require specific KMS keys for SSE-KMS

### Encryption

| Option | Description | Key management |
|---|---|---|
| SSE-S3 | AWS manages keys; AES-256 | AWS fully managed |
| SSE-KMS | Customer-managed KMS key (CMK) | You control key policy, rotation, audit |
| SSE-C | Customer provides key per request | You manage keys entirely |
| DSSE-KMS | Dual-layer encryption with KMS | Highest compliance tier |

For Brewbase: all buckets use SSE-KMS with the `brewbase/s3` CMK. This allows CloudTrail audit of every S3 key access.

### Versioning

When versioning is enabled on a bucket, every PUT creates a new version; every DELETE creates a delete marker (not a true deletion). This protects against:
- Accidental overwrites (restore by deleting the new version)
- Accidental deletes (restore by deleting the delete marker)

A bucket transitions through states: `Unversioned → Versioning-enabled → Versioning-suspended`. Once enabled, versioning can be suspended but not disabled (old versions remain).

### Lifecycle rules

Lifecycle rules automate object transitions and expirations:
- **Transition**: move to cheaper storage class after N days (Intelligent-Tiering, Standard-IA, One Zone-IA, Glacier Instant Retrieval, Glacier Flexible Retrieval, Glacier Deep Archive)
- **Expire**: permanently delete objects (or versions) after N days

**Brewbase lifecycle policy** for the backups bucket:
- Day 0: Standard (immediate upload)
- Day 30: Glacier Instant Retrieval (retrieval in ms, ~$0.004/GB vs Standard $0.023/GB)
- Day 90: Glacier Deep Archive ($0.00099/GB; 12-hour retrieval)
- Day 365: Expire (delete)

### Cross-region replication (CRR)

CRR asynchronously replicates objects to a destination bucket in another region. Requirements:
- Versioning must be enabled on both source and destination
- An IAM role with S3 replication permissions
- CRR only replicates new objects after the rule is configured (not existing objects)

**Brewbase CRR**: ap-south-1 backups bucket → ap-southeast-1 backup-replica bucket for DR.

### Key terms

| Term | Definition |
|---|---|
| Bucket | A container for S3 objects; globally unique name, region-specific storage |
| Object key | The full path string of an object (e.g. `backups/2024/01/db.sql.gz`) |
| Block Public Access | Account/bucket setting that prevents any bucket policy or ACL from granting public access |
| SSE-KMS | Server-side encryption using a KMS CMK; enables CloudTrail audit of key usage |
| Versioning | Per-bucket feature that retains all versions of every object; protects against deletion |
| Lifecycle rule | Policy that transitions objects to cheaper storage or deletes them after a defined time |
| CRR | Cross-Region Replication — async copy of new objects to a destination bucket in another region |
| Presigned URL | A temporary URL that grants access to a specific object without requiring AWS credentials |

## 5. Architecture and working principles

```mermaid
%% C17-D07 — S3 access flow: request evaluation order
flowchart TD
    Request["S3 Request\n(GetObject / PutObject)"]
    SCP["SCP Check\n(Allow action?)"]
    ExplicitDeny["Explicit Deny?\n(bucket policy or identity policy)"]
    BucketPolicy["Bucket Policy\n(resource-based)"]
    VPCEPolicy["VPC Endpoint Policy\n(if via Gateway EP)"]
    IdentityPolicy["Identity Policy\n(IAM role / user)"]
    Allow["ALLOW\nRequest served"]
    Deny["DENY\n403 AccessDenied"]

    Request --> SCP
    SCP -->|"No"| Deny
    SCP -->|"Yes"| ExplicitDeny
    ExplicitDeny -->|"Yes"| Deny
    ExplicitDeny -->|"No"| BucketPolicy
    BucketPolicy -->|"Explicit Allow"| VPCEPolicy
    BucketPolicy -->|"No Allow"| IdentityPolicy
    IdentityPolicy -->|"Allow"| VPCEPolicy
    IdentityPolicy -->|"No Allow"| Deny
    VPCEPolicy -->|"Allow or not restricted"| Allow
    VPCEPolicy -->|"Explicit Deny"| Deny
```

## 6. Real-world engineering examples

**Accidental delete prevented by versioning**: A Brewbase developer runs `aws s3 rm s3://brewbase-backups/db-latest.sql.gz` by mistake. Because versioning is enabled, this creates a delete marker. The original object is recoverable by listing versions and deleting the delete marker: `aws s3api delete-object --bucket brewbase-backups --key db-latest.sql.gz --version-id DM_VERSION_ID`.

**Presigned URL for order receipts**: When a customer requests their order receipt, the Brewbase orders-api generates a presigned URL with a 60-minute expiry. The customer downloads the receipt directly from S3 without any server bandwidth cost. The URL is signed with the orders-api IAM role credentials and expires automatically.

## 7. Technical demonstration

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
BUCKET="brewbase-assets-${ACCOUNT_ID}"

# Create a private bucket with Block Public Access fully enabled
aws s3api create-bucket \
  --bucket $BUCKET \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1 \
  --profile brewbase-lab

aws s3api put-public-access-block \
  --bucket $BUCKET \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
  --profile brewbase-lab

# Enable SSE-S3 encryption by default
aws s3api put-bucket-encryption \
  --bucket $BUCKET \
  --server-side-encryption-configuration '{
    "Rules": [{"ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "AES256"}}]
  }' \
  --profile brewbase-lab

# Apply a bucket policy: enforce HTTPS only + allow only from VPC endpoint
aws s3api put-bucket-policy \
  --bucket $BUCKET \
  --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [
      {
        \"Sid\": \"DenyNonHTTPS\",
        \"Effect\": \"Deny\",
        \"Principal\": \"*\",
        \"Action\": \"s3:*\",
        \"Resource\": [
          \"arn:aws:s3:::$BUCKET\",
          \"arn:aws:s3:::$BUCKET/*\"
        ],
        \"Condition\": {\"Bool\": {\"aws:SecureTransport\": false}}
      }
    ]
  }" \
  --profile brewbase-lab

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket $BUCKET \
  --versioning-configuration Status=Enabled \
  --profile brewbase-lab

# Configure a lifecycle rule: expire objects after 90 days
aws s3api put-bucket-lifecycle-configuration \
  --bucket $BUCKET \
  --lifecycle-configuration '{
    "Rules": [{
      "ID": "expire-old-assets",
      "Status": "Enabled",
      "Filter": {"Prefix": ""},
      "Expiration": {"Days": 90},
      "NoncurrentVersionExpiration": {"NoncurrentDays": 30}
    }]
  }' \
  --profile brewbase-lab

# Upload an object and create a versioned overwrite
echo "v1 content" | aws s3 cp - s3://$BUCKET/test.txt --profile brewbase-lab
echo "v2 content" | aws s3 cp - s3://$BUCKET/test.txt --profile brewbase-lab

# List versions
aws s3api list-object-versions --bucket $BUCKET --prefix test.txt \
  --query 'Versions[*].{VersionId:VersionId,LastModified:LastModified}' \
  --profile brewbase-lab

# Generate a presigned URL (1 hour expiry)
aws s3 presign s3://$BUCKET/test.txt --expires-in 3600 --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB13 — Configure a Brewbase S3 bucket with policies, versioning and lifecycle](../labs/LAB13_Configure_a_Brewbase_S3_bucket/README.md) for the full instructions.

Lab summary:
- Create a private bucket with Block Public Access and SSE-S3
- Apply a bucket policy that denies non-HTTPS requests
- Enable versioning and demonstrate version recovery
- Configure a lifecycle rule transitioning objects to Glacier after 30 days
- Generate a presigned URL and test it with curl

## 9. Common mistakes and troubleshooting
- **Bucket names are global**: if `brewbase-assets` is taken by another account, you get a 409. Always suffix with the account ID or a random string.
- **Forgetting Block Public Access at account level**: even if individual buckets have it set, a misconfigured bucket in the account can be made public unless the account-level setting is also enabled.
- **CRR only replicates new objects**: CRR does not backfill existing objects. If you enable CRR on a bucket with 1 million existing objects, those objects are not replicated until they are overwritten (new PUT).
- **Versioning can be suspended but not disabled**: once you enable versioning, existing versions remain even after suspension. Plan lifecycle rules for noncurrent versions to avoid storing old versions indefinitely.
- **Presigned URLs use the signer's permissions at request time**: if the IAM role that signed the URL loses `s3:GetObject` permission, the presigned URL stops working immediately — the URL does not carry a snapshot of permissions.

## 10. Best practices

- **Enable Block Public Access at the account level**: go to S3 → Block Public Access settings for this account. This prevents any bucket in the account from being accidentally made public, even if a misconfigured bucket policy allows it.
- **Use SSE-KMS for sensitive data**: SSE-S3 is acceptable for non-sensitive data, but SSE-KMS provides CloudTrail audit trails for key usage, CMK rotation, and cross-account key policies. Use SSE-KMS for Brewbase backups and customer data.
- **Enable versioning on all production buckets**: the storage overhead is minimal for text-based data, and versioning is the only protection against `aws s3 rm` accidents.
- **Configure lifecycle rules immediately when creating a versioning-enabled bucket**: without lifecycle rules, noncurrent versions accumulate indefinitely and incur storage costs. Add at minimum a noncurrent version expiration rule.
- **Restrict S3 access to VPC endpoints**: add a bucket policy condition `aws:SourceVpce` or `aws:SourceVpc` to require all access to come through your VPC gateway endpoint. This prevents data from leaving via the public internet even if IAM permissions are misconfigured.

## 11. Knowledge check

1. **What is the globally unique constraint for S3 bucket names, and why does it matter?**

<details><summary>Answer</summary>
S3 bucket names must be unique across all AWS accounts and all regions — they share a single global namespace. This matters because bucket names appear in DNS-based URLs (`bucket-name.s3.amazonaws.com`). If your desired name is taken by another account (or even another region), you will get a 409 BucketAlreadyExists error. Best practice: suffix bucket names with the AWS account ID to guarantee uniqueness within your organization.
</details>

2. **What does the Block Public Access setting `BlockPublicPolicy` do?**

<details><summary>Answer</summary>
`BlockPublicPolicy` prevents any bucket policy from granting public access (access to `Principal: "*"` or `Principal: {"AWS": "*"}`). Even if a developer accidentally writes a bucket policy with `Principal: "*"`, this setting causes S3 to reject the PutBucketPolicy call with an error. This is different from `IgnorePublicAcls`, which allows the policy to be written but ignores its public grants at request time. `BlockPublicPolicy` is the strongest protection because it prevents the misconfiguration from being saved at all.
</details>

3. **A developer runs `aws s3 rm s3://brewbase-backups/db.sql.gz` on a versioned bucket. Is the object truly deleted?**

<details><summary>Answer</summary>
No. On a versioning-enabled bucket, `aws s3 rm` (and the S3 console's delete button without selecting a version) creates a delete marker — a special zero-byte version that makes the object appear deleted to `aws s3 ls`. The object data is still stored under its original version ID. To recover: `aws s3api delete-object --bucket brewbase-backups --key db.sql.gz --version-id <delete-marker-version-id>`. To permanently delete, you must specify the exact version ID of each version.
</details>

4. **What is the minimum S3 storage class transition you can configure for lifecycle rules, and why?**

<details><summary>Answer</summary>
Objects must be in Standard for a minimum of 30 days before they can be transitioned to Standard-IA or One Zone-IA (there is a 30-day minimum for IA classes). There is no minimum for Intelligent-Tiering or Glacier. This is because S3 charges a minimum 30-day storage fee for IA-class objects, so transitions before 30 days do not save money. For Glacier and Glacier Deep Archive, there is no transition minimum from Standard, but Glacier charges a 90-day minimum storage duration.
</details>

5. **You set up CRR from ap-south-1 to ap-southeast-1. There are 50,000 existing objects. How many are replicated by the CRR rule?**

<details><summary>Answer</summary>
Zero existing objects are replicated. CRR only replicates objects written after the replication rule is configured. To replicate existing objects, you must use S3 Batch Replication (a separate feature that processes an existing object inventory). Without Batch Replication, existing objects remain only in the source bucket; new objects (after CRR is enabled) are replicated asynchronously.
</details>

6. **What is a presigned URL, and what determines its permissions?**

<details><summary>Answer</summary>
A presigned URL is a time-limited URL that embeds the signer's AWS credentials and a signature covering a specific S3 action (GET, PUT, etc.) on a specific object, with an expiry. Anyone with the URL can perform that action without their own AWS credentials. Permissions are determined by the IAM role or user that created the presigned URL at request time — if that principal's permissions are revoked after the URL is created, the URL stops working immediately (no grace period). The URL is signed with HMAC-SHA256 (SigV4); it cannot be forged but it can be shared freely within its expiry.
</details>

7. **You want to ensure that only requests coming through the Brewbase VPC gateway endpoint can access the S3 bucket. Which bucket policy condition key enforces this?**

<details><summary>Answer</summary>
Use `aws:SourceVpce` with the VPC endpoint ID (e.g., `vpce-xxxx`) to restrict to that specific endpoint, or `aws:SourceVpc` with the VPC ID to allow any endpoint in that VPC. The condition goes in a Deny statement: deny all S3 actions where `aws:SourceVpce` is NOT the specified endpoint ID. This forces all S3 traffic to flow through the VPC gateway endpoint, preventing access from the public internet or other VPCs even if IAM permissions allow it.
</details>

8. **What is the difference between SSE-S3 and SSE-KMS, and when should you use each?**

<details><summary>Answer</summary>
SSE-S3 (`AES256`) uses an AWS-managed key per object; AWS manages key rotation and access entirely. It is free (no KMS charges) and requires no configuration. SSE-KMS uses a KMS key (CMK) for envelope encryption; you control key policy, can audit every key use in CloudTrail, enforce cross-account restrictions, and require MFA for key deletion. SSE-KMS costs $0.03/10,000 API calls. Use SSE-S3 for non-sensitive data or high-throughput scenarios where KMS API rate limits could throttle performance; use SSE-KMS for sensitive data, compliance requirements, or when you need audit trails of data access.
</details>

## 12. Practical assignment

1. Create a private S3 bucket named `brewbase-assets-<account-id>` in ap-south-1 with Block Public Access fully enabled
2. Apply a bucket policy that denies all non-HTTPS requests
3. Enable versioning; upload the same key twice and list the versions
4. Create a lifecycle rule that transitions objects to Glacier Instant Retrieval after 30 days and deletes noncurrent versions after 30 days
5. Generate a presigned URL with 300-second expiry and test it with `curl`

## 13. Lesson summary

- S3 uses object keys (not real folders); bucket names are globally unique; data is regional
- Always enable Block Public Access at the account level and SSE-KMS for sensitive data
- Versioning creates a new version on every PUT and a delete marker on DELETE — objects are not truly deleted without specifying a version ID
- Lifecycle rules automate transitions to cheaper storage classes and deletion of old versions — configure them when enabling versioning
- CRR replicates only new objects after the rule is configured; use S3 Batch Replication for existing objects

## 14. Further learning

- [S3 User Guide — Bucket policies](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-policies.html)
- [S3 Storage Classes](https://aws.amazon.com/s3/storage-classes/) — Pricing and durability comparison
- [S3 Versioning](https://docs.aws.amazon.com/AmazonS3/latest/userguide/Versioning.html) — How delete markers and version IDs work
- [S3 Lifecycle Configuration](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lifecycle-mgmt.html) — Transition actions and expiration rules
- [S3 Replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication.html) — CRR, SRR, Batch Replication
