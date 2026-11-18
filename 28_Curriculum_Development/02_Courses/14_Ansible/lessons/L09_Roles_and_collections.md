---
id: C14-L09
title: "Roles and collections"
course: C14
module: C14-M3
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 135
---

# Roles and collections

## 1. Lesson introduction

A site.yml that installs NGINX, configures PostgreSQL, deploys three services, and manages the firewall in a single flat list of tasks is hard to review, impossible to reuse, and painful to test. **Roles** solve this by packaging automation into reusable, documented units with a defined interface. **Collections** package multiple roles, modules, and plugins as a versioned bundle.

This lesson refactors the Brewbase automation from previous lessons into roles, packages them in a collection, and pins an external collection version with `requirements.yml`.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write multi-task playbooks with variables and handlers | C14-L08 |
| Use version control with branches and commits | C09-L10 |

## 3. Learning objectives

After this lesson you will be able to:

- Structure automation as roles with defaults, vars, tasks, handlers, templates, files, and meta
- Choose between role defaults and role vars and design a role's public interface
- Install and pin roles and collections from Galaxy and Git with `requirements.yml`
- Package a role inside a collection and use it by its fully qualified name

## 4. Conceptual explanation

### Role layout

```
roles/webserver/
├── defaults/main.yml     # public interface: documented defaults
├── vars/main.yml         # internal constants: not meant to be overridden
├── tasks/main.yml        # task list; can include sub-files
├── handlers/main.yml     # handlers used by this role
├── templates/            # Jinja2 templates
├── files/                # static files
├── meta/main.yml         # role metadata, dependencies, argument_specs
└── README.md             # required by Galaxy; documents the interface
```

Create a skeleton: `ansible-galaxy role init roles/webserver`

### defaults vs vars

| | defaults/main.yml | vars/main.yml |
|---|---|---|
| Precedence | Low (role defaults) | High (overrides inventory vars) |
| Purpose | Public interface — things callers may override | Internal constants — not for callers |
| Example | `nginx_port: 80` | `nginx_config_dir: /etc/nginx` |

### argument_specs — validating the interface

```yaml
# meta/argument_specs.yml
argument_specs:
  main:
    short_description: Configure the Brewbase web server
    options:
      nginx_port:
        type: int
        required: false
        default: 80
        description: Port nginx listens on
      site_root:
        type: path
        required: true
        description: Path to the web root directory
```

Invalid arguments now fail fast with a clear error before any task runs.

### import_role vs include_role

| | import_role (static) | include_role (dynamic) |
|---|---|---|
| Processed | At parse time | At runtime |
| `when` | Applies to entire role | Applies to include task only |
| Tags | Propagate into role | Do not propagate |
| Use for | Most roles | Roles inside loops or conditionals |

### Collections

```
brewbase/
├── galaxy.yml           # namespace, name, version, dependencies
├── roles/
│   ├── webserver/
│   ├── postgresql/
│   └── brewbase_api/
├── plugins/
└── README.md
```

Install: `ansible-galaxy collection build && ansible-galaxy collection install brewbase-platform-1.0.0.tar.gz`

Use: `brewbase.platform.webserver` as the role name.

### requirements.yml

```yaml
collections:
  - name: community.general
    version: ">=9.0.0,<10.0.0"
  - name: ansible.posix
    version: "1.5.4"

roles:
  - name: geerlingguy.nginx
    version: "3.2.0"
    src: https://github.com/geerlingguy/ansible-role-nginx
```

Install: `ansible-galaxy install -r requirements.yml`

### Key terms

| Term | Definition |
|---|---|
| Role | A reusable unit of automation with a defined directory structure |
| Collection | A versioned bundle of roles, modules, and plugins |
| defaults | Role variables callers may override |
| vars | Role internal constants with high precedence |
| argument_specs | Schema that validates role input at parse time |
| Galaxy | Ansible's community hub for roles and collections |

## 5. Architecture and working principles

```mermaid
%% C14-D06
graph TD
    SY[site.yml]
    R1[import_role: brewbase.platform.webserver]
    R2[import_role: brewbase.platform.brewbase_api]
    R3[import_role: brewbase.platform.postgresql]
    COL[brewbase.platform collection]
    WS[roles/webserver/]
    API[roles/brewbase_api/]
    PG[roles/postgresql/]
    SY --> R1
    SY --> R2
    SY --> R3
    R1 --> COL
    R2 --> COL
    R3 --> COL
    COL --> WS
    COL --> API
    COL --> PG
```

