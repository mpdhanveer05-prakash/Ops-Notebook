---
id: C14-L10
title: "Secrets with Ansible Vault and external stores"
course: C14
module: C14-M3
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 105
---

# Secrets with Ansible Vault and external stores

## 1. Lesson introduction

A database password in a Git repository is a security incident waiting to happen. This lesson teaches you to protect secrets with Ansible Vault (encrypting files and individual variable values) and to prevent secrets from appearing in playbook output or logs. It also covers retrieving secrets at runtime from an external store using the community.hashi_vault lookup plugin.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write roles with group_vars and host_vars | C14-L09 |
| Understand basic secrets management | C21-L22 (overview) |

## 3. Learning objectives

After this lesson you will be able to:

- Encrypt files and individual variables with Ansible Vault and use them in playbooks
- Manage multiple vault IDs for different environments without storing passwords in the repository
- Prevent secrets from appearing in output and logs with `no_log` and diff control
- Retrieve secrets at run time from an external store with a lookup plugin

## 4. Conceptual explanation

### Ansible Vault basics

Vault encrypts content with AES-256. Any YAML file or individual string can be vault-encrypted.

```bash
ansible-vault create vars/vault.yml       # create new encrypted file
ansible-vault edit vars/vault.yml         # edit in $EDITOR
ansible-vault view vars/vault.yml         # view decrypted
ansible-vault encrypt vars/vault.yml      # encrypt existing file
ansible-vault decrypt vars/vault.yml      # decrypt in-place
ansible-vault encrypt_string 's3cr3t' --name vault_db_password  # encrypt single value
ansible-vault rekey vars/vault.yml        # change vault password
```

### Vault IDs

Vault IDs tag encrypted content with an identifier, allowing different passwords for different files:

```bash
ansible-vault create --vault-id dev@prompt group_vars/dev/vault.yml
ansible-vault create --vault-id prod@file:~/.vault_prod group_vars/prod/vault.yml
ansible-playbook site.yml --vault-id dev@prompt --vault-id prod@file:~/.vault_prod
```

### Variable file split pattern

Keep plain variables in `vars.yml` and encrypted values in `vault.yml`. `vars.yml` references `vault.yml` variables by name:

```yaml
# group_vars/db/vars.yml (plain, in git)
db_password: "{{ vault_db_password }}"

# group_vars/db/vault.yml (encrypted, in git)
vault_db_password: !vault |
  $ANSIBLE_VAULT;1.1;AES256
  ... encrypted data ...
```

### no_log and diff control

```yaml
- name: Set database password
  ansible.builtin.command: psql -c "ALTER USER brewbase PASSWORD '{{ db_password }}'"
  no_log: true          # suppress all output including args

- name: Deploy secrets file
  ansible.builtin.template:
    src: secrets.env.j2
    dest: /etc/brewbase/secrets.env
  diff: false           # suppress diff output for this task
```

### External secret lookup

```yaml
# requirements.yml
collections:
  - name: community.hashi_vault
    version: ">=6.0.0"
```

```yaml
# In a task or template
db_password: "{{ lookup('community.hashi_vault.hashi_vault',
  'secret=secret/brewbase/db:password
   url=http://localhost:8200
   token=hvs.test-token') }}"
```

### Key terms

| Term | Definition |
|---|---|
| AES-256 | Encryption algorithm used by Ansible Vault |
| Vault ID | A label that identifies which password to use to decrypt a vault |
| `no_log` | Suppresses all task output from logs and display |
| `diff: false` | Suppresses before/after diff for a specific task |
| Lookup plugin | Fetches data from an external source (Vault, files, DNS) at runtime |
| OpenBao | Open-source fork of HashiCorp Vault under MPL 2.0 |

## 5. Architecture and working principles

```mermaid
%% C14-L10-concept
graph LR
    GIT[Git repository<br/>vault.yml encrypted]
    PIPE[CI pipeline / developer]
    VP[Vault password<br/>prompt or file - NOT in git]
    AV[Ansible Vault decrypt<br/>at runtime]
    PB[Playbook tasks<br/>use db_password]
    HCVAULT[HashiCorp Vault / OpenBao<br/>external secret store]
    LKP[community.hashi_vault lookup]
    GIT -->|encrypted vars| AV
    VP -->|decryption key| AV
    AV --> PB
    HCVAULT -->|token auth| LKP
    LKP --> PB
```

