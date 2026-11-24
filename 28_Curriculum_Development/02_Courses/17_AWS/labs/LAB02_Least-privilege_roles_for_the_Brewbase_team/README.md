# LAB02 — Least-privilege roles for the Brewbase team

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: IAM and IAM Access Analyzer policy validation are free. Verify for unused-access analysers, which are charged.  
**Estimated time:** ~60 minutes  

## Objective

Create least-privilege IAM roles for the Brewbase team (developer, read-only viewer, admin) and an IAM user who can only access the account by assuming these roles. Validate the policies with Access Analyzer and verify them with the policy simulator. No role should have more access than it needs.

## Prerequisites

- Completed C17-LAB01 (account secured, CLI configured as `brewbase-lab` profile)
- AWS CLI v2 configured with the `brewbase-lab` profile
- `ACCOUNT_ID` exported: `export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)`

## Setup

No setup script needed. All resources are created by the lab steps.

## Steps

### Part A: Create the developer role

1. Create the trust policy file:
```bash
cat > /tmp/dev-trust.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"AWS": "arn:aws:iam::ACCOUNT_ID:root"},
    "Action": "sts:AssumeRole",
    "Condition": {"Bool": {"aws:MultiFactorAuthPresent": "true"}}
  }]
}
EOF
sed -i "s/ACCOUNT_ID/$ACCOUNT_ID/g" /tmp/dev-trust.json
```

2. Create the developer role:
```bash
aws iam create-role \
  --role-name brewbase-developer \
  --assume-role-policy-document file:///tmp/dev-trust.json \
  --description "Least-privilege role for Brewbase developers" \
  --profile brewbase-lab
```

3. Create the developer permissions policy:
```bash
cat > /tmp/dev-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "EC2ReadOnly",
      "Effect": "Allow",
      "Action": ["ec2:Describe*", "ec2:Get*", "elasticloadbalancing:Describe*"],
      "Resource": "*"
    },
    {
      "Sid": "S3MenuBucketRead",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:ListBucket"],
      "Resource": ["arn:aws:s3:::brewbase-menu", "arn:aws:s3:::brewbase-menu/*"]
    },
    {
      "Sid": "CloudWatchLogsRead",
      "Effect": "Allow",
      "Action": ["logs:GetLogEvents", "logs:FilterLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"],
      "Resource": "*"
    },
    {
      "Sid": "RDSReadOnly",
      "Effect": "Allow",
      "Action": ["rds:Describe*", "rds:List*"],
      "Resource": "*"
    }
  ]
}
EOF
```

4. Validate the policy before attaching:
```bash
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/dev-policy.json \
  --policy-type IDENTITY_POLICY \
  --profile brewbase-lab
# Expected: {"findings": []}
```

5. Create and attach the policy:
```bash
DEV_POLICY_ARN=$(aws iam create-policy \
  --policy-name brewbase-developer-policy \
  --policy-document file:///tmp/dev-policy.json \
  --query Policy.Arn --output text \
  --profile brewbase-lab)

aws iam attach-role-policy \
  --role-name brewbase-developer \
  --policy-arn "$DEV_POLICY_ARN" \
  --profile brewbase-lab
```

### Part B: Create the read-only role

6. Create the read-only role (same trust policy):
```bash
aws iam create-role \
  --role-name brewbase-readonly \
  --assume-role-policy-document file:///tmp/dev-trust.json \
  --description "Read-only role for Brewbase auditors" \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name brewbase-readonly \
  --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess \
  --profile brewbase-lab
```

### Part C: Create the admin role requiring MFA

7. Create the admin trust policy (MFA required, age limit 1 hour):
```bash
cat > /tmp/admin-trust.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"AWS": "arn:aws:iam::ACCOUNT_ID:root"},
    "Action": "sts:AssumeRole",
    "Condition": {
      "Bool": {"aws:MultiFactorAuthPresent": "true"},
      "NumericLessThan": {"aws:MultiFactorAuthAge": "3600"}
    }
  }]
}
EOF
sed -i "s/ACCOUNT_ID/$ACCOUNT_ID/g" /tmp/admin-trust.json

aws iam create-role \
  --role-name brewbase-admin \
  --assume-role-policy-document file:///tmp/admin-trust.json \
  --description "Admin role requiring MFA, 1-hour session" \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name brewbase-admin \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess \
  --profile brewbase-lab
```

### Part D: Create the IAM user and restrict to assume-role only

8. Create the team user:
```bash
aws iam create-user --user-name brewbase-team-user --profile brewbase-lab
aws iam create-login-profile \
  --user-name brewbase-team-user \
  --password "ChangeMe123!" \
  --password-reset-required \
  --profile brewbase-lab
```

