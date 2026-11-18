---
id: C14-L05
title: "Variables, facts and precedence"
course: C14
module: C14-M2
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Variables, facts and precedence

## 1. Lesson introduction

Ansible has over 20 places where you can define a variable. When the same variable is defined in multiple places, one value wins. Understanding this precedence order is essential — getting it wrong silently produces the wrong configuration on some hosts.

This lesson covers every variable source you will use regularly, how facts work, how to register task results and use them later, and how magic variables let one host read another host's data. By the end you will configure the Brewbase orders-api hosts with database connection settings drawn from the db group's host variables and facts.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write playbooks with tasks and handlers | C14-L04 |
| Understand YAML nested structures | C06-L14 |

## 3. Learning objectives

After this lesson you will be able to:

- Define variables in inventories, group_vars, host_vars, plays, roles, and the command line and predict which value wins
- Gather, filter, and use facts, and set custom and cached facts
- Register task results and use them in later tasks
- Use magic variables such as `hostvars`, `groups`, and `inventory_hostname` to configure one host from another's data

## 4. Conceptual explanation

### Simplified precedence ladder

Higher number = higher priority, wins over lower:

| Priority | Source |
|---|---|
| 1 (lowest) | Role defaults (`defaults/main.yml`) |
| 2 | Inventory group_vars |
| 3 | Inventory host_vars |
| 4 | Play vars |
| 5 | Task vars |
| 6 | `set_fact` / `register` |
| 7 | `include_vars` |
| 8 | Extra vars (`-e`) (highest) |

The full ladder has 22 levels but these eight cover almost every real-world case.

### Facts

Facts are variables collected from the managed node at play start by the `setup` module. They describe the host: OS, IP addresses, CPU, memory, disk, network interfaces.

```yaml
# Common facts
ansible_facts['distribution']        # Ubuntu, Rocky
ansible_facts['os_family']           # Debian, RedHat
ansible_facts['default_ipv4']['address']  # primary IP
ansible_facts['hostname']            # short hostname
```

**Filtering facts** speeds up plays:
```yaml
gather_subset:
  - "!all"
  - network       # only network facts
```

**Custom facts** live in `/etc/ansible/facts.d/*.fact` on the managed node (INI or JSON files). Ansible exposes them as `ansible_local.<filename>.<key>`.

### register

```yaml
- name: Check service status
  ansible.builtin.command: systemctl is-active postgresql
  register: pg_status
  changed_when: false

- name: Show result
  ansible.builtin.debug:
    var: pg_status.stdout
```

The `register` result is a dictionary with keys: `rc` (return code), `stdout`, `stderr`, `stdout_lines`, `changed`, `failed`.

### Magic variables

