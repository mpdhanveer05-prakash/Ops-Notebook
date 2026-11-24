# L25 Knowledge Check — Hints

**C17-L25 — KMS and secrets management**

---

**Q1.** Who creates the key, who controls the key policy, and what does it cost? AWS-managed keys are "set and forget" — you trade control for simplicity and free pricing.

**Q2.** Most AWS IAM authorisation is OR logic (identity-based OR resource-based). KMS is different — it uses AND. What happens if the key policy is silent (no Allow or Deny) for a given principal?

**Q3.** Think about a database connection pool. During rotation, some connections are still using the old password. `AWSPREVIOUS` preserves the old value so those connections don't break. What happens to it after the next rotation?

**Q4.** The main factor is automatic rotation. If a credential never rotates, the $0.40/month cost of Secrets Manager buys you nothing over the free SSM Parameter Store Standard tier. When does the cost justify itself?

**Q5.** The key ID and alias don't change — only the internal cryptographic material. What does that mean for applications that reference the key by alias? Can they still decrypt data encrypted with the old key material?

**Q6.** Think of a conveyor belt: `AWSPENDING` → (test passes) → `AWSCURRENT` → (next rotation) → `AWSPREVIOUS`. What is the rotation Lambda doing at each stage?

**Q7.** The ECS task definition has two relevant role fields: execution role and task role. Which one retrieves the secret at startup? Which one does the application use at runtime? The `secrets.valueFrom` field uses which role?

**Q8.** The application reads encrypted data (needs `Decrypt`) and writes new encrypted data (needs `GenerateDataKey`). Does it need `Encrypt`? Who actually calls `Encrypt` — the app or the AWS service?
