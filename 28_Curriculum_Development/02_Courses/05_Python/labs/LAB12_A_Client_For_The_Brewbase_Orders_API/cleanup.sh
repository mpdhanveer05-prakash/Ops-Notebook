#!/usr/bin/env bash
# C05-LAB12 cleanup: stop the mock and delete ~/c05-lab12.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "$here/files/serve-mock.sh" stop 8070 || true
bash "$here/files/serve-mock.sh" stop 8071 || true
rm -rf "$HOME/c05-lab12" /tmp/c05-mock-orders-8070.log /tmp/c05-mock-orders-8071.log
echo "C05-LAB12 cleaned up"
