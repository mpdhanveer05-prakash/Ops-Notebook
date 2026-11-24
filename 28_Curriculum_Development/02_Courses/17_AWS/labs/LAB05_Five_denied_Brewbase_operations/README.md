# LAB05 — Five denied Brewbase operations

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: IAM simulator, Access Analyzer, and CloudTrail history are all free.  
**Estimated time:** ~50 minutes  

## Objective

A setup script creates four IAM roles, one S3 bucket and one KMS key, each with a deliberately planted fault. Starting from five failing CLI commands, you will diagnose the denial category, propose the narrowest fix, apply it, and verify that the validation script's five operations succeed while five must-deny checks still fail.

## Prerequisites

- C17-LAB01, C17-LAB02, C17-LAB03 completed
- `brewbase-lab` CLI profile configured
- Understand the five denial categories from C17-L05

## Setup

```bash
# Create all lab resources (roles, S3 bucket, KMS key, with faults planted)
bash labs/LAB05_Five_denied_Brewbase_operations/setup.sh
```

The setup script creates:
- `brewbase-lab05-boundary-role` — has an identity policy allowing `s3:PutObject` but a permissions boundary that does NOT include `s3:PutObject`
- `brewbase-lab05-passrole-role` — missing `iam:PassRole` for launching EC2
- `brewbase-lab05-bucket` — has a bucket policy with an explicit deny when `aws:SecureTransport: false`
- `brewbase-lab05-kms-key` — a KMS CMK whose key policy does not include the calling role
- `brewbase-lab05-condition-role` — an IAM role that requires `aws:RequestedRegion: ap-south-1`, but the test command targets `us-west-2`

> **Note:** This is a simulation lab. The "setup script" steps below establish the state through CLI commands that you run. There is no automated setup.sh file — the commands are the setup.

## Setup (manual — run as the root or admin role from LAB01)

```bash
# Step 1: Create the boundary policy (intentionally missing s3:PutObject)
aws iam create-policy \
  --policy-name brewbase-lab05-boundary \
  --policy-document '{
    "Version":"2012-10-17",
    "Statement":[{
      "Effect":"Allow",
      "Action":["s3:GetObject","s3:ListBucket","ec2:Describe*","cloudtrail:LookupEvents"],
      "Resource":"*"
    }]
  }' --profile brewbase-lab

# Step 2: Create the boundary role with an identity policy that IS broad
aws iam create-role \
  --role-name brewbase-lab05-boundary-role \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"arn:aws:iam::<YOUR_ACCOUNT_ID>:root"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab

aws iam put-role-policy \
  --role-name brewbase-lab05-boundary-role \
  --policy-name allow-s3 \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:*","Resource":"*"}]}' \
  --profile brewbase-lab

aws iam put-role-permissions-boundary \
  --role-name brewbase-lab05-boundary-role \
  --permissions-boundary arn:aws:iam::<YOUR_ACCOUNT_ID>:policy/brewbase-lab05-boundary \
  --profile brewbase-lab

# Step 3: Create the S3 bucket with an HTTP-deny bucket policy
aws s3api create-bucket \
  --bucket brewbase-lab05-bucket \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1 \
  --profile brewbase-lab

aws s3api put-bucket-policy \
  --bucket brewbase-lab05-bucket \
  --policy '{
    "Version":"2012-10-17",
    "Statement":[{
      "Sid":"DenyHTTP",
      "Effect":"Deny",
      "Principal":"*",
      "Action":"s3:*",
      "Resource":["arn:aws:s3:::brewbase-lab05-bucket","arn:aws:s3:::brewbase-lab05-bucket/*"],
      "Condition":{"Bool":{"aws:SecureTransport":"false"}}
    }]
  }' --profile brewbase-lab

# Step 4: Create the KMS key (intentionally NOT adding current role as key user)
aws kms create-key \
  --description "brewbase-lab05-kms-key" \
  --profile brewbase-lab
# Note the KeyId from output; you will reference it as FAULT4_KEY_ID
```

## Steps

### Part 1: Reproduce the five failures

