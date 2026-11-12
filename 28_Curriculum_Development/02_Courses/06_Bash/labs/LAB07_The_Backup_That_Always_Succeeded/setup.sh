#!/usr/bin/env bash
# C06-LAB07 setup: install the nightly backup script "as found" in ~/c06-lab07, with its config,
# sample menu data and a backups folder that already holds older archives.
# Re-running restores the faulty script (your copy is saved as backup.sh.mine if it differs).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab07"
mkdir -p "$work/menu/items" "$work/backups/staging"
if [[ -f $work/backup.sh ]] && ! cmp -s "$work/backup.sh" "$here/files/backup.sh"; then
  cp "$work/backup.sh" "$work/backup.sh.mine"
fi
install -m 0755 "$here/files/backup.sh" "$work/backup.sh"
cp "$here/files/backup.conf" "$work/backup.conf"
printf '%s\n' "espresso,2.40" "flat white,3.10" "chai latte,3.30" >"$work/menu/items/drinks.csv"
printf '%s\n' "croissant,2.20" >"$work/menu/items/food.csv"
echo "Summer menu" >"$work/menu/README"
echo "older archive" >"$work/backups/menu-20261101-020000.tar.gz.keep"
echo "last night's staging copy" >"$work/backups/staging/menu.tmp"
echo "Installed $work/backup.sh. It reports success:"
(cd "$work" && ./backup.sh) || true
echo
echo "Now see what happens when things go wrong: bash check.sh"
