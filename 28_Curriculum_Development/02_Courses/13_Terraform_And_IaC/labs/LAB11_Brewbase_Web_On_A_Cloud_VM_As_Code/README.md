# C13-LAB11: Brewbase web on a cloud VM, as code

## Objective

In your own AWS account (Azure and Google Cloud equivalents are in the lesson), create a **budget alert first**, then a VPC with public and private subnets, a locked-down firewall rule, and a free-tier-eligible VM that serves a Brewbase page from a container started by cloud-init. Reach the page, open a shell with Session Manager (no SSH), then **destroy everything and prove with the AWS CLI that nothing billable remains**.

## Environment and cost

- Tier: `cloud-free`. Automation: manual (needs your account).
- **Cost box.** Designed for the AWS Free plan (accounts created on or after 15 July 2025: USD 100 of credits, up to USD 100 more for exploring services, account closes after 6 months or when credits run out unless you upgrade). With the lab destroyed in the same session the cost is credits-only, effectively nothing. The things that cost money if you forget them: the VM's **public IPv4 address (USD 0.005 per hour, about USD 0.12 per day)**, the instance itself, and a NAT gateway if you add one (USD 0.045 per hour plus data, about USD 1.08 per day). Prices were read from the AWS VPC pricing page on 2026-11-17; check the current page.
- The budget in `files/budget` is USD 5 per month with an email at 50 percent actual and 100 percent forecast. Budgets alert; they do **not** stop spending.
- Time: 90 to 120 minutes.

## Prerequisites

C13-L09, C16-L05, C16-L08 and the L11 lesson text. An AWS account with budget alerts enabled for billing access, an IAM Identity Center (SSO) user or another short-lived-credential login, the AWS CLI v2, the Session Manager plugin (optional, for the shell step) and Terraform 1.9 or newer or OpenTofu 1.9 or newer.

## Tools and versions

Reference run versions: Terraform 1.17.2 / OpenTofu 1.13.9, `hashicorp/aws` 6.x (`~> 6.0`). Record yours in `NOTES.md`.

## What you will build

```text
files/budget/   its own state: aws_budgets_budget (apply first, destroy last)
files/stack/    VPC 10.42.0.0/16, 2 public + 2 private subnets, internet gateway, route tables,
                security group (HTTP from one CIDR only, no port 22), IAM role for Session Manager,
                one VM with cloud-init, default tags project/owner/purpose on everything
```

There is **no NAT gateway**: the private subnets exist to show the pattern and cost nothing.

## Steps

1. Log in without a long-lived key.

   ```bash
   aws configure sso            # once: creates a named profile
   export AWS_PROFILE=<your-profile>
   aws sso login
   aws sts get-caller-identity
   ```

   Expected: JSON with your account ID and an ARN that mentions an assumed role. If you see `ExpiredToken`, log in again. Never paste access keys into any `.tf` file.

2. Create the budget first.

   ```bash
   cp -r files ~/c13-lab11 && cd ~/c13-lab11/budget
   terraform init
   terraform apply -var owner=<you> -var alert_email=<you@example.com>
   ```

   Expected: `Apply complete! Resources: 1 added`. Confirm the subscription email if AWS sends one. (`tofu` works with the same commands.)

3. Find your public address and plan the stack.

   ```bash
   cd ../stack
   MYIP=$(curl -s https://checkip.amazonaws.com)
   terraform init
   terraform plan -var owner=<you> -var allowed_cidr="$MYIP/32" -out=lab11.plan
   ```

   Read the plan before applying. Expected: 19 resources to add (VPC, internet gateway, 4 subnets, 2 route tables, 4 associations, security group, 2 rules, IAM role, attachment, profile, instance). Check that no resource is a NAT gateway or Elastic IP, and that the instance type is `t3.micro`.

4. Apply and reach the page.

   ```bash
   terraform apply lab11.plan
   curl -s "$(terraform output -raw url)"
   ```

   Expected: `<h1>Brewbase web, provisioned as code</h1>`. cloud-init needs one to three minutes after the instance shows as running: retry if the connection is refused.

5. Open a shell without SSH.

   ```bash
   aws ssm start-session --target "$(terraform output -raw instance_id)"
   # inside: docker ps ; exit
   ```

   Expected: one container `brewbase-web`. The SSM agent needs a minute or two to register.

6. Check the tags and the security group from the CLI.

   ```bash
   aws ec2 describe-security-groups --filters Name=tag:project,Values=c13-lab11 \
     --query 'SecurityGroups[].IpPermissions[].{port:FromPort,cidr:IpRanges[0].CidrIp}'
   ```

   Expected: one entry, port 80, your `/32`. Nothing on port 22.

7. Destroy and verify.

   ```bash
   terraform destroy -var owner=<you> -var allowed_cidr="$MYIP/32"
   cd ../budget && terraform destroy -var owner=<you> -var alert_email=<you@example.com>
   bash ../verify_clean.sh
   ```

   Expected last line: `CLEAN: nothing tagged project=c13-lab11 remains in eu-west-1`. A terminated instance can stay visible for about an hour; the script ignores `terminated`. The tagging API can lag by a few minutes: wait and run it again before assuming a leak.

## Validation

Manual, recorded in `NOTES.md`: (1) screenshot or text of the budget with its two notifications, (2) the `curl` output, (3) the plan summary line, (4) the output of `verify_clean.sh`. A reviewer checks that no static key appears in the repository (`grep -ri "AKIA" .` returns nothing).

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `NoCredentialProviders` or `ExpiredToken` | SSO session ended or `AWS_PROFILE` not exported | `aws sso login`; check `aws sts get-caller-identity` |
| `InvalidParameterCombination ... not eligible for Free Tier` | Instance type not allowed on your plan | Use `-var instance_type=t3.micro`, or `t2.micro` on an older account |
| Connection refused for minutes | cloud-init still installing Docker | Wait; check `/var/log/cloud-init-output.log` through Session Manager |
| Timeout, not refused | Your IP changed or the CIDR is wrong | Re-run with the new `/32`; look at the security group rule |
| `aws ssm start-session` says the target is not connected | Role not attached yet, or no outbound path | Wait two minutes; confirm the instance has a public IPv4 and the egress rule exists |
| `BudgetNotificationsMissingEmail` or permission denied | Billing access not granted to the IAM role | Enable IAM access to billing, or ask the account owner |

## Cleanup

Step 7 is the cleanup. If a destroy fails halfway, run it again; if it keeps failing, list the leftovers with `verify_clean.sh` and delete them in the console, starting with the instance. Do not leave the lab overnight.

## Stretch goals

- Add `terraform test` plan tests for the security group rule (no port 22, no `0.0.0.0/0` ingress).
- Add an Infracost estimate to the plan (C13-L15).
- Port the stack to Azure or Google Cloud using the table in the lesson. Azure and Google Cloud have their own free plans and budgets: read their current terms first.
