# C17-L05 — Troubleshooting: five IAM denials: Practical Assignment Solution

## Step 1: Simulate five actions for the brewbase-developer role

```bash
# 1. s3:PutObject on brewbase-menu
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "s3:PutObject" \
  --resource-arns "arn:aws:s3:::brewbase-menu/test.jpg" \
  --profile brewbase-lab

# 2. ec2:TerminateInstances
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "ec2:TerminateInstances" \
  --resource-arns "arn:aws:ec2:ap-south-1:123456789012:instance/*" \
  --profile brewbase-lab

# 3. iam:CreateUser
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "iam:CreateUser" \
  --resource-arns "arn:aws:iam::123456789012:user/*" \
  --profile brewbase-lab

# 4. cloudtrail:LookupEvents
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "cloudtrail:LookupEvents" \
  --resource-arns "*" \
  --profile brewbase-lab

# 5. kms:Decrypt on a hypothetical key
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "kms:Decrypt" \
  --resource-arns "arn:aws:kms:ap-south-1:123456789012:key/abc123" \
  --profile brewbase-lab
```

## Step 2: Expected evaluation decisions and causing policy

| # | Action | Resource | Expected Decision | Likely Causing Policy |
|---|---|---|---|---|
| 1 | s3:PutObject | brewbase-menu/test.jpg | `allowed` | Identity policy allows `s3:*` on `brewbase-menu/*` |
| 2 | ec2:TerminateInstances | any instance | `implicitDeny` | No `ec2:TerminateInstances` allow in developer policy (only describe actions) |
| 3 | iam:CreateUser | any user | `implicitDeny` | Developer policy does not grant IAM write actions |
| 4 | cloudtrail:LookupEvents | * | `allowed` | Developer policy allows `cloudtrail:LookupEvents` for incident response |
| 5 | kms:Decrypt | specific key | `implicitDeny` | Developer policy does not grant kms:Decrypt; also depends on key policy |

> **Note:** The exact decisions depend on the actual `brewbase-developer` policy attached in C17-LAB02. The table above reflects a typical least-privilege developer policy. Run the simulator to see the actual decisions in your account.

## Step 3: Propose and validate a fix for one denied action

**Scenario:** `ec2:TerminateInstances` is denied. After reviewing the business requirement, only the developer's own tagged instances should be terminable (not production).

**Proposed fix — narrowest allow statement:**
```json
{
  "Sid": "AllowTerminateOwnInstances",
  "Effect": "Allow",
  "Action": "ec2:TerminateInstances",
  "Resource": "arn:aws:ec2:ap-south-1:123456789012:instance/*",
  "Condition": {
    "StringEquals": {
      "aws:ResourceTag/Owner": "${aws:username}",
      "aws:ResourceTag/Environment": "dev"
    }
  }
}
```

**Save to a policy file and validate with Access Analyzer:**
```bash
# Write the full developer policy with the new statement to a file
cat > /tmp/brewbase-developer-updated.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowTerminateOwnInstances",
      "Effect": "Allow",
      "Action": "ec2:TerminateInstances",
      "Resource": "arn:aws:ec2:ap-south-1:123456789012:instance/*",
      "Condition": {
        "StringEquals": {
          "aws:ResourceTag/Owner": "${aws:username}",
          "aws:ResourceTag/Environment": "dev"
        }
      }
    }
  ]
}
EOF

aws accessanalyzer validate-policy \
  --policy-document file:///tmp/brewbase-developer-updated.json \
  --policy-type IDENTITY_POLICY \
  --profile brewbase-lab
# Expected: {"findings": []}

# Re-simulate with context entries to test the condition
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "ec2:TerminateInstances" \
  --resource-arns "arn:aws:ec2:ap-south-1:123456789012:instance/i-dev001" \
  --context-entries '[
    {"ContextKeyName":"aws:ResourceTag/Owner","ContextKeyValues":["developer1"],"ContextKeyType":"string"},
    {"ContextKeyName":"aws:username","ContextKeyValues":["developer1"],"ContextKeyType":"string"},
    {"ContextKeyName":"aws:ResourceTag/Environment","ContextKeyValues":["dev"],"ContextKeyType":"string"}
  ]' \
  --profile brewbase-lab
# Expected: EvalDecision: allowed

# Verify production instance is still denied
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::123456789012:role/brewbase-developer \
  --action-names "ec2:TerminateInstances" \
  --resource-arns "arn:aws:ec2:ap-south-1:123456789012:instance/i-prod001" \
  --context-entries '[
    {"ContextKeyName":"aws:ResourceTag/Owner","ContextKeyValues":["developer1"],"ContextKeyType":"string"},
    {"ContextKeyName":"aws:username","ContextKeyValues":["developer1"],"ContextKeyType":"string"},
    {"ContextKeyName":"aws:ResourceTag/Environment","ContextKeyValues":["prod"],"ContextKeyType":"string"}
  ]' \
  --profile brewbase-lab
# Expected: EvalDecision: implicitDeny (Environment is "prod", not "dev")
```

**Key design decisions:**
- Used `ec2:TerminateInstances` only (not `ec2:*`) — single action, single purpose
- Restricted to the developer's own `Owner` tag and `Environment: dev` tag — cannot terminate others' or production instances
- Used `aws:username` as a dynamic condition value — the policy is reusable across all developers without modification
- Validated with Access Analyzer before attaching — zero findings confirms the policy syntax is correct
