#!/usr/bin/env bash
# C16-LAB10 setup: creates the working folder with the review checker and a starter diagram.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab10}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/review_diagram.py" "$LAB_DIR/"
if [ ! -f "$LAB_DIR/brewbase-network.mmd" ]; then
  cat > "$LAB_DIR/brewbase-network.mmd" <<'N'
%% Your Brewbase production network. Follow the conventions in review_diagram.py (docstring at the top).
flowchart TB
    CUST(["Customers on the internet"])
    %% TODO: DNS zones, internet gateway, VPC subgraph with CIDR, two zones, three tiers, NAT, endpoint, object store, load balancer
N
fi
if [ ! -f "$LAB_DIR/explanation.md" ]; then
  printf '# Brewbase production network: path explanations\n\n## Path 1: a customer opens the shop\nTODO (25 words or more per path; at least five paths)\n' > "$LAB_DIR/explanation.md"
fi
echo "Lab folder ready: $LAB_DIR. Edit brewbase-network.mmd and explanation.md, then run check.sh"
