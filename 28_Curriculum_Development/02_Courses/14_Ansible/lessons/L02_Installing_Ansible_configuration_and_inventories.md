---
id: C14-L02
title: "Installing Ansible, configuration and inventories"
course: C14
module: C14-M1
lesson_number: 2
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 105
---

# Installing Ansible, configuration and inventories

## 1. Lesson introduction

Before Ansible can manage a single server you need three things in place: Ansible itself installed on the control node, a configuration file that tells Ansible how to behave, and an inventory that tells it which servers exist and how to reach them. Getting these three right from the start prevents most of the connection and configuration errors that slow down learners.

This lesson installs ansible-core with pipx (the recommended isolation method), walks through every ansible.cfg setting you will use in this course, and builds a YAML inventory for the Brewbase estate with groups, host variables, and group variables. By the end you will be able to run `ansible all -m ansible.builtin.ping` and get a green `pong` from every host.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use pip, understand Python virtual environments | C05-L10 |
| Edit YAML files without indentation errors | C06-L14 |
| SSH to all three lab VMs with a key (no password) | C14-L01 |

## 3. Learning objectives

After this lesson you will be able to:

- Install ansible-core and collections with pipx and explain the difference between ansible-core and the community ansible package
- Configure Ansible with ansible.cfg and explain the configuration search order
- Write INI and YAML inventories with groups, child groups, host variables and connection settings
- Inspect an inventory with `ansible-inventory --graph` and `--list`

## 4. Conceptual explanation

### ansible-core vs the community ansible package

`ansible-core` is the minimal engine: the CLI tools, the execution framework, and the built-in modules in `ansible.builtin`. The `ansible` community package bundles ansible-core with over 85 collections. For production use, install ansible-core and declare the collections you need in `requirements.yml` — this gives you reproducible, pinned dependencies.

### Installing with pipx

`pipx` installs Python applications in isolated virtual environments, making them available as commands without polluting the system Python. It is the recommended way to install Ansible on a control node.

```bash
pipx install ansible-core
pipx inject ansible-core ansible-lint  # add tools to the same venv
```

### ansible.cfg search order

Ansible reads the first configuration file it finds, in this order:

| Priority | Location |
|---|---|
| 1 (highest) | `$ANSIBLE_CONFIG` environment variable |
| 2 | `./ansible.cfg` in the current directory |
| 3 | `~/.ansible.cfg` in the home directory |
| 4 (lowest) | `/etc/ansible/ansible.cfg` |

For a course project, keep `ansible.cfg` in the project root. Run `ansible-config dump --only-changed` to see which settings differ from defaults.

### Key terms

| Term | Definition |
|---|---|
| ansible-core | The Ansible engine, CLI and built-in modules; installed separately from collections |
| pipx | Tool to install Python CLI apps in isolated venvs |
| ansible.cfg | Configuration file read at Ansible startup |
| Inventory | File or directory listing managed nodes and their variables |
| Group | A named set of hosts; every host belongs to `all` and optionally to named groups |
| host_vars | Directory of per-host variable files |
| group_vars | Directory of per-group variable files |
| FQCN | Fully Qualified Collection Name, e.g. `ansible.builtin.copy` |

### Inventory formats

**INI** is compact; **YAML** is explicit and handles complex structures better. Use YAML for all new inventories.

```ini
# INI inventory
[web]
web-01 ansible_host=192.168.64.10
web-02 ansible_host=192.168.64.11

[db]
db-01 ansible_host=192.168.64.12
```

```yaml
# YAML inventory
all:
  children:
    web:
      hosts:
        web-01:
          ansible_host: 192.168.64.10
        web-02:
          ansible_host: 192.168.64.11
    db:
      hosts:
        db-01:
          ansible_host: 192.168.64.12
```

### group_vars and host_vars

Create directories named `group_vars/` and `host_vars/` next to your inventory file. Inside, create a file named after each group or host:

```
inventory/
  hosts.yml
  group_vars/
    all.yml          # applies to every host
    web.yml          # applies to the web group
    db.yml           # applies to the db group
  host_vars/
    db-01.yml        # applies only to db-01
```

## 5. Architecture and working principles

```mermaid
%% C14-L02-concept
graph LR
    A[ansible.cfg<br/>search order] --> B[./ansible.cfg wins]
    C[hosts.yml<br/>inventory] --> D[groups: web db]
    D --> E[group_vars/web.yml]
    D --> F[group_vars/db.yml]
    C --> G[host_vars/db-01.yml]
    B --> H[ansible-core engine]
    C --> H
    H --> I[ansible all -m ping]
```

## 6. Real-world engineering examples

**Brewbase dev environment:** The team keeps a `dev/` inventory directory with `hosts.yml`, `group_vars/all.yml` (SSH user, Python interpreter), `group_vars/web.yml` (NGINX port, TLS off), and `group_vars/db.yml` (PostgreSQL data directory). A `prod/` directory holds production values. Switching between environments is `ansible-playbook -i dev/ site.yml` vs `ansible-playbook -i prod/ site.yml`.

