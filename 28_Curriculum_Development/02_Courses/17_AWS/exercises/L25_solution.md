# L25 Practical Assignment — Solution

**C17-L25 — KMS and secrets management**

---

## Task 1: Create a KMS CMK with separate admin and user roles

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)

KEY_ID=$(aws kms create-key \
  --description "Brewbase production data key" \
  --key-usage ENCRYPT_DECRYPT \
  --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [
      {
        \"Sid\": \"RootAccess\",
        \"Effect\": \"Allow\",
        \"Principal\": {\"AWS\": \"arn:aws:iam::$ACCOUNT_ID:root\"},
        \"Action\": \"kms:*\",
        \"Resource\": \"*\"
      },
      {
        \"Sid\": \"KeyAdmins\",
        \"Effect\": \"Allow\",
        \"Principal\": {\"AWS\": \"arn:aws:iam::$ACCOUNT_ID:role/BrewbaseKeyAdmins\"},
        \"Action\": [\"kms:Create*\",\"kms:Describe*\",\"kms:Enable*\",\"kms:List*\",
                    \"kms:Put*\",\"kms:Update*\",\"kms:Revoke*\",\"kms:Disable*\",
                    \"kms:Get*\",\"kms:Delete*\",\"kms:ScheduleKeyDeletion\",\"kms:CancelKeyDeletion\"],
        \"Resource\": \"*\"
      },
      {
        \"Sid\": \"KeyUsers\",
        \"Effect\": \"Allow\",
        \"Principal\": {\"AWS\": \"arn:aws:iam::$ACCOUNT_ID:role/BrewbaseAppInstanceProfile\"},
        \"Action\": [\"kms:Decrypt\",\"kms:GenerateDataKey*\",\"kms:DescribeKey\"],
        \"Resource\": \"*\"
      }
    ]
  }" \
  --query 'KeyMetadata.KeyId' --output text \
  --profile brewbase-lab)

aws kms create-alias \
  --alias-name alias/brewbase-prod \
  --target-key-id $KEY_ID \
  --profile brewbase-lab

echo "KMS CMK: $KEY_ID"
echo "Alias: alias/brewbase-prod"
```

---

## Task 2: Enable automatic annual key rotation

```bash
aws kms enable-key-rotation \
  --key-id $KEY_ID \
  --profile brewbase-lab

# Verify rotation is enabled
aws kms get-key-rotation-status \
  --key-id $KEY_ID \
  --query 'KeyRotationEnabled' --output text \
  --profile brewbase-lab
# Expected: True
```

---

## Task 3: Create a Secrets Manager secret

```bash
aws secretsmanager create-secret \
  --name brewbase/prod/db-url \
  --description "Brewbase production RDS credentials" \
  --kms-key-id alias/brewbase-prod \
  --secret-string '{
    "username": "brewbaseadmin",
    "password": "Sup3rS3cur3Passw0rd!",
    "host": "brewbase-pg.xxxxx.ap-south-1.rds.amazonaws.com",
    "port": 5432,
    "dbname": "brewbase"
  }' \
  --profile brewbase-lab

echo "Secret created: brewbase/prod/db-url"
```

---

## Task 4: Retrieve the secret

```bash
SECRET=$(aws secretsmanager get-secret-value \
  --secret-id brewbase/prod/db-url \
  --query 'SecretString' --output text \
  --profile brewbase-lab)

echo "$SECRET" | python3 -m json.tool
# Expected:
# {
#   "username": "brewbaseadmin",
#   "password": "Sup3rS3cur3Passw0rd!",
#   "host": "brewbase-pg.xxxxx.ap-south-1.rds.amazonaws.com",
#   "port": 5432,
#   "dbname": "brewbase"
# }

# Verify the KMS key used
aws secretsmanager describe-secret \
  --secret-id brewbase/prod/db-url \
  --query '{ARN:ARN,KmsKey:KmsKeyId,Rotation:RotationEnabled}' \
  --profile brewbase-lab
```

---

## Task 5: Verify KMS Decrypt call in CloudTrail

```bash
# Wait 2-5 minutes after the GetSecretValue call above
sleep 120

aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=EventName,AttributeValue=Decrypt \
  --start-time "$(date -d '10 minutes ago' --iso-8601=seconds 2>/dev/null || date -v-10M +%Y-%m-%dT%H:%M:%S)" \
  --query 'Events[*].{Time:EventTime,User:Username,Source:EventSource,RequestId:EventId}' \
  --profile brewbase-lab
# Expected: an event with EventSource=kms.amazonaws.com and EventName=Decrypt
# This confirms that GetSecretValue triggered a KMS Decrypt call
```

---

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

aws kms delete-alias \
  --alias-name alias/brewbase-prod \
  --profile brewbase-lab

echo "Cleanup complete (key deletion pending 7 days)"
```
