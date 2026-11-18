# LAB06 — Template an NGINX reverse proxy with TLS

## Goal

Template an NGINX reverse-proxy configuration that routes `/api/orders` and `/api/inventory` to API hosts from inventory groups, enables TLS with a self-signed certificate, and validates before reload. A deliberately broken template must be rejected without taking the site down.

## Prerequisites

- LAB04 complete: nginx running on web hosts

## Parts

### Part 1 — Generate a self-signed certificate

```bash
ansible web -m ansible.builtin.command -b \
  -a "openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/ssl/brewbase.key -out /etc/ssl/brewbase.crt \
  -subj '/CN=brewbase.local'"
```

### Part 2 — Write the template

Create `templates/brewbase_proxy.conf.j2`:
```nginx
# {{ ansible_managed }}
upstream brewbase_orders {
{% for host in groups['web'] -%}
    server {{ hostvars[host]['ansible_facts']['default_ipv4']['address'] }}:3000;
{% endfor -%}
}

server {
    listen {{ nginx_port | default(80) }};
{% if tls_enabled | default(false) | bool %}
    listen {{ tls_port | default(443) }} ssl;
    ssl_certificate     {{ tls_cert | default('/etc/ssl/brewbase.crt') }};
    ssl_certificate_key {{ tls_key  | default('/etc/ssl/brewbase.key') }};
{% endif %}
    server_name {{ ansible_hostname }};

    location /api/orders/ {
        proxy_pass http://brewbase_orders/;
        proxy_set_header Host $host;
    }

    location / {
        root {{ site_root | default('/var/www/brewbase') }};
        try_files $uri $uri/ =404;
    }
}
```

### Part 3 — Deploy with validation

```yaml
# In playbooks/web.yml add:
- name: Deploy reverse proxy config
  ansible.builtin.template:
    src: templates/brewbase_proxy.conf.j2
    dest: /etc/nginx/sites-available/brewbase_proxy.conf
    mode: "0644"
    validate: nginx -t -c %s
  notify: reload nginx
  vars:
    tls_enabled: true
```

```bash
ansible-playbook playbooks/web.yml
```

### Part 4 — Test broken template rejection

Add a syntax error to the template (e.g. remove a closing `}`):
```bash
# Edit template to introduce a syntax error
# Re-run playbook
ansible-playbook playbooks/web.yml
# Should fail at validate step — live config untouched
# Verify nginx is still serving
curl http://<web-01-ip>/
```

## Validation

- NGINX serves content on port 80 (and 443 if TLS configured)
- Broken template run fails at validate, leaves live config unchanged
- `nginx -t` on web hosts returns `syntax is ok`

## Cleanup

No cleanup needed — keep the config for subsequent labs.

## Review checklist

- [ ] Template uses a `for` loop to build upstream block
- [ ] TLS conditional works with `tls_enabled: true/false`
- [ ] `validate:` catches broken template without changing live file
- [ ] Second run reports `changed=0`
