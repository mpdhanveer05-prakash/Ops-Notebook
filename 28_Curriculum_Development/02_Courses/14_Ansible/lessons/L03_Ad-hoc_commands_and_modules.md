---
id: C14-L03
title: "Ad-hoc commands and modules"
course: C14
module: C14-M1
lesson_number: 3
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 90
---

# Ad-hoc commands and modules

## 1. Lesson introduction

Before you write a playbook, ad-hoc commands let you run a single module against one or many hosts from the command line. They are the fastest way to gather information, make a quick change, or verify a state across the estate — think of them as the Ansible equivalent of `ssh host "command"` but parallel, structured, and idempotent.

This lesson teaches you to run ad-hoc commands, choose the right module for each task, read ansible-doc to understand module parameters, and use `--check --diff` to preview changes safely.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use the inventory and ansible.cfg from LAB02 | C14-L02 |
| Use SSH and sudo on remote hosts | C02-L19 |

## 3. Learning objectives

After this lesson you will be able to:

- Run ad-hoc commands with modules against hosts and groups, using become and limits
- Choose between `command`, `shell`, and `raw` modules and explain when each is appropriate
- Use `ansible-doc` to read module documentation and use fully qualified collection names
- Preview changes safely with `--check` and `--diff`

## 4. Conceptual explanation

### Ad-hoc command syntax

```
ansible <pattern> -m <module> -a "<args>" [options]
```

- `<pattern>`: host name, group name, or wildcard (`all`, `web`, `web-*`, `web-01,db-01`)
- `-m <module>`: the module to run (default: `ansible.builtin.command`)
- `-a "<args>"`: module arguments as `key=value` pairs or free-form text

### Module categories

| Category | Examples |
|---|---|
| System | `ping`, `setup`, `user`, `group`, `service`, `systemd_service` |
| Files | `copy`, `file`, `template`, `fetch`, `lineinfile`, `blockinfile` |
| Packages | `package`, `apt`, `dnf`, `pip` |
| Commands | `command`, `shell`, `raw`, `script` |
| Net | `uri`, `get_url` |

### command vs shell vs raw

| Module | Use when | Gotcha |
|---|---|---|
| `command` | Simple command, no shell features needed | No pipes, redirects, variables |
| `shell` | Need pipes (`\|`), redirects (`>`), `&&`, env vars | Harder to make idempotent; injection risk |
| `raw` | Target has no Python (network devices, minimal containers) | No structured return value |

Always prefer a purpose-built module (`apt`, `service`, `copy`) over `command` or `shell` — purpose-built modules are idempotent and return structured data.

### Key terms

| Term | Definition |
|---|---|
| Pattern | Host or group selector for an ad-hoc command or playbook |
| FQCN | Fully Qualified Collection Name: `namespace.collection.module` |
| --become (-b) | Run with privilege escalation (sudo) |
| --limit | Restrict execution to a subset of the matched hosts |
| --check | Dry run — report what would change without changing anything |
| --diff | Show before/after diff for file changes |

## 5. Architecture and working principles

```mermaid
%% C14-L03-concept
sequenceDiagram
    participant U as User
    participant CN as Control Node
    participant MN as Managed Node
    U->>CN: ansible web -m ansible.builtin.package -a "name=nginx state=present" -b
    CN->>MN: SSH: copy package.py module + args
    MN->>MN: Run module (checks if nginx installed)
    MN-->>CN: JSON result {changed: true, ...}
    CN-->>U: web-01 | CHANGED
```

## 6. Real-world engineering examples

**Quick audit:** Before a maintenance window the team ran `ansible all -m ansible.builtin.setup -a "filter=ansible_distribution*"` to confirm OS versions across the fleet. The command ran in parallel and returned structured JSON in four seconds across twenty hosts.

**Emergency fix:** A misconfigured service prevented auto-start. The engineer ran `ansible db -m ansible.builtin.systemd_service -a "name=postgresql enabled=true state=started" -b` to fix all DB hosts at once instead of SSH-ing to each.

## 7. Technical demonstration