**Debugging inventory:** `ansible-inventory --graph` quickly showed that `web-02` had been accidentally placed in both the `web` and `db` groups after a copy-paste error in the YAML file. The fix took thirty seconds.

## 7. Technical demonstration

### Install ansible-core

```bash
pipx install ansible-core
ansible --version   # should show ansible-core 2.19+
```

### Project ansible.cfg

```ini
[defaults]
inventory          = inventory/hosts.yml
remote_user        = ubuntu
private_key_file   = ~/.ssh/ansible_lab
host_key_checking  = True
stdout_callback    = yaml
interpreter_python = auto_silent

[privilege_escalation]
become      = False
become_method = sudo
```

### YAML inventory for Brewbase

```yaml
# inventory/hosts.yml
all:
  vars:
    ansible_ssh_private_key_file: ~/.ssh/ansible_lab
  children:
    web:
      hosts:
        web-01:
          ansible_host: 192.168.64.10
          ansible_user: ubuntu
        web-02:
          ansible_host: 192.168.64.11
          ansible_user: ubuntu
    db:
      hosts:
        db-01:
          ansible_host: 192.168.64.12
          ansible_user: rocky
    dev:
      children:
        web: {}
        db: {}
```

### group_vars/all.yml

```yaml
ansible_python_interpreter: /usr/bin/python3
```

### Inspect and ping

```bash
ansible-inventory --graph
ansible-inventory --list | head -40
ansible all -m ansible.builtin.ping
```

Expected ping output: `web-01 | SUCCESS => {"ping": "pong"}`

## 8. Hands-on lab

**Lab C14-LAB02:** An inventory for Brewbase servers.

See `labs/LAB02_An_inventory_for_Brewbase_servers/README.md`.

**Goal:** Install ansible-core with pipx, create a project `ansible.cfg`, write a YAML inventory with web, api, and db groups, and verify that `ansible-inventory --graph` and `ansible all -m ansible.builtin.ping` work correctly.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wrong `ansible_user` for Rocky Linux | `Permission denied` | Rocky uses `rocky` user by default, not `ubuntu` |
| `ansible.cfg` in home dir shadows project config | Unexpected behaviour | Run `ansible --version` to see which config file is loaded |
| YAML indentation error in inventory | `yaml.scanner.ScannerError` | Validate with `yamllint inventory/hosts.yml` |
| `host_key_checking = False` left on | Security risk | Enable host key checking; add hosts to `~/.ssh/known_hosts` |
| Missing `ansible_python_interpreter` | Warning about Python discovery | Set `interpreter_python = auto_silent` in ansible.cfg |

## 10. Best practices

- Keep `ansible.cfg` in the project root under version control
- Use YAML inventories rather than INI for complex structures
- Keep host-specific secrets in `host_vars/` files encrypted with Ansible Vault (L10)
- Run `ansible-config dump --only-changed` to review non-default settings
- Document every group_vars file with a comment explaining what it configures

## 11. Knowledge check

1. What is the difference between `ansible-core` and the community `ansible` package?
2. Why is `pipx` preferred over `pip install --user ansible`?
3. What is the ansible.cfg search order (highest priority first)?
4. What command shows which ansible.cfg file is in use?
5. What are `group_vars` and `host_vars` and where do you put them?
6. What does `ansible-inventory --graph` output?
7. What connection variable sets the SSH private key path?
8. What command pings all hosts in the inventory?

## 12. Practical assignment

1. Install ansible-core with pipx on your control node. Record the installed version.
2. Create a project directory with `ansible.cfg` pointing to `inventory/hosts.yml`.
3. Write a YAML inventory with groups `web` (web-01, web-02), `db` (db-01), and a parent group `dev` containing both.
4. Create `group_vars/all.yml` with the Python interpreter setting.
5. Create `host_vars/db-01.yml` with a custom variable `db_port: 5432`.
6. Run `ansible-inventory --graph` and paste the output.
7. Run `ansible all -m ansible.builtin.ping` and confirm all hosts return `pong`.

## 13. Lesson summary

ansible-core is the Ansible engine and should be installed with pipx for clean isolation. `ansible.cfg` controls Ansible's behaviour and is loaded from the project directory first. Inventories declare which hosts exist and how to reach them; YAML format handles complex group hierarchies cleanly. The `group_vars/` and `host_vars/` directories separate variable data from host data. With a correct `ansible.cfg` and inventory, `ansible all -m ansible.builtin.ping` returning green for every host confirms that the control node can reach and authenticate to the entire estate.

## 14. Further learning

- Ansible docs: "Building your inventory" — docs.ansible.com/ansible/latest/inventory_guide/
- Ansible docs: "Ansible configuration settings" — docs.ansible.com/ansible/latest/reference_appendices/config.html
- `ansible-config list` — view all available configuration options with descriptions
