# C14 Configuration Management with Ansible

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons are not written yet. Nothing in this course has been tested end to end.
> Part C, DevOps engineering core · Level: beginner → intermediate · About 40 hours · 16 lessons · 15 labs · 4 broken-environment labs

Provisioning gives you servers; something still has to install packages, write configuration, manage services and
users, rotate secrets and roll out releases across all of them in the same way. Ansible is the most widely used tool
for that job, and it is especially common in IT-services and infrastructure roles. In this course you build a small
estate of local VMs and configure the Brewbase web tier, APIs and PostgreSQL with playbooks, Jinja2 templates and
roles; protect secrets with Ansible Vault; scale out with dynamic inventories; test with ansible-lint and Molecule;
run reproducibly in execution environments; manage Windows Server; and hand off cleanly from Terraform/OpenTofu.
The idempotent second run (`changed=0`) is the acceptance test throughout.

## Who this course is for

- Learners on the Infrastructure path (core) and the DevOps path (recommended), particularly those targeting
  IT-services employers where Ansible is frequently requested
- Linux and Windows administrators who repeat the same configuration on many servers
- DevOps engineers who provision with Terraform/OpenTofu and need to configure what they provision
- Engineers maintaining existing Ansible code who want to test and modernise it

## What you will be able to do

- Explain configuration drift, convergence and idempotence, and how Ansible works over SSH and WinRM
- Organise hosts in static and dynamic inventories with group and host variables
- Write idempotent playbooks with handlers, facts, conditionals, loops, blocks and Jinja2 templates
- Perform rolling, health-checked updates behind a load balancer
- Package automation as roles and collections, and keep secrets in Ansible Vault or an external store
- Test roles with ansible-lint and Molecule in CI, and run them from a pinned execution environment
- Configure Windows Server with the same workflow
- Combine Terraform/OpenTofu, Packer and Ansible, and compare Ansible with Puppet, Chef and Salt
- Diagnose connection, privilege, variable, template, idempotence and performance problems

## How the course is organised

| Module | Title | Lessons | Hours | Broken-environment lab |
|---|---|---|---|---|
| C14-M1 | Configuration management and the Ansible model | L01-L03 | 5.0 | – (foundations) |
| C14-M2 | Playbooks | L04-L08 | 10.25 | LAB08 the Friday release playbook fails |
| C14-M3 | Reuse, secrets and scale | L09-L11 | 6.0 | LAB11 twelve hosts, half missing, forty minutes |
| C14-M4 | Quality and operations | L12-L13 | 4.5 | LAB12 it passes once and fails the second time |
| C14-M5 | Windows, provisioning tools and the wider landscape | L14-L16 | 6.0 | LAB15 provisioned but never configured |

Lesson detail: `Course_Syllabus.md` (generated). Objectives: `Learning_Objectives.md`. Optional reading:
`Further_Reading.md`.

## Time

- Lessons and labs: about 32 hours
- Practical assignments and skill validations: about 8 hours
- Project P09 (Ansible automation): 1-2 weeks part-time on top

At 6 hours a week, plan on about 7 weeks.

## Environment you need

- A Linux, macOS or WSL2 control node with Python 3 and pipx
- A current ansible-core release (the course is planned against the 2.19+ line), ansible-lint, Molecule,
  ansible-navigator and ansible-builder
- Three local VMs (two Ubuntu Server 24.04, one Rocky Linux 9) via Multipass, VirtualBox or Hyper-V, about 1 GB RAM each
- Podman or Docker for Molecule, execution environments and the container-based scale-out lab
- Module 5: a Windows Server 2025 (or 2022) evaluation VM with 4 GB RAM; OpenTofu or Terraform for the handoff lab
- 16 GB host RAM recommended when the Windows VM runs alongside the Linux VMs

**Cost: free.** Everything is local; Windows Server is used under its evaluation licence.

## How to study it

1. Commit your Ansible project to Git from the first lab; each module refactors the previous one.
2. Run every playbook twice. If the second run reports changes, the playbook is not finished.
3. Use `--check --diff` before every change to a shared or "production" group.
4. In broken-environment labs, start from the failed run log; raise verbosity step by step and record the evidence
   before changing anything. Never "fix" by disabling host key checking or adding `ignore_errors`.
5. Finish with skill validations C14-SV1 to SV3 and project P09.

Experienced learners can test out of modules: see `Prerequisites.md`.

## Where this course sits

- **Before:** C02 Linux and C06 Bash (required); C05 Python, C04 Networking and C09 Git (recommended)
- **Alongside:** C13 Terraform and OpenTofu (provisioning and Packer), C03/C07 (Windows administration and remoting)
- **After:** C24 Infrastructure Engineering applies Ansible at enterprise scale; C11 pipelines run its tests

## Files in this folder

| File | What it is |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course matters, how it is taught, out-of-scope topics, currency notes |
| `Prerequisites.md` | Required knowledge, self-assessment, skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated; do not edit |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |

## Status

Draft syllabus. Lessons, labs, diagrams and assessments are `planned`. Nothing has been executed or validated.
