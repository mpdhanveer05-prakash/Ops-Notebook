# L12 Knowledge Check — Solution

**Q1:** `production` enforces FQCNs, `no_log` on secrets, full argument docs, strict YAML style. `basic` only catches critical correctness and safety issues.

**Q2:** `# noqa: rule-name — reason why it is acceptable`. Both the rule name and the justification are needed.

**Q3:** The role is not idempotent — it makes changes on every run. This is a bug. Find which task changed and add `changed_when` or fix the underlying logic.

**Q4:** PID 1 must be `systemd`. Use geerlingguy's docker images which start systemd as PID 1.

**Q5:** `molecule converge` — applies the role to running containers without creating or destroying.

**Q6:** YAML Ansible task syntax in `molecule/default/verify.yml`. The `ansible` verifier is the default.

**Q7:** `image: geerlingguy/docker-rockylinux9-ansible:latest` in the platform entry.

**Q8:** `molecule test`
