# LAB12 — Break the role: it passes once and fails the second time

## Goal

Fix a webserver role that converges on Ubuntu but fails on Rocky, fails Molecule's idempotence step, and has ansible-lint violations hidden by a blanket skip. Add a two-platform Molecule scenario, fix the role, write verify tests, and wire lint and Molecule into CI.

## Prerequisites

- LAB09 complete: webserver role created
- Molecule and ansible-lint installed
- Docker or Podman running

## Parts

### Part 1 — Seed the broken role

Add these issues to `roles/webserver/tasks/main.yml`:

```yaml
# Issue 1: uses apt directly (fails on Rocky)
- name: Install nginx
  ansible.builtin.apt:
    name: nginx
    state: present

# Issue 2: always reports changed (non-idempotent)
- name: Reload nginx
  ansible.builtin.command: systemctl reload nginx
  # missing: changed_when: false or notify pattern

# Issue 3: noqa with no reason
- name: Set hostname
  ansible.builtin.command: hostnamectl set-hostname {{ inventory_hostname }}  # noqa: command-instead-of-module
```

Add a blanket skip to `.ansible-lint`:
```yaml
skip_list:
  - command-instead-of-module  # WRONG: hides the issue
```

### Part 2 — Initialize Molecule

```bash
cd roles/webserver
molecule init scenario
```

Add two platforms to `molecule/default/molecule.yml`:
```yaml
platforms:
  - name: ubuntu-test
    image: geerlingguy/docker-ubuntu2404-ansible:latest
    pre_build_image: true
  - name: rocky-test
    image: geerlingguy/docker-rockylinux9-ansible:latest
    pre_build_image: true
```

### Part 3 — Run and observe failures

```bash
molecule test
# Should fail on rocky-test (apt not found)
# Should fail idempotence (reload nginx always changes)
ansible-lint --profile production roles/webserver/
# Should show violations
```

### Part 4 — Fix the role

1. Replace `apt` with `package` (cross-platform)
2. Remove the reload command task; use a handler notified by config change
3. Replace `noqa` blanket with specific justified skips or fix the underlying issue
4. Remove blanket `skip_list` from `.ansible-lint`

### Part 5 — Add verify tests

Create `molecule/default/verify.yml`:
```yaml
---
- name: Verify webserver role
  hosts: all
  tasks:
    - name: Gather service facts
      ansible.builtin.service_facts:

    - name: Assert nginx is running
      ansible.builtin.assert:
        that: "'nginx' in services and services['nginx'].state == 'running'"
        fail_msg: "nginx is not in running state"

    - name: Check site root
      ansible.builtin.stat:
        path: /var/www/brewbase
      register: site_root_stat

    - name: Assert site root exists
      ansible.builtin.assert:
        that: site_root_stat.stat.isdir
        fail_msg: "site root directory does not exist"
```

### Part 6 — Wire into CI

Create `.github/workflows/ci.yml`:
```yaml
name: CI
on: [push, pull_request]
jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: pip install ansible-core ansible-lint
      - run: ansible-lint --profile production

  molecule:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: pip install ansible-core molecule molecule-plugins[docker]
      - run: cd roles/webserver && molecule test
```

## Validation

- `molecule test` passes on both Ubuntu and Rocky platforms
- `ansible-lint --profile production` passes with 0 violations
- CI workflow file exists and would pass on GitHub Actions

## Review checklist

- [ ] `ansible.builtin.package` used instead of `apt`
- [ ] Handler used instead of always-changed reload command
- [ ] All `noqa` skips have justifications
- [ ] Molecule idempotence step passes (changed=0)
- [ ] `verify.yml` assertions pass on both platforms
- [ ] CI workflow created
