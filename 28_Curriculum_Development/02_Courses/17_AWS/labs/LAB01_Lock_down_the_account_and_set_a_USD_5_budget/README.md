# LAB01 — Lock down the account and set a USD 5 budget

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: IAM, Budgets (at this count) and CLI use are free. Verify current Budgets pricing.  
**Estimated time:** ~45 minutes  

## Objective

Secure a new AWS account by enabling MFA on the root user, creating a spend control before any chargeable resource exists, and configuring the AWS CLI with a non-root identity. Success is verified by confirming the CLI shows a non-root caller identity and `aws budgets describe-budgets` lists the new budget.

## Prerequisites

- An AWS account (Free plan or Paid plan)
- AWS CLI v2 installed locally, or access to AWS CloudShell
- An MFA authenticator app (Google Authenticator, Authy, 1Password, or similar)
- An email address for budget alerts

## Setup

No setup script is needed. This lab starts from an unopened or freshly opened AWS account. All steps are performed in the AWS Console and CLI.

## Steps

### Part A: Protect the root user

1. Sign in to the AWS Console at https://console.aws.amazon.com using your account root email and password.

2. Click your account name in the top-right corner → **Security credentials**.

3. Under **Multi-factor authentication (MFA)**, click **Assign MFA device**.

4. Choose **Authenticator app**, name it `root-mfa-primary`, and click **Next**.

5. Open your authenticator app, scan the QR code displayed in the console, then enter two consecutive TOTP codes in the fields provided.

6. Click **Add MFA** and confirm the device appears in the MFA devices list.

7. Under **Alternate contacts**, click **Edit** and add email aliases for Billing, Operations, and Security.

8. Click your account name → **Sign out**.

9. Sign back in with the root email, password, and MFA code to verify the second factor is required.

### Part B: Create the budget

10. In the AWS Console, navigate to **Billing and Cost Management** → **Budgets** → **Create budget**.

11. Select **Use a template (simplified)** → **Monthly cost budget**.

12. Set:
    - Budget name: `brewbase-lab-monthly`
    - Budgeted amount: `5` (USD)
    - Email recipients: your email address

13. Click **Create budget**.

14. Click the budget name and verify three alert thresholds appear: 85% (default template), and optionally add alerts at 50% and 100% forecast:
    - Click **Edit budget** → **Add alert threshold**
    - Add: 100% of budgeted amount, Forecasted, your email

15. Verify with the CLI (after Step 20 below):
    ```bash
    aws budgets describe-budgets \
      --account-id $(aws sts get-caller-identity --query Account --output text)
    ```

### Part C: Create an IAM user for daily operations

16. In the Console, navigate to **IAM** → **Users** → **Create user**.

17. Username: `brewbase-admin`, check **Provide user access to the AWS Management Console** if desired.

18. On the permissions page, select **Attach policies directly** → check **AdministratorAccess** → **Next** → **Create user**.

19. Click the user → **Security credentials** → **Create access key** → choose **CLI** → **Next** → **Create access key**.

20. Copy and save the **Access key ID** and **Secret access key**. The secret is shown only once.

### Part D: Configure the AWS CLI

21. Run the following command locally (not in CloudShell, since CloudShell uses its own session credentials):
    ```bash
    aws configure --profile brewbase-lab
    ```
    Enter:
    - AWS Access Key ID: (paste from Step 20)
    - AWS Secret Access Key: (paste from Step 20)
    - Default region name: `ap-south-1` (or your chosen region)
    - Default output format: `json`

22. Verify the caller identity:
    ```bash
    aws sts get-caller-identity --profile brewbase-lab
    ```

23. Verify the region:
    ```bash
    aws configure get region --profile brewbase-lab
    ```

24. Check available AZs in your chosen region:
    ```bash
    aws ec2 describe-availability-zones \
      --profile brewbase-lab \
      --query 'AvailabilityZones[*].ZoneName'
    ```

## Validation

Success criteria:

- `aws sts get-caller-identity` returns an ARN with `iam::ACCOUNT_ID:user/brewbase-admin` (not `:root`)
- `aws budgets describe-budgets` returns a budget named `brewbase-lab-monthly` with `BudgetLimit.Amount` of `5` (or `10`)
- Signing in as root now requires the MFA code from your authenticator app
- The chosen region has at least 3 Availability Zones in the AZ listing

## Cleanup

This lab creates no chargeable resources. To clean up after C17 is complete:

```bash
# Delete the access key (do this last, after all C17 labs are done)
aws iam delete-access-key \
  --profile brewbase-lab \
  --user-name brewbase-admin \
  --access-key-id AKIA...

# Delete the IAM user
aws iam detach-user-policy \
  --user-name brewbase-admin \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
aws iam delete-user --user-name brewbase-admin

# Remove the CLI profile
aws configure --profile brewbase-lab set aws_access_key_id ""
# Or manually delete the [brewbase-lab] sections from ~/.aws/credentials and ~/.aws/config
```

## Stretch goals (optional)

1. **Budget Action**: After completing C17-L30, return here and add a Budget Action that applies a Deny-All IAM policy to the `brewbase-admin` user when the actual spend reaches 100% of the budget. Test by verifying the action is listed in `aws budgets describe-budget-actions-for-account`.

2. **CloudShell exploration**: Open AWS CloudShell in the Console and run `aws sts get-caller-identity` to compare the CloudShell session ARN with your CLI profile ARN. Notice CloudShell uses an assumed-role ARN tied to the console session user.
