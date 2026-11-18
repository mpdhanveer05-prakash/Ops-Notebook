---
id: C14-L01
title: "Configuration drift and how configuration management fixes it"
course: C14
module: C14-M1
lesson_number: 1
status: draft
validated_on: null
level: beginner
type: mixed
estimated_minutes: 105
---

# Configuration drift and how configuration management fixes it

## 1. Lesson introduction

Log in to a server that has been running for eighteen months without configuration management and you will likely find packages updated by hand, a firewall rule added "just for a quick test" that never got removed, and a sudoers line that nobody remembers adding. This accumulated difference between what a server is and what it is supposed to be is called **configuration drift**. It is invisible until something breaks.

Brewbase's three-server staging environment illustrates the problem. After six months of ad-hoc changes, the web server had a different NGINX version than production, the orders-api host had a debug flag left enabled, and the inventory-api host had a manually installed library that was never documented. When a production incident needed staging to reproduce, the environments behaved differently. No one could explain why.

Configuration management solves this by declaring what a server must look like and enforcing that declaration on every run. This lesson explains configuration drift, the two main configuration management models, and how Ansible implements the desired-state approach. It also guides you through building the three-VM lab estate used throughout the rest of the course.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Log in to a Linux server with an SSH key and use sudo | C02-L19 |
| Install packages and manage systemd services on Ubuntu and Rocky Linux | C02-L11 |
| Read and write YAML without indentation errors | C06-L14 |
| Explain what a hypervisor does and create a VM | C02-L02 |

## 3. Learning objectives

After this lesson you will be able to:

- Explain configuration drift and name three ways it harms a production environment
- Describe desired-state convergence and idempotence and demonstrate the difference with a re-run script
- Describe Ansible's architecture: control node, managed nodes, inventory, modules, plugins, SSH transport, and the Python requirement on targets
- Build a three-VM lab estate (two Ubuntu 24.04, one Rocky Linux 9) with SSH key access from the control node

## 4. Conceptual explanation

### Configuration drift

Drift happens through any manual change that is not tracked and replayed: an engineer fixes a bug at 2 AM and forgets to update the runbook; a security team member hardens one server but not the others; a package auto-update changes a library version on one host. Over time the servers in a group diverge silently.

Three consequences appear regularly in incident reports:

1. **Unreproducible bugs.** Staging and production behave differently, so test results cannot be trusted.
2. **Cascading failures.** A change that worked on one server breaks another whose state was different.
3. **Audit failures.** Compliance tools find unexpected software or settings that nobody can explain.

### Desired-state convergence

A configuration management tool lets you declare the desired state of a system: "NGINX 1.26 must be installed, the firewall must allow port 443, and this user must exist." On every run the tool measures the actual state, compares it to the desired state, and applies only the changes needed to close the gap. If the state is already correct, nothing changes. This is **convergence**.

**Idempotence** means that running the same operation twice produces the same result as running it once. A shell script that runs `useradd brewbase` is not idempotent — it fails on the second run because the user already exists. A configuration management task that ensures the user exists is idempotent because it checks first.

### Push vs pull models

| Model | How it works | Examples |
|---|---|---|
| Push (agentless) | Control node SSHes to managed nodes and applies changes | Ansible |
| Pull (agent-based) | Agent on each node checks in to a server and pulls its catalog | Puppet, Chef |

Ansible uses the push model. There is no agent to install, no port to open beyond SSH, and no server to maintain.

### Key terms

| Term | Definition |
|---|---|
| Control node | The machine where you run Ansible (your workstation or a CI runner) |
| Managed node | A server that Ansible configures; must have Python 3 for most modules |
| Inventory | A list of managed nodes, organized into groups |
| Module | A unit of work (install a package, write a file, restart a service) |
| Plugin | Extends Ansible's core (inventory plugins, callback plugins, connection plugins) |
| Collection | A bundle of modules, plugins and roles distributed through Ansible Galaxy |
| SSH transport | Ansible connects to Linux nodes over SSH using the control node's key |
| WinRM transport | Ansible connects to Windows nodes over WinRM (HTTPS port 5986) |

### Where Ansible fits

Ansible configures what already exists. Terraform and OpenTofu provision the infrastructure (VMs, networks, load balancers). Packer bakes machine images. Ansible then configures the running system. The handoff between provisioning and configuration is covered in L15.

## 5. Architecture and working principles

```mermaid
%% C14-D01
graph TD
    CN[Control Node<br/>ansible-core + collections]
    I[Inventory<br/>hosts.yml]
    M1[web-01<br/>Ubuntu 24.04]
    M2[web-02<br/>Ubuntu 24.04]
    M3[db-01<br/>Rocky Linux 9]
    CN -->|reads| I
    CN -->|SSH + Python modules| M1
    CN -->|SSH + Python modules| M2
    CN -->|SSH + Python modules| M3
    I -.->|group: web| M1
    I -.->|group: web| M2
    I -.->|group: db| M3
```

Ansible copies a small Python module to each managed node over SSH, executes it, collects the JSON result, and removes the module. No persistent agent runs on the managed node.

## 6. Real-world engineering examples

