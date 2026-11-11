#!/usr/bin/env bash
# C01-LAB11 reference solution: the five requests a learner sends, then the finished request log.
# Run setup.sh first. Ubuntu 24.04, no sudo needed.
set -euo pipefail

work="$HOME/c01-lab11"
[[ -d "$work" ]] || { echo "ERROR: $work not found; run setup.sh first" >&2; exit 1; }

echo "== 1. GET a static JSON file (expect 200)"
curl -s -i http://127.0.0.1:8000/shop.json
echo
echo "== 2. GET a file that does not exist (expect 404)"
curl -s -i http://127.0.0.1:8000/shops.json
echo
echo "== 3. GET the brewbase-mini menu (expect 200)"
curl -s -i http://127.0.0.1:8080/menu
echo
echo "== 4. POST a new order as JSON (expect 201)"
curl -s -i -X POST -H "Content-Type: application/json" -d '{"item_id": 2}' http://127.0.0.1:8080/orders
echo
echo "== 5. POST to a read-only path (expect 405)"
curl -s -i -X POST http://127.0.0.1:8080/menu
echo

cat >"$work/requests.txt" <<'EOF'
# C01-LAB11 request log (reference solution)
# METHOD | URL | DATA | STATUS | FIELD | VALUE
GET  | http://127.0.0.1:8000/shop.json  | -              | 200 | address.city | Northbridge
GET  | http://127.0.0.1:8000/shops.json | -              | 404 | Content-Type | text/html
GET  | http://127.0.0.1:8080/menu       | -              | 200 | [1].name     | Flat white
POST | http://127.0.0.1:8080/orders     | {"item_id": 2} | 201 | status       | PENDING
POST | http://127.0.0.1:8080/menu       | -              | 405 | Allow        | GET
EOF
echo "wrote $work/requests.txt"
