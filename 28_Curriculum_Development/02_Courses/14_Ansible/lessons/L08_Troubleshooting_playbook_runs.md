---
id: C14-L08
title: "Troubleshooting playbook runs"
course: C14
module: C14-M2
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Troubleshooting playbook runs

## 1. Lesson introduction

A Friday afternoon playbook run fails. The error message says `UNREACHABLE` on the Rocky host, `Permission denied` on web-01, and a cryptic `AnsibleUndefinedVariable` on web-02. You have thirty minutes before the maintenance window closes.

This lesson is about reading those messages, finding the evidence, and fixing the root cause — not guessing and re-running. It covers the full troubleshooting toolkit: verbosity levels, the `debug` module, the playbook debugger, and callback plugins. The lab gives you a real broken estate to fix.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write and run complete playbooks | C14-L07 |
| Read systemd and SSH log output | C02-L20 |

## 3. Learning objectives

After this lesson you will be able to:

- Diagnose unreachable hosts, authentication failures, and privilege-escalation errors from verbose output
- Diagnose undefined variables, type errors, YAML errors, and template failures
- Find and fix non-idempotent tasks and handlers that never fire
- Use verbosity levels, the `debug` module, the debugger strategy, and callback plugins to collect evidence

## 4. Conceptual explanation

### Error categories

| Category | Symptom | First check |
|---|---|---|
| UNREACHABLE | Host shows `UNREACHABLE` in PLAY RECAP | SSH connectivity: `ssh -v <host>`; check known_hosts |
| Auth failure | `Permission denied (publickey)` | Key in `authorized_keys`? Correct user? |
| Become failure | `sudo: a password is required` | sudoers rule exists? `become_method` correct? |
| Python missing | `MODULE FAILURE ... No module named` | `python3` installed on target? `interpreter_python` set? |
| Undefined variable | `AnsibleUndefinedVariable` | Variable name typo? Missing group_vars file? |
| YAML error | `yaml.scanner.ScannerError` | Indentation or quoting error in playbook or vars |
| Template error | `jinja2.exceptions.UndefinedError` | Variable not defined when template runs |
| Always changed | Shell task reports `changed` on every run | Add `changed_when: false` or a proper condition |
| Handler never fires | Service not reloaded after config change | Task must actually report `changed` to trigger notify |

### Verbosity levels

```bash
ansible-playbook site.yml          # normal output
ansible-playbook site.yml -v       # task args shown
ansible-playbook site.yml -vv      # connection info
ansible-playbook site.yml -vvv     # SSH command-line shown
ansible-playbook site.yml -vvvv    # SSH connection debug
```

### debug module

```yaml
- name: Inspect variable value
  ansible.builtin.debug:
    var: db_port              # shows var name and value
    
- name: Inspect with message
  ansible.builtin.debug:
    msg: "DB host is {{ db_host }}, port {{ db_port }}"
    verbosity: 2              # only shown with -vv
```

### Playbook debugger

```yaml
- name: Failing task
  ansible.builtin.command: broken_command
  debugger: on_failed
```

The debugger drops you into an interactive REPL when the task fails:
- `p task.args` — print task arguments
- `p task_vars` — print all variables
- `u` — update and retry
- `c` — continue
- `q` — quit

### Key terms

| Term | Definition |
|---|---|
| UNREACHABLE | Ansible cannot connect to the host (SSH failure) |
| FAILED | Ansible connected but the module returned failure |
| `changed_when` | Override the condition for reporting `changed` |
| `failed_when` | Override the condition for reporting `failed` |
| `ignore_errors` | Continue play even if this task fails |
| `debugger` | Interactive debugging mode for a task or play |
| `profile_tasks` | Callback plugin that shows per-task execution time |

## 5. Architecture and working principles

```mermaid
%% C14-D05
graph TD
    F[Playbook fails]
    U{UNREACHABLE or FAILED?}
    UN[UNREACHABLE]
    FA[FAILED]
    SSH[Check SSH: ssh -v host]
    KNOWN[known_hosts / host key changed?]
    SUDO[Become failure?]
    VAR[Undefined variable?]
    YAML[YAML error?]
    VERB[Add -vvv to see SSH details]
    DEBUG[Add debug task to inspect vars]
    F --> U
    U --> UN
    U --> FA
    UN --> SSH
    SSH --> KNOWN
    SSH --> VERB
    FA --> SUDO
    FA --> VAR
    FA --> YAML
    VAR --> DEBUG
```