**Fault 1 — Boundary blocks s3:PutObject:**
```bash
aws sts assume-role \
  --role-arn arn:aws:iam::<ACCOUNT_ID>:role/brewbase-lab05-boundary-role \
  --role-session-name lab05-fault1 \
  --profile brewbase-lab
# Use the returned credentials, then:
aws s3 cp /tmp/test.txt s3://brewbase-lab05-bucket/test.txt
# Expected: AccessDenied
```

**Fault 2 — Missing PassRole:**
```bash
aws ec2 run-instances \
  --image-id ami-0abcdef1234567890 \
  --instance-type t3.micro \
  --iam-instance-profile Name=brewbase-instance-profile \
  --count 1 \
  --profile brewbase-lab
# Expected: not authorized to perform: iam:PassRole
```

**Fault 3 — HTTP-deny bucket policy:**
```bash
# Simulate an HTTP request via the policy simulator
aws iam simulate-custom-policy \
  --policy-input-list '[{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:*","Resource":"*"}]}]' \
  --action-names "s3:PutObject" \
  --resource-arns "arn:aws:s3:::brewbase-lab05-bucket/test.txt" \
  --context-entries '[{"ContextKeyName":"aws:SecureTransport","ContextKeyValues":["false"],"ContextKeyType":"boolean"}]' \
  --profile brewbase-lab
# Expected: EvalDecision: explicitDeny (from bucket policy)
```

**Fault 4 — KMS key policy omits role:**
```bash
aws kms decrypt \
  --ciphertext-blob fileb:///tmp/encrypted.bin \
  --key-id <FAULT4_KEY_ID> \
  --profile brewbase-lab
# Expected: AccessDenied (key policy does not include calling role)
```

**Fault 5 — Region condition mismatch:**
```bash
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::<ACCOUNT_ID>:role/brewbase-lab05-condition-role \
  --action-names "ec2:DescribeInstances" \
  --resource-arns "*" \
  --context-entries '[{"ContextKeyName":"aws:RequestedRegion","ContextKeyValues":["us-west-2"],"ContextKeyType":"string"}]' \
  --profile brewbase-lab
# Expected: explicitDeny (role policy denies outside ap-south-1)
```

### Part 2: Diagnose each failure

For each fault, record:
- Which policy layer caused the denial (identity policy, boundary, resource policy, key policy, condition)
- The `EvalDecision` and `SourcePolicyType` from `simulate-principal-policy`

```bash
# Diagnose Fault 1: Check boundary
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::<ACCOUNT_ID>:role/brewbase-lab05-boundary-role \
  --action-names "s3:PutObject" \
  --resource-arns "arn:aws:s3:::brewbase-lab05-bucket/test.txt" \
  --profile brewbase-lab
# Look for: MatchedStatements[*].SourcePolicyType = "IAM Policy" with Type "PermissionsBoundary"

# Diagnose Fault 3: Check bucket policy
aws s3api get-bucket-policy --bucket brewbase-lab05-bucket --profile brewbase-lab

# Diagnose Fault 4: Check key policy
aws kms get-key-policy --key-id <FAULT4_KEY_ID> --policy-name default --profile brewbase-lab
```

### Part 3: Fix each failure (narrowest change only)

**Fix 1 — Add s3:PutObject to the boundary policy:**
```bash
aws iam create-policy-version \
  --policy-arn arn:aws:iam::<ACCOUNT_ID>:policy/brewbase-lab05-boundary \
  --policy-document '{
    "Version":"2012-10-17",
    "Statement":[{
      "Effect":"Allow",
      "Action":["s3:GetObject","s3:ListBucket","s3:PutObject","ec2:Describe*","cloudtrail:LookupEvents"],
      "Resource":"*"
    }]
  }' \
  --set-as-default \
  --profile brewbase-lab
```

