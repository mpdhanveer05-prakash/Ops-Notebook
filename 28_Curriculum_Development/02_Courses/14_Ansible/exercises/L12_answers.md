# L12 Knowledge Check — Answers

1. **What does ansible-lint's `production` profile check that `basic` does not?**
   The `production` profile enforces all rules including fully qualified collection names (FQCNs) on all module references, `no_log` on tasks with secrets, complete argument documentation, and stricter YAML style rules. `basic` focuses on critical correctness and safety rules only.

2. **How do you suppress a single lint rule with justification inline?**
   Add `# noqa: rule-name` as a comment on the task with an explanation: `# noqa: command-instead-of-module — legacy migration script has no module equivalent`

3. **What is the Molecule idempotence step and why is it important?**
   After `converge` runs the role once, `idempotence` runs it again on the same containers and fails if any task reports `changed`. It catches tasks that always change state (non-idempotent), handlers that fire when they should not, and operations that modify state on every run.

4. **What docker image property makes systemd-based service tests work in a container?**
   The image must have `systemd` as PID 1 and have been built to support it (e.g. geerlingguy's docker-ubuntu2404-ansible images). Regular Alpine or slim images do not have systemd and service tasks will fail.

5. **What does `molecule converge` do?**
   It runs only the `converge` step — applies the role to the test containers that must already exist from `molecule create`. Used during development to quickly iterate on role changes without destroying and recreating containers.

6. **What verifier writes verification tests in Ansible task syntax?**
   The `ansible` verifier (default) uses a `molecule/default/verify.yml` playbook with standard Ansible tasks and `ansible.builtin.assert`. The `testinfra` verifier uses Python pytest code instead.

7. **How do you add Rocky Linux 9 as a second test platform in Molecule?**
   Add a second entry to the `platforms:` list in `molecule/default/molecule.yml`:
   ```yaml
   - name: rocky-9-test
     image: geerlingguy/docker-rockylinux9-ansible:latest
     pre_build_image: true
   ```

8. **What command runs the full Molecule test sequence?**
   `molecule test` — runs create, prepare, converge, idempotence, side-effect, verify, cleanup, destroy in sequence.
