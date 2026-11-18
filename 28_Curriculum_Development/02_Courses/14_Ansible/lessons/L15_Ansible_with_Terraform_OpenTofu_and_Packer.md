---
id: C14-L15
title: "Ansible with Terraform, OpenTofu and Packer"
course: C14
module: C14-M5
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

# Ansible with Terraform, OpenTofu and Packer

## 1. Lesson introduction

Terraform and OpenTofu create infrastructure. Ansible configures it. These tools have different strengths and knowing where one ends and the other begins prevents overlap, conflict, and "who owns this?" arguments at 2 AM.

This lesson covers the three handoff patterns (output-to-inventory, cloud inventory plugin with tags, and Packer image baking), the `wait_for_connection` idiom that handles SSH not-yet-ready, and the common handoff failures that occur in real pipelines.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write dynamic inventories with plugins | C14-L11 |
| Understand Terraform/OpenTofu basics | C13-L09 |

## 3. Learning objectives

After this lesson you will be able to:

- Divide responsibilities between provisioning, image baking, and configuration
- Hand off from provisioning to configuration with generated or plugin-based inventories
- Use Ansible as a Packer provisioner to bake images
- Diagnose handoff failures: empty inventory, SSH not ready, stale outputs

## 4. Conceptual explanation

### Division of responsibilities

| Tool | Responsibility | Does NOT do |
|---|---|---|
| Terraform / OpenTofu | Provision VMs, networks, DNS, cloud resources | Software configuration, file deployment |
| Packer | Build machine images with software pre-installed | Manage running infrastructure |
| Ansible | Configure running systems, deploy software | Provision infrastructure |

### Three handoff patterns

**Pattern 1: terraform output to inventory**

```bash
# After terraform apply:
terraform output -json > /tmp/tf_outputs.json
# Then use a script to convert to Ansible inventory
ansible-playbook site.yml -i /tmp/inventory.yml
```

**Pattern 2: cloud.terraform inventory plugin**

```yaml
# inventory/terraform.terraform.tfstate.yml
plugin: cloud.terraform.terraform_provider
project_path: ../terraform/
```

This reads Terraform state directly and groups hosts from resources.

**Pattern 3: cloud inventory plugins with tags**

```yaml
# inventory/aws.aws_ec2.yml
plugin: aws_ec2
regions: [eu-west-1]
filters:
  tag:project: brewbase
  instance-state-name: running
keyed_groups:
  - key: tags.role
    prefix: role
```

### wait_for_connection

After Terraform creates a VM, SSH may not be ready for 30-60 seconds. `wait_for_connection` polls:

```yaml
- name: Wait for SSH to become available
  ansible.builtin.wait_for_connection:
    timeout: 120
    delay: 10

- name: Gather facts after connection ready
  ansible.builtin.setup:
```

### Packer with Ansible provisioner

```hcl
# image.pkr.hcl
source "amazon-ebs" "brewbase" {
  ami_name  = "brewbase-web-${formatdate("YYYYMMDD", timestamp())}"
  ...
}

build {
  sources = ["source.amazon-ebs.brewbase"]
  
  provisioner "ansible" {
    playbook_file = "../ansible/packer.yml"
    extra_arguments = ["--vault-id", "packer@/run/secrets/vault_pass"]
  }
}
```

### Key terms

| Term | Definition |
|---|---|
| Handoff | The point where provisioning ends and configuration begins |
| `wait_for_connection` | Ansible module that polls until SSH is available |
| `cloud.terraform` | Ansible collection that reads Terraform state as inventory |
| Immutable image | A machine image that is replaced rather than updated in-place |
| Bake | Build an image with software pre-installed (Packer + Ansible provisioner) |
| `local-exec` provisioner | Terraform provisioner that runs a command locally — avoid for Ansible |

### Avoid local-exec

Terraform's `local-exec` provisioner runs `ansible-playbook` after resource creation. This is fragile (Terraform doesn't retry Ansible failures correctly, destroys don't re-run Ansible, state is inconsistent). Use a separate pipeline step or the `cloud.terraform` inventory plugin instead.

## 5. Architecture and working principles

```mermaid
%% C14-D10
graph LR
    TF[OpenTofu / Terraform<br/>provision VMs containers]
    TFSTATE[terraform.tfstate<br/>or outputs]
    INV[Ansible inventory<br/>cloud.terraform plugin]
    WFC[wait_for_connection<br/>SSH ready?]
    ANS[ansible-playbook<br/>configure software]
    PACKER[Packer<br/>build base image]
    BAKED[Baked image<br/>AMI / OVA]
    TF --> TFSTATE
    TFSTATE --> INV
    INV --> WFC
    WFC --> ANS
    PACKER -->|ansible provisioner| ANS
    ANS --> BAKED
    BAKED -->|launch from image| TF
```

