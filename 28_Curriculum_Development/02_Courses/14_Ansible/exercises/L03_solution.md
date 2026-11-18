# L03 Knowledge Check — Solution

**Q1:** `-b` enables `become` (privilege escalation). Default method is `sudo`. The task runs as `root` unless `become_user` specifies another user.

**Q2:** Use `shell` when you need: pipes (`|`), redirects (`>`), `&&`/`||`, shell variables, glob expansion. For everything else, use `command`.

**Q3:** FQCN = `ansible.builtin.copy`. It is unambiguous. Short name `copy` could be shadowed by another collection. FQCNs are required by ansible-lint at the `production` profile.

**Q4:** `--check` = dry run (no changes). `--diff` = show file diff. Use together: `ansible web -m ansible.builtin.copy -a "..." --check --diff`.

**Q5:** `ansible.builtin.package` — it auto-selects the correct package manager based on `ansible_os_family`.

**Q6:** `-s` shows only parameter names and one-line descriptions. Full view includes examples, return values, notes, and version history.

**Q7:** `CHANGED` shown in yellow. Task executed and modified state on the managed node.

**Q8:** `ansible-doc -l ansible.builtin`
