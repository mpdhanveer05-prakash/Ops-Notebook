---
id: C14-L13
title: "Execution environments, ansible-navigator and automation controllers"
course: C14
module: C14-M4
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Execution environments, ansible-navigator and automation controllers

## 1. Lesson introduction

A playbook that works on your laptop may fail in CI because the CI runner has a different ansible-core version, different collection versions, or a different Python environment. **Execution environments** (EEs) are container images that bundle a specific ansible-core version with its collections and Python dependencies, so the same image runs identically everywhere.

This lesson builds an EE, runs playbooks inside it with `ansible-navigator`, and surveys the landscape of automation controllers (AWX, AAP, Semaphore).

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write roles in a collection | C14-L09 |
| Build and use container images | C12-L07 |

## 3. Learning objectives

After this lesson you will be able to:

- Build an execution environment image with `ansible-builder` that pins ansible-core, collections, and Python dependencies
- Run playbooks inside the EE with `ansible-navigator` and inspect runs with replay artefacts
- Explain AWX's release pause, Red Hat Ansible Automation Platform, and what a controller adds
- Describe event-driven automation with rulebooks

## 4. Conceptual explanation

### Why execution environments exist

| Problem | Without EE | With EE |
|---|---|---|
| Dependency drift | Each control node may have different versions | All use the same pinned image |
| Reproducibility | "Works on my machine" | Same image on laptop, CI, controller |
| Isolation | Python conflicts between tools | Containerised; no conflicts |

### execution-environment.yml (version 3)

```yaml
version: 3
build_arg_defaults:
  ANSIBLE_GALAXY_SERVER_LIST: ""
dependencies:
  ansible_core:
    package_pip: ansible-core==2.19.0
  ansible_runner:
    package_pip: ansible-runner
  galaxy:
    collections:
      - name: community.general
        version: ">=9.0.0"
      - name: ansible.posix
        version: ">=1.5.0"
  python:
    - psycopg2-binary
    - requests
  system:
    - libpq-dev [platform:rpm]
    - libpq-dev [platform:dpkg]
images:
  base_image:
    name: ghcr.io/ansible/community-ee-base:2.19
```

Build: `ansible-builder build -t brewbase-ee:1.0.0 --tag-build-arg`

### ansible-navigator

```bash
ansible-navigator run site.yml \
  --execution-environment-image brewbase-ee:1.0.0 \
  --mode stdout \
  --inventory inventory/

# Interactive mode (TUI)
ansible-navigator run site.yml \
  --execution-environment-image brewbase-ee:1.0.0 \
  --mode interactive
```

Settings in `ansible-navigator.yml`:
```yaml
ansible-navigator:
  execution-environment:
    image: brewbase-ee:1.0.0
    enabled: true
  mode: stdout
  playbook-artifact:
    enable: true
    save-as: artifacts/run-{time_stamp}.json
```

Replay a run: `ansible-navigator replay artifacts/run-20261118.json`

### Automation controller landscape

| Tool | Status | Notes |
|---|---|---|
| AWX | Paused since 24.6.1 (2024-07-02) | Open-source; no new releases; use Semaphore instead for FOSS |
| Ansible Automation Platform (AAP) | Active, subscription | Red Hat enterprise product; interactive labs at ansible.com |
| Semaphore | Active, open-source | Community alternative to AWX; available on GitHub |
| Rundeck | Active | Multi-tool; not Ansible-specific |

**What a controller adds:** RBAC (who can run which jobs), credentials storage, schedules (cron-like job runs), audit logs, project sync from Git, inventory sync, workflow templates.

### Event-Driven Ansible

Rulebooks define sources (webhooks, Kafka, Prometheus alerts), rules, and actions (run a playbook, send a notification). Overview only — not in scope for this course.

### Key terms

| Term | Definition |
|---|---|
| Execution environment | Container image with pinned ansible-core, collections, Python deps |
| ansible-builder | Tool that builds EE images from `execution-environment.yml` |
| ansible-navigator | CLI/TUI for running playbooks inside EEs with artifact recording |
| Playbook artifact | JSON record of a run, replayable with ansible-navigator |
| AWX | Open-source automation controller; releases paused since mid-2024 |
| AAP | Ansible Automation Platform — Red Hat's enterprise controller (subscription) |

## 5. Architecture and working principles