```bash
# Ping all hosts
ansible all -m ansible.builtin.ping

# Gather facts about OS distribution
ansible all -m ansible.builtin.setup -a "filter=ansible_distribution*"

# Install nginx on web group (with sudo)
ansible web -m ansible.builtin.package -a "name=nginx state=present" -b

# Create a user on all hosts
ansible all -m ansible.builtin.user -a "name=brewbase state=present shell=/bin/bash" -b

# Copy a file
ansible web -m ansible.builtin.copy -a "src=index.html dest=/var/www/html/index.html mode=0644" -b

# Check and diff before changing a file
ansible web -m ansible.builtin.copy \
  -a "src=nginx.conf dest=/etc/nginx/nginx.conf" \
  -b --check --diff

# Read ansible-doc for a module
ansible-doc ansible.builtin.user
ansible-doc -s ansible.builtin.copy   # short synopsis

# List all modules in a collection
ansible-doc -l ansible.builtin

# Run only on specific hosts within a group
ansible web --limit web-01 -m ansible.builtin.ping

# Run command (no pipes)
ansible all -m ansible.builtin.command -a "uptime"

# Run shell (with pipes)
ansible all -m ansible.builtin.shell -a "ps aux | grep nginx"
```

## 8. Hands-on lab

**Lab C14-LAB03:** First changes across the estate.

See `labs/LAB03_First_changes_across_the_estate/README.md`.

**Goal:** Use ad-hoc commands to install packages on Ubuntu and Rocky hosts with the correct distribution-specific module, create the brewbase service user, distribute a file, and restart a service with `--check --diff` before every change. Re-run each command to confirm it reports `ok` (not `changed`).

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using `shell` when `command` works | Works but harder to lint | Use `command`; switch to `shell` only when you need shell features |
| Not using `-b` for privileged tasks | `Permission denied` | Add `-b` (`--become`) to the command |
| Using `apt` module on Rocky Linux | `MODULE FAILURE` | Use `dnf` or the generic `package` module |
| Forgetting quotes around args with spaces | Shell splits the argument | Quote the `-a` value: `-a "name=my package state=present"` |
| Ad-hoc for recurring tasks | Untracked changes | Write a playbook for anything you will run more than once |

## 10. Best practices

- Use ad-hoc commands for queries and emergencies; use playbooks for recurring changes
- Always use `--check --diff` before applying a file change to production
- Prefer `ansible.builtin.package` over `apt`/`dnf` for cross-distribution playbooks when the package name is the same
- Read `ansible-doc <module>` before using a module for the first time
- Document emergency ad-hoc changes in your runbook or incident tracker

## 11. Knowledge check

1. What does the `-b` flag do in an ad-hoc command?
2. When should you use `shell` instead of `command`?
3. What is a Fully Qualified Collection Name and why is it preferred over a short module name?
4. What flag shows the before-and-after diff for a file change without applying it?
5. Why should you prefer `ansible.builtin.package` over `ansible.builtin.apt` in a multi-distro environment?
6. What does `ansible-doc -s ansible.builtin.copy` show?
7. What output status means Ansible made a change on the remote host?
8. What command lists all modules available in the `ansible.builtin` collection?

## 12. Practical assignment

1. Run `ansible all -m ansible.builtin.setup -a "filter=ansible_os_family"` and record the OS family for each host.
2. Install the `curl` package on all hosts using `ansible.builtin.package`. Re-run to confirm `ok`.
3. Create the `brewbase` system user on all hosts. Re-run to confirm `ok`.
4. Copy a file to `/tmp/test.txt` on web-01 only using `--limit`. Use `--check --diff` first, then apply.
5. Run `ansible-doc ansible.builtin.service` and identify the parameter that enables a service at boot.

## 13. Lesson summary

Ad-hoc commands are single-module invocations useful for queries, quick fixes, and verifying state across the estate. The `ansible <pattern> -m <module> -a "<args>"` syntax is the core. Prefer purpose-built modules (`package`, `service`, `copy`) over `command` and `shell` because they are idempotent and return structured data. Use `--check --diff` before applying changes. `ansible-doc` is the in-terminal reference for every module's parameters and return values.

## 14. Further learning

- Ansible docs: "Introduction to ad hoc commands" — docs.ansible.com/ansible/latest/command_guide/intro_adhoc.html
- Ansible docs: "Module Index" — docs.ansible.com/ansible/latest/collections/ansible/builtin/
- `ansible-doc -l` to list all installed modules
