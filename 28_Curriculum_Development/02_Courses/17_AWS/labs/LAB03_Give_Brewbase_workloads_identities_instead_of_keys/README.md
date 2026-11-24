# LAB03 — Give Brewbase workloads identities instead of keys

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: IAM and STS are free.  
**Estimated time:** ~40 minutes  

## Objective

Create the instance role used by Brewbase EC2 instances, a role trusted by a GitHub Actions OIDC provider scoped to one repository and branch, and demonstrate assume-role between two CLI profiles. No IAM access keys should exist on any role.

## Prerequisites

- C17-LAB01 and C17-LAB02 completed
- `ACCOUNT_ID` exported: `export ACCOUNT_ID=$(aws sts get-caller-identity --profile brewbase-lab --query Account --output text)`

## Setup

No setup script needed.

## Steps

### Part A: Create the instance role and profile

1. Create the EC2 trust policy:
```bash
cat > /tmp/ec2-trust.json << 'EOF'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}
EOF
```

2. Create the role and attach SSM policy:
```bash
aws iam create-role \
  --role-name brewbase-instance-role \
  --assume-role-policy-document file:///tmp/ec2-trust.json \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name brewbase-instance-role \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore \
  --profile brewbase-lab
```

3. Create the instance profile:
```bash
aws iam create-instance-profile \
  --instance-profile-name brewbase-instance-profile \
  --profile brewbase-lab

aws iam add-role-to-instance-profile \
  --instance-profile-name brewbase-instance-profile \
  --role-name brewbase-instance-role \
  --profile brewbase-lab
```

4. Verify no access keys exist on the role:
```bash
aws iam list-access-keys --user-name brewbase-instance-role --profile brewbase-lab 2>&1
# Expected: NoSuchEntityException (roles do not have access keys — this is correct)
```

### Part B: Create the OIDC provider

5. Create the GitHub Actions OIDC provider:
```bash
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 1b511abead59c6ce207077c0bf0e0043b1382612 \
  --profile brewbase-lab
```

6. Write and create the CI role trust policy:
```bash
cat > /tmp/ci-trust.json << EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {"token.actions.githubusercontent.com:aud": "sts.amazonaws.com"},
      "StringLike": {"token.actions.githubusercontent.com:sub": "repo:myorg/brewbase:ref:refs/heads/main"}
    }
  }]
}
EOF

aws iam create-role \
  --role-name brewbase-ci-deploy \
  --assume-role-policy-document file:///tmp/ci-trust.json \
  --profile brewbase-lab

aws iam attach-role-policy \
  --role-name brewbase-ci-deploy \
  --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess \
  --profile brewbase-lab
```

### Part C: Demonstrate cross-account assume-role

7. Create a second CLI profile that assumes the developer role (simulating cross-account):
```bash
# Add to ~/.aws/config:
# [profile brewbase-developer]
# role_arn = arn:aws:iam::ACCOUNT_ID:role/brewbase-developer
# source_profile = brewbase-lab
# mfa_serial = arn:aws:iam::ACCOUNT_ID:mfa/brewbase-admin  (if MFA required)
aws configure set role_arn "arn:aws:iam::${ACCOUNT_ID}:role/brewbase-developer" \
  --profile brewbase-developer
aws configure set source_profile brewbase-lab --profile brewbase-developer
```

8. Verify the assumed role ARN:
```bash
aws sts get-caller-identity --profile brewbase-developer
# Expected ARN format: arn:aws:sts::ACCOUNT_ID:assumed-role/brewbase-developer/botocore-session-...
```

## Validation

Success criteria:
- `aws iam get-instance-profile --instance-profile-name brewbase-instance-profile` returns the profile with the role attached
- `aws iam list-open-id-connect-providers` returns the GitHub Actions provider
- `aws sts get-caller-identity --profile brewbase-developer` shows an `assumed-role` ARN, not an IAM user ARN
- No IAM users have access keys for `brewbase-instance-role` (roles cannot have access keys — this is by design)

## Cleanup

```bash
# Remove role from instance profile
aws iam remove-role-from-instance-profile \
  --instance-profile-name brewbase-instance-profile \
  --role-name brewbase-instance-role --profile brewbase-lab

# Delete instance profile and role
aws iam delete-instance-profile --instance-profile-name brewbase-instance-profile --profile brewbase-lab
aws iam detach-role-policy --role-name brewbase-instance-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore --profile brewbase-lab
aws iam delete-role --role-name brewbase-instance-role --profile brewbase-lab

# Delete CI role
aws iam detach-role-policy --role-name brewbase-ci-deploy --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess --profile brewbase-lab
aws iam delete-role --role-name brewbase-ci-deploy --profile brewbase-lab

# Delete OIDC provider
PROVIDER_ARN=$(aws iam list-open-id-connect-providers --query 'OpenIDConnectProviderList[?contains(Arn, `token.actions.githubusercontent.com`)].Arn' --output text --profile brewbase-lab)
aws iam delete-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN" --profile brewbase-lab
```

## Stretch goals (optional)

1. If you have a GitHub repository with Actions enabled, add the OIDC workflow from the GitHub documentation and verify that `aws sts get-caller-identity` in the workflow returns the `brewbase-ci-deploy` role ARN.
2. Create a third AWS CLI profile that simulates a cross-account deployment: use `role_arn` pointing to `brewbase-ci-deploy` and add `--external-id` to the config to test the External ID pattern.
