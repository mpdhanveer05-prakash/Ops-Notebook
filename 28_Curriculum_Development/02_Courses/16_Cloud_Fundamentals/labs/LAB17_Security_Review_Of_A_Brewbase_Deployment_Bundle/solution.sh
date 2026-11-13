#!/usr/bin/env bash
# C16-LAB17 reference solution: findings.csv and envelope encryption of backup.dump.
set -euo pipefail
base=${C16_LAB17_DIR:-$HOME/c16-lab17}
cd "$base"
cat > findings.csv <<'CSV'
file,weakness,severity,fix
storage.yaml,public-bucket,critical,Make brewbase-backups private and block public access; give the DR team a role instead of anonymous access
storage.yaml,unencrypted-backup,high,Enable encryption at rest with a customer-managed key and encrypt the dumps before upload
app.env,leaked-secret,critical,Remove the password and keys from Git; rotate them and load them from a secrets manager at start-up
network.yaml,open-db-port,critical,Restrict port 5432 to the private subnet 10.30.1.0/24 only
network.yaml,open-admin-port,high,Restrict SSH to a corporate VPN source range or use a session manager instead of a public port 22
iam.yaml,over-privileged-role,high,Replace the wildcard policy with the specific actions and resources orders-api needs
iam.yaml,stale-access-key,high,Replace the long-lived CI key with short-lived federated credentials; rotate or delete the old key now
compute.yaml,metadata-v1,medium,Require session tokens (v2 only) for the metadata service so SSRF cannot read role credentials
logging.yaml,logging-disabled,medium,Enable the control-plane audit trail and send it to a write-protected bucket
load_balancer.yaml,no-tls,medium,Redirect port 80 to 443 and encrypt the load balancer to orders-api hop as well
CSV
mkdir -p kms
openssl rand -hex 32 > kms/master.key         # stands in for the KMS master key: never leaves kms/
openssl rand -hex 32 > data.key              # one-time data key for this backup
openssl enc -aes-256-cbc -pbkdf2 -in backup.dump -out backup.dump.enc -pass file:data.key
openssl enc -aes-256-cbc -pbkdf2 -in data.key -out data.key.enc -pass file:kms/master.key
rm -f data.key backup.dump                   # keep only the ciphertext and the wrapped data key
echo "Findings written and backup encrypted in $base"
