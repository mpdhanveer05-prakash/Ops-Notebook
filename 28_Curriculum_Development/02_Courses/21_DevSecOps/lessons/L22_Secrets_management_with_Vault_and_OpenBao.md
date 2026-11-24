---
id: C21-L22
title: "Secrets management with Vault and OpenBao"
course: C21
module: C21-M7
lesson_number: 22
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Static secrets — database passwords committed to Kubernetes Secrets, AWS keys stored in `.env` files — sprawl across repositories, cannot be audited, and are hard to rotate. Vault and OpenBao replace them with dynamic credentials that expire, are attributed to a specific application, and are centralised in an audited secret store. This lesson configures OpenBao (the community Vault fork) with KV v2, dynamic PostgreSQL credentials and the transit engine for Brewbase.

## 2. Prerequisites

- C21-L04: Secret scanning and leaked-credential response

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain Vault and OpenBao architecture including storage, seal, auth methods, secrets engines and policies
2. Configure KV v2, dynamic PostgreSQL credentials and the transit engine for Brewbase
3. Write least-privilege policies and verify them with token capabilities
4. Compare Vault and OpenBao licensing and cloud secret managers

## 4. Conceptual explanation

### Why static secrets fail

| Problem | Consequence |
|---|---|
| **Sprawl** | Same password copied to multiple locations; impossible to track where it was used |
| **No rotation** | Password never changes; breach window is indefinite |
| **No attribution** | Cannot tell which application, service or user used a credential |
| **No audit** | No record of when a secret was accessed or by whom |
| **Shared credentials** | Multiple services share one database user; blast radius of a compromise is the entire database |

### Vault vs OpenBao

HashiCorp changed Vault's licence from MPL 2.0 to BUSL 1.1 in 2023. OpenBao is a community fork (Linux Foundation) that continues the original open-source development under MPL 2.0. The CLI command changes from `vault` to `bao` in OpenBao; the API is compatible.

| | Vault (HashiCorp) | OpenBao |
|---|---|---|
| Licence | BUSL 1.1 (not open-source) | MPL 2.0 (open-source) |
| CLI | `vault` | `bao` |
| API | Identical | Identical |
| Cloud-managed | HCP Vault | None (self-hosted only) |
| Enterprise features | Yes (paid) | Community-maintained equivalents |

For self-hosted, non-commercial use: either works. For commercial use: check BUSL 1.1 restrictions; OpenBao is an alternative. This lesson uses OpenBao; replace `bao` with `vault` for HashiCorp Vault.

### Vault/OpenBao architecture

```
Storage backend (Raft integrated storage)
  └── Barrier (encryption layer — secrets encrypted at rest)
        └── Core
              ├── Auth methods (how clients authenticate)
              │     ├── userpass
              │     ├── AppRole (service-to-service)
              │     ├── Kubernetes (pod identity)
              │     └── OIDC
              ├── Secrets engines (how secrets are managed)
              │     ├── KV v2 (versioned key-value store)
              │     ├── Database (dynamic credentials)
              │     └── Transit (encryption as a service)
              ├── Policies (what authenticated clients can access)
              └── Audit devices (tamper-evident log of all requests)
```

