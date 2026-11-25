---
id: C24-L21
title: "Infrastructure automation for hybrid estates"
course: C24
module: C24-M7
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Managing a hybrid estate of physical servers, Hyper-V VMs, Proxmox containers, and cloud instances through ad hoc scripts and manual configuration does not scale. This lesson replaces the ad hoc approach with source-of-truth-driven provisioning: a YAML inventory defines the desired state; Ansible + Terraform read that state and converge the estate toward it; golden images baked with Packer or cloud-init templates ensure every new server starts from a known baseline.

## 2. Prerequisites

- C24-L02: Designing and building the lab estate
- C24-L19: Fleet hardening with CIS benchmarks
- C24-L20: Patch management at scale

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a source-of-truth YAML inventory that drives both Ansible and Terraform
2. Build a golden image for Linux using Packer or a cloud-init template
3. Write an Ansible playbook that provisions a new VM end-to-end from the YAML inventory
4. Identify the difference between imperative provisioning (manual scripts) and declarative infrastructure-as-code

## 4. Conceptual explanation

### The source-of-truth inventory

The source-of-truth inventory is a machine-readable definition of every server in the estate: its hostname, role, hardware, network, and configuration. All provisioning tools read from it; no server exists that is not in the inventory.

```yaml
# estate/inventory.yaml
servers:
  - hostname: brew-orders01
    fqdn: brew-orders01.brewbase.local
    role: orders-api
    site: dc1
    hypervisor: brew-hvhost01
    cpu: 4
    ram_gb: 8
    disk_gb: 60
    os: rocky9
    ip: 10.0.1.40
    gateway: 10.0.1.1
    dns: [10.0.1.10, 10.0.100.10]
    vlan: 20
    tags: [production, database-client, ring3]
    backup:
      type: restic
      frequency: daily
      retention_days: 30
    monitoring:
      enabled: true
      checks: [http_health, process_orders_api, postgres_connection]

  - hostname: brew-web01
    fqdn: brew-web01.brewbase.local
    role: web-frontend
    site: dc1
    hypervisor: brew-hvhost01
    cpu: 2
    ram_gb: 4
    disk_gb: 40
    os: windows2025
    ip: 10.0.1.30
    gateway: 10.0.1.1
    dns: [10.0.1.10, 10.0.100.10]
    vlan: 20
    tags: [production, iis, ring3]
```

This YAML is the **single source of truth**. When a server needs to change (more RAM, different role), the engineer updates the YAML, commits to git, and the pipeline applies the change.

### Golden images

A golden image is a pre-built OS image that includes:
- The base OS, fully patched
- Core packages (agent tools, monitoring, logging)
- CIS hardening applied
- SSH keys and cloud-init configured

Every new server starts from the golden image, not a vanilla OS install. This reduces provisioning time (no need to patch from day zero), ensures consistent configuration, and embeds security from day one.

**Packer for Hyper-V / KVM golden images:**

```hcl
# packer/rocky9-base.pkr.hcl

variable "output_dir" {
  default = "C:/Templates"
}

source "hyperv-iso" "rocky9" {
  iso_url          = "https://download.rockylinux.org/pub/rocky/9/isos/x86_64/Rocky-9.4-x86_64-minimal.iso"
  iso_checksum     = "sha256:xxxxxxxx"  # from Rocky download page
  vm_name          = "rocky9-base"
  output_directory = "${var.output_dir}/rocky9-base"
  cpus             = 2
  memory           = 2048
  disk_size        = 20480
  switch_name      = "Lab-Internal"
  headless         = true
  boot_command = [
    "<tab> inst.ks=http://{{ .HTTPIP }}:{{ .HTTPPort }}/ks.cfg<enter>"
  ]
  http_directory = "packer/http"
  communicator   = "ssh"
  ssh_username   = "packer"
  ssh_password   = "packer"
  shutdown_command = "sudo systemctl poweroff"
}

build {
  sources = ["source.hyperv-iso.rocky9"]

  provisioner "shell" {
    scripts = [
      "packer/scripts/01-update.sh",
      "packer/scripts/02-cis-hardening.sh",
      "packer/scripts/03-install-agents.sh",
      "packer/scripts/04-cloud-init.sh",
      "packer/scripts/05-cleanup.sh"
    ]
  }
}
```

```bash
# packer/scripts/01-update.sh
#!/usr/bin/env bash
set -euo pipefail
dnf update -y
dnf install -y cloud-init cloud-utils-growpart rsync curl git vim

# packer/scripts/02-cis-hardening.sh
#!/usr/bin/env bash
# Apply Level 1 CIS controls (abbreviated)
sed -i 's/#PermitRootLogin yes/PermitRootLogin no/' /etc/ssh/sshd_config
echo "install cramfs /bin/false" >> /etc/modprobe.d/cis.conf

# packer/scripts/05-cleanup.sh
#!/usr/bin/env bash
# Clean up for golden image
cloud-init clean --logs
rm -rf /var/log/* /tmp/* /var/tmp/*
truncate -s 0 /etc/machine-id
```

