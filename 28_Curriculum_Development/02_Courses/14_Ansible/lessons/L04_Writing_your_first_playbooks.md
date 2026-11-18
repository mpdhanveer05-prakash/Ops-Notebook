---
id: C14-L04
title: "Writing your first playbooks"
course: C14
module: C14-M2
lesson_number: 4
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 120
---

# Writing your first playbooks

## 1. Lesson introduction

Ad-hoc commands are great for one-off queries, but every change you make to your infrastructure should be repeatable, reviewable, and stored in version control. A **playbook** is a YAML file that describes one or more plays, each containing an ordered list of tasks to run against a set of hosts. It is the primary unit of Ansible automation.

This lesson teaches you to write a complete playbook that installs NGINX, deploys a configuration file, and uses a handler to reload NGINX only when the configuration changes. You will run it twice and show that the second run reports `changed=0` — the idempotent second run is the acceptance test used throughout this course.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Run ad-hoc commands and read module docs | C14-L03 |
| Write valid YAML with nested lists and maps | C06-L14 |

## 3. Learning objectives

After this lesson you will be able to:

- Write playbooks with plays, tasks, become, and handlers that configure a service idempotently
- Run playbooks with syntax checks, check mode, diff, tags, limits, and step mode
- Control change reporting with `changed_when` and `failed_when` for command-style tasks
- Prove idempotence by showing a second run reports zero changes

## 4. Conceptual explanation

### Playbook structure

```
Playbook
└── Play (hosts + settings)
    ├── Tasks (ordered list of module calls)
    └── Handlers (tasks triggered by notify)
```

A **play** maps a set of hosts to a set of tasks. A **task** calls one module with arguments. A **handler** is a task that runs at the end of a play only if notified — typically used to restart or reload a service after a configuration file changes.

### Key terms

| Term | Definition |
|---|---|
| Play | A mapping of hosts to tasks; runs top to bottom |
| Task | One module call with a name and arguments |
| Handler | A task that runs once at play end, only when notified |
| notify | A task-level key that names the handler to trigger |
| gather_facts | Whether Ansible collects system facts before running tasks (default: true) |
| become | Privilege escalation at play or task level |
| tags | Labels applied to tasks for selective execution |
| changed_when | Override when a task reports `changed` |
| failed_when | Override when a task reports `failed` |

### Handlers

Handlers solve a common problem: "reload NGINX only if the config file actually changed." Without handlers you would restart NGINX on every run. With a handler, the task notifies `reload nginx` and the handler runs once at the end of the play — but only if the task reported `changed`.

```yaml
tasks:
  - name: Deploy NGINX config
    ansible.builtin.template:
      src: nginx.conf.j2
      dest: /etc/nginx/nginx.conf
    notify: reload nginx

handlers:
  - name: reload nginx
    ansible.builtin.service:
      name: nginx
      state: reloaded
```

### changed_when and failed_when

Command-style tasks (`command`, `shell`) always report `changed` because Ansible cannot know whether the command made a change. Use `changed_when` to tell Ansible what actually indicates a change:

```yaml
- name: Check if service needs migration
  ansible.builtin.command: myapp --check-migration
  register: migration_check
  changed_when: migration_check.rc == 1
  failed_when: migration_check.rc > 1
```

## 5. Architecture and working principles

```mermaid
%% C14-D02
graph TD
    P[ansible-playbook site.yml]
    PL[Play: hosts=web]
    T1[Task: install nginx]
    T2[Task: deploy config]
    T3[Task: ensure nginx started]
    H[Handler: reload nginx]
    P --> PL
    PL --> T1
    T1 --> T2
    T2 -->|notify if changed| H
    T2 --> T3
    T3 --> H
    H -->|runs once at play end if notified| H
```

## 6. Real-world engineering examples

**Brewbase web tier:** The web playbook installs NGINX, deploys the React build, writes the NGINX virtual host config, and opens the firewall. On first run: `changed=5`. On subsequent runs: `changed=0`. When only the NGINX config changes, the handler reloads NGINX — no restart, no downtime.

**Demonstrating idempotence to a new team:** A team switching from shell scripts was skeptical. The engineer ran the playbook, then ran it again live in a demo. The second run showed `ok=5 changed=0` and nothing restarted. The team was convinced.

## 7. Technical demonstration

