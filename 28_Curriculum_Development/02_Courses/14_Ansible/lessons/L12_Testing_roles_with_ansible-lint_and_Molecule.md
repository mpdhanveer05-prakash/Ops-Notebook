---
id: C14-L12
title: "Testing roles with ansible-lint and Molecule"
course: C14
module: C14-M4
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

# Testing roles with ansible-lint and Molecule

## 1. Lesson introduction

A role that works once is not the same as a role that works reliably. Without automated testing, a change to a role can break Ubuntu support while still passing on Rocky Linux, or introduce a non-idempotent task that only shows up on the third run. **ansible-lint** catches style and correctness violations. **Molecule** runs the role in a container or VM and verifies it converges, is idempotent, and passes explicit assertions.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write roles with defaults and argument_specs | C14-L09 |
| Use Docker or Podman | C12-L07 |
| Understand CI pipeline basics | C11-L05 |

## 3. Learning objectives

After this lesson you will be able to:

- Lint playbooks and roles with ansible-lint profiles and yamllint and fix or justify findings
- Create Molecule scenarios that create, converge, check idempotence, verify, and destroy test instances
- Write verification tests with Ansible assertions or testinfra
- Run lint and Molecule in a CI pipeline on every pull request

## 4. Conceptual explanation

### ansible-lint

ansible-lint analyses playbook and role YAML against a set of rules organised into **profiles**:

| Profile | Description |
|---|---|
| `min` | Only the most critical rules |
| `basic` | Safety and correctness rules |
| `moderate` | + style and best practices |
| `safety` | Security-focused rules |
| `shared` | For roles to be published on Galaxy |
| `production` | All rules — maximum strictness |

```bash
ansible-lint                           # lint everything in current dir
ansible-lint roles/webserver/          # lint one role
ansible-lint --profile production      # use strictest profile
ansible-lint --list-rules              # show all rules
```

Skip a rule with justification:
```yaml
- name: Run legacy script   # noqa: command-instead-of-module
  ansible.builtin.command: /usr/local/bin/legacy-migrate.sh
  changed_when: false
```

### Molecule workflow

```
molecule create     → start test instances
molecule converge   → run the role
molecule idempotence → run again, assert changed=0
molecule verify     → run verification tests
molecule destroy    → remove instances
molecule test       → all of the above in sequence
```

### molecule.yml

```yaml
dependency:
  name: galaxy
  options:
    requirements-file: requirements.yml

driver:
  name: docker

platforms:
  - name: ubuntu-24.04-test
    image: geerlingguy/docker-ubuntu2404-ansible:latest
    pre_build_image: true
  - name: rocky-9-test
    image: geerlingguy/docker-rockylinux9-ansible:latest
    pre_build_image: true

provisioner:
  name: ansible

verifier:
  name: ansible
```

### Verification with assert

```yaml
# molecule/default/verify.yml
- name: Verify webserver role
  hosts: all
  tasks:
    - name: Check nginx is running
      ansible.builtin.service_facts:
    - name: Assert nginx is active
      ansible.builtin.assert:
        that:
          - "'nginx' in services"
          - "services['nginx'].state == 'running'"
        fail_msg: "nginx is not running"

    - name: Check site root exists
      ansible.builtin.stat:
        path: "{{ site_root }}"
      register: site_root_stat
    - name: Assert site root is a directory
      ansible.builtin.assert:
        that: site_root_stat.stat.isdir
```

### Key terms

| Term | Definition |
|---|---|
| ansible-lint | Static analyser for Ansible playbooks and roles |
| Molecule | Framework for testing Ansible roles in isolated environments |
| `noqa` | Inline suppression of a specific ansible-lint rule with justification |
| idempotence step | Molecule re-runs the role and fails if `changed > 0` |
| scenario | A named Molecule test configuration (default is the default scenario) |
| converge | Run the role against the test instances |

## 5. Architecture and working principles

```mermaid
%% C14-D07
graph TD
    PR[Pull Request]
    LINT[ansible-lint<br/>profile: production]
    MOL[molecule test]
    CREATE[molecule create<br/>start containers]
    CONV[molecule converge<br/>run role]
    IDEM[molecule idempotence<br/>run again, changed=0?]
    VER[molecule verify<br/>assertion tests]
    DEST[molecule destroy<br/>remove containers]
    PASS[CI: PASS]
    FAIL[CI: FAIL]
    PR --> LINT
    PR --> MOL
    MOL --> CREATE
    CREATE --> CONV
    CONV --> IDEM
    IDEM --> VER
    VER --> DEST
    LINT -->|0 violations| PASS
    DEST -->|all passed| PASS
    LINT -->|violations| FAIL
    IDEM -->|changed>0| FAIL
    VER -->|assert failed| FAIL
```