**Cloud-init template for Hyper-V provisioning (from L02 extended):**

```yaml
# templates/rocky9/user-data
#cloud-config
hostname: __HOSTNAME__
fqdn: __FQDN__

users:
  - name: brewadmin
    sudo: ALL=(ALL) NOPASSWD:ALL
    ssh_authorized_keys:
      - ssh-ed25519 AAAAC3Nza... brewbase-infra-key

packages:
  - qemu-guest-agent
  - prometheus-node-exporter

runcmd:
  - systemctl enable --now qemu-guest-agent
  - systemctl enable --now prometheus-node-exporter
  - hostnamectl set-hostname __FQDN__
  - realm join -U svc-domjoin@BREWBASE.LOCAL brewbase.local --one-time-password __OTP__
```

### Ansible inventory from YAML

Ansible can read a custom inventory plugin or a script that parses `inventory.yaml`:

```python
#!/usr/bin/env python3
# inventory/dynamic_inventory.py — Ansible dynamic inventory from estate/inventory.yaml
import yaml, json, sys

with open("estate/inventory.yaml") as f:
    estate = yaml.safe_load(f)

inventory = {
    "_meta": {"hostvars": {}},
    "all": {"children": ["brewbase"]},
    "brewbase": {"children": []}
}

groups = {}
for server in estate.get("servers", []):
    host = server["fqdn"]
    # Add to role group
    role_group = f"role_{server['role'].replace('-','_')}"
    groups.setdefault(role_group, {"hosts": []})["hosts"].append(host)
    # Add to ring group
    for tag in server.get("tags", []):
        if tag.startswith("ring"):
            groups.setdefault(tag, {"hosts": []})["hosts"].append(host)
    # Host variables
    inventory["_meta"]["hostvars"][host] = {
        "ansible_host": server["ip"],
        "brewbase_role": server["role"],
        "brewbase_site": server["site"],
        "brewbase_cpu": server["cpu"],
        "brewbase_ram_gb": server["ram_gb"],
    }

for group_name, group_data in groups.items():
    inventory[group_name] = group_data
    if group_name not in inventory["brewbase"]["children"]:
        inventory["brewbase"]["children"].append(group_name)

print(json.dumps(inventory, indent=2))
```

```bash
# Use dynamic inventory
ansible -i inventory/dynamic_inventory.py ring3 -m ping
```

### End-to-end provisioning playbook

```yaml
---
# provision-vm.yml — read from inventory.yaml, provision on Hyper-V
- name: Provision new VM from source-of-truth inventory
  hosts: localhost
  gather_facts: false

  vars_prompt:
    - name: target_hostname
      prompt: "Hostname to provision (from inventory.yaml)"
      private: false

  tasks:
    - name: Load inventory
      include_vars:
        file: estate/inventory.yaml
        name: estate

    - name: Find server definition
      set_fact:
        server: "{{ estate.servers | selectattr('hostname', 'equalto', target_hostname) | first }}"

    - name: Create VM on Hyper-V host
      community.windows.win_hyperv:
        name: "{{ server.hostname }}"
        generation: 2
        state: present
        memory: "{{ server.ram_gb * 1024 }}"
        processors: "{{ server.cpu }}"
        switch: "Lab-Servers"
      delegate_to: "{{ server.hypervisor }}"

    - name: Generate cloud-init user-data
      template:
        src: templates/rocky9/user-data.j2
        dest: "/tmp/{{ server.hostname }}-user-data"
      vars:
        hostname: "{{ server.hostname }}"
        fqdn: "{{ server.fqdn }}"
        ip: "{{ server.ip }}"
        gateway: "{{ server.gateway }}"

    - name: Register new host in DNS
      community.windows.win_dns_record:
        name: "{{ server.hostname }}"
        type: A
        value: "{{ server.ip }}"
        zone: brewbase.local
      delegate_to: brew-dc01

    - name: Add to Ansible inventory (dynamic; just documents the addition)
      debug:
        msg: "New server {{ server.fqdn }} at {{ server.ip }} is ready for first configuration"
```

### Infrastructure as code principles

**Idempotency:** Running the provisioning playbook twice must not create duplicate servers or fail. Use `state: present` checks (the Hyper-V module above) rather than `New-VM` unconditionally.

**Declarative vs imperative:**
- **Imperative:** "Create this VM with these settings" — a script you run once; re-running creates duplicates
- **Declarative:** "This VM should exist with these settings" — a playbook you run repeatedly; it converges the actual state to the desired state

