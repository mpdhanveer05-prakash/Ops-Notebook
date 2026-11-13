#!/usr/bin/env bash
# C16-LAB04 reference: writes the SAMPLE-WALKTHROUGH evidence file (fake identifiers) so check.sh can be seen to pass.
# This is not evidence of a real account. A real learner replaces every section with their own redacted output.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab04}"
mkdir -p "$LAB_DIR"
cat > "$LAB_DIR/evidence.txt" <<'EOF'
MODE: SAMPLE-WALKTHROUGH
# Fake identifiers throughout. Written from the README walkthrough, not from a real account.

## 1. MFA on the owner identity
SAMPLE: MFA enabled with an authenticator app, and a second method (a hardware security key) registered.
Recovery codes are printed and kept in a locked drawer at home, not stored in the cloud account or on the laptop.
The owner identity has no access keys and is used only to change billing settings.

## 2. Identity check output (non-owner identity)
{
    "UserId": "AROAEXAMPLEID:asha-learner",
    "Account": "123456789012",
    "Arn": "arn:aws:sts::123456789012:assumed-role/learner/asha-learner"
}
The Arn is an assumed role named learner, not root, so this is the day-to-day identity.

## 3. Budget listing
BudgetName: brewbase-learning-monthly   BudgetLimit: 5.0 USD   TimeUnit: MONTHLY
Notifications: ACTUAL > 50 percent, ACTUAL > 80 percent, ACTUAL > 100 percent, to a mailbox I read daily.
A budget alert notifies with a delay and does not stop spending.

## 4. Tags and naming
Tags: owner=asha, environment=learning, cost-centre=brewbase-course, expiry=2026-12-01
Naming convention: bb-learn-<role>-<nn>, for example bb-learn-web-01.

## 5. Free offer and cleanup
Free offer (to verify on the provider page at sign-up): a credit-based plan; at its end the account is limited or must be
upgraded, so I have the end date in my calendar. Cleanup routine: after every lab list resources by tag, delete them in
reverse dependency order, verify the list is empty, and look at the billing page the next day.
EOF
echo "Sample evidence written to $LAB_DIR/evidence.txt"