## 6. Real-world engineering examples

**Brewbase local pipeline:** An OpenTofu configuration creates three Docker containers with the correct labels. After `tofu apply`, the `cloud.terraform` inventory plugin reads the state, groups containers by their `role` label, and ansible-playbook runs `site.yml`. One command provisions and configures from scratch; a second run reports `changed=0`.

**Golden image:** A Packer build runs a minimal Ansible playbook that installs the monitoring agent, sets security hardening, and installs the .NET runtime. The resulting VM image is used by Terraform to launch new application servers. The boot-time Ansible run only deploys the application code — not the base software.

## 7. Technical demonstration

```hcl
# main.tf (OpenTofu / Terraform)
resource "docker_container" "brewbase" {
  for_each = { web-01 = "web", web-02 = "web", db-01 = "db" }
  name     = each.key
  image    = "lscr.io/linuxserver/openssh-server:latest"
  labels {
    label = "role"
    value = each.value
  }
}

output "containers" {
  value = { for k, v in docker_container.brewbase : k => v.ip_address }
}
```

```yaml
# inventory/brewbase.terraform.tfstate.yml
plugin: cloud.terraform.terraform_provider
project_path: ../terraform/
```

```yaml
# playbooks/post_provision.yml
---
- name: Configure provisioned hosts
  hosts: all
  gather_facts: false
  tasks:
    - name: Wait for SSH
      ansible.builtin.wait_for_connection:
        timeout: 120
        delay: 5

    - name: Gather facts
      ansible.builtin.setup:

- name: Configure web hosts
  hosts: role_web
  import_playbook: web.yml
```

```bash
# Full pipeline
tofu apply -auto-approve
ansible-playbook -i inventory/ playbooks/post_provision.yml
# Second run
ansible-playbook -i inventory/ playbooks/post_provision.yml   # changed=0
```

## 8. Hands-on lab

**Lab C14-LAB15:** Break the handoff — provisioned but never configured.

See `labs/LAB15_Break_the_handoff/README.md`.

**Goal:** Fix a pipeline where the inventory is empty after an output rename, the playbook runs before SSH is ready, and a destroyed host remains in a stale inventory file.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Stale terraform.tfstate | Hosts from previous run still in inventory | Re-run `tofu apply` or delete destroyed resources from state |
| SSH not ready | `UNREACHABLE` on first run | Add `wait_for_connection` task before first real task |
| Inventory plugin `project_path` wrong | Empty inventory | Verify path relative to inventory file |
| Output renamed in Terraform | Inventory shows old hosts | Update the inventory plugin's resource filter |
| `local-exec` for Ansible | State corruption | Use a pipeline step or cloud.terraform plugin instead |

## 10. Best practices

- Separate provisioning and configuration into distinct pipeline stages
- Never use `local-exec` to call ansible-playbook from Terraform
- Use `wait_for_connection` as the first task in any post-provision play
- Run `ansible-playbook --check` after provisioning to preview changes before applying
- Document the handoff boundary: what Terraform owns vs what Ansible owns

## 11. Knowledge check

1. What is the division of responsibility between Terraform/OpenTofu and Ansible?
2. What does `wait_for_connection` do?
3. What inventory plugin reads Terraform state directly?
4. Why should you avoid Terraform's `local-exec` provisioner for running Ansible?
5. What is the Packer + Ansible pattern and when would you use it?
6. What handoff pattern uses `terraform output -json` to generate inventory?
7. What happens if you run the ansible-playbook before `wait_for_connection` succeeds?
8. What is the difference between a baked image and a boot-time configured server?

## 12. Practical assignment

1. Write an OpenTofu configuration that creates two SSH-enabled Docker containers.
2. Write a `cloud.terraform` inventory plugin file that reads the Terraform state.
3. Write a `post_provision.yml` playbook with `wait_for_connection` as the first task.
4. Run `tofu apply` followed by `ansible-playbook` and confirm both containers are configured.
5. Run `tofu destroy` and re-apply; confirm the pipeline works from scratch.

## 13. Lesson summary

Terraform/OpenTofu provisions infrastructure; Ansible configures it. The handoff is clean when you use the `cloud.terraform` inventory plugin (reads state directly) or cloud inventory plugins with resource tags. `wait_for_connection` handles the period between resource creation and SSH availability. Packer uses Ansible as a provisioner to bake images with software pre-installed. Avoid Terraform's `local-exec` provisioner for Ansible because it creates state management problems.

## 14. Further learning

- cloud.terraform collection documentation
- Packer docs: "Ansible provisioner"
- C13: Terraform and IaC — provisioning side of the handoff
