# C17-L03 — Roles for workloads, cross-account access and federation: Practical Assignment Solution

## Step 1: Create the brewbase-instance-role

```bash
# Trust policy (EC2 service can assume this role)
cat > /tmp/ec2-trust.json << 'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "ec2.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }]
}
EOF

aws iam create-role \
  --role-name brewbase-instance-role \
  --assume-role-policy-document file:///tmp/ec2-trust.json \
  --description "Role for all Brewbase EC2 instances and ECS tasks"

# Attach SSM access (required for Session Manager in C17-LAB07)
aws iam attach-role-policy \
  --role-name brewbase-instance-role \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore

# Create the instance profile and attach the role
aws iam create-instance-profile \
  --instance-profile-name brewbase-instance-profile
aws iam add-role-to-instance-profile \
  --instance-profile-name brewbase-instance-profile \
  --role-name brewbase-instance-role
```

## Step 2: Create the GitHub Actions OIDC provider

```bash
# Get the current thumbprint for token.actions.githubusercontent.com
# (verify this thumbprint is current when you run the lab)
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 1b511abead59c6ce207077c0bf0e0043b1382612

# Verify
aws iam list-open-id-connect-providers
```

## Step 3: Write the CI deployment role trust policy

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
GITHUB_ORG="myorg"           # replace with your GitHub org
GITHUB_REPO="brewbase"       # replace with your repo name

cat > /tmp/github-actions-trust.json << EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
      },
      "StringLike": {
        "token.actions.githubusercontent.com:sub": "repo:${GITHUB_ORG}/${GITHUB_REPO}:ref:refs/heads/main"
      }
    }
  }]
}
EOF
```

## Step 4: Validate the trust policy

```bash
aws accessanalyzer validate-policy \
  --policy-document file:///tmp/github-actions-trust.json \
  --policy-type RESOURCE_POLICY
# Expected: {"findings": []}
```

## Step 5: Record the instance profile ARN

```bash
aws iam get-instance-profile \
  --instance-profile-name brewbase-instance-profile \
  --query 'InstanceProfile.Arn'
# Example output:
# "arn:aws:iam::123456789012:instance-profile/brewbase-instance-profile"
```

Record this ARN — you will pass it to `--iam-instance-profile` when launching instances in C17-LAB11.
