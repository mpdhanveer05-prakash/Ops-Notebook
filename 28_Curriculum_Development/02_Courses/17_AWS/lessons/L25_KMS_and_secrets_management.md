---
id: C17-L25
title: "CloudWatch metrics, logs and alarms"
course: C17
module: C17-M6
lesson_number: 25
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

## 1. Lesson introduction

Secrets — database passwords, API keys, TLS private keys — must never appear in source code, environment variables baked into AMIs, or CloudFormation templates in plaintext. AWS Key Management Service (KMS) provides managed encryption keys; AWS Secrets Manager stores, rotates, and retrieves secrets with IAM-controlled access.

Brewbase uses KMS to encrypt EBS volumes, RDS storage, S3 objects (SSE-KMS), and SQS messages. Secrets Manager stores the RDS master password, the Valkey (ElastiCache) auth token, and third-party API keys.

## 2. Prerequisites

- Completed C17-L08 (IAM — key policies use IAM principals)
- Completed C17-L12 (EBS — `--storage-encrypted` uses KMS)
- Completed C17-L18 (RDS — `--storage-encrypted` and `--kms-key-id`)

## 3. Learning objectives

- Explain the difference between AWS-managed keys (aws/service) and customer-managed keys (CMKs)
- Write a KMS key policy that separates key administrators from key users
- Store and retrieve a secret in Secrets Manager with automatic rotation
- Inject Secrets Manager secrets into EC2 (via SSM) and ECS (via task definition `secrets` field)

## 4. Conceptual explanation

### KMS key types

| Key type | Who creates it | Key policy | Cost |
|---|---|---|---|
| AWS-managed key | AWS (per service, e.g., `aws/rds`) | Managed by AWS; account has decrypt access | Free |
| Customer-managed key (CMK) | You | You control the key policy | $1/month + $0.03/10K API calls |
| AWS-owned key | AWS (shared across accounts) | No visibility | Free |

**When to use CMKs**: when you need to control who can encrypt/decrypt beyond the service default, audit all key usage in CloudTrail, enforce cross-account access, or meet compliance requirements that mandate customer-managed keys. For Brewbase's production RDS, use a CMK so you can audit all decrypt operations (every RDS read that decrypts a column uses the KMS key).

### KMS key policy

The key policy is a resource-based policy on the KMS key. It must explicitly grant access; no IAM policy can grant KMS actions without the key policy also allowing it.

**Key policy best practice — separate roles**:
```json
{
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::ACCOUNT:root"},
      "Action": "kms:*",
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::ACCOUNT:role/BrewbaseKeyAdmins"},
      "Action": ["kms:Create*", "kms:Describe*", "kms:Enable*", "kms:List*",
                 "kms:Put*", "kms:Update*", "kms:Revoke*", "kms:Disable*",
                 "kms:Get*", "kms:Delete*", "kms:ScheduleKeyDeletion", "kms:CancelKeyDeletion"],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::ACCOUNT:role/BrewbaseAppInstanceProfile"},
      "Action": ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*",
                 "kms:GenerateDataKey*", "kms:DescribeKey"],
      "Resource": "*"
    }
  ]
}
```

**Key administrators** can manage the key (create, describe, disable, schedule deletion) but cannot use it for cryptographic operations. **Key users** can encrypt and decrypt but cannot change the key policy.

### Secrets Manager

Secrets Manager stores secrets as JSON key-value pairs (or plaintext). Key features:
- **Automatic rotation**: native integration with RDS, Redshift, DocumentDB (Lambda-backed rotation). The Lambda function updates the secret and the database credentials atomically.
- **Cross-region replication**: replicate secrets to DR regions automatically.
- **Resource policy**: control which IAM principals can retrieve the secret, including cross-account access.
- **Cost**: $0.40/secret/month + $0.05/10K API calls.

**Rotation window**: when automatic rotation is enabled with a rotation period of 30 days, Secrets Manager schedules a rotation Lambda invocation within a randomised window inside that period. For RDS, the rotation Lambda: (1) generates a new password, (2) updates the RDS user password, (3) stores the new password in Secrets Manager. The old password remains valid during the rotation window (the `AWSPREVIOUS` version) for in-flight connections.

### SSM Parameter Store vs. Secrets Manager

