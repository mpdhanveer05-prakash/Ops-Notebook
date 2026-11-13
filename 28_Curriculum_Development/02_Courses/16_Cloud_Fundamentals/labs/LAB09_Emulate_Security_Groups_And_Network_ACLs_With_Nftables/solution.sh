#!/usr/bin/env bash
# C16-LAB09 reference solution: re-applies the stateless rule set including the reply rule (110) for the ephemeral range.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
sudo env NL_RUN="$NL_RUN" HERE="$HERE" bash -c '
  set -euo pipefail
  source "$HERE/files/netlab.sh"; source "$HERE/files/rules.sh"
  rules_router_stateless
'
echo "Added the app->web reply rule for ports 32768-60999."
