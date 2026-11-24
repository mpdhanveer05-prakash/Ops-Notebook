# LAB25 — Encrypt Brewbase resources with KMS and store credentials in Secrets Manager

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** KMS key: $1/month × (1/720 hours per lab) ≈ $0.001. Secrets Manager: $0.40/month × (1/720) ≈ $0.001. CloudTrail: free for management events. Total ≈ $0.00 for a 2-hour lab.  
**Estimated time:** ~75 minutes  

## Objective

Create a KMS customer-managed key with a key policy separating administrators from users, enable automatic key rotation, store the Brewbase RDS credentials in Secrets Manager encrypted with the CMK, retrieve the secret, and verify the decrypt call appears in CloudTrail.

## Prerequisites

- `brewbase-lab` CLI profile with `kms:*` and `secretsmanager:*` permissions
- `jq` or `python3` for JSON formatting

## Steps

### Part A: Create the KMS CMK

1. Create the CMK with a key policy:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

KEY_ID=$(aws kms create-key \
  --description "Brewbase production data key" \
  --key-usage ENCRYPT_DECRYPT \
  --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{
      \"Effect\": \"Allow\",
      \"Principal\": {\"AWS\": \"arn:aws:iam::$ACCOUNT_ID:root\"},
      \"Action\": \"kms:*\",
      \"Resource\": \"*\"
    }]
  }" \
  --query 'KeyMetadata.KeyId' --output text \
  --profile brewbase-lab)

aws kms create-alias \
  --alias-name alias/brewbase-prod \
  --target-key-id $KEY_ID \
  --profile brewbase-lab

echo "KMS Key ID: $KEY_ID"
```

2. Enable automatic rotation:
```bash
aws kms enable-key-rotation --key-id $KEY_ID --profile brewbase-lab
aws kms get-key-rotation-status --key-id $KEY_ID \
  --query 'KeyRotationEnabled' --output text --profile brewbase-lab
# Expected: True
```

### Part B: Create a Secrets Manager secret

3. Create the secret:
```bash
aws secretsmanager create-secret \
  --name brewbase/prod/db-url \
  --description "Brewbase RDS credentials" \
  --kms-key-id alias/brewbase-prod \
  --secret-string '{"username":"brewbaseadmin","password":"LabPassw0rd!","host":"localhost","port":5432,"dbname":"brewbase"}' \
  --profile brewbase-lab
echo "Secret created"
```

4. Retrieve and verify the secret:
```bash
aws secretsmanager get-secret-value \
  --secret-id brewbase/prod/db-url \
  --query 'SecretString' --output text \
  --profile brewbase-lab | python3 -m json.tool
# Expected: JSON with username, password, host, port, dbname
```

5. Check which KMS key the secret uses:
```bash
aws secretsmanager describe-secret \
  --secret-id brewbase/prod/db-url \
  --query '{KmsKey:KmsKeyId,Rotation:RotationEnabled}' \
  --profile brewbase-lab
# Expected: KmsKey contains alias/brewbase-prod or the key ARN
```

### Part C: Verify KMS audit in CloudTrail

6. Wait 2–5 minutes, then search CloudTrail for the Decrypt event:
```bash
sleep 120
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=Decrypt \
  --query 'Events[0:3].{Time:EventTime,User:Username}' \
  --profile brewbase-lab
# Expected: at least one Decrypt event from the GetSecretValue call in Step 4
```

**Question**: What CloudTrail event does `secretsmanager:GetSecretValue` generate in KMS, and why?

**Answer**: `kms:Decrypt`. When you call `GetSecretValue`, Secrets Manager calls KMS to decrypt the secret's data encryption key (DEK). The DEK decrypts the secret value. This generates a `Decrypt` event in CloudTrail attributed to the Secrets Manager service on behalf of your IAM principal. This audit trail lets you detect anomalous secret access.

## Validation

Success criteria:
- KMS key `alias/brewbase-prod` exists with key rotation enabled
- Secrets Manager secret `brewbase/prod/db-url` uses `alias/brewbase-prod`
- `GetSecretValue` returns the correct JSON structure
- CloudTrail shows a `Decrypt` event for `kms.amazonaws.com` within 5 minutes of Step 4

## Cleanup

```bash
aws secretsmanager delete-secret \
  --secret-id brewbase/prod/db-url \
  --force-delete-without-recovery \
  --profile brewbase-lab

aws kms schedule-key-deletion \
  --key-id $KEY_ID \
  --pending-window-in-days 7 \
  --profile brewbase-lab

aws kms delete-alias --alias-name alias/brewbase-prod --profile brewbase-lab
echo "Cleanup complete (key pending deletion for 7 days)"
```

## Stretch goals (optional)

1. **Rotation simulation**: manually trigger a secret rotation with `aws secretsmanager rotate-secret --secret-id brewbase/prod/db-url --rotate-immediately`. Note that this requires a rotation Lambda to be configured first.
2. **Cross-account access**: add a resource policy to the secret granting `secretsmanager:GetSecretValue` to a role in a different account. Test that the cross-account role can retrieve the secret.
3. **Parameter Store comparison**: create the same credentials in SSM Parameter Store as a `SecureString` parameter (which uses KMS). Compare the retrieval commands and costs between the two services.