## 6. Real-world engineering examples

**Cross-platform failure caught by Molecule:** The webserver role used `ansible.builtin.apt` directly without a when condition. It passed on Ubuntu but failed with `MODULE_FAILURE` on Rocky Linux. Adding a two-platform Molecule scenario caught this immediately. Fix: use `ansible.builtin.package` or add `when: ansible_os_family == 'Debian'`.

**Idempotence failure:** A `community.general.ufw` task fired a handler on every run, not just the first. Molecule's idempotence step showed `changed=1` on the second run. The bug was a handler that always reloaded ufw regardless of whether anything changed.

## 7. Technical demonstration

```bash
# Install Molecule with Docker driver
pipx inject ansible-core molecule molecule-plugins[docker]
# or
pip install molecule molecule-plugins[docker]

# Initialize a Molecule scenario for an existing role
cd roles/webserver
molecule init scenario

# Edit molecule/default/molecule.yml to add both platforms

# Run full test sequence
molecule test

# Run only lint
ansible-lint roles/webserver/

# Run lint at production profile
ansible-lint --profile production roles/webserver/

# Run only converge (faster during development)
molecule converge

# Run only verify
molecule verify

# Keep containers after test for debugging
molecule converge && molecule verify
# molecule destroy  ← run when done
```

```yaml
# .ansible-lint
profile: production
skip_list:
  - yaml[line-length]  # lines > 160 acceptable in this project
warn_list: []
exclude_paths:
  - .git/
  - molecule/
```

## 8. Hands-on lab

**Lab C14-LAB12:** Break the role — it passes once and fails the second time.

See `labs/LAB12_Break_the_role/README.md`.

**Goal:** Fix a webserver role that fails on Rocky Linux, fails Molecule's idempotence step, and has lint violations. Add a two-platform Molecule scenario and wire lint and Molecule into CI.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `noqa` without a comment | ansible-lint warns about unexplained skips | Add an inline comment: `# noqa: rule — reason` |
| systemd not available in container | Molecule fails on service start | Use systemd-capable images (geerlingguy's docker images) |
| Molecule idempotence fails on handler | `changed=1` on second run | Find why the handler fires when it should not |
| `molecule test` deletes containers on failure | Cannot inspect the broken state | Use `molecule converge` during development; `test` for CI |

## 10. Best practices

- Run `ansible-lint` and `yamllint` in CI on every pull request
- Use `molecule test` in CI; use `molecule converge` during development
- Test on all supported platforms (Ubuntu 24.04 and Rocky Linux 9 at minimum)
- Always include the idempotence step — it catches a whole class of bugs
- Write verify tests that check the actual service state, not just file presence

## 11. Knowledge check

1. What does ansible-lint's `production` profile check that `basic` does not?
2. How do you suppress a single lint rule with justification inline?
3. What is the Molecule idempotence step and why is it important?
4. What docker image property makes systemd-based service tests work in a container?
5. What does `molecule converge` do?
6. What verifier writes verification tests in Ansible task syntax?
7. How do you add Rocky Linux 9 as a second test platform in Molecule?
8. What command runs the full Molecule test sequence including create, converge, idempotence, verify, and destroy?

## 12. Practical assignment

1. Install ansible-lint and run it against your webserver role at the `production` profile. Fix all errors; justify any skips with `noqa` comments.
2. Install Molecule with the Docker driver and run `molecule init scenario` in the webserver role.
3. Add two platforms to `molecule.yml`: Ubuntu 24.04 and Rocky Linux 9.
4. Add a `verify.yml` that asserts NGINX is running and the site root directory exists.
5. Run `molecule test` and confirm it passes on both platforms.

## 13. Lesson summary

ansible-lint finds style, correctness, and security issues before code reaches production. Molecule creates throwaway test environments, runs the role, checks idempotence, and runs explicit assertions. Together they catch cross-platform failures, non-idempotent tasks, and broken logic before anything reaches a real server. Running both in CI on every pull request closes the feedback loop so quality problems are caught when they are cheapest to fix.

## 14. Further learning

- ansible-lint docs: ansible-lint.readthedocs.io
- Molecule docs: ansible.readthedocs.io/projects/molecule/
- C11-L05: CI/CD pipelines — integrating lint and Molecule into GitHub Actions
