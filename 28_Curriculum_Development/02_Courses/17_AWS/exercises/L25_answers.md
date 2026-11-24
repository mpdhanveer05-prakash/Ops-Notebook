# L25 Knowledge Check — Answers

**C17-L25 — KMS and secrets management**

---

**Q1. What is the difference between an AWS-managed key and a customer-managed key?**

AWS-managed keys are created by AWS for a specific service (e.g., `aws/rds`). You cannot control the key policy, disable, or rotate them. Free. Customer-managed keys (CMKs) are created by you with a key policy you define. You control who can administer and use the key, can audit all usage in CloudTrail, and can disable/schedule deletion. Cost: $1/month per key.

---

**Q2. Why must the KMS key policy grant access, even if the IAM policy of the calling principal also grants it?**

KMS uses AND logic: both the key policy and IAM policy must allow the action. If the key policy does not allow an action for a principal, the call fails even if the IAM policy grants it. The standard pattern is to include the account root in the key policy, delegating further control to IAM for all account principals.

---

**Q3. What is the `AWSPREVIOUS` secret version in Secrets Manager, and why does it exist?**

`AWSPREVIOUS` is the previous active secret value retained during rotation. Existing connections using the old password can drain gracefully. After the next rotation, `AWSPREVIOUS` is overwritten. The three stages are: `AWSPENDING` (new value being prepared), `AWSCURRENT` (active), `AWSPREVIOUS` (old, grace period).

---

**Q4. When should you use Secrets Manager vs. SSM Parameter Store?**

Secrets Manager: rotating credentials, cross-region replication, native RDS rotation, when $0.40/month per secret is acceptable. SSM Parameter Store: non-rotating configuration, high-volume reads (Standard is free), hierarchical parameter organisation. Both integrate with ECS task definitions and Lambda.

---

**Q5. What is automatic key rotation in KMS, and what happens to data encrypted with the old key material?**

Automatic key rotation replaces the cryptographic key material annually. The key ID, alias, and ARN remain the same. Data encrypted with old key material is not re-encrypted; KMS retains all previous key material versions and uses the correct version to decrypt. New encryptions use the latest key material.

---

**Q6. What are the three secret version stages in Secrets Manager rotation?**

(1) `AWSPENDING` — the new secret value being prepared by the rotation Lambda; (2) `AWSCURRENT` — the active secret value used by applications; (3) `AWSPREVIOUS` — the previous active secret value, retained for a grace period. The Lambda moves through these stages: creates `AWSPENDING`, tests it, then promotes to `AWSCURRENT` and demotes old `AWSCURRENT` to `AWSPREVIOUS`.

---

**Q7. How do you inject a Secrets Manager secret into an ECS Fargate task?**

In the task definition's container definition, use the `secrets` field with `valueFrom` pointing to the Secrets Manager ARN. The ECS agent (using the task execution role) retrieves and decrypts the secret at task startup and injects it as an environment variable. The task execution role needs `secretsmanager:GetSecretValue` on the specific ARN and `kms:Decrypt` on the CMK.

---

**Q8. What is the minimum set of KMS permissions the Brewbase application role needs?**

`kms:Decrypt` (to decrypt the data encryption key when reading), `kms:GenerateDataKey` (to generate a new DEK when writing), and `kms:DescribeKey` (to verify the key exists). The application does not need `kms:Encrypt` for most use cases — AWS services handle encryption internally with envelope encryption.