**Drift detection:** Scheduled Ansible runs with `--check` detect drift (differences between desired state in YAML and actual state) without making changes. Alert on drift.

```bash
# Daily drift detection run (--check mode; no changes)
ansible-playbook provision-vm.yml --check --diff -e target_hostname=brew-orders01
# Outputs what would change; non-zero exit code if drift detected
```

## 5. Architecture and working principles

```mermaid
graph TD
    YAML["estate/inventory.yaml\n(source of truth)\nGit repository"]
    PACKER["Packer build\n(golden image)"]
    ANSIBLE["Ansible\nprovision-vm.yml"]
    DRIFT["Drift detection\n(--check mode, nightly)"]
    HV["Hyper-V host\n(actual VMs)"]

    YAML --> ANSIBLE
    PACKER --> HV
    ANSIBLE --> HV
    YAML --> DRIFT
    DRIFT -->|"drift found"| ANSIBLE
    HV -.->|"actual state"| DRIFT

    style YAML fill:#1565c0,color:#fff
    style DRIFT fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The server that existed only in the engineer's head:** A team decommissioned a server but forgot to remove it from DNS and firewall rules. 6 months later, a new server was assigned the same IP, causing an IP conflict that took 4 hours to diagnose. Fix: when a server is decommissioned, delete it from `inventory.yaml`, commit to git, and run the provisioning pipeline — which removes the DNS record, firewall rules, and monitoring configuration automatically.

**The golden image that drifted:** A team built a golden image in January and used it for provisioning all year. By December, new servers were 11 months behind on patches and CIS controls had drifted because the golden image was never rebuilt. Fix: rebuild the golden image monthly (automated Packer build triggered by a CI/CD schedule); version-tag each image; deprecate images older than 90 days.

**The Ansible playbook that provisioned 40 servers twice:** An engineer ran a provisioning playbook against the wrong target group. The playbook used `New-VM` without checking for existence first. 40 duplicate VMs were created, all with the same IP, causing a network conflict. Fix: use idempotent resource creation (`state: present`); add a confirmation step (`pause: seconds=30, prompt="About to provision 40 servers, Ctrl+C to cancel"`) before the main task.

## 7. Technical demonstration

```bash
# Parse estate/inventory.yaml and show summary
python3 -c "
import yaml
with open('estate/inventory.yaml') as f:
    estate = yaml.safe_load(f)
servers = estate.get('servers', [])
print(f'Total servers: {len(servers)}')
from collections import Counter
roles = Counter(s['role'] for s in servers)
sites = Counter(s['site'] for s in servers)
print('By role:', dict(roles))
print('By site:', dict(sites))
"

# Generate Ansible inventory from YAML
python3 inventory/dynamic_inventory.py | python3 -m json.tool | head -40

