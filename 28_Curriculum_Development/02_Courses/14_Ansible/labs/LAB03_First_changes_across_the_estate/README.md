# LAB03 — First changes across the estate

## Goal

Use ad-hoc commands to install packages, create a service user, distribute a file, and restart a service. Use `--check --diff` before every change and re-run to confirm idempotence.

## Prerequisites

- LAB02 complete: inventory and ansible.cfg working, all hosts ping

## Parts

### Part 1 — Install packages (distro-aware)

```bash
# Install curl on Ubuntu hosts using apt
ansible web -m ansible.builtin.apt -a "name=curl state=present update_cache=true" -b --check --diff
ansible web -m ansible.builtin.apt -a "name=curl state=present update_cache=true" -b

# Install curl on Rocky host using dnf
ansible db -m ansible.builtin.dnf -a "name=curl state=present" -b --check --diff
ansible db -m ansible.builtin.dnf -a "name=curl state=present" -b

# Re-run both — should report ok (changed=0)
ansible all -m ansible.builtin.package -a "name=curl state=present" -b
```

### Part 2 — Create the brewbase service user

```bash
ansible all -m ansible.builtin.user \
  -a "name=brewbase comment='Brewbase service account' shell=/bin/bash system=yes state=present" \
  -b --check --diff

ansible all -m ansible.builtin.user \
  -a "name=brewbase comment='Brewbase service account' shell=/bin/bash system=yes state=present" \
  -b

# Re-run — should report ok
ansible all -m ansible.builtin.user \
  -a "name=brewbase comment='Brewbase service account' shell=/bin/bash system=yes state=present" \
  -b
```

### Part 3 — Distribute a file

Create a local file `banner.txt` with content `Brewbase Estate - managed by Ansible`.

```bash
echo "Brewbase Estate - managed by Ansible" > banner.txt

ansible all -m ansible.builtin.copy \
  -a "src=banner.txt dest=/etc/brewbase-banner.txt mode=0644 owner=root" \
  -b --check --diff

ansible all -m ansible.builtin.copy \
  -a "src=banner.txt dest=/etc/brewbase-banner.txt mode=0644 owner=root" \
  -b

# Verify
ansible all -m ansible.builtin.command -a "cat /etc/brewbase-banner.txt"
```

### Part 4 — Start a service

```bash
# Install nginx on web hosts first
ansible web -m ansible.builtin.package -a "name=nginx state=present" -b
ansible web -m ansible.builtin.service -a "name=nginx state=started enabled=true" -b
# Re-run — should report ok
ansible web -m ansible.builtin.service -a "name=nginx state=started enabled=true" -b
```

## Validation

- Each command reports `CHANGED` on first run
- Each re-run reports `ok` (green) with no `CHANGED`
- `ansible all -m ansible.builtin.command -a "id brewbase"` returns the user info on all hosts
- `ansible all -m ansible.builtin.command -a "cat /etc/brewbase-banner.txt"` returns the banner

## Cleanup

```bash
ansible all -m ansible.builtin.user -a "name=brewbase state=absent remove=true" -b
ansible all -m ansible.builtin.file -a "path=/etc/brewbase-banner.txt state=absent" -b
```

## Review checklist

- [ ] Package installed on correct host types with correct module
- [ ] brewbase user exists on all three hosts
- [ ] Banner file deployed to all three hosts
- [ ] All re-runs reported `ok` with no changes
- [ ] You used `--check --diff` before every change
