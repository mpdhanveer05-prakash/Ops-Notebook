# C13-L11 Provisioning a cloud network and compute: reference solution and marking notes

## Reference

The lab's `labs/LAB11_Brewbase_Web_On_A_Cloud_VM_As_Code/files/` folder is the reference `bench/`:

- `budget/main.tf`: provider with `default_tags`, a variable `owner`, `alert_email`, and `aws_budgets_budget` with an ACTUAL 50 percent notification and a FORECASTED 100 percent notification.
- `stack/`: `versions.tf` (provider and `default_tags`), `variables.tf` (`owner` and `allowed_cidr` with no defaults; `allowed_cidr` rejects `0.0.0.0/0`), `network.tf`, `compute.tf`, `cloud-init.yaml`, `outputs.tf` (`url`, `public_ip`, `instance_id`).
- `verify_clean.sh`: the verification commands.

These files were checked with `terraform fmt -check` and `terraform validate` (Terraform 1.17.2, `hashicorp/aws` 6.x). They were not applied to a real account.

## Reference RUNBOOK.md (outline)

1. `aws sso login`, `export AWS_PROFILE=...`, `aws sts get-caller-identity` (expect an `assumed-role` ARN in the intended account).
2. `cd budget && terraform init && terraform apply -var owner=... -var alert_email=...` (expect 1 resource).
3. `cd ../stack && terraform init && terraform plan -var owner=... -var allowed_cidr=<ip>/32 -out=bench.plan` (expect 19 to add), then `terraform apply bench.plan`.
4. `curl -s $(terraform output -raw url)` (expect the Brewbase heading, possibly after a minute or two).
5. `terraform destroy ...` in `stack`, then in `budget`.
6. `aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values=c13-lab11 --query 'ResourceTagMappingList[].ResourceARN'` (expect `[]`).
7. Cost line: 0.005 USD per hour x 24 x 30 = USD 3.60 per month per public IPv4 address (rate from the AWS VPC pricing page on the date you checked it).

## Marking notes

| Criterion | Evidence | Marks |
|---|---|---|
| Budget separate, with ACTUAL and FORECASTED notifications | `budget/` folder and plan | 2 |
| Tags via `default_tags`; `owner` has no default | grep and `variables.tf` | 2 |
| `allowed_cidr` validation rejects `0.0.0.0/0` and invalid CIDRs | try `-var allowed_cidr=0.0.0.0/0`: plan fails with the message | 2 |
| No NAT gateway, EIP resource or port 22 | the greps return nothing | 2 |
| Outputs URL and instance ID | `terraform output` | 1 |
| Runbook complete, destroy order correct (stack then budget) | read it | 2 |
| Cost calculation shown and correct (USD 3.60) | arithmetic visible | 1 |

Common errors to mark down: a static key in the provider block (automatic fail of the credentials criterion), budget in the same state as the stack, `ingress` open to the world "for testing", a runbook that destroys the budget first, a cost figure without the multiplication shown.