## 6. Real-world engineering examples

**Reuse across projects:** The `brewbase.platform.postgresql` role is used by three different playbooks: the main site, the monitoring setup, and the backup playbook. When the PostgreSQL major version changes, one role update fixes all three.

**Galaxy hardening roles:** Teams install `devsec.hardening` from Galaxy and call `import_role: name: devsec.hardening.os_hardening`. They review the role's README and defaults to understand what it changes. Pinning the version in `requirements.yml` prevents surprise changes when Galaxy updates.

## 7. Technical demonstration

```bash
# Create role skeleton
ansible-galaxy role init roles/webserver
ansible-galaxy role init roles/brewbase_api
ansible-galaxy role init roles/postgresql

# Install from requirements.yml
ansible-galaxy install -r requirements.yml

# Create collection
ansible-galaxy collection init brewbase.platform
```

```yaml
# site.yml using roles
---
- name: Configure Brewbase web tier
  hosts: web
  roles:
    - role: brewbase.platform.webserver
      vars:
        nginx_port: 80
        site_root: /var/www/brewbase

- name: Configure Brewbase API tier
  hosts: web
  roles:
    - role: brewbase.platform.brewbase_api
      vars:
        api_port: 3000
        db_host: "{{ hostvars[groups['db'][0]]['db_host'] }}"
```

```yaml
# roles/webserver/defaults/main.yml
nginx_port: 80
site_root: /var/www/brewbase
tls_enabled: false

# roles/webserver/vars/main.yml
_nginx_config_dir: /etc/nginx
_nginx_sites_dir: "{{ _nginx_config_dir }}/sites-available"
```

## 8. Hands-on lab

**Lab C14-LAB09:** Refactor Brewbase automation into roles.

See `labs/LAB09_Refactor_Brewbase_automation_into_roles/README.md`.

**Goal:** Split M2 playbooks into common, webserver, brewbase_api, and postgresql roles in a `brewbase.platform` collection. Pin an external collection in `requirements.yml`.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using `vars/` for caller-settable variables | Callers cannot override | Move public variables to `defaults/` |
| `import_role` inside a loop | Parse error | Use `include_role` for dynamic inclusion |
| Missing `galaxy.yml` in collection | Build fails | Ensure `galaxy.yml` has namespace, name, and version |
| Circular role dependency | Stack overflow error | Review `meta/main.yml` dependencies; break cycles |

## 10. Best practices

- Document every `defaults/main.yml` variable with a comment
- Add `argument_specs` for roles that have required inputs
- Pin collection versions in `requirements.yml` and commit that file
- Keep roles focused: one role does one thing (webserver, not webserver-and-database)
- Review community roles before using: read the README, check for `no_log`, check task count

## 11. Knowledge check

1. What is the difference between `defaults/main.yml` and `vars/main.yml` in a role?
2. What command creates a role skeleton directory structure?
3. What does `argument_specs` do?
4. When should you use `include_role` instead of `import_role`?
5. What is a collection and what can it contain?
6. What file pins collection versions for a project?
7. What command installs roles and collections from that file?
8. What is an FQCN for a role and when is it required?

## 12. Practical assignment

1. Create a `webserver` role with `ansible-galaxy role init`.
2. Move the NGINX tasks from your playbook into `roles/webserver/tasks/main.yml`.
3. Move NGINX-related variables to `roles/webserver/defaults/main.yml`.
4. Add `argument_specs` requiring `site_root` as a path.
5. Add a `requirements.yml` that pins `community.general >= 9.0.0` and install it.
6. Update `site.yml` to use the role and verify the second run reports `changed=0`.

## 13. Lesson summary

Roles package automation into reusable, testable units with a standard directory layout. `defaults/` holds the public interface (caller-settable variables); `vars/` holds internal constants. `argument_specs` validates the interface at parse time, giving fast, clear errors for missing required variables. Collections bundle multiple roles and plugins into a versioned unit installable from Galaxy or Git. `requirements.yml` pins versions for reproducibility. With roles, `site.yml` shrinks to a readable list of `import_role` calls.

## 14. Further learning

- Ansible docs: "Roles" — docs.ansible.com/ansible/latest/playbook_guide/playbooks_reuse_roles.html
- Ansible docs: "Developing collections"
- Ansible Galaxy — galaxy.ansible.com
- Book: *Ansible for DevOps*, Chapter 7