| Feature | Parameter Store | Secrets Manager |
|---|---|---|
| Cost | Free (Standard) / $0.05/parameter/month (Advanced) | $0.40/secret/month |
| Automatic rotation | No | Yes (native for RDS, Lambda-backed for others) |
| Cross-region replication | No | Yes |
| Secret versioning | Yes (labels) | Yes (AWSCURRENT, AWSPREVIOUS, AWSPENDING) |
| Use case | Configuration, non-rotating secrets | Rotating credentials, database passwords |

### Key terms

| Term | Definition |
|---|---|
| CMK | Customer-managed key — a KMS key you create and control |
| Key policy | A resource-based policy on a KMS key controlling who can administer and use it |
| Key administrator | An IAM principal that can manage the key but not use it for encryption |
| Automatic rotation | Secrets Manager replacing a secret's value on a schedule via a Lambda function |
| AWSCURRENT | The active version label of a Secrets Manager secret |
| AWSPREVIOUS | The previous version label — still valid during the rotation window |

## 5. Architecture and working principles

```mermaid
%% C17-D09 — reference: RDS topology showing KMS-encrypted storage and Secrets Manager for credentials
flowchart TD
    App["Brewbase App\n(EC2 / ECS Task)"]
    SM["Secrets Manager\nbrewbase/prod/db-url\nauto-rotation: 30 days"]
    KMS["KMS CMK\nbrewbase-rds-key\nkey policy: app role = user"]
    RDS["RDS PostgreSQL\nStorage encrypted\nwith KMS CMK"]
    CWL["CloudTrail\nLogs all KMS Decrypt calls"]

    App -->|"GetSecretValue"| SM
    SM -->|"Decrypt secret"| KMS
    App -->|"TLS connection\n(password from SM)"| RDS
    RDS -->|"Storage encrypt/decrypt"| KMS
    KMS -->|"API calls logged"| CWL
```

## 6. Real-world engineering examples

**Security incident prevented**: a Brewbase developer accidentally commits `DATABASE_URL=postgres://brewbaseadmin:P@ssw0rd@brewbase-pg.xxxxx.ap-south-1.rds.amazonaws.com/brewbase` to a public GitHub repository. With Secrets Manager automatic rotation enabled, the password is automatically changed within 30 days. With CMK audit logging in CloudTrail, the security team can see every `kms:Decrypt` call and detect anomalous access patterns. Without rotation, the credential remains valid indefinitely after being exposed.

**Cross-account secret sharing**: the Brewbase analytics team runs in a separate AWS account and needs read-only access to the production RDS endpoint secret. The Secrets Manager resource policy grants `secretsmanager:GetSecretValue` to the analytics account's IAM role. The KMS CMK key policy grants `kms:Decrypt` to the same role. No credential copying or manual sharing is needed.

## 7. Technical demonstration

