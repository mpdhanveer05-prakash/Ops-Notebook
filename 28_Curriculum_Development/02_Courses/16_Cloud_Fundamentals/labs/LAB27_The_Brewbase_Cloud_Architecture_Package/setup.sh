#!/usr/bin/env bash
# C16-LAB27 setup: create the package workspace in $C16_LAB27_DIR (default ~/c16-lab27) with the brief and empty templates.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=${C16_LAB27_DIR:-$HOME/c16-lab27}
pkg=$work/package
mkdir -p "$pkg"
cp "$here/files/brief.md" "$work/brief.md"
mk() { [[ -f $pkg/$1 ]] || printf '%s\n' "$2" > "$pkg/$1"; }
mk cidr_plan.csv "name,cidr,tier,zone"
mk identity.csv "principal,type,role,permissions,mfa"
mk monitoring.csv "signal,type,threshold,severity,notify,runbook"
mk cost_estimate.csv "item,provider,region,quantity,unit,unit_price,monthly"
mk review.csv "id,pillar,finding,severity,owner,action"
mk provider_mapping.csv "building_block,aws,azure,gcp"
echo "Workspace ready in $work. Read brief.md, then complete the files in $pkg (see README). Run: bash check.sh"