```mermaid
%% C14-D08
graph TD
    EEY[execution-environment.yml<br/>pinned versions]
    AB[ansible-builder build]
    EE[brewbase-ee:1.0.0<br/>container image]
    AN[ansible-navigator run]
    HOSTS[Managed hosts]
    ART[Run artifact<br/>JSON replay]
    CTRL[Automation controller<br/>AWX / AAP / Semaphore]
    EEY --> AB
    AB --> EE
    EE --> AN
    AN -->|SSH inside container| HOSTS
    AN --> ART
    EE --> CTRL
    CTRL -->|job runs| HOSTS
```

## 6. Real-world engineering examples

**CI reproducibility:** The CI pipeline builds the EE image on every merge to main, tags it with the git SHA, and pushes it to the registry. All test runs and production runs use the tagged image. When a collection update breaks playbooks, the team can pin the previous version in `execution-environment.yml` and rebuild.

**Replay investigation:** A production run failed at 3 AM. The engineer ran `ansible-navigator replay run-20261118-030045.json` in the morning and stepped through the failed task to find the root cause without touching the production systems.

## 7. Technical demonstration

```bash
# Install ansible-builder and ansible-navigator
pipx install ansible-builder
pipx install ansible-navigator

# Build the execution environment
ansible-builder build \
  --file execution-environment.yml \
  --tag brewbase-ee:1.0.0 \
  --verbosity 2

# Inspect what was built
podman run --rm brewbase-ee:1.0.0 ansible --version
podman run --rm brewbase-ee:1.0.0 ansible-galaxy collection list

# Run a playbook with ansible-navigator
ansible-navigator run site.yml \
  --execution-environment-image brewbase-ee:1.0.0 \
  --mode stdout \
  --inventory inventory/

# Replay the last run
ansible-navigator replay $(ls -t artifacts/*.json | head -1)
```

## 8. Hands-on lab

**Lab C14-LAB13:** A pinned execution environment for Brewbase automation.

See `labs/LAB13_A_pinned_execution_environment/README.md`.

**Goal:** Build an EE, run `site.yml` through ansible-navigator against the VM estate, and replay the run artefact.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| SSH keys not available inside EE | `Permission denied` | Mount `~/.ssh` as a volume or use `--ssh-agent` |
| Inventory not found inside EE | `No hosts matched` | Pass inventory path explicitly or mount the project directory |
| EE image too large | Long build times | Use `community-ee-base` as base; only add needed collections |
| `mode: interactive` without TUI | Blank screen | Use `--mode stdout` in non-interactive environments |

## 10. Best practices

- Pin both ansible-core and collection versions in `execution-environment.yml`
- Tag EE images with the git SHA for traceability
- Save playbook artefacts in CI for post-incident replay
- Use Semaphore instead of AWX for open-source controller needs (AWX releases paused)
- Test the EE image in CI before promoting it to production

## 11. Knowledge check

1. What problem do execution environments solve?
2. What tool builds an execution environment image?
3. What file defines the contents of an execution environment?
4. What does `ansible-navigator replay` do?
5. What is the status of AWX as of late 2024?
6. What does an automation controller add over running ansible-playbook from the CLI?
7. How does ansible-navigator differ from ansible-playbook?
8. What is Event-Driven Ansible and what does a rulebook define?

## 12. Practical assignment

1. Write an `execution-environment.yml` that pins ansible-core 2.19, `community.general >= 9.0`, and `ansible.posix`.
2. Build the image with `ansible-builder build`.
3. Run `ansible-navigator run site.yml --execution-environment-image <tag> --mode stdout` and confirm it succeeds.
4. Enable artifact saving in `ansible-navigator.yml` and replay the saved artifact.
5. Write a paragraph explaining what you would use AWX/AAP for that the CLI does not provide.

## 13. Lesson summary

Execution environments containerise Ansible's dependencies — ansible-core, collections, and Python libraries — ensuring identical behaviour on every control node and CI runner. `ansible-builder` builds EE images from a declarative `execution-environment.yml`. `ansible-navigator` runs playbooks inside EEs and records run artefacts for later replay. The automation controller landscape includes AWX (releases paused), AAP (Red Hat enterprise), and Semaphore (active open-source alternative). Controllers add RBAC, scheduling, credential management, and audit trails to automation at scale.

## 14. Further learning

- Ansible docs: "Building and using execution environments"
- ansible-navigator docs: ansible-navigator.readthedocs.io
- Semaphore: github.com/semaphoreui/semaphore
- Red Hat interactive labs: ansible.com/products/automation-platform/trial
