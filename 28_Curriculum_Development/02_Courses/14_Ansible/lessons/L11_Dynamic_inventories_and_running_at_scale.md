---
id: C14-L11
title: "Dynamic inventories and running at scale"
course: C14
module: C14-M3
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Dynamic inventories and running at scale

## 1. Lesson introduction

A static inventory becomes a maintenance burden as infrastructure grows. When servers are created and destroyed daily by cloud automation, keeping an INI or YAML file up to date is not viable. **Dynamic inventories** solve this by querying the actual infrastructure state at run time.

This lesson covers inventory plugins, the constructed plugin for grouping and variable assignment, and performance tuning (forks, pipelining, fact caching) that matters when you scale from three VMs to thirty containers or three hundred cloud instances.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write and use static inventories with group_vars | C14-L10 |
| Use Docker or Podman to run containers | C12-L07 |

## 3. Learning objectives

After this lesson you will be able to:

- Build inventories from external sources with inventory plugins using `keyed_groups` and `compose`
- Combine static and dynamic sources in one inventory directory
- Tune run time with forks, pipelining, fact caching, and `gather_subset`
- Diagnose missing hosts and slow runs

## 4. Conceptual explanation

### Inventory plugins

Inventory plugins replace legacy inventory scripts. Configure them with YAML files ending in a plugin-specific suffix:

| Plugin | File suffix | Source |
|---|---|---|
| `aws_ec2` | `*.aws_ec2.yml` | AWS EC2 instances |
| `azure_rm` | `*.azure_rm.yml` | Azure VMs |
| `gcp_compute` | `*.gcp_compute.yml` | GCP instances |
| `community.docker.docker_containers` | `*.docker_containers.yml` | Local Docker containers |
| `constructed` | `*.constructed.yml` | Group/compose from other sources |

### community.docker.docker_containers for local practice

```yaml
# inventory/brewbase.docker_containers.yml
plugin: community.docker.docker_containers
docker_host: unix:///var/run/docker.sock
```

This discovers all running containers as managed nodes.

### keyed_groups and compose

```yaml
# inventory/brewbase.constructed.yml
plugin: constructed
groups:
  web: "'web' in (labels | default({}))"
  db: "'db' in (labels | default({}))"
keyed_groups:
  - key: labels.env
    prefix: env
compose:
  ansible_host: networks.bridge.IPAddress
  ansible_user: "'root'"
```

### Combined inventory directory

```
inventory/
  hosts.yml              # static hosts
  brewbase.docker_containers.yml  # dynamic source
  brewbase.constructed.yml        # grouping on top
  group_vars/
    all.yml
```

Pass the directory: `ansible-playbook -i inventory/ site.yml`

### Performance tuning

```ini
# ansible.cfg
[defaults]
forks = 20                    # parallel connections (default: 5)
gather_facts = smart          # only gather facts if not cached

[ssh_connection]
pipelining = True             # reduce SSH round trips (requires no requiretty in sudoers)
control_path_dir = /tmp/.ansible/cp
```

**Fact caching** stores facts between runs:
```ini
[defaults]
fact_caching = jsonfile
fact_caching_connection = /tmp/ansible-facts
fact_caching_timeout = 7200
```

**gather_subset** limits which facts are collected:
```yaml
gather_facts: true
gather_subset:
  - "!all"
  - min        # hostname, OS, Python
  - network    # + network facts
```

### Key terms

| Term | Definition |
|---|---|
| Inventory plugin | A Python plugin that generates inventory from an external source |
| keyed_groups | Auto-creates groups from attribute values in the inventory source |
| compose | Assigns variable values by composing expressions from source attributes |
| Pipelining | Sends multiple SSH operations in one connection (requires sudo without tty) |
| Fact caching | Stores gathered facts on disk or in Redis between runs |
| `forks` | Number of hosts Ansible processes in parallel |

## 5. Architecture and working principles

```mermaid
%% C14-L11-concept
graph LR
    DOC[docker_containers plugin]
    CON[constructed plugin]
    STA[hosts.yml static]
    DIR[inventory/ directory]
    ANS[Ansible engine]
    DOC -->|12 containers| DIR
    STA -->|3 VMs| DIR
    CON -->|groups from labels| DIR
    DIR --> ANS
    ANS -->|forks=20 pipelining| M1[Hosts in parallel]
```

## 6. Real-world engineering examples

