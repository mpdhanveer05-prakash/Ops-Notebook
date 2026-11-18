# L03 Knowledge Check — Answers

1. **What does the `-b` flag do in an ad-hoc command?**
   `-b` enables privilege escalation (become). By default it runs `sudo` on the managed node, allowing the task to run as root or another privileged user.

2. **When should you use `shell` instead of `command`?**
   Use `shell` when you need shell features: pipes (`|`), redirects (`>`, `>>`), logical operators (`&&`, `||`), shell variables (`$HOME`), or glob expansion. For simple commands that don't need these features, use `command`.

3. **What is a Fully Qualified Collection Name and why is it preferred?**
   An FQCN is the full namespace.collection.module name, e.g. `ansible.builtin.copy`. It is preferred because it is unambiguous — if two collections provide a module with the same short name, the FQCN makes clear which one you mean. It also makes automation more robust when the default collection changes.

4. **What flag shows the before-and-after diff for a file change without applying it?**
   `--diff` shows the unified diff. Combined with `--check` (dry run), it gives a full preview without making any changes: `--check --diff`.

5. **Why should you prefer `ansible.builtin.package` over `ansible.builtin.apt` in a multi-distro environment?**
   `ansible.builtin.package` is a generic module that delegates to the correct underlying package manager (apt on Ubuntu/Debian, dnf on Rocky/RHEL, etc.) based on the OS. `ansible.builtin.apt` only works on Debian-based systems and fails on Rocky Linux.

6. **What does `ansible-doc -s ansible.builtin.copy` show?**
   The `-s` (short) flag shows a compact synopsis of the module's parameters with one-line descriptions, without the full examples and notes. Useful for a quick reminder of parameter names.

7. **What output status means Ansible made a change on the remote host?**
   `CHANGED` (shown in yellow). `OK` means the state was already correct and no change was made. `FAILED` means the module could not complete. `UNREACHABLE` means Ansible could not connect to the host.

8. **What command lists all modules available in the `ansible.builtin` collection?**
   `ansible-doc -l ansible.builtin`
