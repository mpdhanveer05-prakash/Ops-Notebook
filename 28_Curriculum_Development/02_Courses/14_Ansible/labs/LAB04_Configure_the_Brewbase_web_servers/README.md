# LAB04 — Configure the Brewbase web servers

## Goal

Write a playbook that installs NGINX on the web group, deploys the Brewbase static site index page, configures the firewall, and reloads NGINX through a handler only when configuration changes. Second run must report `changed=0`.

## Prerequisites

- LAB02/03 complete: working inventory and SSH access to all hosts

## Parts

### Part 1 — Create the template

Create `templates/brewbase.conf.j2`:
```nginx
server {
    listen {{ nginx_port | default(80) }};
    server_name {{ inventory_hostname }};
    root {{ site_root }};
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }
}
```

Create `files/index.html`:
```html
<!DOCTYPE html>
<html><body><h1>Brewbase</h1><p>Managed by Ansible</p></body></html>
```

### Part 2 — Write the playbook

Create `playbooks/web.yml`:
```yaml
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

    - name: Create site root
      ansible.builtin.file:
        path: "{{ site_root }}"
        state: directory
        owner: www-data
        group: www-data
        mode: "0755"

    - name: Deploy index page
      ansible.builtin.copy:
        src: files/index.html
        dest: "{{ site_root }}/index.html"
        mode: "0644"

    - name: Deploy NGINX vhost config
      ansible.builtin.template:
        src: templates/brewbase.conf.j2
        dest: /etc/nginx/sites-available/brewbase.conf
        mode: "0644"
      notify: reload nginx

    - name: Enable vhost
      ansible.builtin.file:
        src: /etc/nginx/sites-available/brewbase.conf
        dest: /etc/nginx/sites-enabled/brewbase.conf
        state: link
      notify: reload nginx

    - name: Ensure nginx started and enabled
      ansible.builtin.service:
        name: nginx
        state: started
        enabled: true

    - name: Allow HTTP through firewall
      community.general.ufw:
        rule: allow
        port: "{{ nginx_port | string }}"
        proto: tcp
      ignore_errors: true   # ufw may not be installed in minimal lab

  handlers:
    - name: reload nginx
      ansible.builtin.service:
        name: nginx
        state: reloaded
```

### Part 3 — Run and validate

```bash
ansible-playbook playbooks/web.yml --syntax-check
ansible-playbook playbooks/web.yml --check --diff
ansible-playbook playbooks/web.yml
# Record PLAY RECAP

# Second run — idempotence check
ansible-playbook playbooks/web.yml
# Verify changed=0

# Verify nginx serves content
ansible web -m ansible.builtin.uri -a "url=http://{{ ansible_host }}/ return_content=true" 2>/dev/null || \
  ansible web -m ansible.builtin.command -a "curl -s http://localhost/"
```

## Validation

- First run: nginx installed, config deployed, handler fires (`changed` on config tasks)
- Second run: `ok=N changed=0` for all web hosts
- `curl http://<web-01-ip>/` returns the Brewbase index page

## Cleanup

```bash
ansible web -m ansible.builtin.package -a "name=nginx state=absent" -b
ansible web -m ansible.builtin.file -a "path=/var/www/brewbase state=absent" -b
```

## Review checklist

- [ ] Playbook passes `--syntax-check`
- [ ] First run shows changes on install and config tasks
- [ ] Handler fires on first run (reload nginx appears in output)
- [ ] Second run reports `changed=0`
- [ ] Modifying `index.html` and re-running shows only the copy task changed, handler does not fire (nginx config unchanged)
