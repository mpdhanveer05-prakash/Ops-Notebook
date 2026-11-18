# LAB15 — Break the handoff: provisioned but never configured

## Goal

OpenTofu creates SSH-enabled Brewbase host containers. The provided pipeline script fails: inventory is empty after an output rename, the playbook runs before SSH is ready, and a destroyed host remains in a stale inventory file. Fix the handoff and document the division of responsibilities.

## Prerequisites

- OpenTofu installed
- Docker or Podman running
- cloud.terraform collection installed
- LAB11 experience with dynamic inventories

## Parts

### Part 1 — Set up the OpenTofu configuration

Create `terraform/main.tf`:
```hcl
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {}

resource "docker_container" "brewbase" {
  for_each = {
    "web-01" = "web"
    "web-02" = "web"
    "db-01"  = "db"
  }
  name  = each.key
  image = "lscr.io/linuxserver/openssh-server:latest"
  env = [
    "PUID=1000",
    "PGID=1000",
    "USER_PASSWORD=ansible123",
    "PUBLIC_KEY_FILE=/dev/null"
  ]
  labels {
    label = "role"
    value = each.value
  }
}

# BROKEN: output name changed from "hosts" to "container_ips"
output "container_ips" {
  value = { for k, v in docker_container.brewbase : k => v.ip_address }
}
```

### Part 2 — The broken pipeline script

```bash
# pipeline.sh (broken)
#!/usr/bin/env bash
tofu apply -auto-approve

# FAULT 1: reads old output name "hosts" (now renamed to "container_ips")
tofu output -json hosts > /tmp/inventory.json 2>/dev/null || echo "{}" > /tmp/inventory.json

# FAULT 2: no wait for SSH - runs playbook immediately
ansible-playbook -i inventory/ site.yml

# FAULT 3: stale static inventory from previous run still present
# (hosts that no longer exist remain in hosts.yml)
```

### Part 3 — Diagnose the faults

```bash
bash pipeline.sh 2>&1 | tee /tmp/pipeline_failure.log
```

For each failure, identify:
- What went wrong
- What evidence in the log led you to the conclusion
- What the fix is

### Part 4 — Fix the handoff

**Fix 1:** Update the inventory plugin to use the correct output name or update the Terraform output name.

**Fix 2:** Add `wait_for_connection` to the playbook.

**Fix 3:** Remove stale static inventory or use dynamic-only inventory.

Write `inventory/brewbase.terraform.tfstate.yml`:
```yaml
plugin: cloud.terraform.terraform_provider
project_path: ../terraform/
```

Write corrected `playbooks/post_provision.yml`:
```yaml
---
- name: Wait for and configure provisioned hosts
  hosts: all
  gather_facts: false
  tasks:
    - name: Wait for SSH
      ansible.builtin.wait_for_connection:
        timeout: 60
        delay: 5

    - name: Gather facts
      ansible.builtin.setup:

    - name: Configure base
      ansible.builtin.copy:
        content: "Managed by Ansible\n"
        dest: /etc/brewbase-managed
```

### Part 5 — Validate end-to-end

```bash
tofu destroy -auto-approve
tofu apply -auto-approve
ansible-playbook -i inventory/ playbooks/post_provision.yml
# Confirm all hosts configured

# Second run
ansible-playbook -i inventory/ playbooks/post_provision.yml   # changed=0
```

## Validation

- All three containers appear in inventory after `tofu apply`
- Playbook succeeds on first run after SSH becomes available
- No stale hosts in inventory after `tofu destroy`
- Second run reports `changed=0`

## Cleanup

```bash
tofu destroy -auto-approve
```

## Review checklist

- [ ] Fault 1 identified (output name mismatch) and fixed
- [ ] Fault 2 identified (no wait_for_connection) and fixed
- [ ] Fault 3 identified (stale inventory) and fixed
- [ ] End-to-end pipeline works from scratch
- [ ] Division of responsibilities documented (1 paragraph)
