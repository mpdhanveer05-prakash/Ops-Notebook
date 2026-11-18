# LAB11 — Break the scale-out: twelve hosts, half missing, forty minutes

## Goal

Fix a provided inventory configuration that silently drops half the containers (wrong label key, filter typo) and runs slowly (forks=5, no pipelining, full fact gathering). Record before/after timings.

## Prerequisites

- Docker or Podman running on the control node
- LAB09 complete: collection and roles structure

## Parts

### Part 1 — Start twelve containers

```bash
for ROLE in web api db monitor; do
  for N in 1 2 3; do
    docker run -d \
      --name "${ROLE}-${N}" \
      --label role=${ROLE} \
      --label environment=dev \
      --label project=brewbase \
      -p 0:22 \
      lscr.io/linuxserver/openssh-server:latest
  done
done

docker ps | wc -l   # should show 13 (header + 12 containers)
```

### Part 2 — The broken inventory (do not fix yet)

The provided broken inventory files:

`inventory/brewbase.docker_containers.yml` (broken — wrong docker_host):
```yaml
plugin: community.docker.docker_containers
docker_host: tcp://localhost:2375  # WRONG: should be unix:///var/run/docker.sock
```

`inventory/brewbase.constructed.yml` (broken — wrong label key):
```yaml
plugin: constructed
keyed_groups:
  - key: labels.Role    # WRONG: label is 'role' (lowercase)
    prefix: role
  - key: labels.env     # WRONG: label is 'environment'
    prefix: env
```

### Part 3 — Measure slow run

Temporarily use a fixed docker_host but keep the broken label keys:
```bash
# Fix docker_host only for timing measurement
sed -i 's|tcp://localhost:2375|unix:///var/run/docker.sock|' inventory/brewbase.docker_containers.yml

# ansible.cfg is set to forks=5, pipelining=False, full gather_facts
time ansible -i inventory/ all -m ansible.builtin.setup 2>&1 | tail -5
# Record the time
```

### Part 4 — Diagnose missing hosts

```bash
ansible-inventory -i inventory/ --graph    # half the groups empty
ansible-inventory -i inventory/ --list | python3 -m json.tool | grep -A5 '"role_web"'
docker inspect web-1 --format '{{json .Config.Labels}}'   # check actual labels
```

### Part 5 — Fix the inventory

Fix `brewbase.constructed.yml`:
```yaml
plugin: constructed
keyed_groups:
  - key: labels.role           # correct: lowercase
    prefix: role
  - key: labels.environment    # correct: full word
    prefix: env
```

Verify: `ansible-inventory -i inventory/ --graph` shows all 12 hosts in correct groups.

### Part 6 — Tune for performance

Update `ansible.cfg`:
```ini
[defaults]
forks = 20
gather_subset = min

[ssh_connection]
pipelining = True
```

```bash
time ansible -i inventory/ all -m ansible.builtin.setup
# Record the time — should be at least 50% faster
```

## Validation

- `ansible-inventory --graph` shows all 12 hosts in correct groups
- After tuning: run time at least 50% lower than before
- Document before/after timings in a table

## Cleanup

```bash
docker rm -f $(docker ps -aq --filter label=project=brewbase)
```

## Review checklist

- [ ] All 12 containers appear in correct groups after fix
- [ ] Before timing recorded
- [ ] After timing shows >=50% improvement
- [ ] You identified the two broken inventory keys from `docker inspect` output