```bash
# 1. Create a KMS CMK with a key policy
KEY_ID=$(aws kms create-key \
  --description "Brewbase production data key" \
  --key-usage ENCRYPT_DECRYPT \
  --policy '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {"AWS": "arn:aws:iam::'"$(aws sts get-caller-identity --query Account --output text)"':root"},
        "Action": "kms:*",
        "Resource": "*"
      }
    ]
  }' \
  --query 'KeyMetadata.KeyId' --output text \
  --profile brewbase-lab)

aws kms create-alias \
  --alias-name alias/brewbase-prod \
  --target-key-id $KEY_ID \
  --profile brewbase-lab
echo "KMS Key: $KEY_ID"

# 2. Create a Secrets Manager secret for the RDS password
aws secretsmanager create-secret \
  --name brewbase/prod/db-url \
  --description "Brewbase production RDS credentials" \
  --kms-key-id alias/brewbase-prod \
  --secret-string '{"username":"brewbaseadmin","password":"initial-secure-password","host":"brewbase-pg.xxxxx.ap-south-1.rds.amazonaws.com","port":5432,"dbname":"brewbase"}' \
  --profile brewbase-lab

# 3. Retrieve the secret
aws secretsmanager get-secret-value \
  --secret-id brewbase/prod/db-url \
  --query 'SecretString' --output text \
  --profile brewbase-lab | python3 -m json.tool

# 4. Enable automatic rotation (30-day rotation using Lambda)
# Note: the rotation Lambda must be deployed first
# aws secretsmanager rotate-secret \
#   --secret-id brewbase/prod/db-url \
#   --rotation-lambda-arn $ROTATION_LAMBDA_ARN \
#   --rotation-rules AutomaticallyAfterDays=30

# 5. Verify KMS usage in CloudTrail
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=Decrypt \
  --query 'Events[0:3].{Time:EventTime,User:Username,Source:EventSource}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB25 — Encrypt Brewbase resources with KMS and store credentials in Secrets Manager](../labs/LAB25_KMS_and_Secrets_Manager/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Putting the account root as the only key administrator**: if the IAM user account that manages the key is deleted or loses access, and the key policy does not grant access to the account root, the key becomes unrecoverable. Always include the account root ARN in the key policy as a fail-safe.
- **Not separating key administrators from key users**: if the application role is a key administrator, a compromised application can disable or delete the encryption key (causing catastrophic data loss). Key administrators should be a separate ops/security role with no application code access.
- **Using Secrets Manager for non-rotating configuration**: at $0.40/secret/month, storing 50 non-rotating configuration values in Secrets Manager costs $20/month. Use SSM Parameter Store Standard (free) for non-rotating configuration; use Secrets Manager only for credentials that benefit from automatic rotation.
- **Not granting the rotation Lambda access to the KMS key**: the Secrets Manager rotation Lambda must be able to call `kms:Decrypt` and `kms:GenerateDataKey` to read and re-encrypt the secret during rotation. Add the Lambda function's execution role to the KMS key policy as a key user.

## 10. Best practices

- **Use alias/name for KMS key references**: reference keys by alias (`alias/brewbase-prod`) rather than key ID in application code and policies. Aliases can be remapped to a new key without changing application configuration.
- **Enable KMS key rotation**: for CMKs, enable automatic annual key material rotation (`--enable-key-rotation`). This rotates the cryptographic key material but preserves the key ID and alias — existing encrypted data can still be decrypted, but all new encryptions use the new key material.
- **Grant minimum permissions in key policies**: the application role should have only `kms:Decrypt`, `kms:GenerateDataKey*`, and `kms:DescribeKey`. It does not need `kms:Encrypt` for most cases (the AWS service encrypts data on write automatically).
- **Tag KMS keys for cost allocation and access control**: use the `kms:ResourceTag` condition in IAM policies to restrict which keys a role can use (`Condition: "StringEquals": {"kms:ResourceTag/Environment": "production"}`).

## 11. Knowledge check

1. **What is the difference between an AWS-managed key and a customer-managed key?**

<details><summary>Answer</summary>
AWS-managed keys are created and managed by AWS for use with a specific service (e.g., `aws/rds`, `aws/s3`). You cannot control the key policy, disable, delete, or rotate them manually. They are free. Customer-managed keys (CMKs) are created by you, with a key policy you define. You can control who can administer and use the key, enable automatic key rotation, disable and schedule deletion, and audit all usage in CloudTrail. CMKs cost $1/month per key plus API call charges.
</details>

2. **Why must the KMS key policy grant access, even if the IAM policy of the calling principal also grants it?**

<details><summary>Answer</summary>
KMS key policies use an AND logic with IAM policies. For a KMS API call to succeed, both the key policy and the IAM policy must allow it. The key policy is the primary control — if it does not allow an action for a principal, the call fails even if the IAM policy grants it. The exception is the account root: if the key policy grants `kms:*` to the account root (`arn:aws:iam::ACCOUNT:root`), then IAM policies within the account can control access through IAM alone. This is why including the account root in the key policy is the standard pattern — it delegates control to IAM for all account principals.
</details>

3. **What is the `AWSPREVIOUS` secret version in Secrets Manager, and why does it exist?**

<details><summary>Answer</summary>
When Secrets Manager rotates a secret, the new value is stored as `AWSCURRENT` and the old value is moved to `AWSPREVIOUS`. The `AWSPREVIOUS` version remains valid during the rotation window so that existing database connections (using the old password) can continue working without immediate disruption. The rotation Lambda updates the database password and the secret atomically, but connections established before the rotation (which may have cached the old password) can drain their current connection pool using `AWSPREVIOUS`. After the next rotation, `AWSPREVIOUS` is overwritten.
</details>

4. **When should you use Secrets Manager vs. SSM Parameter Store?**

<details><summary>Answer</summary>
Use Secrets Manager for: rotating credentials (database passwords, API keys that expire), cross-region replication of secrets, native RDS/Redshift/DocumentDB rotation integration, and when the $0.40/month cost per secret is acceptable. Use SSM Parameter Store for: non-rotating configuration (environment variables, feature flags, service URLs), high-volume secret reads (SSM Standard is free, Secrets Manager charges per API call), and hierarchical parameter organisation (`/brewbase/production/db-host`). Both integrate with ECS task definitions (the `secrets` field) and Lambda environment variables.
</details>

5. **What is automatic key rotation in KMS, and what happens to data encrypted with the old key material?**

<details><summary>Answer</summary>
Automatic key rotation replaces the cryptographic key material behind a KMS CMK on an annual basis. The key ID, alias, and ARN remain the same — only the internal key material changes. Data encrypted with the old key material is not re-encrypted; instead, KMS retains all previous key material versions and uses the correct version to decrypt existing data. New encryptions use the latest key material. Enable automatic rotation with `aws kms enable-key-rotation --key-id <key-id>`. It is not available for imported key material or asymmetric keys.
</details>

6. **What are the three secret version stages in Secrets Manager rotation?**

<details><summary>Answer</summary>
Secrets Manager uses staging labels during rotation: (1) `AWSPENDING` — the new secret value being prepared by the rotation Lambda (not yet active); (2) `AWSCURRENT` — the active, current secret value used by applications; (3) `AWSPREVIOUS` — the previous active secret value, retained for a grace period. The rotation Lambda moves through these stages: creates a new version (`AWSPENDING`), tests it, then promotes it to `AWSCURRENT` while demoting the old `AWSCURRENT` to `AWSPREVIOUS`.
</details>

7. **How do you inject a Secrets Manager secret into an ECS Fargate task?**

<details><summary>Answer</summary>
In the ECS task definition's container definition, use the `secrets` field with `valueFrom` pointing to the Secrets Manager ARN: `{"name": "DB_PASSWORD", "valueFrom": "arn:aws:secretsmanager:ap-south-1:123456789012:secret:brewbase/prod/db-url:password::"}`. The ECS agent (using the task execution role) retrieves and decrypts the secret at task startup and injects it as the environment variable `DB_PASSWORD`. The task execution role needs `secretsmanager:GetSecretValue` on the specific secret ARN and `kms:Decrypt` on the CMK used to encrypt the secret.
</details>

8. **What is the minimum set of KMS permissions the Brewbase application role needs?**

<details><summary>Answer</summary>
The application role needs: `kms:Decrypt` (to decrypt the data encryption key when reading encrypted data), `kms:GenerateDataKey` (to generate a new data encryption key when writing encrypted data), and `kms:DescribeKey` (to verify the key exists and retrieve its metadata). It does not need `kms:Encrypt` for most use cases — AWS services (RDS, S3, Secrets Manager) handle the actual encryption with envelope encryption internally. The application never sees the raw KMS key; it only sees the encrypted data.
</details>

## 12. Practical assignment

1. Create a KMS CMK with an alias and a key policy that separates administrators from users
2. Enable automatic annual key material rotation on the CMK
3. Create a Secrets Manager secret for the Brewbase RDS credentials, encrypted with the CMK
4. Retrieve the secret from the CLI and verify the JSON structure
5. Verify that the KMS `Decrypt` call appears in CloudTrail within 5 minutes

## 13. Lesson summary

- AWS-managed keys are free but offer no customer control; CMKs cost $1/month but give you full control over key policy, rotation, and audit
- KMS key policies are mandatory — no IAM policy grants KMS access without the key policy also allowing it
- Secrets Manager's automatic rotation replaces credentials on a schedule; `AWSPREVIOUS` preserves the old value during the rotation window
- Use Secrets Manager for rotating credentials; use SSM Parameter Store Standard for non-rotating configuration
- ECS task definitions inject secrets at task startup via the `secrets.valueFrom` field and the task execution role

## 14. Further learning

- [AWS KMS Developer Guide](https://docs.aws.amazon.com/kms/latest/developerguide/)
- [AWS Secrets Manager User Guide](https://docs.aws.amazon.com/secretsmanager/latest/userguide/)
- [KMS key policies](https://docs.aws.amazon.com/kms/latest/developerguide/key-policies.html)
- [Secrets Manager rotation](https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotating-secrets.html)
- [ECS secrets](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/specifying-sensitive-data-secrets.html)
