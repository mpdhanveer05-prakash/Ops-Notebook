#!/usr/bin/env bash
# C16-LAB16 reference solution: correct predictions, explanations and three least-privilege roles.
set -euo pipefail
base=${C16_LAB16_DIR:-$HOME/c16-lab16}
cd "$base"
cat > predictions.txt <<'P'
1 Allow
2 Deny
3 Allow
4 Deny
5 Deny
6 Allow
7 Allow
8 Deny
9 Allow
10 Allow
11 Deny
12 Allow
P
cat > explanations.md <<'E'
R1: Allow. The worker identity policy worker-queue allows queue:Receive on queue/order-processing; nothing denies it.
R2: Deny. Implicit deny: worker-queue lists Receive and Delete only, so queue:Send has no allow anywhere.
R3: Allow. api-queue-send allows queue:Send on that queue for orders-api.
R4: Deny. Explicit deny: guardrail G-NO-DB-DELETE matches db:Delete and the developer has no break-glass tag; it beats the developer's own allow dev-delete-db.
R5: Deny. dev-read-from-vpn would allow but its source_ip_in condition (10.0.0.0/8) fails for 203.0.113.9, so nothing allows: implicit deny.
R6: Allow. Same statement as R5, but 10.1.2.3 is inside 10.0.0.0/8, so the condition holds.
R7: Allow. ci-push allows image:Push on image/orders-api.
R8: Deny. dev-deploy-prod-mfa needs mfa true; the request has mfa false; the staging allow does not cover env/prod.
R9: Allow. Same statement as R8 with mfa true.
R10: Allow. backup-bucket-all allows storage:* on the backups bucket objects and nothing denies PutObject.
R11: Deny. backup-bucket-all allows it, but the bucket resource policy backups-immutable explicitly denies storage:DeleteObject*; explicit deny wins over allow.
R12: Allow. web-frontend has no identity policy; the resource policy web-reads-images on the bucket allows it (same account, so one allow is enough).
E
mkdir -p policies
cat > policies/new_roles.json <<'J'
{
  "identity_policies": {
    "role/reporting": [
      {"sid": "rep-db-read", "effect": "Allow", "actions": ["db:Read"], "resources": ["db/orders"]},
      {"sid": "rep-files-read", "effect": "Allow", "actions": ["storage:GetObject"], "resources": ["bucket/brewbase-reports/*"]}
    ],
    "role/inventory-api": [
      {"sid": "inv-db", "effect": "Allow", "actions": ["db:Read", "db:Write"], "resources": ["db/inventory"]},
      {"sid": "inv-secret", "effect": "Allow", "actions": ["secret:Read"], "resources": ["secret/inventory-db"]}
    ],
    "role/log-shipper": [
      {"sid": "logs-put", "effect": "Allow", "actions": ["storage:PutObject"], "resources": ["bucket/brewbase-logs/*"]}
    ]
  }
}
J
echo "Solution files written in $base"