## 6. Real-world engineering examples

**The changed host key:** A VM was rebuilt but its IP was reused. `UNREACHABLE` with "Host key verification failed." Fix: `ssh-keygen -R <ip>` then `ssh-keyscan -H <ip> >> ~/.ssh/known_hosts`. Adding the host key back takes thirty seconds; not knowing why it failed takes thirty minutes.

**The always-changed shell task:** A task running `service nginx status` with the `shell` module reported `changed` on every run. This prevented the play summary from being used as a drift indicator. Fix: add `changed_when: false` — the task checks status but never makes a change.

## 7. Technical demonstration

```bash
# Test SSH before Ansible
ssh -v ubuntu@web-01

# Check known_hosts
ssh-keygen -F 192.168.64.10        # is the host in known_hosts?
ssh-keygen -R 192.168.64.10        # remove stale entry

# Test become
ansible web-01 -m ansible.builtin.command -a "whoami" -b -vvv

# Inspect a variable before it causes a template failure
ansible-playbook site.yml --check -v \
  -e "ansible_verbosity=2"

# Profile task execution time
ANSIBLE_STDOUT_CALLBACK=profile_tasks ansible-playbook site.yml

# Use the debugger on a failing task
ansible-playbook site.yml --start-at-task "Deploy config" -v
```

```yaml
# Debug pattern: inspect before the failing task
- name: Debug db_host before template
  ansible.builtin.debug:
    var: db_host

- name: Deploy API config
  ansible.builtin.template:
    src: api.env.j2
    dest: /etc/brewbase/api.env
  when: db_host is defined
```

## 8. Hands-on lab

**Lab C14-LAB08:** Break the automation — the Friday release playbook fails.

See `labs/LAB08_Break_the_automation/README.md`.

**Goal:** A setup script seeds five faults: host key changed, missing sudoers rule, YAML error in group_vars, renamed variable, and always-changed shell task. Fix each from the failed run log.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Rerunning without reading the error | Waste time, same error | Read the TASK line and the error message first |
| Adding `ignore_errors: true` to hide problems | Hidden failures accumulate | Use `ignore_errors` only when the failure is genuinely expected |
| Not testing SSH directly | Hours spent adjusting playbook | Always verify `ssh user@host` works before debugging Ansible |
| Disabling host_key_checking globally | Security risk | Fix the known_hosts entry instead |

## 10. Best practices

- Read the error message first — the TASK line, the error type, and the first line of the error body
- Verify SSH connectivity independently before debugging Ansible
- Use `debug: var=` tasks before the failing task to inspect variable values
- Keep `ignore_errors` rare and always commented with why it is safe
- Write an incident note documenting the fault, evidence used, and fix applied

## 11. Knowledge check

1. What is the difference between `UNREACHABLE` and `FAILED` in a PLAY RECAP?
2. What verbosity flag shows the actual SSH command Ansible executes?
3. A task with `register: result` fails. What key in `result` tells you the return code?
4. How do you make a shell task not report `changed` on every run?
5. A handler is never firing even though the config task runs. What is the most likely cause?
6. What does `debugger: on_failed` do?
7. What callback plugin shows how long each task took?
8. What command removes a stale host key from known_hosts?

## 12. Practical assignment

1. Intentionally break your playbook in four ways: wrong SSH user, missing variable, YAML indentation error, shell task with no `changed_when`. Run the playbook and record the error message for each.
2. Fix each fault using only the information in the error messages and verbose output.
3. Add a `debug` task before a template task to verify the variable is defined.
4. Enable `profile_tasks` callback and identify the slowest task.
5. Write a two-paragraph incident note for one of the faults.

## 13. Lesson summary

Troubleshooting Ansible starts with reading the error — not guessing. `UNREACHABLE` means SSH failed; `FAILED` means the module ran but returned failure. Verbosity flags (`-v` to `-vvvv`) reveal increasing levels of connection detail. The `debug` module inspects variable values before they cause downstream failures. The playbook debugger provides an interactive shell at the moment of failure. Shell tasks that always report `changed` and handlers that never fire are common, subtle bugs — both have straightforward fixes once identified.

## 14. Further learning

- Ansible docs: "Debugging playbooks"
- Ansible docs: "Understanding privilege escalation"
- C02-L20: Reading system logs on Linux