**Seal:** Vault starts sealed. The barrier key (required to decrypt all stored secrets) is not in memory. Vault must be unsealed before it can serve requests. Options:
- **Manual unseal**: 3-of-5 key shares (Shamir's Secret Sharing)
- **Auto-unseal**: cloud KMS (AWS KMS, GCP Cloud KMS) or transit seal

### KV v2

KV v2 stores versioned key-value secrets. Every write creates a new version; deleted secrets can be recovered.

```bash
# Enable KV v2
bao secrets enable -path=secret kv-v2

# Write a secret
bao kv put secret/brewbase/database \
  username="orders_api" \
  password="$(openssl rand -base64 32)"

# Read the latest version
bao kv get secret/brewbase/database

# Read a specific version
bao kv get -version=2 secret/brewbase/database

# List all secrets at a path
bao kv list secret/brewbase/
```

### Dynamic database credentials

Dynamic credentials are generated on demand and expire after a lease period. The database engine creates a unique PostgreSQL user for each request.

```bash
# Configure the database secrets engine
bao secrets enable database

bao write database/config/brewbase-postgres \
  plugin_name=postgresql-database-plugin \
  allowed_roles="orders-api-role" \
  connection_url="postgresql://{{username}}:{{password}}@postgres:5432/brewbase?sslmode=disable" \
  username="vault_admin" \
  password="admin_password"

bao write database/roles/orders-api-role \
  db_name=brewbase-postgres \
  creation_statements="CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}'; GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO \"{{name}}\";" \
  default_ttl="1h" \
  max_ttl="24h"

# Generate credentials
bao read database/creds/orders-api-role
# → username: v-orders-api-abc123  password: Def456...  lease_duration: 1h
```

### Transit encryption as a service

The transit engine provides encryption/decryption without storing the plaintext. Applications encrypt data with a named key; the key never leaves Vault.

```bash
# Enable and configure transit
bao secrets enable transit
bao write -f transit/keys/brewbase-customer-data type=aes256-gcm96

# Encrypt
PLAINTEXT="sensitive customer data"
CIPHERTEXT=$(echo -n "$PLAINTEXT" | base64 | \
  bao write -field=ciphertext transit/encrypt/brewbase-customer-data plaintext=-)

# Decrypt (application decrypts; Vault holds the key)
bao write -field=plaintext transit/decrypt/brewbase-customer-data \
  ciphertext="$CIPHERTEXT" | base64 --decode
```

### Policies and least privilege

```hcl
# policies/orders-api.hcl
# Policy for orders-api service: can read dynamic DB credentials and write KV secrets
path "database/creds/orders-api-role" {
  capabilities = ["read"]
}

path "secret/data/brewbase/orders-api/*" {
  capabilities = ["read", "list"]
}

# Explicitly deny admin capabilities
path "sys/*" {
  capabilities = ["deny"]
}
```

```bash
# Write the policy
bao policy write orders-api policies/orders-api.hcl

# Verify token capabilities
bao token capabilities -path=database/creds/orders-api-role
# → read

bao token capabilities -path=sys/mounts
# → deny
```

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "OpenBao"
        KV[KV v2\nversioned secrets]
        DB[Database engine\ndynamic PostgreSQL users]
        TRANSIT[Transit engine\nencryption as a service]
        AUDIT[Audit log\ntamper-evident]
        POL[Policies\nleast privilege]
    end

    APP[orders-api\nAppRole or k8s auth]
    PG[(PostgreSQL)]
    
    APP -->|authenticate| POL
    POL -->|allowed| DB -->|create user| PG
    DB -->|dynamic creds + lease| APP
    APP -->|connect with dynamic creds| PG
    APP -->|audit every request| AUDIT

    style DB fill:#34a853,color:#fff
    style AUDIT fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The 847-day old password rotation:** A team discovered their orders-api had used the same PostgreSQL password for 847 days. The password was in the Kubernetes Secret manifest (base64-encoded, committed to the repository). After migrating to OpenBao dynamic credentials, each orders-api pod gets a unique 1-hour PostgreSQL user. The blast radius of any compromise is limited to the lease period (1 hour) and one service's access level. Rotation is automatic — no manual procedure.

**The transit engine that survived the breach:** A Brewbase service stored encrypted customer order details using Vault's transit engine. When an attacker gained access to the application database, they found only ciphertext — the plaintext was never stored. The transit key in Vault was never exposed (the attacker had application-level access, not Vault access). Post-incident analysis confirmed the transit key had protected the sensitive data throughout.

**The audit log that proved the insider threat:** A platform engineer abused their Vault admin access to read a production database password. The Vault audit log recorded the access: timestamp, token, path accessed, and source IP. The security team identified the abuse within 15 minutes of detection. Post-incident: Vault admin capabilities removed from operations team; JIT (just-in-time) access via break-glass procedure with manager approval and auto-expiry.

## 7. Technical demonstration

```bash
# Start OpenBao in production-mode with Raft storage
mkdir -p bao-data

cat > bao-config.hcl << 'EOF'
storage "raft" {
  path    = "/vault/data"
  node_id = "brewbase-node-1"
}

listener "tcp" {
  address       = "0.0.0.0:8200"
  tls_disable   = "true"  # TLS in production; disabled for local lab
}

api_addr     = "http://127.0.0.1:8200"
cluster_addr = "https://127.0.0.1:8201"
ui           = true
EOF

docker run -d \
  --name openbao \
  -p 8200:8200 \
  -v $(pwd)/bao-config.hcl:/vault/config/config.hcl \
  -v $(pwd)/bao-data:/vault/data \
  --cap-add=IPC_LOCK \
  quay.io/openbao/openbao:latest \
  bao server -config=/vault/config/config.hcl

export BAO_ADDR="http://127.0.0.1:8200"

# Initialise and unseal
INIT_OUTPUT=$(bao operator init -key-shares=1 -key-threshold=1 -format=json)
UNSEAL_KEY=$(echo "$INIT_OUTPUT" | jq -r '.unseal_keys_b64[0]')
ROOT_TOKEN=$(echo "$INIT_OUTPUT" | jq -r '.root_token')

bao operator unseal "$UNSEAL_KEY"
export BAO_TOKEN="$ROOT_TOKEN"
bao status

# --- Configure KV v2 ---
bao secrets enable -path=secret kv-v2

bao kv put secret/brewbase/app \
  environment="production" \
  log_level="info"

bao kv get secret/brewbase/app

# --- Configure dynamic PostgreSQL credentials ---
# Start PostgreSQL
docker run -d --name postgres \
  -e POSTGRES_PASSWORD=adminpass \
  -e POSTGRES_DB=brewbase \
  -p 5432:5432 \
  postgres:16-alpine

bao secrets enable database

bao write database/config/brewbase-postgres \
  plugin_name=postgresql-database-plugin \
  allowed_roles="orders-api-role,worker-role" \
  connection_url="postgresql://postgres:adminpass@host.docker.internal:5432/brewbase?sslmode=disable" \
  username="postgres" \
  password="adminpass"

bao write database/roles/orders-api-role \
  db_name=brewbase-postgres \
  creation_statements="CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}'; GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO \"{{name}}\";" \
  revocation_statements="REVOKE ALL ON ALL TABLES IN SCHEMA public FROM \"{{name}}\"; DROP ROLE IF EXISTS \"{{name}}\";" \
  default_ttl="1h" \
  max_ttl="24h"

# Generate and test credentials
bao read database/creds/orders-api-role
# → lease_id, username: v-orders-api-XYZ, password: ..., lease_duration: 1h

# --- Configure transit engine ---
bao secrets enable transit
bao write -f transit/keys/customer-data type=aes256-gcm96

CIPHERTEXT=$(echo -n "sensitive order details" | base64 | \
  bao write -field=ciphertext transit/encrypt/customer-data plaintext=-)
echo "Encrypted: $CIPHERTEXT"

bao write -field=plaintext transit/decrypt/customer-data \
  ciphertext="$CIPHERTEXT" | base64 --decode
# → sensitive order details

# --- Enable audit device ---
bao audit enable file file_path=/tmp/bao-audit.log

# --- Write and test policy ---
cat > orders-api-policy.hcl << 'EOF'
path "database/creds/orders-api-role" {
  capabilities = ["read"]
}
path "secret/data/brewbase/app" {
  capabilities = ["read"]
}
path "transit/encrypt/customer-data" {
  capabilities = ["update"]
}
path "transit/decrypt/customer-data" {
  capabilities = ["update"]
}
EOF

bao policy write orders-api orders-api-policy.hcl

# Create a token with this policy and test capabilities
TEST_TOKEN=$(bao token create -policy=orders-api -field=token)
BAO_TOKEN="$TEST_TOKEN" bao token capabilities database/creds/orders-api-role
# → read
BAO_TOKEN="$TEST_TOKEN" bao token capabilities sys/mounts
# → deny

# Revoke a lease (simulate rotation)
LEASE_ID=$(bao read -field=lease_id database/creds/orders-api-role)
bao lease revoke "$LEASE_ID"
```

## 8. Hands-on lab

See [labs/LAB22_secrets_management/README.md](../labs/LAB22_secrets_management/README.md).

**Goal:** Run OpenBao (or Vault) in a production-style single node with Raft storage, configure the database engine for Brewbase, write policies, enable audit logging and revoke a lease.

**Success criteria:**
- OpenBao running with Raft storage, initialised, unsealed
- Dynamic PostgreSQL credentials generated and tested
- KV v2 and transit engine configured
- Least-privilege policy for orders-api with verified capabilities
- Audit log enabled; lease revocation tested

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Vault in `dev` mode in production | Sealed data not persisted; restarting loses all secrets | Use production mode with Raft storage |
| Audit device not enabled | No record of secret access; audit requirement not met | Enable audit device immediately after initialisation |
| DB connection string with hardcoded admin password | Admin credential for `vault_admin` exposed | Use a least-privilege Vault admin user; rotate this credential too |
| `max_ttl` longer than `default_ttl` × 10 | Long-lived credentials reduce the benefit of dynamic secrets | Keep `max_ttl` < 24h for database credentials |

## 10. Best practices

1. **Dynamic credentials for all database access** — static passwords are a single point of failure; dynamic credentials limit the blast radius to the lease period.
2. **Enable audit devices on day 1** — the audit log is the forensic record; retro-enabling it means you have blind spots.
3. **Least-privilege policies** — write specific paths; never use `*` or `+` wildcards in production policies.
4. **Auto-unseal for production** — manual unseal requires key holders to be available 24/7; use cloud KMS auto-unseal.
5. **Revoke-on-incident** — Vault's revocation API lets you immediately invalidate all credentials issued to a compromised service (by prefix, AppRole, or token).

## 11. Knowledge check

1. OpenBao differs from HashiCorp Vault primarily in that:
   a) OpenBao uses a different storage backend
   b) OpenBao is licensed under MPL 2.0 (open-source), while HashiCorp Vault changed to the more restrictive BUSL 1.1 licence
   c) OpenBao does not support dynamic database credentials
   d) OpenBao requires Kubernetes; Vault can run standalone

