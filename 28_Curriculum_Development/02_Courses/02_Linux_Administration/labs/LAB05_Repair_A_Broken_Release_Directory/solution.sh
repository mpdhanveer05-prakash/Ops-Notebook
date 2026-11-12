#!/usr/bin/env bash
# C02-LAB05 reference solution: the commands a learner would type, as a script (re-runs itself with sudo).
set -euo pipefail
ROOT="${C02_LAB05_ROOT:-/srv/brewbase-web}"
if [[ $EUID -ne 0 && $ROOT == /srv/* ]]; then
  exec sudo env C02_LAB05_ROOT="$ROOT" bash "$0" "$@"
fi
cd "$ROOT"

echo "== Evidence"
bin/show-menu | head -n 3 || true
ls -l current                      # current -> releases/20261112-1 (in red: dangling)
readlink -f current || true        # the target does not exist
ls releases
tail -n 4 deploy.log

echo "== Fault 1: point current at the newest complete release, atomically"
ln -s releases/20261112-2 current.new
mv -T current.new current          # rename() replaces the old link in one step
readlink current

echo "== Fault 2: the live config is an older release's; find a recent copy of the right one"
cat releases/20261112-2/config/app.conf
find "$ROOT" -name 'app.conf*' -mmin -1440 -printf '%TY-%Tm-%Td %TH:%TM  %p\n' | sort
diff shared/.backup/app.conf.20261112 releases/20261112-2/config/app.conf || true
cp shared/.backup/app.conf.20261112 releases/20261112-2/config/app.conf
bin/show-menu | grep '<h1>'

echo "== Fault 3: the file named -rf"
ls -la shared/tmp
rm -v -- shared/tmp/-rf            # '--' ends options; ./-rf would also work

echo "== Fault 4: where did the space go? (du -sh * skips dot-directories)"
du -sh -- * .[!.]* 2>/dev/null | sort -h
find "$ROOT" -type f -size +100M -exec ls -lh {} +
rm -rv -- .cache/old-builds

echo "== Archive the old releases, verify, then remove them"
tar -czf archive/old-releases.tar.gz releases/20261028 releases/20261105
tar -tzf archive/old-releases.tar.gz | head -n 5
rm -r -- releases/20261028 releases/20261105
ls -l releases archive
