---
id: C14-L06
title: "Templates with Jinja2"
course: C14
module: C14-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Templates with Jinja2

## 1. Lesson introduction

A static file deployed by `ansible.builtin.copy` is the same on every host. A **template** generates different content for each host based on variables, facts, and logic. Jinja2 is the template engine Ansible uses: it is embedded in Python and already familiar to anyone who has used Flask, Django, or Salt.

This lesson teaches you to write Jinja2 templates for NGINX reverse proxy configurations, control whitespace, use filters, validate generated files before deploying them, and handle the stricter templating rules introduced in ansible-core 2.19.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write playbooks with variables and facts | C14-L05 |
| Understand NGINX virtual host configuration | C04-L19 |

## 3. Learning objectives

After this lesson you will be able to:

- Generate configuration files with the `template` module using variables, loops, conditionals, and filters
- Validate generated files before they replace live configuration
- Control whitespace and escaping so templates produce valid YAML, INI, and NGINX syntax
- Adapt templates to the stricter templating rules of ansible-core 2.19+

## 4. Conceptual explanation

### template vs copy

| Module | Use when |
|---|---|
| `copy` | File content is identical on every host |
| `template` | Content varies per host (uses Jinja2 expressions) |

### Jinja2 syntax

```
{{ expression }}     ← outputs a value
{% statement %}      ← control flow (for, if, set)
{# comment #}        ← comment, not output
```

### Filters

Filters transform values: `{{ value | filter }}`.

| Filter | Example | Result |
|---|---|---|
| `default` | `{{ port \| default(80) }}` | 80 if port undefined |
| `mandatory` | `{{ key \| mandatory }}` | Error if undefined |
| `upper` | `{{ name \| upper }}` | NAME |
| `join` | `{{ list \| join(',') }}` | a,b,c |
| `to_nice_yaml` | `{{ dict \| to_nice_yaml }}` | YAML string |
| `regex_replace` | `{{ s \| regex_replace('a','b') }}` | Replaces a with b |

### Whitespace control

By default Jinja2 preserves newlines around block tags. Use `-%}` to strip trailing whitespace:

```
{% for item in items -%}
{{ item }}
{%- endfor %}
```

`trim_blocks: true` in `ansible.cfg` strips the first newline after a block tag.

### Validation

The `template` module's `validate` parameter runs a command on a temp copy before replacing the live file:

```yaml
- name: Deploy nginx config
  ansible.builtin.template:
    src: nginx.conf.j2
    dest: /etc/nginx/nginx.conf
    validate: nginx -t -c %s
```

If validation fails, the live file is not touched.

### ansible-core 2.19+ changes

- Conditionals in `when:` must evaluate to a boolean; using an untrusted string as a condition raises an error
- Variables received from managed nodes are not re-templated to prevent injection

### Key terms

| Term | Definition |
|---|---|
| Jinja2 | The template engine used by Ansible |
| Filter | A transformation applied to a value with the `\|` pipe |
| `ansible_managed` | A string inserted into templates to mark them as Ansible-managed |
| validate | Template parameter that runs a check command before deploying |
| `trim_blocks` | Jinja2 option to strip the newline after block tags |

## 5. Architecture and working principles

```mermaid
%% C14-L06-concept
graph LR
    T[templates/nginx.conf.j2<br/>Jinja2 source]
    V[Variables + Facts]
    TM[template module]
    TMP[/tmp/ansible-tmpXXX<br/>rendered file]
    VAL[nginx -t -c %s<br/>validation]
    DEST[/etc/nginx/nginx.conf<br/>deployed]
    T --> TM
    V --> TM
    TM --> TMP
    TMP --> VAL
    VAL -->|pass| DEST
    VAL -->|fail| ERR[Error - live file untouched]
```

## 6. Real-world engineering examples

**NGINX reverse proxy:** The Brewbase web tier routes `/api/orders` to the orders-api and `/api/inventory` to the inventory-api. The upstream block is built from a Jinja2 `for` loop over the inventory `api` group, so adding a new API server to the inventory automatically adds it to the upstream without editing the template.

**TLS certificate paths:** Development uses self-signed certs in `/etc/ssl/brewbase/`. Production uses Let's Encrypt paths. A single template with a conditional (`{% if env == 'prod' %}`) generates the correct path for each environment.

## 7. Technical demonstration