9. Attach a policy that only allows assuming the three Brewbase roles:
```bash
cat > /tmp/assume-only-policy.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowAssumeBrewbaseRoles",
    "Effect": "Allow",
    "Action": "sts:AssumeRole",
    "Resource": [
      "arn:aws:iam::ACCOUNT_ID:role/brewbase-developer",
      "arn:aws:iam::ACCOUNT_ID:role/brewbase-readonly",
      "arn:aws:iam::ACCOUNT_ID:role/brewbase-admin"
    ]
  }]
}
EOF
sed -i "s/ACCOUNT_ID/$ACCOUNT_ID/g" /tmp/assume-only-policy.json

ASSUME_POLICY_ARN=$(aws iam create-policy \
  --policy-name brewbase-assume-roles-only \
  --policy-document file:///tmp/assume-only-policy.json \
  --query Policy.Arn --output text \
  --profile brewbase-lab)

aws iam attach-user-policy \
  --user-name brewbase-team-user \
  --policy-arn "$ASSUME_POLICY_ARN" \
  --profile brewbase-lab
```

### Part E: Validate with the policy simulator

10. Test that the developer role can describe EC2:
```bash
aws iam simulate-principal-policy \
  --policy-source-arn "arn:aws:iam::${ACCOUNT_ID}:role/brewbase-developer" \
  --action-names "ec2:DescribeInstances" \
  --resource-arns "*" \
  --profile brewbase-lab
# Expected: EvalDecision: allowed
```

11. Test that the developer role cannot terminate instances:
```bash
aws iam simulate-principal-policy \
  --policy-source-arn "arn:aws:iam::${ACCOUNT_ID}:role/brewbase-developer" \
  --action-names "ec2:TerminateInstances" \
  --resource-arns "*" \
  --profile brewbase-lab
# Expected: EvalDecision: implicitDeny
```

12. Test that the team user cannot do anything directly (only assume roles):
```bash
aws iam simulate-principal-policy \
  --policy-source-arn "arn:aws:iam::${ACCOUNT_ID}:user/brewbase-team-user" \
  --action-names "ec2:DescribeInstances" \
  --resource-arns "*" \
  --profile brewbase-lab
# Expected: EvalDecision: implicitDeny (the user has no direct EC2 permissions)
```

## Validation

Success criteria (all must pass):
- `aws iam list-roles --query 'Roles[?starts_with(RoleName, `brewbase-`)].RoleName'` returns all three roles
- Policy simulator shows `ec2:DescribeInstances` → `allowed` for `brewbase-developer`
- Policy simulator shows `ec2:TerminateInstances` → `implicitDeny` for `brewbase-developer`
- Policy simulator shows `ec2:DescribeInstances` → `implicitDeny` for `brewbase-team-user` (direct access)
- Access Analyzer reports no findings on `dev-policy.json`

## Cleanup

```bash
# Detach and delete policies
aws iam detach-role-policy --role-name brewbase-developer --policy-arn "$DEV_POLICY_ARN" --profile brewbase-lab
aws iam detach-role-policy --role-name brewbase-readonly --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess --profile brewbase-lab
aws iam detach-role-policy --role-name brewbase-admin --policy-arn arn:aws:iam::aws:policy/AdministratorAccess --profile brewbase-lab
aws iam detach-user-policy --user-name brewbase-team-user --policy-arn "$ASSUME_POLICY_ARN" --profile brewbase-lab

# Delete roles and user
aws iam delete-role --role-name brewbase-developer --profile brewbase-lab
aws iam delete-role --role-name brewbase-readonly --profile brewbase-lab
aws iam delete-role --role-name brewbase-admin --profile brewbase-lab
aws iam delete-login-profile --user-name brewbase-team-user --profile brewbase-lab
aws iam delete-user --user-name brewbase-team-user --profile brewbase-lab

# Delete customer managed policies
aws iam delete-policy --policy-arn "$DEV_POLICY_ARN" --profile brewbase-lab
aws iam delete-policy --policy-arn "$ASSUME_POLICY_ARN" --profile brewbase-lab

# Verify
aws iam list-roles --query 'Roles[?starts_with(RoleName, `brewbase-`)].RoleName' --profile brewbase-lab
# Expected: empty list (or only roles from later labs)
```

## Stretch goals (optional)

1. **Add a permissions boundary**: Create a managed policy that excludes `iam:*` and `organizations:*`, then apply it as a permissions boundary to `brewbase-developer`. Verify that `aws iam simulate-principal-policy` still returns `allowed` for `ec2:DescribeInstances` (the boundary also allows it).

2. **IAM Identity Center (Paid plan only)**: If you have an AWS Organization, create an IAM Identity Center permission set that matches the `brewbase-developer` policy, assign it to a test user, and compare the ARN format of the assumed role session with the IAM role session.
