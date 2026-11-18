#!/usr/bin/env bash
# C04-LAB15 fault injection (Part B). Simulates a bad certificate deployment:
#   shop.brewbase.test - an expired leaf, deployed WITHOUT its intermediate certificate
#   api.brewbase.test  - a valid, complete chain, but the certificate was issued for www.brewbase.test
# Then reloads NGINX. Do not read this file before you have diagnosed the faults from the client side.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/pki.sh
source "$LAB_DIR/files/pki.sh"

[[ -f $PKI/intermediate.crt ]] || { echo "Run Part A (or setup.sh) first: $PKI/intermediate.crt is missing" >&2; exit 1; }

issue_expired shop.brewbase.test
install_leaf_only shop.brewbase.test

issue_leaf api.brewbase.test 30 www.brewbase.test
install_fullchain api.brewbase.test

reload_nginx
echo "Part B: a new certificate deployment just went out. Customers are reporting browser warnings."
