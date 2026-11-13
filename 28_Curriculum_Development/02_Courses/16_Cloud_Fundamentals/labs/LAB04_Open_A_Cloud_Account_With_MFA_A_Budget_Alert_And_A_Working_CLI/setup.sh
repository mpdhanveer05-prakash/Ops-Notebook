#!/usr/bin/env bash
# C16-LAB04 setup: create the evidence template. This lab creates nothing in any cloud account.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab04}"
mkdir -p "$LAB_DIR"
if [ ! -f "$LAB_DIR/evidence.txt" ]; then
  cat > "$LAB_DIR/evidence.txt" <<'EOF'
# C16-LAB04 evidence (redact account numbers, e-mail addresses and anything secret; never paste keys)
# If you did not open an account, write SAMPLE-WALKTHROUGH on the next line and explain each step in your own words.
MODE: TODO (REAL-ACCOUNT or SAMPLE-WALKTHROUGH)

## 1. MFA on the owner identity
TODO: method used (authenticator app, security key or passkey); where recovery codes are kept (not the codes)

## 2. Identity check output (non-owner identity)
TODO: paste the output of aws sts get-caller-identity, az account show, or gcloud config list

## 3. Budget listing
TODO: paste the CLI budget listing; it must show a USD 5 (or equivalent) monthly budget and thresholds 50, 80 and 100 percent

## 4. Tags and naming
TODO: four tags (owner, environment, cost-centre, expiry) with example values; naming convention

## 5. Free offer and cleanup
TODO: end date and consequence of your free offer; your cleanup routine
EOF
fi
echo "Evidence template ready: $LAB_DIR/evidence.txt"
echo "Follow README.md, fill in each section, then run check.sh"