**Fix 2 — Add iam:PassRole to the calling role's policy:**
```bash
aws iam put-role-policy \
  --role-name brewbase-lab05-passrole-role \
  --policy-name allow-passrole \
  --policy-document '{
    "Version":"2012-10-17",
    "Statement":[{
      "Effect":"Allow",
      "Action":"iam:PassRole",
      "Resource":"arn:aws:iam::<ACCOUNT_ID>:role/brewbase-instance-role",
      "Condition":{"StringEquals":{"iam:PassedToService":"ec2.amazonaws.com"}}
    }]
  }' --profile brewbase-lab
```

**Fix 3 — Bucket policy is correct; ensure CLI uses HTTPS (default):**
```bash
# Verify no --no-verify-ssl flag; check aws configure get region
aws configure get region --profile brewbase-lab
# Confirm connection is HTTPS (the CLI default; no fix needed if no override is set)
```

**Fix 4 — Add calling role as a KMS key user:**
```bash
# Get current key policy
aws kms get-key-policy --key-id <FAULT4_KEY_ID> --policy-name default \
  --output text --query Policy > /tmp/current-key-policy.json

# Edit to add the calling role ARN under Statement, then put the updated policy
aws kms put-key-policy \
  --key-id <FAULT4_KEY_ID> \
  --policy-name default \
  --policy file:///tmp/updated-key-policy.json \
  --profile brewbase-lab
```

**Fix 5 — Use the correct region (ap-south-1):**
```bash
# Re-simulate with the correct region
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::<ACCOUNT_ID>:role/brewbase-lab05-condition-role \
  --action-names "ec2:DescribeInstances" \
  --resource-arns "*" \
  --context-entries '[{"ContextKeyName":"aws:RequestedRegion","ContextKeyValues":["ap-south-1"],"ContextKeyType":"string"}]' \
  --profile brewbase-lab
# Expected: EvalDecision: allowed
```

### Part 4: Validate all five fixes

```bash
# Re-run simulate-principal-policy for each — all five should return allowed
# Confirm the five must-deny checks still return denied (e.g. HTTP bucket access, out-of-region ec2 from wrong role)
```

### Part 5: Write an incident note

Create a file `/tmp/lab05-incident-note.txt` with:
- The timestamp of each denial and fix
- The denial type (boundary / passrole / resource policy / key policy / condition)
- The fix applied (what was added/changed and why)
- The verification method used

## Validation

Success criteria:
- `simulate-principal-policy` returns `EvalDecision: allowed` for all five repaired operations
- The five must-deny cases (HTTP bucket access, wrong-region action, etc.) still return `EvalDecision: explicitDeny` or `implicitDeny`
- No `Action: "*"` or `Resource: "*"` was used in any fix
- Incident note is written with timestamps and reasoning

## Cleanup

```bash
# Delete the boundary role and its policies
aws iam delete-role-permissions-boundary --role-name brewbase-lab05-boundary-role --profile brewbase-lab
aws iam delete-role-policy --role-name brewbase-lab05-boundary-role --policy-name allow-s3 --profile brewbase-lab
aws iam delete-role --role-name brewbase-lab05-boundary-role --profile brewbase-lab
aws iam delete-policy --policy-arn arn:aws:iam::<ACCOUNT_ID>:policy/brewbase-lab05-boundary --profile brewbase-lab

# Empty and delete the S3 bucket
aws s3 rm s3://brewbase-lab05-bucket --recursive --profile brewbase-lab
aws s3api delete-bucket --bucket brewbase-lab05-bucket --profile brewbase-lab

# Schedule KMS key deletion (minimum 7-day waiting period)
aws kms schedule-key-deletion --key-id <FAULT4_KEY_ID> --pending-window-in-days 7 --profile brewbase-lab
```

## Stretch goals (optional)

1. Use `aws cloudtrail lookup-events` to find the failed API calls from your testing session. Identify the `errorMessage` and `userIdentity` fields for each failure.
2. Write a 60-second runbook for diagnosing a new IAM AccessDenied in your team's production account, following the five-step methodology from L05.
3. Create a read-only incident response policy (`iam:Get*`, `iam:List*`, `sts:DecodeAuthorizationMessage`, `cloudtrail:LookupEvents`, `accessanalyzer:ValidatePolicy`) and attach it to a separate `brewbase-incident-responder` role with no other permissions.
