#!/usr/bin/env bash
# C16-LAB08 reference solution: builds the network with netlab.sh and installs the sample CIDR plan.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab08}"
sudo env NL_RUN="${NL_RUN:-/tmp/c16-netlab}" bash "$HERE/files/netlab.sh" up
cp "$HERE/files/cidr-plan.sample.csv" "$LAB_DIR/cidr-plan.csv"
echo "Network is up; sample plan copied to $LAB_DIR/cidr-plan.csv"