```jinja2
{# templates/nginx.conf.j2 #}
# {{ ansible_managed }}
upstream brewbase_api {
{% for host in groups['web'] %}
    server {{ hostvars[host]['ansible_facts']['default_ipv4']['address'] }}:{{ api_port }};
{% endfor %}
}

server {
    listen {{ nginx_port | default(80) }};
    server_name {{ ansible_fqdn }};
    root {{ site_root }};

    {% if tls_enabled | default(false) %}
    listen {{ tls_port | default(443) }} ssl;
    ssl_certificate     {{ tls_cert_path }};
    ssl_certificate_key {{ tls_key_path }};
    {% endif %}

    location /api/ {
        proxy_pass http://brewbase_api;
        proxy_set_header Host $host;
    }

    location / {
        try_files $uri $uri/ =404;
    }
}
```

```yaml
# playbooks/web.yml (template task)
- name: Deploy NGINX reverse proxy config
  ansible.builtin.template:
    src: templates/nginx.conf.j2
    dest: /etc/nginx/sites-available/brewbase.conf
    mode: "0644"
    validate: nginx -t -c %s
  notify: reload nginx
```

```bash
# Test a template locally without a managed node
ansible localhost -m ansible.builtin.template \
  -a "src=templates/nginx.conf.j2 dest=/tmp/test.conf" \
  -e "nginx_port=80 site_root=/var/www/brewbase api_port=3000"
cat /tmp/test.conf
```

## 8. Hands-on lab

**Lab C14-LAB06:** Template an NGINX reverse proxy with TLS.

See `labs/LAB06_Template_an_NGINX_reverse_proxy_with_TLS/README.md`.

**Goal:** Template an NGINX reverse proxy config that routes `/api/orders` and `/api/inventory` to API hosts from inventory groups, enables TLS, and validates before reload.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Jinja2 expression in a YAML value not quoted | `yaml.scanner.ScannerError` | Quote values starting with `{{`: `dest: "{{ path }}"` |
| Whitespace inside NGINX block causes syntax error | `nginx: configuration file test failed` | Use `-%}` to strip trailing whitespace after `%}` |
| `validate` path uses `%s` literally | Validation error | `%s` is replaced by the temp file path at runtime — keep it as is |
| Conditional not boolean in 2.19+ | `The conditional result was not boolean` | Use `\| bool` filter: `when: "{{ flag }}" \| bool` |

## 10. Best practices

- Always add `# {{ ansible_managed }}` at the top of templates so operators know the file is controlled by Ansible
- Use `validate:` for every config file that has a syntax check tool
- Keep templates in a `templates/` directory at the role or playbook level
- Use `default()` filter for optional variables to avoid undefined errors
- Test templates locally with `ansible localhost -m template` before running against managed nodes

## 11. Knowledge check

1. What is the difference between `{{ }}` and `{% %}` in Jinja2?
2. What does the `validate` parameter in the `template` module do?
3. What does `{{ port | default(8080) }}` return if `port` is not defined?
4. What does `ansible_managed` contain?
5. How do you iterate over a list in a Jinja2 template?
6. What does `-%}` do at the end of a block tag?
7. Why must YAML values containing Jinja2 expressions be quoted?
8. What ansible-core 2.19+ change affects conditional expressions?

## 12. Practical assignment

1. Write a Jinja2 template for `/etc/nginx/sites-available/brewbase.conf` that uses a `for` loop over the web group to build an upstream block.
2. Add a conditional block that includes TLS settings when `tls_enabled: true`.
3. Deploy the template with the `template` module and `validate: nginx -t -c %s`.
4. Deliberately introduce a syntax error into the template and confirm validation catches it without changing the live file.
5. Add `# {{ ansible_managed }}` to the template header.

## 13. Lesson summary

The `template` module uses Jinja2 to generate host-specific configuration files from a single source template. Expressions (`{{ }}`), statements (`{% %}`), and filters (`|`) give templates the power to loop, branch, and transform data. The `validate` parameter runs a syntax check before deploying, protecting live services from bad configurations. ansible-core 2.19+ enforces stricter boolean conditionals. Templates plus validation make config file management safe and repeatable.

## 14. Further learning

- Ansible docs: "Templating with Jinja2"
- Jinja2 docs: jinja.palletsprojects.com/en/3.1.x/templates/
- ansible-core 2.19 porting guide — stricter templating changes