| Variable | Contains |
|---|---|
| `inventory_hostname` | Current host's name in the inventory |
| `hostvars` | All variables for all hosts (access another host's facts) |
| `groups` | Dictionary of group names to host lists |
| `group_names` | List of groups the current host belongs to |
| `play_hosts` | List of hosts in the current play |

## 5. Architecture and working principles

```mermaid
%% C14-D03
graph TD
    EV[Extra vars -e<br/>priority 8]
    SF[set_fact / register<br/>priority 6]
    PV[Play vars<br/>priority 4]
    HV[host_vars<br/>priority 3]
    GV[group_vars<br/>priority 2]
    RD[Role defaults<br/>priority 1]
    WIN[Winning value<br/>used in task]
    EV -->|overrides all| WIN
    SF --> WIN
    PV --> WIN
    HV --> WIN
    GV --> WIN
    RD --> WIN
```

## 6. Real-world engineering examples

**DB host lookup:** The orders-api service needs the database host's IP. Using `hostvars`:
```yaml
db_host: "{{ hostvars[groups['db'][0]]['ansible_facts']['default_ipv4']['address'] }}"
```
This reads the primary IP from the first db group host's facts — the API config is generated correctly even when the IP changes.

**--extra-vars for environment toggle:** `ansible-playbook site.yml -e env=prod` overrides any `env` variable defined in group_vars, making it safe to target different environments from the same playbook.

## 7. Technical demonstration

```yaml
# group_vars/db.yml
db_port: 5432
db_name: brewbase

# host_vars/db-01.yml
db_host: 192.168.64.12
```

```yaml
# playbooks/api.yml
---
- name: Configure orders-api
  hosts: web
  become: true
  vars:
    api_port: 3000

  tasks:
    - name: Gather facts from db group
      ansible.builtin.setup:
      delegate_to: "{{ groups['db'][0] }}"
      delegate_facts: true

    - name: Write API config
      ansible.builtin.template:
        src: templates/api.env.j2
        dest: /etc/brewbase/api.env
        mode: "0640"
      vars:
        db_connection: "postgresql://{{ hostvars[groups['db'][0]]['db_host'] }}:{{ hostvars[groups['db'][0]]['db_port'] }}/{{ hostvars[groups['db'][0]]['db_name'] }}"

    - name: Register API health
      ansible.builtin.command: curl -s http://localhost:{{ api_port }}/health
      register: api_health
      changed_when: false
      failed_when: api_health.rc != 0

    - name: Show API health
      ansible.builtin.debug:
        var: api_health.stdout

    - name: Set custom fact for monitoring
      ansible.builtin.set_fact:
        brewbase_api_running: "{{ api_health.rc == 0 }}"
        cacheable: true
```

```bash
# Prove precedence: group_vars says db_port=5432, override at CLI
ansible-playbook playbooks/api.yml -e db_port=5433 --check
# Check which value wins
ansible web -m ansible.builtin.debug -a "var=db_port"
```

## 8. Hands-on lab

**Lab C14-LAB05:** Let the API servers find the database.

See `labs/LAB05_Let_the_API_servers_find_the_database/README.md`.

**Goal:** Configure orders-api hosts with DB connection settings from db group variables and facts, register a service status check, and complete a precedence quiz.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Undefined variable error | `AnsibleUndefinedVariable` | Check spelling, use `default()` filter: `{{ myvar \| default('fallback') }}` |
| Wrong precedence assumption | Variable has unexpected value | Use `ansible -m debug -a "var=myvar"` to inspect the actual value |
| Facts not available from other hosts | `hostvars` lookup returns empty | Add a fact-gathering task with `delegate_to` and `delegate_facts: true` |
| `register` on a task with `loop` | Result is a list not a single dict | Use `result.results[N]` to access individual loop iteration results |

## 10. Best practices

- Document every public variable in `group_vars/all.yml` with a comment
- Use `default()` filter for optional variables: `{{ port \| default(8080) }}`
- Use `mandatory` filter for required variables: `{{ db_password \| mandatory }}`
- Use `--extra-vars` only for environment-specific overrides that differ per run
- Avoid deeply nested `hostvars` lookups; set a local variable with `set_fact` first

## 11. Knowledge check

1. Which variable source has the highest precedence?
2. What module collects system facts at play start?
3. How do you access the primary IP address of a host from its facts?
4. What does `register` do with a task result?
5. What magic variable holds variables for every host in the inventory?
6. What does `gather_subset: ["!all", "network"]` do?
7. If `db_port` is set to `5432` in `group_vars/db.yml` and to `5433` with `-e db_port=5433`, which value wins?
8. What filter makes a task fail if a variable is not defined?

## 12. Practical assignment

1. Add `db_port: 5432` and `db_name: brewbase` to `group_vars/db.yml`.
2. Write a playbook task on the web group that reads `db_port` from `hostvars[groups['db'][0]]` and writes it to a file at `/etc/brewbase/db.conf`.
3. Run the playbook, then run again and confirm `changed=0`.
4. Override `db_port` with `-e db_port=5433` and verify the file is updated.
5. Register the output of `ansible.builtin.command: hostname -f` and use `debug` to display it.

## 13. Lesson summary

Variables come from many sources; the precedence ladder determines which value wins, with extra vars (`-e`) always at the top. Facts are auto-collected system data. The `register` keyword captures task output for use in later tasks. Magic variables — especially `hostvars`, `groups`, and `inventory_hostname` — allow one host to reference another's data. Together these mechanisms allow playbooks to be fully data-driven and work correctly across heterogeneous environments.

## 14. Further learning

- Ansible docs: "Using Variables" — docs.ansible.com/ansible/latest/playbook_guide/playbooks_variables.html
- Ansible docs: "Special Variables" (magic variables)
- Ansible docs: "Discovering variables: facts and magic variables"
