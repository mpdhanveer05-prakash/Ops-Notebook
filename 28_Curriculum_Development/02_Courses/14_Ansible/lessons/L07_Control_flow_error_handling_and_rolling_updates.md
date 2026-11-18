---
id: C14-L07
title: "Control flow, error handling and rolling updates"
course: C14
module: C14-M2
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

# Control flow, error handling and rolling updates

## 1. Lesson introduction

A playbook that works on one host but breaks halfway through on a second host is a problem. A deployment that takes every web server offline at once is worse. This lesson teaches the control flow tools — `when`, `loop`, `until`, `block/rescue/always`, and `serial` — that make playbooks robust, selective, and safe to run against production fleets.

The capstone is a rolling update: deploy a new orders-api release to two API hosts behind HAProxy, one host at a time, with health checks and automatic rollback if the check fails.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write playbooks with handlers and variables | C14-L05 |
| Understand basic load balancer concepts | C04-L20 |

## 3. Learning objectives

After this lesson you will be able to:

- Use `when`, `loop`, `until`/retries, and `loop_control` to express conditional and repeated work
- Handle failures with `block`, `rescue`, and `always`; stop a run safely with `any_errors_fatal` and `max_fail_percentage`
- Perform a rolling update with `serial`, `delegate_to`, and health checks
- Use `run_once`, `delegate_to`, and `local_action` correctly

## 4. Conceptual explanation

### when — conditionals

```yaml
- name: Install Apache on Debian
  ansible.builtin.package:
    name: apache2
    state: present
  when: ansible_facts['os_family'] == "Debian"
```

Multiple conditions use lists (AND) or `or`:
```yaml
when:
  - ansible_facts['os_family'] == "RedHat"
  - ansible_facts['distribution_major_version'] | int >= 9
```

### loop

```yaml
- name: Create directories
  ansible.builtin.file:
    path: "{{ item }}"
    state: directory
  loop:
    - /var/log/brewbase
    - /etc/brewbase
    - /var/lib/brewbase
```

For dicts: `loop: "{{ my_dict | dict2items }}"` with `item.key` and `item.value`.

`loop_control` customises output:
```yaml
loop_control:
  label: "{{ item.name }}"   # show name instead of whole item
  index_var: idx             # loop counter variable
```

### until / retries — waiting for readiness

```yaml
- name: Wait for API to be healthy
  ansible.builtin.uri:
    url: http://localhost:3000/health
    status_code: 200
  register: health
  until: health.status == 200
  retries: 10
  delay: 5
```

### block / rescue / always

```yaml
- name: Deploy with rollback
  block:
    - name: Stop service
      ansible.builtin.service: { name: orders-api, state: stopped }
    - name: Deploy new binary
      ansible.builtin.copy: { src: orders-api, dest: /usr/local/bin/ }
    - name: Start service
      ansible.builtin.service: { name: orders-api, state: started }
  rescue:
    - name: Rollback to previous version
      ansible.builtin.copy: { src: orders-api.prev, dest: /usr/local/bin/orders-api }
    - name: Start previous version
      ansible.builtin.service: { name: orders-api, state: started }
  always:
    - name: Log deployment attempt
      ansible.builtin.lineinfile:
        path: /var/log/deployments.log
        line: "Deploy attempted {{ ansible_date_time.iso8601 }}"
```

### serial — rolling updates

```yaml
- name: Rolling deployment
  hosts: web
  serial: 1          # one host at a time (can be %, list, or number)
  max_fail_percentage: 0
```

`serial: "30%"` processes 30% of hosts at a time. `serial: [1, 2, "100%"]` does 1 host, then 2, then all remaining.

### Key terms

| Term | Definition |
|---|---|
| `serial` | Number of hosts to process per batch in a rolling update |
| `delegate_to` | Run a task on a different host than the current one |
| `run_once` | Run a task on only one host from the current play |
| `any_errors_fatal` | Stop the entire play if any host fails (default: false) |
| `max_fail_percentage` | Stop the play if the failure percentage exceeds this threshold |
| `strategy` | Execution strategy: `linear` (default) or `free` |

## 5. Architecture and working principles

```mermaid
%% C14-D04
sequenceDiagram
    participant P as Playbook
    participant LB as HAProxy
    participant H1 as api-01
    participant H2 as api-02
    P->>LB: delegate_to: drain api-01
    P->>H1: stop service
    P->>H1: deploy new binary
    P->>H1: start service
    P->>H1: until health check passes
    P->>LB: delegate_to: re-add api-01
    P->>LB: delegate_to: drain api-02
    P->>H2: stop / deploy / start
    P->>H2: until health check passes
    P->>LB: delegate_to: re-add api-02
```

## 6. Real-world engineering examples