```yaml
# playbooks/web.yml
---
- name: Configure Brewbase web servers
  hosts: web
  become: true
  vars:
    nginx_port: 80
    site_root: /var/www/brewbase

  tasks:
    - name: Install nginx
      ansible.builtin.package:
        name: nginx
        state: present

    - name: Create site root directory
      ansible.builtin.file:
        path: "{{ site_root }}"
        state: directory
        owner: www-data
        group: www-data
        mode: "0755"

    - name: Deploy NGINX virtual host config
      ansible.builtin.template:
        src: templates/brewbase.conf.j2
        dest: /etc/nginx/sites-available/brewbase.conf
        mode: "0644"
      notify: reload nginx

    - name: Enable NGINX site
      ansible.builtin.file:
        src: /etc/nginx/sites-available/brewbase.conf
        dest: /etc/nginx/sites-enabled/brewbase.conf
        state: link
      notify: reload nginx

    - name: Ensure nginx is started and enabled
      ansible.builtin.service:
        name: nginx
        state: started
        enabled: true

  handlers:
    - name: reload nginx
      ansible.builtin.service:
        name: nginx
        state: reloaded
```

```bash
# Syntax check
ansible-playbook playbooks/web.yml --syntax-check

# Dry run with diff
ansible-playbook playbooks/web.yml --check --diff

# Run the playbook
ansible-playbook playbooks/web.yml

# Run again — expect changed=0
ansible-playbook playbooks/web.yml

# Run only tasks tagged 'config'
ansible-playbook playbooks/web.yml --tags config

# Run from a specific task
ansible-playbook playbooks/web.yml --start-at-task "Deploy NGINX virtual host config"

# Step through tasks interactively
ansible-playbook playbooks/web.yml --step

# Limit to one host
ansible-playbook playbooks/web.yml --limit web-01
```

## 8. Hands-on lab

**Lab C14-LAB04:** Configure the Brewbase web servers.

See `labs/LAB04_Configure_the_Brewbase_web_servers/README.md`.

**Goal:** Write a playbook that installs NGINX on the web group, deploys the Brewbase static site, configures the firewall, and reloads NGINX through a handler only when configuration changes. Second run must report `changed=0`.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Handler name doesn't match `notify` | Handler never runs | Handler `name:` must exactly match the `notify:` string (case-sensitive) |
| Duplicate handler notifications | Handler runs multiple times per play | Handlers run once regardless of how many times notified — this is correct behaviour |
| `shell` task always reporting `changed` | Misleading run reports | Add `changed_when: false` or use a proper condition |
| YAML indentation error | `yaml.scanner.ScannerError` | Use 2-space indent; validate with `--syntax-check` |
| Forgetting `become: true` | `Permission denied` on privileged tasks | Add `become: true` at play or task level |

## 10. Best practices

- Run `--syntax-check` before every apply
- Run `--check --diff` before applying to production
- Name every task with a present-tense description of the resulting state
- Keep handlers at the bottom of each play; use `flush_handlers` only when needed mid-play
- Prove idempotence: a second run with `changed=0` is the acceptance test
- Tag tasks logically (`install`, `config`, `service`) for selective runs

## 11. Knowledge check

1. What is a handler and when does it run?
2. What is the difference between a task and a handler?
3. What does `notify` do in a task?
4. How do you run only tasks tagged `config` in a playbook?
5. Why does a `shell` task always report `changed` and how do you fix it?
6. What does `--syntax-check` verify?
7. What does `gather_facts: false` do and when would you use it?
8. What command-line flag runs the playbook interactively, one task at a time?

## 12. Practical assignment

1. Write `playbooks/web.yml` that installs NGINX, creates `/var/www/brewbase`, deploys an `index.html`, and ensures NGINX is started. Include a handler that reloads NGINX when the config changes.
2. Run `--syntax-check` to validate the YAML.
3. Run with `--check --diff` and review the preview.
4. Apply the playbook and record the PLAY RECAP.
5. Run the playbook a second time and confirm `changed=0`.
6. Change the `index.html` content and re-run. Confirm only the copy task reports `changed` and the handler fires.

## 13. Lesson summary

Playbooks are the primary unit of Ansible automation. A play maps hosts to tasks; tasks call modules; handlers respond to task notifications. The key patterns — using `notify` to trigger handlers only on change, using `changed_when` for command tasks, running `--check --diff` before applying — keep automation safe and readable. The definitive acceptance test is a second run that reports `changed=0`.

## 14. Further learning

- Ansible docs: "Working with playbooks" — docs.ansible.com/ansible/latest/playbook_guide/
- Ansible docs: "Handlers: running operations on change"
- Book: *Ansible for DevOps*, Chapter 4 (handlers and idempotence)
