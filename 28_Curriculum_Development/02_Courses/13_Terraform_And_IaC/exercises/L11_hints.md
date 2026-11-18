# C13-L11 Provisioning a cloud network and compute: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the lab files</summary>

Copy the lab's `files/budget` and `files/stack` into `bench/budget` and `bench/stack`. The assignment mostly asks you to prove properties of what is already there, then write the runbook. Run `terraform fmt` and `terraform validate` in each folder first.
</details>

<details>
<summary>Hint 2: the three "no" checks</summary>

Use `grep -rnE "aws_nat_gateway|aws_eip|from_port *= *22" bench/stack`. If anything matches, remove it or explain it. Remember that `associate_public_ip_address = true` on the instance is not an Elastic IP: it does not need an `aws_eip` resource.
</details>

<details>
<summary>Hint 3: variables without defaults</summary>

A variable with no `default` forces the caller to provide a value, which is what you want for `owner` and `allowed_cidr`. Pass them with `-var` or a `*.tfvars` file that is **not** committed (add it to `.gitignore`).
</details>

<details>
<summary>Hint 4: the runbook</summary>

Write it as numbered commands a stranger could paste: login, `get-caller-identity`, apply budget, plan and apply stack with a saved plan, curl, destroy stack, destroy budget, verify. Put the expected output under each command. For the cost line, show the multiplication: rate per hour x 24 x 30.
</details>

<details>
<summary>Hint 5: the verification command</summary>

`aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values=c13-lab11` should print an empty list. Wait a few minutes if it does not, and cross-check with `aws ec2 describe-vpcs --filters Name=tag:project,Values=c13-lab11`.
</details>
