# L01 Knowledge Check — Solution (Full Worked Answers)

**Q1: What is configuration drift and what causes it?**

Configuration drift is the state where servers in a fleet have diverged from each other and from their documented or intended state due to untracked manual changes. Causes include: emergency fixes applied directly on the server and not recorded in playbooks, package updates applied to some hosts but not others, security hardening steps applied inconsistently, and developers or operations staff making "quick" changes that become permanent.

**Q2: What does idempotence mean for a configuration management task?**

An idempotent operation produces the same outcome regardless of how many times it is applied. For Ansible, a task is idempotent when it first checks the current state and only makes a change if the current state differs from the desired state. Example: `ansible.builtin.user name=brewbase state=present` checks whether the user exists; if yes, it reports `ok`; if no, it creates the user and reports `changed`.

**Q3: Name the two transport protocols Ansible uses to reach managed nodes.**

- **SSH** (OpenSSH, port 22 by default) for Linux, macOS, and BSD managed nodes
- **WinRM over HTTPS** (port 5986) for Windows managed nodes. OpenSSH for Windows is an alternative when WinRM cannot be used.

**Q4: What is the difference between a module and a plugin in Ansible?**

| | Module | Plugin |
|---|---|---|
| Runs on | Managed node | Control node |
| Purpose | Does work on the target (install, copy, restart) | Extends Ansible core (inventory discovery, output formatting, connection handling) |
| Examples | `ansible.builtin.package`, `ansible.builtin.copy` | `aws_ec2` inventory plugin, `yaml` callback plugin |

**Q5: Why does Ansible require Python on the managed node?**

Ansible's default operation is to copy a small Python program (the module) to `/tmp` on the managed node, run it with the managed node's Python interpreter, collect the JSON output, and delete the program. Without Python, the module cannot execute. Exceptions: `raw` runs shell commands without Python, and `script` transfers and runs any script.

**Q6: What is the difference between the push model and the pull model?**

- **Push (Ansible):** The control node initiates SSH connections outward to managed nodes and applies changes immediately. Good for ad-hoc tasks and simple estates. No agent to maintain.
- **Pull (Puppet, Chef):** An agent on each managed node periodically polls a central server for its catalog and applies changes locally. Good for large fleets where agents can self-heal independently of the control node being available.

**Q7: A shell script creates a user with `useradd`. Why is this not idempotent?**

`useradd` does not check whether the user already exists before trying to create it. On the first run it succeeds. On the second run it exits with code 9 (`UID_MIN`, "username already in use") and the script may abort or continue with side effects. To make it idempotent you would need to wrap it: `id brewbase &>/dev/null || useradd brewbase`. Ansible's `user` module does this check automatically.

**Q8: What command would you run to preview changes without applying them?**

```bash
ansible-playbook site.yml --check --diff
```

- `--check` (dry-run): Ansible reports what it *would* change but does not apply any change. Some modules do not support check mode and will be skipped.
- `--diff`: For modules that modify files, Ansible shows a unified diff of the before and after content.
- Together they give a safe preview suitable for reviewing before applying changes to production.
