# LAB10 — Protect the Brewbase database credentials

## Goal

Move PostgreSQL and API credentials into vault-encrypted files with separate dev and prod vault IDs, rotate the database password, and fetch one secret from a local OpenBao dev server container.

## Prerequisites

- LAB09 complete: roles and collection structure
- Docker or Podman available for the OpenBao container

## Parts

### Part 1 — Encrypt existing credentials

```bash
# Create vault-encrypted files for db group
ansible-vault create --vault-id dev@prompt inventory/group_vars/db/vault.yml
```

Add to vault.yml:
```yaml
vault_db_password: brewbase-dev-secret
vault_db_user: brewbase_app
```

Create plain vars file:
```yaml
# inventory/group_vars/db/vars.yml
db_password: "{{ vault_db_password }}"
db_user: "{{ vault_db_user }}"
```

### Part 2 — Add no_log to sensitive tasks

In your postgresql role, add `no_log: true` to any task that uses `db_password`:
```yaml
- name: Set PostgreSQL user password
  community.postgresql.postgresql_user:
    name: "{{ db_user }}"
    password: "{{ db_password }}"
  no_log: true
```

Add `diff: false` to the API config template task:
```yaml
- name: Deploy API secrets config
  ansible.builtin.template:
    src: api-secrets.env.j2
    dest: /etc/brewbase/secrets.env
    mode: "0600"
  diff: false
  no_log: true
```

### Part 3 — Rotate the database password

```bash
ansible-vault edit --vault-id dev@prompt inventory/group_vars/db/vault.yml
# Change vault_db_password to a new value

ansible-playbook site.yml --vault-id dev@prompt
# Verify changed on db password task, changed on API config
```

### Part 4 — Start local OpenBao dev server

```bash
docker run --rm -d --name openbao \
  -p 8200:8200 \
  -e VAULT_DEV_ROOT_TOKEN_ID=hvs.dev-token \
  ghcr.io/openbao/openbao:latest server -dev

# Store a secret
docker exec openbao bao kv put secret/brewbase/api api_key=brewbase-test-key-123
```

### Part 5 — Retrieve secret from OpenBao

Add to requirements.yml: `community.hashi_vault >= 6.0.0`

```yaml
# In a playbook task
- name: Get API key from OpenBao
  ansible.builtin.set_fact:
    openbao_api_key: "{{ lookup('community.hashi_vault.hashi_vault',
      'secret=secret/brewbase/api:api_key
       url=http://localhost:8200
       token=hvs.dev-token') }}"
  no_log: true
```

## Validation

```bash
# No plaintext secrets in git-tracked files
git diff HEAD --cached | grep -v ANSIBLE_VAULT | grep -i 'password\|secret\|token' || echo "PASS: no plaintext secrets"

# Playbook runs without showing secrets
ansible-playbook site.yml --vault-id dev@prompt 2>&1 | grep -v 'censored' | grep -i password || echo "PASS: no passwords in output"
```

## Cleanup

```bash
docker stop openbao
```

## Review checklist

- [ ] `git grep` finds no plaintext passwords
- [ ] `no_log: true` on all tasks using secret variables
- [ ] `diff: false` on secrets file template
- [ ] Database password rotated successfully
- [ ] OpenBao lookup retrieves a secret at runtime
