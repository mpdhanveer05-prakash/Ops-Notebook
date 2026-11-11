#!/usr/bin/env bash
# C01-LAB13 reference solution: what a learner would type, as a script.
set -euo pipefail

WORK="$HOME/c01-lab13"
cd "$WORK"

# Part A - the same three menu items in three formats (UTF-8, LF line endings).
cat > excerpt.csv <<'CSV'
id,name,price_cents
1,Espresso,240
6,Café au lait,320
8,Crème brûlée latte,420
CSV

cat > excerpt.json <<'JSON'
[
  {"id": 1, "name": "Espresso", "price_cents": 240},
  {"id": 6, "name": "Café au lait", "price_cents": 320},
  {"id": 8, "name": "Crème brûlée latte", "price_cents": 420}
]
JSON

cat > excerpt.yaml <<'YAML'
- id: 1
  name: Espresso
  price_cents: 240
- id: 6
  name: Café au lait
  price_cents: 320
- id: 8
  name: Crème brûlée latte
  price_cents: 420
YAML

# Part B - convert the till export from Windows-1252 to UTF-8 and strip the CR before each LF.
iconv -f WINDOWS-1252 -t UTF-8 menu_export.csv | sed 's/\r$//' > menu.csv

# Part C - the specials file uses CR alone as its line ending: turn every CR into LF.
tr '\r' '\n' < specials.csv > specials.tmp
mv specials.tmp specials.csv

echo "Solution applied in $WORK"