**Zero-downtime deploy:** Brewbase deploys orders-api with `serial: 1`. Each iteration: drain the host from HAProxy, stop the service, deploy, start, health-check with `until` retries. If the health check fails three times, the `rescue` block re-deploys the previous binary. HAProxy never routes to a host that failed its health check.

**Multi-distro loop:** A single task installs the correct packages on Ubuntu and Rocky by looping over a list defined per OS family in `group_vars`.

## 7. Technical demonstration

```yaml
# Rolling deployment playbook skeleton
- name: Zero-downtime orders-api rollout
  hosts: web
  serial: 1
  max_fail_percentage: 0
  vars:
    api_binary: /usr/local/bin/orders-api
    api_port: 3000
    lb_host: "{{ groups['lb'][0] }}"

  tasks:
    - name: Drain host from load balancer
      community.general.haproxy:
        state: disabled
        host: "{{ inventory_hostname }}"
        backend: orders_api
        socket: /var/run/haproxy.sock
      delegate_to: "{{ lb_host }}"

    - name: Deploy and restart
      block:
        - name: Stop orders-api
          ansible.builtin.service:
            name: orders-api
            state: stopped

        - name: Deploy new binary
          ansible.builtin.copy:
            src: dist/orders-api
            dest: "{{ api_binary }}"
            mode: "0755"
            backup: true

        - name: Start orders-api
          ansible.builtin.service:
            name: orders-api
            state: started

        - name: Wait for health check
          ansible.builtin.uri:
            url: "http://localhost:{{ api_port }}/health"
            status_code: 200
          register: health
          until: health.status == 200
          retries: 6
          delay: 5

      rescue:
        - name: Restore previous binary
          ansible.builtin.command:
            cmd: "cp {{ api_binary }}.bak {{ api_binary }}"
          notify: start orders-api

    - name: Re-add host to load balancer
      community.general.haproxy:
        state: enabled
        host: "{{ inventory_hostname }}"
        backend: orders_api
        socket: /var/run/haproxy.sock
      delegate_to: "{{ lb_host }}"
```

## 8. Hands-on lab

**Lab C14-LAB07:** Zero-downtime rollout of orders-api.

See `labs/LAB07_Zero-downtime_rollout_of_orders-api/README.md`.

**Goal:** Deploy a new orders-api release to two API hosts behind HAProxy, one host at a time, with health checks. A bad release stops after the first host.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| `serial` not set | All hosts updated simultaneously | Add `serial: 1` or `serial: "30%"` |
| `rescue` block re-raises the original error | Rescue task also fails | The rescue block runs on failure; ensure rescue tasks are independent |
| `delegate_to` with become | Privilege escalation fails on delegate host | Add `become: true` to the delegated task |
| `until` retries exhaust | Task fails after all retries | Increase `retries` or `delay`; check the health endpoint manually |
| `run_once` with `serial` | Runs once per batch not once total | Understand that `run_once` runs once per play, not once per batch |

## 10. Best practices

- Always combine `serial` with `max_fail_percentage: 0` for zero-downtime deployments
- Use `block/rescue/always` for any task sequence that must roll back on failure
- Use `until` for health checks — never `pause` with a fixed wait time
- Keep `delegate_to` tasks close to the tasks they serve; document which host they run on
- Test rolling updates on the staging estate before production

## 11. Knowledge check

1. What does `serial: 1` do in a play?
2. How do you run a task only on the first host in the `db` group?
3. What is the difference between `block` and `rescue`?
4. What does `any_errors_fatal: true` do?
5. How does `until` differ from a standard retry?
6. What does `delegate_to` do?
7. In a `loop`, how do you limit the output to show only the item's `name` key?
8. What is `max_fail_percentage` and when would you set it to 25?

## 12. Practical assignment

1. Write a playbook with `serial: 1` that deploys a file to web hosts one at a time, logging each deployment to `/var/log/deploy.log` in the `always` block.
2. Add a `when` condition that skips the deploy task on Rocky Linux hosts.
3. Add a `loop` over a list of three packages and install them all.
4. Add an `until` health check that polls `http://localhost/` with a 3-second delay and 5 retries.
5. Test that if the health check fails, the `rescue` block runs.

## 13. Lesson summary

Control flow in Ansible playbooks combines `when` for conditionals, `loop` for iteration, `until`/retries for polling, and `block/rescue/always` for structured error handling. Rolling updates use `serial` to process hosts in batches, `delegate_to` to manage the load balancer, and `until` for health checks. Together these patterns enable zero-downtime deployments that automatically roll back on failure — a production-grade capability built entirely in YAML.

## 14. Further learning

- Ansible docs: "Loops", "Conditionals", "Error handling", "Delegation"
- Ansible docs: "Strategies and rolling updates"
- C11 CI/CD — integrating rolling updates into pipelines
