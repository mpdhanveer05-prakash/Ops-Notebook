#!/usr/bin/env bash
# C02-LAB05 check: is brewbase-web repaired? Run as learner (no sudo needed).
# Checks the symlink target, the served menu, the config checksum, the tmp cleanup, the free space
# (no stray archives) and the archive of old releases. Exits 1 if anything fails.
#   bash check.sh            check the repaired tree
#   bash check.sh --cleaned  check that cleanup.sh removed the tree
set -euo pipefail
ROOT="${C02_LAB05_ROOT:-/srv/brewbase-web}"
GOOD=20261112-2

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e "$ROOT" ]]; then echo "FAIL $ROOT still exists"; exit 1; fi
  echo "PASS $ROOT removed"; exit 0
fi
[[ -e "$ROOT/.c02-lab05" ]] || { echo "FAIL $ROOT not found: run setup.sh first"; exit 1; }

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

# The configuration the hotfix release shipped with (setup.sh writes the same text).
expected_conf=$(printf '# brewbase-web configuration\nrelease=%s\nmenu_file=%s\ncurrency=INR\nlisten_port=8080\n' "$GOOD" public/menu-winter.html)
expected_sum=$(printf '%s\n' "$expected_conf" | sha256sum | cut -d' ' -f1)

# 1. current -> releases/20261112-2
if [[ -L "$ROOT/current" ]]; then
  target=$(readlink -f -- "$ROOT/current" || true)
  if [[ -d $target && $target == "$(readlink -f -- "$ROOT/releases/$GOOD")" ]]; then
    pass "current is a symlink to releases/$GOOD ($(readlink -- "$ROOT/current"))"
  else
    fail "current points to '$(readlink -- "$ROOT/current")', which is not the existing releases/$GOOD"
  fi
else
  fail "current is not a symbolic link (recreate it with ln -s, do not copy the directory)"
fi

# 2. the release's own files are intact
if [[ -f "$ROOT/releases/$GOOD/public/menu-winter.html" ]]; then pass "releases/$GOOD/public/menu-winter.html is intact"; else fail "releases/$GOOD/public/menu-winter.html is missing: the release was damaged (run setup.sh to start again)"; fi

# 3. config checksum
live="$ROOT/releases/$GOOD/config/app.conf"
if [[ -f $live ]] && [[ $(sha256sum < "$live" | cut -d' ' -f1) == "$expected_sum" ]]; then
  pass "config/app.conf matches the release's original (sha256 ${expected_sum:0:12}...)"
else
  fail "releases/$GOOD/config/app.conf is not the release's original configuration"
fi

# 4. the site serves the winter menu
served=$(bash "$ROOT/bin/show-menu" 2>/dev/null || true)
if grep -i "winter menu" >/dev/null <<< "$served"; then pass "bin/show-menu serves the winter menu"; else fail "bin/show-menu still serves: $(grep -o '<h1>[^<]*' <<< "$served" | sed 's/<h1>//' || echo nothing)"; fi

# 5. tmp is empty (including the file named -rf)
left=$(find "$ROOT/shared/tmp" -mindepth 1 2>/dev/null | wc -l)
if [[ -d "$ROOT/shared/tmp" && $left -eq 0 ]]; then pass "shared/tmp is empty"; else fail "shared/tmp still holds $left entries: ls -la $ROOT/shared/tmp"; fi

# 6. free space: no stray large files anywhere in the tree
big=$(find "$ROOT" -type f -size +50M 2>/dev/null | wc -l)
used_mb=$(du -sm "$ROOT" | cut -f1)
if [[ $big -eq 0 && $used_mb -lt 100 ]]; then pass "no files over 50 MiB; the tree uses ${used_mb} MiB"; else fail "$big file(s) over 50 MiB remain; the tree uses ${used_mb} MiB (look in hidden directories too)"; fi

# 7. archive of the two old releases
arch=""
for a in "$ROOT/archive/old-releases.tar.gz" "$ROOT/archive/old-releases.tar.zst"; do [[ -f $a ]] && arch=$a; done
if [[ -z $arch ]]; then
  fail "archive/old-releases.tar.gz (or .tar.zst) not found"
else
  list=$(tar -tf "$arch" 2>/dev/null || true)
  ok=1
  for r in 20261028 20261105; do
    if grep -E "(^|/)releases/$r/config/app.conf$" >/dev/null <<< "$list"; then :; else ok=0; fi
  done
  if grep -E "(^|/)releases/$GOOD/" >/dev/null <<< "$list"; then ok=0; fi
  if [[ $ok -eq 1 ]]; then pass "$(basename "$arch") contains releases 20261028 and 20261105 (and not $GOOD)"; else fail "$(basename "$arch") must contain releases/20261028/ and releases/20261105/ with their files, and not $GOOD (tar -tf $arch)"; fi
fi

# 8. old releases removed after archiving
remaining=$(find "$ROOT/releases" -mindepth 1 -maxdepth 1 -printf '%f ' 2>/dev/null)
if [[ ${remaining% } == "$GOOD" ]]; then pass "releases/ now holds only $GOOD"; else fail "releases/ holds: ${remaining% } (expected only $GOOD)"; fi

if (( fails > 0 )); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
