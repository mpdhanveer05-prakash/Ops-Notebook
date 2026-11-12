#!/usr/bin/env bash
# C02-LAB05 setup: builds a fake brewbase-web release tree under /srv, then breaks it (four faults).
# Run as learner on ubu1 (or rocky1); it re-runs itself with sudo because /srv belongs to root.
# Re-running rebuilds the tree from scratch (all earlier fixes are lost).
#   C02_LAB05_ROOT=/some/dir   build somewhere else (testing; no sudo if you can write there)
#   C02_LAB05_STRAY_MB=1024    size of each of the two stray archives (default 1024 MiB = 2 GiB in total)
set -euo pipefail
ROOT="${C02_LAB05_ROOT:-/srv/brewbase-web}"
STRAY_MB="${C02_LAB05_STRAY_MB:-1024}"

if [[ $EUID -ne 0 && $ROOT == /srv/* ]]; then
  exec sudo env C02_LAB05_ROOT="$ROOT" C02_LAB05_STRAY_MB="$STRAY_MB" bash "$0" "$@"
fi
if [[ -e "$ROOT" && ! -e "$ROOT/.c02-lab05" ]]; then
  echo "FAIL $ROOT exists but was not created by this lab; move it away first." >&2
  exit 1
fi
if ! command -v tar >/dev/null; then
  echo "Installing tar (missing on minimal installs)"
  if command -v dnf >/dev/null; then dnf install -y -q tar; else apt-get install -y -qq tar; fi
fi

rm -rf -- "$ROOT"
mkdir -p "$ROOT"/{releases,shared/tmp,shared/backups,shared/.backup,shared/fallback,bin,archive,.cache/old-builds}
touch "$ROOT/.c02-lab05"

menu() { # menu <season> <item1> <item2>
  printf '<!doctype html>\n<title>Brewbase %s menu</title>\n<h1>Brewbase %s menu</h1>\n<ul><li>%s</li><li>%s</li></ul>\n' "$1" "$1" "$2" "$3"
}
conf() { # conf <release> <menu file>
  printf '# brewbase-web configuration\nrelease=%s\nmenu_file=%s\ncurrency=INR\nlisten_port=8080\n' "$1" "$2"
}
release() { # release <name> <days ago> <menu file>
  local d="$ROOT/releases/$1"
  mkdir -p "$d/public" "$d/config"
  menu autumn "Pumpkin spice latte" "Masala chai" > "$d/public/menu-autumn.html"
  [[ $3 == public/menu-winter.html ]] && menu winter "Hot chocolate" "Cardamom flat white" > "$d/public/menu-winter.html"
  conf "$1" "$3" > "$d/config/app.conf"
  echo "$1" > "$d/VERSION"
  find "$d" -exec touch -h -d "$2 days ago" {} +
}

# The healthy design: three releases, "current" pointing at the newest.
release 20261028 15 public/menu-autumn.html
release 20261105 7 public/menu-autumn.html
release 20261112-2 0 public/menu-winter.html
menu autumn "Pumpkin spice latte" "Masala chai" > "$ROOT/shared/fallback/menu.html"

cat > "$ROOT/bin/show-menu" <<'SH'
#!/usr/bin/env bash
# Prints the menu the site is serving: current/<menu_file from current/config/app.conf>,
# or the cached fallback menu when the current release or its menu cannot be read.
root="${C02_LAB05_ROOT:-/srv/brewbase-web}"
cur="$root/current"
if [[ -r "$cur/config/app.conf" ]]; then
  mf=$(sed -n 's/^menu_file=//p' "$cur/config/app.conf" | head -n 1)
  if [[ -n $mf && -r "$cur/$mf" ]]; then cat "$cur/$mf"; exit 0; fi
fi
echo "(release not readable: serving the cached fallback menu)" >&2
cat "$root/shared/fallback/menu.html"
SH
chmod 755 "$ROOT/bin/show-menu"

cat > "$ROOT/deploy.log" <<'LOG'
2026-11-12T09:30:02Z deploy 20261112-1 started
2026-11-12T09:31:40Z switched current -> releases/20261112-1
2026-11-12T11:02:15Z deploy 20261112-2 started (hotfix: winter menu and prices)
2026-11-12T11:02:58Z backup: shared/.backup/app.conf.20261112 written from the release config
2026-11-12T11:03:09Z ERROR could not switch current -> releases/20261112-2 (No space left on device)
2026-11-12T11:20:44Z cleanup: removed releases/20261112-1 (superseded by 20261112-2)
2026-11-12T11:21:30Z cleanup: shared/tmp still not empty after 'rm -v *' (1 entry left); stopping
2026-11-12T11:40:12Z manual change by ops: copied config from an older release "to test something"
LOG

# Decoy backups: old, harmless copies of earlier configurations.
conf 20261020 public/menu-autumn.html > "$ROOT/shared/backups/app.conf.20261020"
conf 20261105 public/menu-autumn.html > "$ROOT/shared/backups/app.conf.20261105"
touch -d "20 days ago" "$ROOT/shared/backups/app.conf.20261020"
touch -d "7 days ago" "$ROOT/shared/backups/app.conf.20261105"

# --- the faults ---------------------------------------------------------------------------------
# 1. "current" points to a release that the cleanup deleted (a dangling symlink).
ln -sfn releases/20261112-1 "$ROOT/current"
# 2. The good config was saved in a hidden backup directory, then the live one was overwritten with an older one.
cp "$ROOT/releases/20261112-2/config/app.conf" "$ROOT/shared/.backup/app.conf.20261112"
touch -d "3 hours ago" "$ROOT/shared/.backup/app.conf.20261112"
conf 20261105 public/menu-autumn.html > "$ROOT/releases/20261112-2/config/app.conf"
touch -d "2 hours ago" "$ROOT/releases/20261112-2/config/app.conf"
# 3. A file literally named "-rf" that 'rm *' treats as options, so it is never removed.
: > "$ROOT/shared/tmp/-rf"
# 4. Two stray build archives in a dot-directory, invisible to 'ls' and to 'du -sh *'.
for b in build-20261001 build-20261015; do
  f="$ROOT/.cache/old-builds/$b.tar.gz"
  fallocate -l "${STRAY_MB}M" "$f" 2>/dev/null || truncate -s "${STRAY_MB}M" "$f"
done
touch -d "30 days ago" "$ROOT/.cache/old-builds/"*.tar.gz

cat <<'EOF'

=== Ticket BB-2214 (Priority 2) ===================================================
"Yesterday's release was supposed to put the winter menu live, but the site still
 serves the old autumn menu. The deploy job also complained about disk space, and
 the nightly tmp cleanup keeps failing. Please fix the release, tidy up, and archive
 the old releases (20261028 and 20261105) into /srv/brewbase-web/archive/
 old-releases.tar.gz before removing them. Don't touch release 20261112-2's menus."
=====================================================================================
See what the site serves:  /srv/brewbase-web/bin/show-menu
When you think it is fixed: bash check.sh
EOF
