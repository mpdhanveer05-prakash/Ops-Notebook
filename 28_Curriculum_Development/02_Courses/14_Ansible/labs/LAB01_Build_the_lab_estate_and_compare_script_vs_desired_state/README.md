# LAB01 — Build the lab estate and compare script vs desired state

## Goal

Create two Ubuntu 24.04 VMs and one Rocky Linux 9 VM, configure SSH key access from your control node to all three, then demonstrate the difference between a non-idempotent Bash script and an idempotent Ansible task.

## Prerequisites

- A Linux, macOS, or WSL2 control node with Python 3.10+
- Multipass, VirtualBox, or Hyper-V installed
- At least 4 GB free RAM and 20 GB free disk space

## Parts

### Part 1 — Create the VMs

Using Multipass:
```bash
multipass launch 24.04 --name web-01 --cpus 1 --memory 1G --disk 8G
multipass launch 24.04 --name web-02 --cpus 1 --memory 1G --disk 8G
multipass launch rocky-9 --name db-01  --cpus 1 --memory 1G --disk 8G
```

### Part 2 — Configure SSH key access

```bash
# Generate a lab key (skip if you already have one)
ssh-keygen -t ed25519 -f ~/.ssh/ansible_lab -N ""

# Copy to each host
for HOST in web-01 web-02 db-01; do
  multipass exec $HOST -- bash -c "mkdir -p ~/.ssh && echo '$(cat ~/.ssh/ansible_lab.pub)' >> ~/.ssh/authorized_keys && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys"
done

# Get IPs
multipass list
```

Add to `~/.ssh/config`:
```
Host web-01
  HostName <web-01-ip>
  User ubuntu
  IdentityFile ~/.ssh/ansible_lab
Host web-02
  HostName <web-02-ip>
  User ubuntu
  IdentityFile ~/.ssh/ansible_lab
Host db-01
  HostName <db-01-ip>
  User rocky
  IdentityFile ~/.ssh/ansible_lab
```

Verify: `ssh web-01 hostname` — should return `web-01` without a password prompt.

### Part 3 — Run the non-idempotent script twice

Save as `add_motd.sh`:
```bash
#!/usr/bin/env bash
useradd brewbase
echo "Managed by $(hostname)" >> /etc/motd
systemctl restart nginx 2>/dev/null || echo "nginx not installed"
```

```bash
ssh web-01 "sudo bash -s" < add_motd.sh   # first run — succeeds
ssh web-01 "sudo bash -s" < add_motd.sh   # second run — useradd fails, motd duplicated
ssh web-01 "sudo cat /etc/motd"           # two lines — drift
```

### Part 4 — Run the Ansible playbook twice

Create `site.yml`:
```yaml
- name: Base configuration
  hosts: all
  become: true
  tasks:
    - name: Ensure brewbase user exists
      ansible.builtin.user:
        name: brewbase
        state: present
    - name: Set MOTD
      ansible.builtin.copy:
        dest: /etc/motd
        content: "Managed by Ansible\n"
        mode: "0644"
```

```bash
ansible-playbook -i inventory.yml site.yml   # first run
ansible-playbook -i inventory.yml site.yml   # second run — expect changed=0
```

## Validation

- `ssh web-01 hostname` completes without a password
- `ssh web-02 hostname` completes without a password
- `ssh db-01 hostname` completes without a password
- Second script run shows `useradd: user 'brewbase' already exists`
- Second Ansible run shows `changed=0` for all hosts

## Cleanup

```bash
multipass delete web-01 web-02 db-01
multipass purge
```

## Review checklist

- [ ] All three VMs reachable with SSH key (no password)
- [ ] Script second run produced errors and duplicated MOTD line
- [ ] Ansible second run reported changed=0 for all three hosts
- [ ] You can explain why the script is not idempotent but the playbook is