2. A "sealed" Vault/OpenBao means:
   a) The Vault service is not running
   b) The barrier encryption key is not in memory; Vault cannot decrypt stored secrets and cannot serve requests
   c) The network firewall is blocking access to the Vault port
   d) Vault has been shut down and all data deleted

3. The main security benefit of dynamic database credentials over static passwords is:
   a) They are harder to guess because they are randomly generated
   b) Each credential has a limited lifetime (TTL) and is unique per request; a leaked credential expires automatically and can be traced to the specific service that generated it
   c) They are stored encrypted in the database
   d) They work with any database type without additional configuration

4. Vault's transit secrets engine provides:
   a) Encrypted storage for key-value secrets with versioning
   b) Encryption-as-a-service: applications encrypt and decrypt data using a key that never leaves Vault
   c) Automatic rotation of TLS certificates
   d) Secure transmission of secrets between multiple Vault instances

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design a Vault policy for a Brewbase worker service that (a) can read dynamic database credentials with the `worker-role`, (b) can encrypt/decrypt data with the `customer-data` transit key, (c) cannot read any other secrets or modify Vault configuration. Write the HCL policy and the commands to verify each capability.
2. Research HashiCorp Vault's auto-unseal with AWS KMS. How does it work? What is the security model? What happens if the KMS key is deleted? Compare this with the community-contributed OpenBao approach to auto-unseal.
3. Write a comparison of Vault/OpenBao versus AWS Secrets Manager for a team deploying Brewbase on AWS. Consider: cost, multi-cloud portability, dynamic database credentials, audit logging, and open-source availability. Which would you recommend and why?

## 13. Lesson summary

Static secrets sprawl, cannot be audited, and are hard to rotate. OpenBao (MPL 2.0 fork of Vault) replaces them with dynamic credentials that expire, are attributed, and are audited. KV v2 provides versioned key-value storage. The database secrets engine generates unique, short-lived PostgreSQL users per service request. The transit engine provides encryption-as-a-service. Least-privilege policies restrict what each service can access. Audit devices record every request tamper-evidently. Enable audit on day 1; use dynamic credentials for all database access; keep `max_ttl` short.

## 14. Further learning

- [OpenBao documentation](https://openbao.org/docs/) — API and configuration reference
- [HashiCorp Vault documentation](https://developer.hashicorp.com/vault/docs) — compatible with OpenBao
- [Database secrets engine](https://developer.hashicorp.com/vault/docs/secrets/databases) — dynamic credentials reference
- [Transit secrets engine](https://developer.hashicorp.com/vault/docs/secrets/transit) — encryption as a service
- [Vault policies](https://developer.hashicorp.com/vault/docs/concepts/policies) — policy syntax reference