**Brewbase staging drift:** After six months without configuration management, `ansible-playbook --check` against the staging servers reported 47 tasks that would change. NGINX version, firewall rules, missing users, and incorrect file permissions were all out of sync with the production playbook. Running the playbook brought staging into alignment in four minutes.

**Friday emergency fix:** An on-call engineer fixed a port conflict on the orders-api host by changing the systemd unit file by hand. The next Ansible run detected the change and reverted it because the playbook defined the correct port. The engineer was surprised but then updated the playbook, committed it, and re-ran. The incident became a code change instead of an undocumented manual action.

## 7. Technical demonstration

### Demonstrating non-idempotence

```bash
#!/usr/bin/env bash
# add_motd.sh — not idempotent
useradd brewbase
echo "Brewbase server - managed by $(hostname)" >> /etc/motd
systemctl restart nginx
```

Run once: succeeds. Run twice: `useradd` fails because the user exists, `/etc/motd` now has the line twice, NGINX restarts unnecessarily.

### Ansible equivalent (idempotent)

```yaml
# site.yml
- name: Configure Brewbase base settings
  hosts: all
  become: true
  tasks:
    - name: Ensure brewbase user exists
      ansible.builtin.user:
        name: brewbase
        state: present

    - name: Set message of the day
      ansible.builtin.copy:
        dest: /etc/motd
        content: "Brewbase server - managed by Ansible\n"
        mode: "0644"

    - name: Ensure nginx is running
      ansible.builtin.service:
        name: nginx
        state: started
        enabled: true
```

Run once: creates user, writes file, starts NGINX. Run twice: reports `ok` for every task — nothing changes because the state already matches.

### Verifying idempotence

```bash
ansible-playbook site.yml
# Second run — expect changed=0
ansible-playbook site.yml
# PLAY RECAP: web-01: ok=3 changed=0 unreachable=0 failed=0
```

## 8. Hands-on lab

**Lab C14-LAB01:** Build the lab estate and compare script vs desired state.

See `labs/LAB01_Build_the_lab_estate/README.md` for the full lab guide.

**Goal:** Create two Ubuntu 24.04 VMs and one Rocky Linux 9 VM with cloud-init SSH keys, verify passwordless SSH from the control node, and demonstrate the idempotence difference between a Bash script and an Ansible task.

**Validation:** SSH works to all three hosts without passwords and the script's second run shows side effects that the Ansible run does not.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Confusing `changed` with `failed` | Task shows yellow but run succeeds | Understand that `changed` means Ansible made a change — this is expected on first run |
| SSH key not in `authorized_keys` | `UNREACHABLE` on first ping | Copy the control node's public key with `ssh-copy-id` |
| Python not installed on target | `MODULE FAILURE` | Install `python3` on the managed node before running Ansible |
| Running Ansible as root on control node | Works but bad practice | Create a dedicated user; use `become: true` only on tasks that need it |

## 10. Best practices

- Commit your inventory and playbooks to version control from day one
- Run with `--check --diff` before applying to production
- Test idempotence: a second run with `changed=0` is the acceptance test
- Name every task with a description that reads as a present-tense statement of what will be true when the task succeeds
- Keep the control node's SSH known_hosts up to date — disable host key checking only in isolated lab environments

## 11. Knowledge check

1. What is configuration drift and what causes it?
2. What does idempotence mean for a configuration management task?
3. Name the two transport protocols Ansible uses to reach managed nodes.
4. What is the difference between a module and a plugin in Ansible?
5. Why does Ansible require Python on the managed node?
6. What is the difference between the push model and the pull model?
7. A shell script creates a user with `useradd`. Why is this not idempotent?
8. What command would you run to preview what an Ansible playbook would change without actually changing anything?

## 12. Practical assignment

1. Create a three-VM estate using Multipass, VirtualBox, or Hyper-V: `web-01` (Ubuntu 24.04), `web-02` (Ubuntu 24.04), `db-01` (Rocky Linux 9).
2. Configure SSH key-based access from your control node to all three VMs.
3. Write a Bash script that adds a user, writes an MOTD, and installs a package. Run it twice and document the second-run errors.
4. Write an equivalent Ansible playbook with three tasks. Run it twice and show the second run reports `changed=0`.
5. Write one paragraph explaining what changed between run 1 and run 2 for each approach and why.

## 13. Lesson summary

Configuration drift is the silent accumulation of differences between what a server should be and what it actually is. Configuration management fixes this by declaring desired state and enforcing it on every run. Ansible implements the push model: a control node connects to managed nodes over SSH, runs Python modules, and reports results. The key properties — idempotence and convergence — mean that running a playbook twice produces the same result as running it once, and that repeated runs move the system closer to the declared state without causing harm. You built the three-VM Brewbase lab estate that all subsequent lessons in this course will use.

## 14. Further learning

- Ansible documentation: "What is Ansible?" — docs.ansible.com/ansible/latest/getting_started/
- Book: *Ansible for DevOps* by Jeff Geerling, Chapter 1
- Red Hat: "What is configuration management?" — redhat.com/topics/automation/what-is-configuration-management
- Course C13-L01: Infrastructure as Code fundamentals (Terraform/OpenTofu comparison)