**Container-based scale test:** Twelve SSH-enabled containers labelled by role and environment are discovered with `docker_containers` and grouped with `constructed`. Running with `forks=20` and `pipelining=true` completes the full fact gathering in eight seconds instead of forty.

**Cloud dynamic inventory:** An `aws_ec2.yml` plugin discovers all EC2 instances tagged `project=brewbase`. `keyed_groups` on the `env` tag creates `env_dev`, `env_prod` groups automatically.

## 7. Technical demonstration

```bash
# Start twelve test containers
for ROLE in web api db; do
  for N in 1 2 3 4; do
    docker run -d --name "${ROLE}-${N}" \
      --label role=${ROLE} \
      --label env=dev \
      linuxserver/openssh-server
  done
done

# inventory/brewbase.docker_containers.yml
# plugin: community.docker.docker_containers
# docker_host: unix:///var/run/docker.sock

ansible-inventory -i inventory/ --graph
ansible -i inventory/ all -m ansible.builtin.ping

# Measure run time before tuning
time ansible -i inventory/ all -m ansible.builtin.setup

# Enable pipelining and increase forks
# ansible.cfg: forks=20, pipelining=True
time ansible -i inventory/ all -m ansible.builtin.setup

# Enable fact caching and run twice
ansible-playbook -i inventory/ site.yml  # first run: gathers facts
ansible-playbook -i inventory/ site.yml  # second run: uses cache
```

```bash
# Debug missing hosts
ansible-inventory -i inventory/ --graph    # check group membership
ansible-inventory -i inventory/ --list     # full JSON — look for missing hosts
ansible -i inventory/ all --list-hosts     # count hosts
```

## 8. Hands-on lab

**Lab C14-LAB11:** Break the scale-out — twelve hosts, half missing, forty minutes.

See `labs/LAB11_Break_the_scale-out/README.md`.

**Goal:** Fix a provided inventory configuration that silently drops half the hosts (wrong label key, filter typo) and runs slowly (low forks, no pipelining, full fact gathering). Record before/after timings.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wrong label key in keyed_groups | Group empty | Check actual container labels with `docker inspect` |
| `pipelining = True` with `requiretty` | Become fails | Add `Defaults !requiretty` to sudoers for the ansible user |
| Fact cache stale after host rebuild | Wrong facts used | Delete the cache file or set a shorter `fact_caching_timeout` |
| `forks` too high for the control node | SSH connection exhaustion | Start with 20; increase cautiously; check system limits |

## 10. Best practices

- Use `ansible-inventory --graph` to verify group membership before running playbooks
- Enable pipelining for all non-Windows environments (requires `Defaults !requiretty`)
- Use fact caching for large fleets where facts change rarely
- Profile runs with `profile_tasks` to identify the slowest tasks before tuning
- Combine static (jump hosts, special hosts) and dynamic (cloud instances, containers) in one inventory directory

## 11. Knowledge check

1. What is the difference between an inventory plugin and a legacy inventory script?
2. What does `keyed_groups` do in a constructed inventory plugin?
3. What does `compose` do in a constructed inventory plugin?
4. Why might `pipelining = True` break sudo on some hosts?
5. What does `fact_caching = jsonfile` do?
6. What is the default `forks` value and why would you change it?
7. What command shows the inventory as a JSON structure for debugging?
8. What `gather_subset` value collects only the minimum facts needed?

## 12. Practical assignment

1. Start four Docker containers labelled with `role=web` and `role=db`.
2. Write a `docker_containers.yml` inventory plugin file to discover them.
3. Write a `constructed.yml` file that creates `web` and `db` groups from the `role` label.
4. Run `ansible-inventory --graph` and verify the groups.
5. Enable `pipelining = True` and `forks = 10` and time `ansible all -m setup`. Compare to default settings.

## 13. Lesson summary

Inventory plugins replace static files for dynamic infrastructure by querying the actual state at run time. The `constructed` plugin layers grouping and variable composition on top of any other source. Performance improvements — forks, pipelining, fact caching, and selective `gather_subset` — can reduce run time by 50% or more on larger fleets. `ansible-inventory --graph` and `--list` are the first tools to reach for when hosts appear missing or in wrong groups.

## 14. Further learning

- Ansible docs: "Using inventory plugins"
- community.docker collection documentation
- Ansible docs: "Optimizing Ansible performance"
