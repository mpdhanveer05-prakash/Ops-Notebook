---
id: C13-L11
course: C13
module: C13-M5
title: Provisioning a cloud network and compute
level: intermediate
type: hands-on
estimated_minutes: 165
prerequisites: [C13-L09, C16-L08, C16-L05]
environment: cloud-free
cost: "Free-plan resources only if destroyed in the session; a forgotten NAT gateway or larger VM costs about USD 1-2 per day"
tools: ["Terraform 1.17.2 or OpenTofu 1.13.9", "hashicorp/aws provider 6.x", "AWS CLI v2 (with IAM Identity Center login)", "Azure CLI and gcloud (for the equivalents only)"]
diagrams: [C13-D08]
labs: [C13-LAB11]
deprecations: [DEP-17]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Provisioning a cloud network and compute

## 1. Lesson introduction

Until now your infrastructure has cost nothing and could not hurt anyone. Containers on your laptop disappear when you stop Docker. A cloud account is different in three ways at once: the resources are real and reachable from the internet, the provider bills you by the hour for some of them, and the credentials that let Terraform create them are as powerful as the person who owns the account.

Consider a learner who follows a tutorial. They paste an access key into a provider block, create a VPC, a NAT gateway "because the diagram had one" and a VM with SSH open to the world. They close the laptop on Friday. On Monday they find a bill, an alert from the provider about a crypto-mining process on the VM, and an access key in a public Git repository. None of these steps was complicated. All of them were avoidable by habits this lesson teaches: authenticate without long-lived keys, set a budget before you create anything, expose the minimum, tag everything so you can find it, and always finish with a destroy that you verify.

You will also meet the real shape of a small cloud network: a virtual network split into public and private subnets across two zones, route tables, a firewall, and a VM that configures itself at first boot with cloud-init. AWS is the default in this lesson; Azure and Google Cloud equivalents are tabulated. The cloud concepts themselves belong to [C16](../../16_Cloud_Fundamentals/README.md) and the AWS services to C17: here the subject is expressing them as code safely.

**The problem this lesson solves:** how to create real cloud infrastructure with Terraform or OpenTofu without leaking credentials, surprising yourself with costs, or leaving billable resources behind.

## 2. Prerequisites

- C13-L09: reusable modules and how a root module composes resources. The lab uses plain resources, but the layout habits carry over.
- C16-L05 and C16-L08: virtual networks, subnets, security groups and virtual machines in a cloud.
- C13-L03 and C13-L04: `count`, `for_each`, variables and outputs.

**Self-check:**

