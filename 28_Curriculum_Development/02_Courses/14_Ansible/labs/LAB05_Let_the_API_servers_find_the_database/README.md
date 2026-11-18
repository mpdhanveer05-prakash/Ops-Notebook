# LAB05 — Let the API servers find the database

## Goal

Configure orders-api hosts with database connection settings drawn from the db group's host variables and facts. Register a service status check. Complete a precedence quiz by predicting then verifying values.

## Prerequisites

- LAB04 complete: web playbook working

## Parts

### Part 1 — Set up db group variables

`inventory/group_vars/db.yml`:
```yaml
db_port: 5432
db_name: brewbase
db_user: brewbase_app
```

`inventory/host_vars/db-01.yml`:
```yaml
db_host: 192.168.64.12   # replace with actual db-01 IP
```

### Part 2 — Write the API configuration playbook

Create `playbooks/api.yml`:
```yaml
---
- name: Configure orders-api
  hosts: web
  become: true
  tasks:
    - name: Ensure /etc/brewbase directory exists
      ansible.builtin.file:
        path: /etc/brewbase
        state: directory
        mode: "0750"

    - name: Write API database config
      ansible.builtin.copy:
        dest: /etc/brewbase/db.conf
        content: |
          DB_HOST={{ hostvars[groups['db'][0]]['db_host'] }}
          DB_PORT={{ hostvars[groups['db'][0]]['db_port'] }}
          DB_NAME={{ hostvars[groups['db'][0]]['db_name'] }}
        mode: "0640"

    - name: Verify config was written
      ansible.builtin.command: cat /etc/brewbase/db.conf
      register: db_conf_content
      changed_when: false

    - name: Display config
      ansible.builtin.debug:
        var: db_conf_content.stdout_lines
```

### Part 3 — Run and verify

```bash
ansible-playbook playbooks/api.yml
# Second run — confirm changed=0
ansible-playbook playbooks/api.yml

# Check the config on web-01
ansible web -m ansible.builtin.command -a "cat /etc/brewbase/db.conf"
```

### Part 4 — Precedence quiz

Predict which value you will see, then verify:

1. `db_port` with no override: ____
2. `db_port` with `-e db_port=9999`: ____
3. Add `db_port: 9876` to `inventory/group_vars/all.yml`; now what wins, all or db group? ____

```bash
ansible db -m ansible.builtin.debug -a "var=db_port"
ansible db -m ansible.builtin.debug -a "var=db_port" -e db_port=9999
```

## Validation

- `/etc/brewbase/db.conf` on web hosts contains the correct db-01 IP and port
- Second run reports `changed=0`
- Precedence quiz predictions match observed values

## Cleanup

```bash
ansible web -m ansible.builtin.file -a "path=/etc/brewbase state=absent" -b
```

## Review checklist

- [ ] `db.conf` on web hosts contains the db-01 IP and correct port
- [ ] Second run reports `changed=0`
- [ ] You explained why group_vars/db wins over group_vars/all
- [ ] You confirmed extra vars override group_vars