# Check drift (dry run)
ansible-playbook provision-vm.yml --check --diff -e target_hostname=brew-orders01
```

## 8. Hands-on lab

**Lab C24-LAB21: Source-of-truth provisioning**

Add a new server definition (`brew-orders02`, 4 vCPU, 8 GB RAM, Rocky Linux, 10.0.1.41) to `estate/inventory.yaml`. Run the dynamic inventory script and verify the new server appears in the `ring3` and `role_orders_api` groups. Run the provision-vm.yml playbook (against Hyper-V in the lab) to create the VM. After provisioning, verify DNS resolution and SSH access.

**Success criteria:**
- `estate/inventory.yaml` contains the new server definition
- `python3 inventory/dynamic_inventory.py` output includes `brew-orders02.brewbase.local` in `ring3`
- Hyper-V Manager on `brew-hvhost01` shows the VM `brew-orders02` created
- `ssh brewadmin@brew-orders02.brewbase.local` connects and shows `hostname brew-orders02`

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Non-idempotent provisioning scripts | Re-running creates duplicates or fails with "already exists" | Use `state: present` for all resource creation; test by running playbook twice |
| Inventory YAML not committed to git | No audit trail; engineers make undocumented changes | Enforce git-based changes; protect `main` branch; require PR review for inventory changes |
| Golden image never rebuilt | New servers provisioned with outdated image (months behind on patches) | Rebuild golden image monthly in CI/CD; version-tag images; deprecate after 90 days |
| Dynamic inventory returns stale data | Ansible runs against servers that no longer exist | Ensure dynamic inventory reads from the live source; add a validation step that cross-checks inventory against actual Hyper-V VMs |

## 10. Best practices

1. **Treat inventory.yaml as the master record** — if a server is not in the inventory, it should not exist; decommissioning means deleting from inventory, not just shutting down the VM.
2. **Rebuild golden images on a schedule** — a golden image that is not rebuilt becomes a liability; automate the Packer build on a monthly CI/CD schedule.
3. **Version-control everything** — inventory YAML, Packer templates, Ansible playbooks, cloud-init templates — in git with branch protection and PR reviews.
4. **Run provisioning pipelines in check mode on a schedule** — daily drift detection without making changes catches configuration drift before it accumulates.
5. **Parametrise, do not hardcode** — use variables for site, ring, role, and hypervisor; hardcoded server names in playbooks mean manual updates for every change.

## 11. Knowledge check

1. A source-of-truth inventory YAML is preferable to maintaining server lists in multiple places because:
   a) YAML is faster to parse than other formats
   b) Multiple lists (Ansible inventory, DNS records, monitoring, firewall rules, backup jobs) drift apart over time; a server decommissioned in the monitoring tool but still active in the firewall creates security exposure; a single source of truth means changes in the YAML propagate to all dependent systems through automation, so the actual state of the estate converges to the documented state
   c) YAML is the only format Ansible supports
   d) Multiple lists cannot be version-controlled

2. A golden image differs from a vanilla OS installation in that:
   a) A golden image is smaller in size
   b) A golden image is a pre-built OS image that includes patches, core packages, security hardening (CIS controls), and agent configuration applied at build time; starting from a golden image means every new server begins in a known, secure, up-to-date state without requiring a lengthy bootstrap phase; a vanilla installation starts with default settings and requires all of these steps to be applied by configuration management on first boot, which takes longer and may fail or drift
   c) A golden image cannot be customised after provisioning
   d) A vanilla OS installation includes more packages than a golden image

3. Idempotency in an Ansible provisioning playbook means:
   a) The playbook runs faster on the second execution
   b) Running the playbook multiple times produces the same end state as running it once; a task that creates a VM with `state: present` checks whether the VM already exists and skips creation if it does; a task using `New-VM` without existence checking creates a duplicate VM on each run; idempotency is essential for provisioning automation because pipelines may re-run on retry, cron schedule, or drift correction without human intervention
   c) The playbook cannot make destructive changes
   d) The playbook requires manual confirmation before each task

4. Packer builds a golden image by:
   a) Downloading the latest OS patches directly into a running VM
   b) Booting a VM from an ISO or cloud image in a supported hypervisor (Hyper-V, VMware, QEMU/KVM, cloud), running provisioner scripts (shell, Ansible, Chef) that install packages, apply hardening, and install agents, then shutting down the VM and exporting the resulting disk image; the exported image is the golden image, versioned and stored in a template library; Packer automates what would otherwise be a manual image bake process and makes it repeatable and version-controlled
   c) Cloning an existing production VM and removing sensitive data
   d) Capturing a snapshot of a manually configured server

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Python script that reads `estate/inventory.yaml` and validates it against a JSON Schema: required fields (`hostname`, `fqdn`, `role`, `site`, `ip`, `cpu`, `ram_gb`, `os`), valid IP address format, CPU between 1 and 128, RAM between 1 and 1024, OS in an allowed list (`rocky9`, `ubuntu2404`, `windows2025`). The script should exit non-zero with descriptive errors if validation fails. Add this script as a CI/CD gate that runs on every pull request that modifies `inventory.yaml`.
2. Research Terraform's `external` data source as a way to read the `estate/inventory.yaml` file and create Hyper-V or Proxmox VMs declaratively. Compare this approach (Terraform managing VM lifecycle) versus pure Ansible (Ansible managing VM lifecycle). What are the trade-offs for Brewbase: state management (Terraform state file vs Ansible idempotency), drift detection (Terraform plan vs Ansible check mode), and operations (terraform destroy vs ansible remove task)?
3. Design a golden image lifecycle policy for Brewbase: define the build schedule (how often), version naming convention, deprecation timeline (how old before it cannot be used for new VMs), security scan gate (what must pass before an image is published), and storage location (Hyper-V template, Proxmox storage). Write the policy as a Markdown document that could be published as an internal engineering standard.

## 13. Lesson summary

Source-of-truth-driven provisioning treats a YAML inventory as the master record of the estate; Ansible reads it to provision VMs, register DNS, configure monitoring, and enforce backup jobs — all from a single consistent definition. Golden images baked with Packer provide a patched, hardened starting point for every new server, eliminating bootstrap drift. Idempotent Ansible playbooks converge actual state to desired state and can be run repeatedly for drift correction. Daily `--check` mode runs detect drift without making changes. Version control, branch protection, and PR reviews on the inventory YAML create an audit trail for every change to the estate.

## 14. Further learning

- [Ansible dynamic inventory](https://docs.ansible.com/ansible/latest/dev_guide/developing_inventory.html)
- [Packer documentation](https://developer.hashicorp.com/packer/docs)
- [cloud-init documentation](https://cloudinit.readthedocs.io/)
- [Terraform Proxmox provider](https://registry.terraform.io/providers/Telmate/proxmox/latest/docs)