## 6. Real-world engineering examples

**Rotate database password:** One playbook run updates the PostgreSQL password, re-encrypts the vault file with the new value, and re-deploys the API config. The old password never appears in Git history because only the encrypted vault value changed.

**CI pipeline secret:** The CI runner has a vault password stored as a CI secret (not in the repository). The pipeline runs `ansible-playbook --vault-id prod@file:/run/secrets/vault_pass site.yml`. The vault password file exists only during the pipeline run.

## 7. Technical demonstration

```bash
# Create vault-encrypted vars for db group
ansible-vault create --vault-id dev@prompt inventory/group_vars/db/vault.yml
# In the editor, add:
# vault_db_password: s3cr3t-dev
# vault_db_user: brewbase_app

# Create plain vars file referencing vault vars
cat > inventory/group_vars/db/vars.yml << 'EOF'
db_password: "{{ vault_db_password }}"
db_user:     "{{ vault_db_user }}"
EOF

# Run playbook with vault
ansible-playbook site.yml --vault-id dev@prompt

# Verify no password in git
git grep -i password          # should find only references, not values
git grep vault_db_password    # should find only the reference, not the ciphertext value

# Encrypt a single string inline
ansible-vault encrypt_string --vault-id dev@prompt 'my-secret' --name 'vault_api_key'
```

```yaml
# Playbook task with no_log
- name: Configure PostgreSQL password
  community.postgresql.postgresql_user:
    name: "{{ db_user }}"
    password: "{{ db_password }}"
    login_host: localhost
  no_log: true
```

## 8. Hands-on lab

**Lab C14-LAB10:** Protect the Brewbase database credentials.

See `labs/LAB10_Protect_the_Brewbase_database_credentials/README.md`.

**Goal:** Move PostgreSQL and API credentials into vault-encrypted files, rotate the database password in one run, and fetch one secret from a local OpenBao dev server container.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Committing decrypted vault file | Secret in git history | Use `ansible-vault encrypt` before `git add` |
| Vault password in ansible.cfg | Password exposed in git | Use `--vault-id @prompt` or a file outside the repo |
| Forgetting `no_log` on a task with secrets | Secret appears in logs | Add `no_log: true` to any task with secret variable args |
| `diff: false` missing on secrets file template | File diff shows secrets | Add `diff: false` to template tasks that render secrets |

## 10. Best practices

- Encrypt only the values, not the entire vars file — keep structure visible
- Never store vault passwords in `ansible.cfg` or in the repository
- Use vault IDs to separate dev and prod passwords
- Run `git grep -r 'ANSIBLE_VAULT'` to verify all secret files are encrypted
- Add `no_log: true` to every task that uses a secret variable

## 11. Knowledge check

1. What encryption algorithm does Ansible Vault use?
2. What command encrypts a single string value for use in a YAML file?
3. What is a vault ID and why use multiple vault IDs?
4. What does `no_log: true` on a task suppress?
5. Why should the vault password never be stored in `ansible.cfg`?
6. What is the variable file split pattern?
7. What does `diff: false` on a template task prevent?
8. What lookup plugin retrieves secrets from HashiCorp Vault or OpenBao?

## 12. Practical assignment

1. Create `inventory/group_vars/db/vault.yml` with `vault_db_password: mysecret` encrypted with Ansible Vault.
2. Create `inventory/group_vars/db/vars.yml` referencing `vault_db_password`.
3. Write a task that uses `db_password` with `no_log: true`.
4. Run `git grep -i password` and confirm no plaintext password appears.
5. Rekey the vault file (change the vault password) and confirm the playbook still works.

## 13. Lesson summary

Ansible Vault encrypts secrets at AES-256 strength. The variable file split pattern keeps structure readable in Git while keeping values encrypted. Vault IDs separate dev and prod passwords. `no_log` prevents secrets from appearing in task output and logs. External stores (HashiCorp Vault, OpenBao) go further by centralising secrets and providing audit trails, accessed via lookup plugins at runtime.

## 14. Further learning

- Ansible docs: "Encrypting content with Ansible Vault"
- HashiCorp Vault / OpenBao documentation
- community.hashi_vault collection: galaxy.ansible.com
- C21: DevSecOps — secrets management at scale
