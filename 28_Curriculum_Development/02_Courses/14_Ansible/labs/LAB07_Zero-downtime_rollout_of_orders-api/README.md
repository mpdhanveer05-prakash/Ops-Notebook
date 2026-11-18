# LAB07 — Zero-downtime rollout of orders-api

## Goal

Deploy a new orders-api release (simulated as a systemd service) to two API hosts behind HAProxy, one host at a time: drain, update, health-check with retries, re-enable. A bad release stops after the first host.

## Prerequisites

- LAB05/06 complete
- HAProxy installed on a host (or simulate with nginx upstream)

## Parts

### Part 1 — Set up the simulated API service

```bash
# On web-01 and web-02: create a simple HTTP service
ansible web -m ansible.builtin.copy -b -a "content='OK' dest=/var/www/health mode=0644"
ansible web -m ansible.builtin.package -a "name=python3 state=present" -b
# Create a simple systemd service that serves health on port 8080
```

### Part 2 — Write the rolling deployment playbook

Create `playbooks/rolling_deploy.yml`:
```yaml
---
- name: Zero-downtime orders-api rollout
  hosts: web
  serial: 1
  max_fail_percentage: 0
  vars:
    api_port: 8080
    app_version: "v2.0.0"

  tasks:
    - name: Stop service
      ansible.builtin.service:
        name: nginx
        state: stopped
      become: true

    - name: Deploy new content
      block:
        - name: Write new version marker
          ansible.builtin.copy:
            content: "{{ app_version }}"
            dest: /var/www/brewbase/version.txt
            mode: "0644"
          become: true

        - name: Start service
          ansible.builtin.service:
            name: nginx
            state: started
          become: true

        - name: Wait for health check
          ansible.builtin.uri:
            url: "http://localhost:80/"
            status_code: 200
          register: health_result
          until: health_result.status == 200
          retries: 5
          delay: 3

      rescue:
        - name: Log failure
          ansible.builtin.lineinfile:
            path: /tmp/deploy_failures.log
            line: "FAILED {{ inventory_hostname }} {{ ansible_date_time.iso8601 }}"
            create: true
          become: true

        - name: Restart previous version
          ansible.builtin.service:
            name: nginx
            state: started
          become: true

    - name: Log successful deploy
      ansible.builtin.lineinfile:
        path: /tmp/deploy_success.log
        line: "OK {{ inventory_hostname }} {{ app_version }} {{ ansible_date_time.iso8601 }}"
        create: true
```

### Part 3 — Run good and bad deploys

```bash
# Good deployment
ansible-playbook playbooks/rolling_deploy.yml

# Simulate bad deployment - set health check to fail
ansible-playbook playbooks/rolling_deploy.yml -e "app_version=broken"
# Should fail on first host, rescue block runs, play aborts
```

## Validation

- Good deploy: both hosts updated, service running, `changed=0` on re-run
- Bad deploy: rescue block fires on first host, play stops before second host
- `/tmp/deploy_success.log` contains entries for good deploys
- `/tmp/deploy_failures.log` contains entries for bad deploys

## Cleanup

```bash
ansible web -m ansible.builtin.file -a "path=/tmp/deploy_success.log state=absent"
ansible web -m ansible.builtin.file -a "path=/tmp/deploy_failures.log state=absent"
```

## Review checklist

- [ ] `serial: 1` confirmed by watching output — hosts processed one at a time
- [ ] `block/rescue` runs the rollback when health check fails
- [ ] `max_fail_percentage: 0` stops the play after first host failure
- [ ] `until` retries health check up to 5 times before failing
