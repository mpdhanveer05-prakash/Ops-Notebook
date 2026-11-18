# LAB13 — A pinned execution environment for Brewbase automation

## Goal

Build an execution environment containing the pinned ansible-core version and the collections the course uses, run `site.yml` through ansible-navigator against the VM estate, and replay the run artefact.

## Prerequisites

- LAB12 complete: tested webserver role
- Podman or Docker installed
- ansible-builder and ansible-navigator installed

## Parts

### Part 1 — Install tools

```bash
pipx install ansible-builder
pipx install ansible-navigator
ansible-builder --version
ansible-navigator --version
```

### Part 2 — Write execution-environment.yml

Create `execution-environment.yml`:
```yaml
version: 3
dependencies:
  ansible_core:
    package_pip: ansible-core==2.19.0
  ansible_runner:
    package_pip: ansible-runner
  galaxy:
    collections:
      - name: community.general
        version: ">=9.0.0,<10.0.0"
      - name: ansible.posix
        version: ">=1.5.0"
      - name: community.docker
        version: ">=3.0.0"
  python:
    - requests
images:
  base_image:
    name: ghcr.io/ansible/community-ee-base:latest
```

### Part 3 — Build the image

```bash
ansible-builder build \
  --file execution-environment.yml \
  --tag brewbase-ee:1.0.0 \
  --verbosity 2

# Verify contents
podman run --rm brewbase-ee:1.0.0 ansible --version
podman run --rm brewbase-ee:1.0.0 ansible-galaxy collection list
```

### Part 4 — Write ansible-navigator.yml

Create `ansible-navigator.yml`:
```yaml
ansible-navigator:
  execution-environment:
    image: brewbase-ee:1.0.0
    enabled: true
    volume-mounts:
      - src: ~/.ssh
        dest: /home/runner/.ssh
        label: z
  mode: stdout
  playbook-artifact:
    enable: true
    save-as: artifacts/run-{time_stamp}.json
```

```bash
mkdir -p artifacts
```

### Part 5 — Run site.yml through ansible-navigator

```bash
ansible-navigator run site.yml \
  --inventory inventory/ \
  --mode stdout

# Second run — confirm changed=0
ansible-navigator run site.yml \
  --inventory inventory/ \
  --mode stdout
```

### Part 6 — Replay the artefact

```bash
ansible-navigator replay $(ls -t artifacts/*.json | head -1)
# Navigate with arrow keys to inspect task details
# Press 0 to open a task, Escape to go back
```

## Validation

- EE image builds without errors
- `ansible-navigator run` completes with the same result as `ansible-playbook`
- Second run reports `changed=0`
- `ansible-navigator replay` loads the artifact and shows the task list

## Cleanup

```bash
podman rmi brewbase-ee:1.0.0
```

## Review checklist

- [ ] `execution-environment.yml` pins ansible-core and collections
- [ ] Image builds successfully
- [ ] `ansible-navigator run` succeeds with same results as ansible-playbook
- [ ] Run artifact saved to `artifacts/`
- [ ] `ansible-navigator replay` shows the task list from the run
