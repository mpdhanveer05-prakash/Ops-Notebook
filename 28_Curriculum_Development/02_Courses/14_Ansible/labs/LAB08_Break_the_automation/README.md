# LAB08 — Break the automation: the Friday release playbook fails

## Goal

A setup script seeds five faults in the estate and the repository. Starting from the failed run log, the learner finds and fixes each fault. Final state: clean run with `changed=0` on re-run, plus a written incident note.

## Prerequisites

- LAB07 complete: working rolling deploy playbook

## Seeded faults (do not read until you have attempted diagnosis)

<details>
<summary>Fault list (spoilers)</summary>

1. Host key changed on db-01 (VM was rebuilt)
2. The rocky user on db-01 is missing from sudoers
3. A YAML syntax error in `inventory/group_vars/all.yml` (bad indentation)
4. The variable `api_port` was renamed to `orders_api_port` in the playbook but not in the template
5. A shell task checking service status has no `changed_when` and always reports changed

</details>

## Parts

### Part 1 — Run the failing playbook

```bash
ansible-playbook site.yml 2>&1 | tee /tmp/failed_run.log
```

Review the PLAY RECAP and each FAILED/UNREACHABLE task.

### Part 2 — Diagnose and fix fault by fault

For each fault:
1. Identify the error type (UNREACHABLE, FAILED, undefined variable, etc.)
2. Collect evidence (verbose output, SSH test, debug task)
3. Apply the fix
4. Verify the specific fault is resolved before moving to the next

### Part 3 — Seed the faults yourself

If a setup script is not available, manually introduce the faults:

```bash
# Fault 1: change the host key
ssh-keygen -R <db-01-ip>
# Then rebuild or regenerate the VM host key

# Fault 2: remove sudoers entry
ansible db-01 -m ansible.builtin.lineinfile \
  -a "path=/etc/sudoers line='rocky ALL=(ALL) NOPASSWD: ALL' state=absent" -b

# Fault 3: break group_vars YAML
# Edit inventory/group_vars/all.yml - remove indentation from one key

# Fault 4: rename variable in playbook only
# In playbooks/api.yml: rename api_port: 3000 to orders_api_port: 3000
# Leave the template still using {{ api_port }}

# Fault 5: add shell status check task without changed_when
# - name: Check nginx status
#   ansible.builtin.shell: systemctl is-active nginx
```

### Part 4 — Write the incident note

Template:
```
Date: 
Service: Brewbase automation
Fault N: [Description]
Evidence: [What you saw in the output]
Fix: [What you changed]
```

## Validation

- `ansible-playbook site.yml` completes with no FAILED or UNREACHABLE
- Second run reports `changed=0` for all tasks
- Incident note covers all five faults with evidence and fix

## Review checklist

- [ ] Fault 1 (host key) fixed without disabling host_key_checking
- [ ] Fault 2 (sudoers) fixed and become works
- [ ] Fault 3 (YAML) fixed by running yamllint first
- [ ] Fault 4 (variable name) fixed in template
- [ ] Fault 5 (changed_when) added to shell task
- [ ] Incident note written
