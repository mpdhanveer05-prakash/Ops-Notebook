# C17-L01 — The AWS account, the Free plan and spend controls: Practical Assignment Solution

## Step 1: Verify root MFA and sign out

1. Sign in to the AWS Console at https://console.aws.amazon.com using your root email address and password.
2. When prompted, enter the TOTP code from your authenticator app.
3. Navigate to your account name → **Security credentials** → confirm that an MFA device is listed under **Multi-factor authentication (MFA)**.
4. Sign out immediately: account name → **Sign out**.

## Step 2: Create the brewbase-admin IAM user

Sign back in with an existing IAM user, or as root if this is a brand-new account with no IAM users yet.

```bash
# Create the user
aws iam create-user --user-name brewbase-admin

# Attach the administrator policy (temporary — will be tightened in C17-L02)
aws iam attach-user-policy \
  --user-name brewbase-admin \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

# Create access keys
aws iam create-access-key --user-name brewbase-admin
# Save the AccessKeyId and SecretAccessKey — the secret is only shown once
```

## Step 3: Configure the CLI named profile

```bash
aws configure --profile brewbase-lab
# AWS Access Key ID [None]: AKIA...  (paste the AccessKeyId from step 2)
# AWS Secret Access Key [None]: ...  (paste the SecretAccessKey)
# Default region name [None]: ap-south-1
# Default output format [None]: json
```

## Step 4: Verify the caller identity

```bash
aws sts get-caller-identity --profile brewbase-lab
```

Expected output (not root):
```json
{
    "UserId": "AIDAIOSFODNN7EXAMPLE",
    "Account": "123456789012",
    "Arn": "arn:aws:iam::123456789012:user/brewbase-admin"
}
```

The ARN must show `user/brewbase-admin`, not `:root`. Record this ARN for your documentation.

## Step 5: Create the budget

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --profile brewbase-lab --query Account --output text)

aws budgets create-budget \
  --profile brewbase-lab \
  --account-id "$ACCOUNT_ID" \
  --budget '{
    "BudgetName": "brewbase-lab-monthly",
    "BudgetLimit": {"Amount": "10", "Unit": "USD"},
    "TimeUnit": "MONTHLY",
    "BudgetType": "COST"
  }' \
  --notifications-with-subscribers '[
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 80,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "you@example.com"}]
    },
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "you@example.com"}]
    },
    {
      "Notification": {
        "NotificationType": "FORECASTED",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "you@example.com"}]
    }
  ]'
```

Verify the budget was created:
```bash
aws budgets describe-budgets \
  --profile brewbase-lab \
  --account-id "$ACCOUNT_ID" \
  --query 'Budgets[*].{Name:BudgetName,Limit:BudgetLimit.Amount}'
```

The budget ARN follows this pattern: `arn:aws:budgets::ACCOUNT_ID:budget/brewbase-lab-monthly`

## Documentation to record

```
Caller Identity ARN:  arn:aws:iam::ACCOUNT_ID:user/brewbase-admin
Budget ARN:           arn:aws:budgets::ACCOUNT_ID:budget/brewbase-lab-monthly
Lab region:           ap-south-1  (3 AZs: ap-south-1a, ap-south-1b, ap-south-1c — sufficient for multi-AZ labs)
Region selection reason: 3 AZs available, low data-transfer latency for India-based learners, all required services (EKS, Fargate, RDS Multi-AZ) are available
```
