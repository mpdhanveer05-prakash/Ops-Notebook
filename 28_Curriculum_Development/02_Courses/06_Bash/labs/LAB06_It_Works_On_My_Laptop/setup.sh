#!/usr/bin/env bash
# C06-LAB06 setup: "deploy" four scripts that work in their author's shell into ~/c06-lab06/bin,
# with the author's tools and customer data. Re-running restores the broken versions.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab06"
mkdir -p "$work/bin" "$work/tools" "$work/data"
cp "$here/files/broken/"*.sh "$work/bin/"
chmod 0755 "$work/bin/disk-report.sh" "$work/bin/menu-count.sh" "$work/bin/sync-status.sh"
chmod 0644 "$work/bin/welcome-letters.sh"        # the deploy forgot the execute bit
install -m 0755 "$here/files/bbctl" "$work/tools/bbctl"
cp "$here/files/customers.txt" "$work/data/customers.txt"
cp "$here/files/author.bashrc" "$work/author.bashrc"
rm -f "$work/.gitattributes"
echo "Deployed to $work/bin:"
ls -l "$work/bin"
echo
echo "The author swears they all work. See for yourself the way the deploy runs them:  bash check.sh"
