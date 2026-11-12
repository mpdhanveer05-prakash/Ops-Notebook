#!/usr/bin/env bash
# C06-LAB15 reference solution: install inventory-report.sh in ~/c06-lab15 and run it against the stub.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HOME/c06-lab15"
cat > inventory-report.sh <<'EOF'
#!/usr/bin/env bash
# inventory-report.sh - Brewbase reports from API JSON with jq (C06-LAB15)
# Usage: inventory-report.sh [BASE_URL] [OUTDIR]
#   BASE_URL  stub API (default http://127.0.0.1:8065), serving /inventory.json and /orders.json
#   OUTDIR    where the reports go (default ./out); samples/ is read from the current directory
# Exit: 0 reports written, 1 unexpected data (nothing is written), 2 the API could not be fetched
set -euo pipefail
base=${1:-http://127.0.0.1:8065}
out=${2:-out}
sku=${BB_SKU:-MILK-WHL}            # the item whose reorder level is changed in inventory-updated.json
level=${BB_LEVEL:-36}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsS "$base/inventory.json" -o "$tmp/inventory.json" || { echo "cannot fetch $base/inventory.json" >&2; exit 2; }
curl -fsS "$base/orders.json" -o "$tmp/orders.json" || { echo "cannot fetch $base/orders.json" >&2; exit 2; }

# Refuse to report on data we do not understand: every item needs a string sku and numeric stock and
# reorder_level; every order needs a string status and a numeric total_cents.
jq -e '.items | type == "array" and all(.[]; (.sku | type == "string") and (.stock | type == "number")
       and (.reorder_level | type == "number"))' "$tmp/inventory.json" > /dev/null \
  || { echo "inventory.json: an item is missing sku, stock or reorder_level" >&2; exit 1; }
jq -e 'type == "array" and all(.[]; (.status | type == "string") and (.total_cents | type == "number"))' \
  "$tmp/orders.json" > /dev/null \
  || { echo "orders.json: an order is missing status or total_cents" >&2; exit 1; }

mkdir -p "$out"
# 1. Low stock: TSV, sorted by sku
jq -r '.items | map(select(.stock < .reorder_level)) | sort_by(.sku)[]
       | [.sku, .name, .stock, .reorder_level] | @tsv' "$tmp/inventory.json" > "$out/low-stock.tsv"
# 2. Orders by status: CSV with a header
jq -r '["status", "count", "total_cents"],
       (group_by(.status)[] | [.[0].status, length, (map(.total_cents) | add)]) | @csv' \
  "$tmp/orders.json" > "$out/orders-by-status.csv"
# 3. Instances without an "owner" tag (exact key; Tags may be missing altogether)
jq -r '.Reservations[].Instances[]
       | select(any(.Tags[]?; .Key == "owner") | not) | .InstanceId' \
  samples/ec2-describe-instances.json > "$out/unowned-instances.txt"
# 4. Pods that are not Running
jq -r '.items[] | select(.status.phase != "Running") | "\(.metadata.name) \(.status.phase)"' \
  samples/kubectl-get-pods.json > "$out/pods-not-running.txt"
# 5. The inventory with one item's reorder level changed; values passed in safely
jq --arg sku "$sku" --argjson level "$level" \
   '.items |= map(if .sku == $sku then .reorder_level = $level else . end)' \
   "$tmp/inventory.json" > "$out/inventory-updated.json"
echo "reports written to $out/"
EOF
chmod +x inventory-report.sh
bash "$here/files/serve-api.sh" start "$HOME/c06-lab15/api"
./inventory-report.sh