1. What is the difference between a public and a private subnet? (A public subnet has a route to an internet gateway; a private one does not, so its instances cannot be reached from the internet directly.)
2. Why does a plan show `known after apply` for an instance ID? (The provider only learns the ID when the cloud creates the resource.)
3. What does `terraform destroy` need in order to find what to delete? (The state: it destroys what the state records, not what the code says.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Authenticate a provider without long-lived keys, using SSO profiles, CLI login or workload identity.
2. Provision a virtual network with public and private subnets, route tables, firewall rules and a VM bootstrapped with cloud-init, reaching it without opening SSH.
3. Apply default tags and a naming convention for cost allocation, and create a budget alert as code before any billable resource.
4. Identify the resources that cost money even when idle, and choose free-tier-eligible sizes.
5. Destroy everything and verify with the cloud's own CLI that nothing billable remains.

## 4. Conceptual explanation

### 4.1 Credentials: who is Terraform pretending to be?

A provider block tells Terraform which API to call. It does not say who is calling. Terraform looks for credentials in a standard order (environment variables, shared config files, a named profile, an instance or workload identity) and uses whatever it finds. The safest design keeps the credentials **out of the code and out of the state**, and makes them **short-lived**.

| Approach | Lifetime | Verdict |
|---|---|---|
| Access key and secret in the provider block | Until someone rotates it | Never: it ends up in Git and in plan output |
| Static key in `~/.aws/credentials` | Until rotated | Avoid; acceptable only as a last resort on a personal machine |
| **SSO profile** (AWS IAM Identity Center, `aws sso login`) | Hours | Default for people at a keyboard |
| **CLI login** (`az login`, `gcloud auth application-default login`) | Hours (tokens refresh) | Default on Azure and Google Cloud |
| **Workload identity / OIDC federation** | Minutes, per pipeline run | Default for pipelines (taught in C13-L16, owned by C11) |

With an SSO profile the provider block contains no credentials at all. You run `aws sso login` in a terminal, export `AWS_PROFILE`, and the AWS provider uses the cached short-lived token. Because the token is not in your configuration, the same code runs for every teammate using their own identity, and a leaked repository leaks nothing.

> **Security warning.** A static key in a `.tf` file or in `terraform.tfvars` committed to Git is found by automated scanners within minutes of a push to a public repository. Treat any key that ever appeared in Git as compromised, even after you delete it: rotate it.

### 4.2 The anatomy of a small cloud network

Every major cloud has the same four ideas under different names.

1. **A virtual network** with an address range, written as a CIDR block (for example `10.42.0.0/16`, which holds 65,536 addresses).
2. **Subnets**: slices of that range, each living in one availability zone (one data centre group). Splitting across two zones means one zone failing does not take out the whole network. The function `cidrsubnet("10.42.0.0/16", 8, 3)` adds 8 bits to the prefix and picks slice number 3, giving `10.42.3.0/24` (256 addresses). Terraform computes this for you, so a typo in a CIDR cannot silently overlap two subnets.
3. **Routing.** A subnet is "public" only because its route table sends `0.0.0.0/0` (everything not local) to an **internet gateway**. A "private" subnet has no such route. Reaching the internet from a private subnet needs a **NAT gateway**, which is exactly the component that costs money by the hour (section 4.5).
4. **Firewalls.** A security group (AWS), network security group (Azure) or firewall rule (Google Cloud) lists the traffic allowed to reach or leave a resource. By default nothing may come in; you add the minimum.

### 4.3 The VM and its first boot

A VM needs an image (the operating system), a size and a subnet. To configure it at first boot without logging in, you pass **cloud-init** data (called `user_data` on AWS, `custom_data` on Azure, `metadata_startup_script` or cloud-init user-data on Google Cloud). cloud-init is a standard agent in most cloud images: on first boot it reads a YAML document and installs packages, writes files and runs commands. This is **boot-time configuration**, fast to change but run on every new instance; the alternative, baking the result into an image, is the subject of C13-L13.

Two cautions. First, `user_data` is visible to anyone who can describe the instance, so it must never contain a secret. Second, changing `user_data` on an existing instance usually **replaces the instance** (the plan shows `forces replacement`): the new data only runs at first boot.

### 4.4 Reaching the VM without opening SSH

Opening port 22 to `0.0.0.0/0` is the most common cloud misconfiguration; internet scanners try it constantly. Modern clouds provide a shell through the provider's own control plane instead:

- AWS **Session Manager** (part of Systems Manager): the VM runs the SSM agent, has an IAM role that allows it to register, and you start a session with `aws ssm start-session`. No inbound port is needed, and sessions are logged.
- Azure **Bastion** (a managed jump host, which has its own hourly cost) or Run Command.
- Google Cloud **IAP TCP forwarding**: SSH tunnelled through Identity-Aware Proxy, with access controlled by IAM.

In the lab the security group allows one inbound rule: HTTP on port 80 from the learner's single address. Everything else is closed.

### 4.5 What costs money

Free tiers protect a *tiny* amount of usage. Know the items that bill by the hour whether or not they do useful work:

| Resource | Why it surprises people |
|---|---|
| NAT gateway | Billed per hour (USD 0.045 in the AWS example price list read for this lesson) plus per GB processed: about USD 1.08 a day just to exist |
| Public IPv4 address | Since 2024 AWS charges USD 0.005 per hour for every public IPv4 address, in use or idle: about USD 0.12 a day each |
| Load balancer | Hourly charge plus usage units |
| VM larger than the free size | Hourly; and a stopped VM still pays for its disk |
| Managed database | Hourly, often with a minimum storage charge |

> **What changed (DEP-17).** In July 2025 AWS replaced the 12-month free tier for new accounts with a **Free plan** based on credits: USD 100 on sign-up and up to USD 100 more for completing activities, with the account closing after six months or when credits run out unless you upgrade. Older accounts keep the older rules. Eligible instance types depend on the account's age: for accounts created on or after 15 July 2025 the AWS documentation lists `t3.micro`, `t3.small`, `t4g.micro`, `t4g.small`, `c7i-flex.large` and `m7i-flex.large`; older accounts have `t2.micro` and `t3.micro`. Tutorials written before 2025 describe "750 free hours"; do not rely on them. Always check the current free-tier page and your Billing console.

Free plans are not a reason to skip cleanup. Credits are finite, and an account upgraded to a paid plan bills in full.

### 4.6 Tags, names and cost allocation

When the bill arrives the provider can group costs by **tag**, but only if resources have them. Terraform makes this easy: in the AWS provider, `default_tags` adds a set of tags to every taggable resource it creates, so one block labels the whole configuration with `project`, `owner` and `purpose`. Equivalents are `tags` on Azure resources and `labels` on Google Cloud (set through a shared `local` map in both cases). Tags have a second use that this lesson depends on: after `destroy`, you can ask the provider "what still carries `project=c13-lab11`?" and expect an empty answer.

A **naming convention** gives names meaning: `<project>-<component>-<env>` such as `c13-lab11-web`. Names appear in consoles, logs and bills; a consistent pattern makes a resource's owner and purpose obvious to the person who finds it at 02:00.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| CIDR block | An address range written as address/prefix, e.g. `10.42.0.0/16` | A subnet (a CIDR is just the notation) |
| Internet gateway | Component that connects a VPC to the public internet | NAT gateway (lets private hosts reach out, but nothing in) |
| NAT gateway | Managed service translating private addresses for outbound traffic; billed hourly | Internet gateway |
| Security group | Stateful firewall attached to a resource's network interface | Network ACL (stateless, per subnet) |
| cloud-init | First-boot configuration agent reading user data | Ansible (configures running machines repeatedly) |
| SSO profile | A named CLI profile that fetches short-lived credentials after a browser login | An IAM user's static access key |
| `default_tags` | Provider setting that tags every taggable resource | A tag you add on one resource |
| Budget | A spending threshold that sends alerts | A spending cap (budgets alert, they do not stop spending) |

## 5. Architecture and working principles

### 5.1 Two root modules, two states

The lab splits the work into two Terraform configurations, each with **its own state**:

- `budget/`: one resource, the budget with its email notifications.
- `stack/`: the network, firewall, role and VM.

The split encodes an order of operations. The budget is applied **first** so the alert exists before anything can cost money, and destroyed **last** so you keep alerting while you tear down. A single configuration cannot express "this resource must outlive the others" except with awkward targeting; two states can. This is the same reasoning you will meet in C13-L12 for cluster and platform layers.

### 5.2 How the pieces connect

```mermaid
%% C13-D08 Brewbase web on a cloud VM - network and access
flowchart TB
    user["Learner browser<br/>one /32 address"]
    ssm["AWS Systems Manager<br/>Session Manager"]
    igw["Internet gateway"]
    subgraph vpc["VPC 10.42.0.0/16 (tags: project, owner, purpose)"]
        subgraph az1["Availability zone A"]
            pub1["Public subnet 10.42.0.0/24"]
            vm["Web VM<br/>cloud-init: Docker + nginx<br/>IAM role for SSM"]
            sg{{"Security group<br/>in: tcp 80 from learner /32<br/>no port 22"}}
            priv1["Private subnet 10.42.10.0/24<br/>no route to internet"]
        end
        subgraph az2["Availability zone B"]
            pub2["Public subnet 10.42.1.0/24"]
            priv2["Private subnet 10.42.11.0/24<br/>no route to internet"]
        end
        rtpub["Public route table<br/>0.0.0.0/0 to internet gateway"]
    end
    user -->|"HTTP 80"| igw
    igw --> rtpub
    rtpub --> pub1
    pub1 --- sg
    sg --> vm
    vm -. "HTTPS out: package and image pulls, SSM agent" .-> igw
    ssm -. "shell session via agent" .-> vm
    classDef cost fill:#fef3c7,stroke:#b45309,color:#1c1917
    class vm,igw cost
```

*Figure C13-D08: Brewbase web on a cloud VM. Amber boxes are the components that carry or can carry cost.*

1. The learner's browser sends an HTTP request to the VM's public IPv4 address. It enters the VPC through the internet gateway.
2. The public route table sends traffic for the subnet through the gateway; the public subnet holds the VM.
3. The security group is evaluated for the VM's network interface: the request is allowed only because its source address matches the single `/32` rule. Nothing else, including port 22, is permitted.
4. nginx in a Docker container, started by cloud-init, answers with the Brewbase page.
5. Outbound traffic (package installs, the image pull, the SSM agent's connection) leaves through the same gateway; this is why the VM needs a public IPv4 address in a design with no NAT gateway.
6. Administration happens through Session Manager: the agent calls out to the service, and the learner's `aws ssm start-session` command is authorised by IAM, not by a network rule.

**Alt text:** A VPC with two availability zones, each with a public and a private subnet. The web VM in the public subnet is protected by a security group allowing HTTP from one address, reached through an internet gateway, and administered through Session Manager; the private subnets have no route out.

### 5.3 The cost of the "no NAT" design

The design in the lab puts the VM in a public subnet with a public IPv4 address, because the alternative (VM in a private subnet plus a NAT gateway so it can install packages) adds about USD 1.08 a day for the NAT alone (0.045 x 24). For production you would usually go the other way: VMs in private subnets, a load balancer in the public ones, VPC endpoints for AWS services. The lab chooses the cheaper design on purpose and says so. A good engineer states the trade-off rather than copying a reference architecture whose bill they have not read.

### 5.4 Equivalents on Azure and Google Cloud

| Concept | AWS (lab default) | Azure | Google Cloud |
|---|---|---|---|
| Provider auth | SSO profile, `aws sso login` | `az login`; the `azurerm` provider uses the CLI session | `gcloud auth application-default login` (ADC) |
| Provider | `hashicorp/aws` | `hashicorp/azurerm` | `hashicorp/google` |
| Virtual network | `aws_vpc` | `azurerm_virtual_network` | `google_compute_network` |
| Subnet | `aws_subnet` (per zone) | `azurerm_subnet` (spans zones) | `google_compute_subnetwork` (regional) |
| Internet path | `aws_internet_gateway` + route | Default outbound access is being retired: use an explicit NAT gateway or public IP | Default internet route; Cloud NAT for private VMs |
| Firewall | `aws_security_group` | `azurerm_network_security_group` | `google_compute_firewall` |
| VM | `aws_instance` | `azurerm_linux_virtual_machine` | `google_compute_instance` |
| First-boot config | `user_data` | `custom_data` | instance metadata (cloud-init user-data or a startup script) |
| Keyless admin shell | Session Manager | Bastion or Run Command | IAP TCP forwarding |
| Tagging | `default_tags` | `tags` | `labels` |
| Budget as code | `aws_budgets_budget` | `azurerm_consumption_budget_resource_group` | `google_billing_budget` |

The shapes are the same; the details differ, so the other clouds are tabulated rather than given separate labs. C17, C18 and C19 teach each cloud's services and reuse the patterns from this lesson.

## 6. Real-world engineering examples

**The Monday bill.** A start-up engineer creates a proof of concept: a VPC, a NAT gateway and a medium VM, with `terraform apply` run from a laptop. The project is paused and nobody runs `destroy`. The estate costs a few dollars a day, which nobody notices for weeks because the account has no budget and no tags. The fix is cultural and technical: a budget alert applied before everything else, an `owner` tag on every resource, and a weekly "list everything tagged and expired" job. The lab builds the first two.

**Keys in the repository.** A contractor commits `terraform.tfvars` with an access key because the provider block needed it. A scanner finds the key; the account is used to start GPU instances. The team moves to SSO for people and OIDC federation for pipelines (C13-L16), adds a secret scanner as a pre-commit check (C21), and learns that deleting a commit does not undo a leak.

**Reviewing the plan, not the code.** A reviewer sees an innocent one-line change to `user_data`. The plan shows `aws_instance.web must be replaced`: the public IP will change and the instance's data will be lost. Because the team posts plans on pull requests (C13-L16), the review catches it, and they move the change into a rolling replacement behind a load balancer.

## 7. Technical demonstration

All commands are for Linux or macOS (or Git Bash/WSL on Windows) with the AWS CLI v2 and Terraform or OpenTofu installed. Replace the placeholders. The configuration lives in the lab's `files/` folder; here we read it in pieces. The files passed `terraform fmt -check` and `terraform validate` while this lesson was written; the apply steps need your account and have not been run by the author.

### 7.1 Log in without a key

```bash
aws configure sso
export AWS_PROFILE=c13
aws sso login
aws sts get-caller-identity --query Arn --output text
```

```text
arn:aws:sts::123456789012:assumed-role/AWSReservedSSO_Admin_0123456789abcdef/you@example.com
```

The ARN is illustrative. `assumed-role` is the evidence that you hold a temporary role session. The message `The SSO session associated with this profile has expired` means: run `aws sso login` again.

### 7.2 The provider block with default tags

```hcl
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      project = "c13-lab11"
      owner   = var.owner
      purpose = "learning"
    }
  }
}
```

There is no key, no profile name and no account ID in the code. The profile comes from `AWS_PROFILE`; the tags are applied to every taggable resource. The plan shows them as `tags_all`, computed from the provider, and a resource that declares its own `tags` merges with them.

### 7.3 The budget, first

```hcl
resource "aws_budgets_budget" "lab" {
  name         = "c13-lab11-monthly"
  budget_type  = "COST"
  limit_amount = var.monthly_limit_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 50
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }
}
```

`limit_amount` is a **string** (`"5"`), a quirk of the provider. The notification fires when *actual* spend passes 50 percent of USD 5. A second notification of type `FORECASTED` (in the lab file) warns before you get there. This sends email; it does not stop anything. Cost data is also delayed by hours, so a budget is a safety net, not a brake.

### 7.4 Subnets computed from one range

```hcl
resource "aws_subnet" "public" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  availability_zone = local.azs[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index)
}
```

You can check the arithmetic in `terraform console` without any cloud access:

```bash
echo 'cidrsubnet("10.42.0.0/16", 8, 0)' | terraform console
echo 'cidrsubnet("10.42.0.0/16", 8, 11)' | terraform console
```

```text
"10.42.0.0/24"
"10.42.11.0/24"
```

Why 8? A /16 plus 8 bits is a /24. Slice 0 is `10.42.0.0/24`; slice 11 is `10.42.11.0/24`. The lab uses slices 0 and 1 for public subnets and 10 and 11 for private ones, leaving gaps so you can add more later without renumbering.

### 7.5 One rule in, no SSH

```hcl
resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = var.allowed_cidr
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}
```

A separate resource per rule (instead of inline `ingress` blocks) avoids the old problem where inline and separate rules overwrite each other. The variable `allowed_cidr` has a validation that rejects `0.0.0.0/0`, so a careless value fails at plan time with a readable message.

### 7.6 Plan, apply, verify, destroy

```bash
terraform plan -var owner=you -var allowed_cidr="203.0.113.7/32" -out=lab11.plan
terraform apply lab11.plan
curl -s "$(terraform output -raw url)"
terraform destroy -var owner=you -var allowed_cidr="203.0.113.7/32"
```

Applying a **saved plan** guarantees you apply exactly what you reviewed. The address `203.0.113.7` is from a documentation-only range; use your own. The plan should end with `Plan: 19 to add, 0 to change, 0 to destroy.` (count the resources in the lab files: VPC, gateway, 4 subnets, 2 route tables, 4 associations, security group, 2 rules, role, attachment, profile, instance). After `destroy`, expect `Destroy complete! Resources: 19 destroyed.`

### 7.7 Verify with the cloud's CLI

Terraform says the resources are gone; the CLI is the independent witness.

```bash
aws resourcegroupstaggingapi get-resources --tag-filters Key=project,Values=c13-lab11 \
  --query 'ResourceTagMappingList[].ResourceARN' --output text
aws ec2 describe-instances --filters Name=tag:project,Values=c13-lab11 \
  Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId'
```

```text
[]
```

Empty output means nothing tagged remains. The tagging API can lag a few minutes, and a terminated instance stays listed for a while with state `terminated` (which is free): filter on the live states as above. Resources created without tags will not appear, so also check the console's billing page the next day.

### Common errors

| Message | Cause | Fix |
|---|---|---|
| `No valid credential sources found` | No profile exported or session expired | `export AWS_PROFILE=...`, `aws sso login` |
| `InvalidParameterCombination: ... not eligible for Free Tier` | Instance type not allowed on your plan | Choose an eligible size; check account age |
| `DependencyViolation` on destroying a VPC | A resource outside Terraform (a hand-made interface or endpoint) uses it | Find it with `aws ec2 describe-network-interfaces --filters Name=vpc-id,Values=...`; delete it and retry |
| `Invalid value for variable ... allowed_cidr` | You passed `0.0.0.0/0` or a bad CIDR | Use a `/32` of your own address |

## 8. Hands-on lab

**Lab C13-LAB11: Brewbase web on a cloud VM, as code.** Full instructions are in [`labs/LAB11_Brewbase_Web_On_A_Cloud_VM_As_Code/README.md`](../labs/LAB11_Brewbase_Web_On_A_Cloud_VM_As_Code/README.md).

- **Objective:** budget first, then network, firewall and VM with cloud-init; reach the page; destroy and verify.
- **Environment and cost:** `cloud-free`, AWS by default. Free-plan resources only; destroyed in the session the cost is credits-only. Forgotten, the public IPv4 address alone is about USD 0.12 a day and a NAT gateway (not in the lab) about USD 1.08 a day.
- **Prerequisites and tools:** an AWS account with SSO login, AWS CLI v2, Terraform 1.9+ or OpenTofu 1.9+.
- **Steps:** log in with SSO; apply `budget/`; plan and apply `stack/`; `curl` the page; open a Session Manager shell; destroy `stack/` then `budget/`; run `verify_clean.sh`.
- **Validation:** manual: the `curl` output, the plan summary, and a clean `verify_clean.sh` result. This lab is `manual` because it needs a real account; it is never run with shared credentials.
- **Troubleshooting and cleanup:** tables in the lab README. The cleanup is the destroy plus the verification script.

## 9. Common mistakes and troubleshooting

**Beginner mistakes**

- **Credentials in code.** A `provider "aws"` block with `access_key`. Replace with SSO and environment variables; rotate any key that touched Git.
- **Opening `0.0.0.0/0` "just to test".** The test never gets undone. Use your own `/32`, and a validation on the variable.
- **Creating a NAT gateway for a lab.** It is the usual surprise charge. Ask "does this need to reach the internet, and is there a cheaper way?" before adding one.
- **Skipping the destroy.** `terraform destroy` is part of the lab, not an optional tail. Put it in your calendar before you start.
- **Assuming a budget is a limit.** It only emails you.

**Production failures**

- **Provider or account mix-up.** The wrong `AWS_PROFILE` is exported and the plan shows resources being created in an account you did not intend. Always run `aws sts get-caller-identity` before `apply`, and put the expected account ID in a check (an `allowed_account_ids` setting on the AWS provider rejects the wrong account).
- **`user_data` change replaces the VM.** Read the plan for `forces replacement`.
- **Destroy blocked by a dependency.** Something created by hand (or by another tool) is attached to a resource Terraform manages. List dependents with the CLI, remove them, retry.
- **Free-tier surprises.** An instance type that was free last year is not free on the new plan; the console may not warn you. Check the account's creation date and the current free-tier page.

**Debugging procedure for a failed apply**

1. Read the first error, not the last; later errors are often consequences.
2. Run `aws sts get-caller-identity` to confirm who and where you are.
3. Re-run `terraform plan`: it often shows that the failed resource is simply not there yet and the apply can continue.
4. If an API error mentions a quota, limit or eligibility, fix the input (size, region) rather than retrying.
5. Use `TF_LOG=debug` only as a last resort and never paste its output in public: it contains request details.

**Security mistakes**

- A role with `AdministratorAccess` attached to the VM "so it works". Attach only what the instance needs (here, the managed SSM policy).
- IMDSv1 left enabled. The lab sets `http_tokens = "required"`, which forces IMDSv2 and blocks the most common credential-theft path from a vulnerable web app.
- An unencrypted root disk. The lab sets `encrypted = true` (C13-L15 scans for this).

## 10. Best practices

1. **People use SSO; pipelines use OIDC federation.** No long-lived keys anywhere; a short, boring credential lifetime.
2. **Budget and tags before resources.** The budget is a separate state applied first; `default_tags` (or equivalents) on every configuration.
3. **Cheapest design that teaches the point, with the trade-off written down.** In the lab: public subnet, no NAT, no load balancer.
4. **Minimum exposure.** One source address, one port. No SSH; use the provider's session tool.
5. **Plan, save, apply the saved plan.** In pipelines this is mandatory (C13-L16).
6. **Never put secrets in `user_data`.** Fetch them at runtime from a secrets service using the instance role.
7. **Verify cleanup with the provider's CLI**, and do it by tag so a leak is findable.
8. **Pin the provider** (`~> 6.0`) and commit the lock file, so a teammate gets the same behaviour.
9. **Guard the account.** `allowed_account_ids` on the AWS provider turns "wrong profile" into a plan-time error.

## 11. Knowledge check

Answers and explanations are in [`exercises/L11_answers.md`](../exercises/L11_answers.md).

1. (Multiple choice) Which credential approach is best for a person running Terraform on a laptop? (a) an access key in the provider block; (b) an access key in `terraform.tfvars`; (c) an SSO profile with `aws sso login`; (d) the root user's password.
2. (Multiple choice) What makes a subnet "public" on AWS? (a) its name; (b) a route to an internet gateway in its route table; (c) a security group allowing port 80; (d) a public IP on one instance.
3. (Calculation) `cidrsubnet("10.42.0.0/16", 8, 3)` returns what? How many addresses does that subnet hold?
4. (Conceptual) Why is the budget created in a separate configuration, applied first and destroyed last?
5. (Scenario) The plan for a one-line edit of `user_data` shows `aws_instance.web must be replaced`. What do you check, and what are your options?
6. (Scenario) After `terraform destroy` succeeds, the tagging API lists a VPC with the lab's tag. Give two possible explanations and how you tell them apart.
7. (Conceptual) A teammate says "a budget of USD 5 means we cannot spend more than USD 5". Correct them and name two controls that actually limit exposure.
8. (Practical) Write the validation block that rejects `0.0.0.0/0` for a CIDR variable `allowed_cidr`.
9. (Cost) A NAT gateway at USD 0.045 per hour runs for a 30-day month. What is its fixed monthly cost before data charges? A public IPv4 address at USD 0.005 per hour?
10. (Predict) The cloud-init file installs Docker, but `docker ps` shows nothing five minutes after boot. Name three places or commands you check.

## 12. Practical assignment

**Context.** The Brewbase team wants a throwaway cloud test bench for the web front end, reproducible by any engineer, costing nothing when idle.

**Task.** Using the lab files as a starting point, produce a repository folder `bench/` that:

1. Creates the budget in its own configuration with an email notification and a forecast alert.
2. Creates the network and VM in `stack/` with `default_tags` including `project`, `owner` and `purpose`, an `owner` variable with no default, and an `allowed_cidr` variable that rejects `0.0.0.0/0`.
3. Has **no** NAT gateway, Elastic IP resource or inbound port 22 rule.
4. Outputs the URL and the instance ID.
5. Contains a `RUNBOOK.md` with: login steps (SSO), apply order, destroy order, the verification command and its expected empty output, and the monthly cost of the VM's public IPv4 address if it were left running (show the calculation).

**Acceptance criteria (testable).**

- `terraform validate` (or `tofu validate`) succeeds in both directories; `terraform fmt -check` succeeds.
- `grep -rE "access_key|secret_key|AKIA" bench/` returns nothing.
- `grep -rE "aws_nat_gateway|aws_eip|from_port *= *22" bench/stack` returns nothing.
- A reviewer can follow `RUNBOOK.md` and, after destroy, get an empty tag listing.
- The runbook's cost line equals 0.005 x 24 x 30 = USD 3.60 per month per address (and states that the rate was checked on the current pricing page).

Hints and a reference solution are in `exercises/L11_hints.md` and `exercises/L11_solution.md`.

## 13. Lesson summary

- Authenticate with short-lived credentials: SSO for people, OIDC for pipelines; never put keys in code.
- Create the budget alert before the resources, in its own state, and destroy it last. A budget alerts; it does not cap.
- A public subnet is one whose route table points at an internet gateway; `cidrsubnet` computes non-overlapping slices.
- Expose the minimum: one source `/32`, one port, no SSH; use Session Manager (or Bastion/IAP) for shells.
- cloud-init configures a VM at first boot, but changing it usually replaces the instance and it must never carry secrets.
- NAT gateways, public IPv4 addresses, load balancers and oversized VMs bill by the hour; free plans are credit-limited and depend on account age.
- Tag everything with `default_tags`, then verify cleanup by tag with the provider's own CLI.

## 14. Further learning

Optional, and the lesson does not depend on them.

- Terraform documentation (`terraform_docs`): the AWS provider docs live in the Terraform Registry; read the `aws_vpc`, `aws_instance` and `aws_budgets_budget` pages.
- OpenTofu documentation (`opentofu_docs`): confirms that the same configuration runs on OpenTofu.
- Terraform best practices (`terraform_best_practices`): naming and tagging conventions.
- Terraform tutorials (`terraform_tutorials`): HashiCorp's AWS getting-started track, for comparison with this lab.
- The AWS Free Tier page and the VPC pricing page: check them for current numbers before every cloud lab.
