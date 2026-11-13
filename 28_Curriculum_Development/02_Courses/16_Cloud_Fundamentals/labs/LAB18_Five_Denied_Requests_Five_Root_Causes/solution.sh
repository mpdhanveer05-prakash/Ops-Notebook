#!/usr/bin/env bash
# C16-LAB18 reference solution: fix the five root causes and write the diagnosis.
set -euo pipefail
base=${C16_LAB18_DIR:-$HOME/c16-lab18}
py=${PYTHON:-python3}
command -v "$py" >/dev/null 2>&1 || py=python
cd "$base"
"$py" - <<'PY'
import json

acc = json.load(open("policies/account.json"))
idp = acc["identity_policies"]

# 1. missing allow: the resource name in worker-queue had a typo
for s in idp["role/worker"]:
    if s["sid"] == "worker-queue":
        s["resources"] = ["queue/order-processing"]

# 2. explicit deny: a stale migration freeze denied every db write; keep it only for the archive database
for s in idp["role/orders-api"]:
    if s["sid"] == "freeze-writes-2024-migration":
        s["resources"] = ["db/orders-archive"]

# 4. resource-policy deny: the orders-api subnet moved to 10.1.0.0/16; add it to the queue policy
for s in acc["resource_policies"]["queue/order-processing"]:
    if s["sid"] == "queue-vpc-only":
        s["unless"] = {"source_ip_in": ["10.0.0.0/16", "10.1.0.0/16"]}

# 5. condition failure: a pipeline cannot present MFA; trust the CI runner subnet instead
for s in idp["role/ci-deploy"]:
    if s["sid"] == "ci-prod":
        s["condition"] = {"source_ip_in": ["10.20.0.0/24"]}

json.dump(acc, open("policies/account.json", "w"), indent=2)

# 3. guardrail deny: guardrails are owned by the organisation, so the job must run in an allowed region
reqs = json.load(open("requests_failing.json"))
for r in reqs:
    if r["id"] == 3:
        r["context"]["region"] = "eu-west-1"
json.dump(reqs, open("requests_failing.json", "w"), indent=1)
PY
cat > diagnosis.md <<'D'
F1: cause=missing-allow. Implicit deny; worker-queue names queue/orders-processing (typo), so nothing matches queue/order-processing. Fixed the resource name.
F2: cause=explicit-deny. Identity statement freeze-writes-2024-migration denies db:Write on db/*; explicit deny beats api-db. Narrowed it to db/orders-archive.
F3: cause=guardrail. Guardrail G-EU-ONLY denies everything outside eu-west-1 and eu-central-1; the backup job ran with region us-east-1. Guardrails are not ours to edit, so the job config (request context) now uses eu-west-1.
F4: cause=resource-policy. The queue policy queue-vpc-only denies senders outside 10.0.0.0/16; orders-api now lives in 10.1.0.0/16. Added that range to the unless list; other networks stay denied.
F5: cause=condition. ci-prod allows deploy:Update on env/prod only with mfa true; a pipeline has no MFA. Replaced the condition with the CI runner subnet 10.20.0.0/24.
D
echo "Fixes applied in $base"
