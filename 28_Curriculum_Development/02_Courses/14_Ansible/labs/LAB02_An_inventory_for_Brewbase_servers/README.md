# LAB02 — An inventory for Brewbase servers

## Goal

Install ansible-core with pipx, create a project `ansible.cfg`, and write a YAML inventory with web, api, and db groups so that `ansible-inventory --graph` shows the expected tree and `ansible all -m ansible.builtin.ping` succeeds for all hosts.

## Prerequisites

- Three VMs running from LAB01 (web-01, web-02, db-01)
- SSH key access configured from the control node

## Parts

### Part 1 — Install ansible-core

```bash
pipx install ansible-core
ansible --version
```

Record the ansible-core version shown.

### Part 2 — Project structure

```bash
mkdir -p brewbase-ansible/inventory/group_vars
mkdir -p brewbase-ansible/inventory/host_vars
cd brewbase-ansible
```

### Part 3 — ansible.cfg

Create `ansible.cfg` in the project root:
```ini
[defaults]
inventory          = inventory/hosts.yml
remote_user        = ubuntu
private_key_file   = ~/.ssh/ansible_lab
host_key_checking  = True
stdout_callback    = yaml
interpreter_python = auto_silent

[privilege_escalation]
become        = False
become_method = sudo
```

### Part 4 — YAML inventory

Create `inventory/hosts.yml`:
```yaml
all:
  children:
    web:
      hosts:
        web-01:
          ansible_host: <web-01-ip>
          ansible_user: ubuntu
        web-02:
          ansible_host: <web-02-ip>
          ansible_user: ubuntu
    db:
      hosts:
        db-01:
          ansible_host: <db-01-ip>
          ansible_user: rocky
    dev:
      children:
        web: {}
        db: {}
```

Replace `<ip>` values with your actual VM IPs from `multipass list`.

### Part 5 — group_vars

`inventory/group_vars/all.yml`:
```yaml
ansible_python_interpreter: /usr/bin/python3
ansible_ssh_private_key_file: ~/.ssh/ansible_lab
```

`inventory/group_vars/db.yml`:
```yaml
db_port: 5432
db_name: brewbase
```

### Part 6 — Inspect and ping

```bash
ansible-inventory --graph
ansible-inventory --list | python3 -m json.tool | head -40
ansible all -m ansible.builtin.ping
```

## Validation

- `ansible-inventory --graph` shows `@dev` containing `@web` (web-01, web-02) and `@db` (db-01)
- `ansible all -m ansible.builtin.ping` returns `pong` for all three hosts with no UNREACHABLE
- `ansible-config dump --only-changed` shows your project settings

## Cleanup

The VMs stay running for subsequent labs. No cleanup needed.

## Review checklist

- [ ] `ansible --version` shows ansible-core 2.17+
- [ ] `ansible.cfg` is in the project root
- [ ] `ansible-inventory --graph` output matches expected tree
- [ ] All three hosts return `pong` from ping
- [ ] `group_vars/db.yml` contains `db_port` variable
