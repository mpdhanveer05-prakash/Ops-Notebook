# LAB09 — Refactor Brewbase automation into roles

## Goal

Split the M2 playbooks into common, webserver, brewbase_api, and postgresql roles, place them in a `brewbase.platform` collection, and pin an external collection version in `requirements.yml`. Site.yml must be under 30 lines and the estate must converge cleanly.

## Prerequisites

- LAB07/08 complete: working multi-task playbooks

## Parts

### Part 1 — Create the collection skeleton

```bash
ansible-galaxy collection init brewbase.platform
cd brewbase/platform
# Creates: docs/ plugins/ roles/ galaxy.yml README.md
```

Edit `galaxy.yml`:
```yaml
namespace: brewbase
name: platform
version: 1.0.0
authors: ["Your Name"]
description: Brewbase infrastructure roles
```

### Part 2 — Create roles

```bash
ansible-galaxy role init roles/webserver
ansible-galaxy role init roles/brewbase_api
ansible-galaxy role init roles/postgresql
ansible-galaxy role init roles/common
```

### Part 3 — Move tasks into roles

Move nginx tasks → `roles/webserver/tasks/main.yml`
Move nginx variables → `roles/webserver/defaults/main.yml`
Move nginx templates → `roles/webserver/templates/`

Add `argument_specs` to webserver role:
```yaml
# roles/webserver/meta/argument_specs.yml
argument_specs:
  main:
    options:
      site_root:
        type: path
        required: true
      nginx_port:
        type: int
        required: false
        default: 80
```

### Part 4 — Write requirements.yml

```yaml
collections:
  - name: community.general
    version: ">=9.0.0,<10.0.0"
  - name: ansible.posix
    version: ">=1.5.0"
```

```bash
ansible-galaxy collection install -r requirements.yml
```

### Part 5 — Slim down site.yml

```yaml
# site.yml (target: under 30 lines)
---
- name: Common base
  hosts: all
  roles:
    - role: brewbase.platform.common

- name: Web tier
  hosts: web
  roles:
    - role: brewbase.platform.webserver
      vars:
        site_root: /var/www/brewbase

- name: Database
  hosts: db
  roles:
    - role: brewbase.platform.postgresql
```

```bash
wc -l site.yml   # verify under 30 lines
ansible-playbook site.yml
ansible-playbook site.yml   # second run: changed=0
```

### Part 6 — Test argument_specs

```bash
# Try running with missing required argument
ansible-playbook site.yml -e "site_root="
# Should fail with a clear argument validation error
```

## Validation

- `wc -l site.yml` returns <= 30
- `ansible-playbook site.yml` converges cleanly
- Second run reports `changed=0`
- Missing `site_root` triggers an argument_specs error before any task runs

## Cleanup

No cleanup needed — keep roles for subsequent labs.

## Review checklist

- [ ] site.yml uses FQCN role names
- [ ] `defaults/main.yml` documents all public variables
- [ ] `argument_specs` present in webserver role
- [ ] `requirements.yml` pins collection versions
- [ ] Second run reports `changed=0`
