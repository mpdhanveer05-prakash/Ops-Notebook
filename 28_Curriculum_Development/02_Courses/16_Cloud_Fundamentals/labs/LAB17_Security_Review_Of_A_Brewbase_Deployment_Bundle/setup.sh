#!/usr/bin/env bash
# C16-LAB17 setup: copy the deployment bundle (without the answer key) and create the backup to protect.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB17_DIR:-$HOME/c16-lab17}
mkdir -p "$base/bundle" "$base/kms"
for f in "$here"/files/bundle/*; do
  [[ $(basename "$f") == answer_key.json ]] && continue
  cp "$f" "$base/bundle/"
done
# a deterministic sample "database dump" with an obvious marker string
{
  echo "-- brewbase nightly dump (training data, fake)"
  for i in $(seq 1 200); do echo "INSERT INTO orders VALUES ($i, 'customer-$i', 'flat white', $((i * 7 % 50 + 300)));"; done
} > "$base/backup.dump"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$base/backup.dump" | cut -d' ' -f1 > "$base/.backup.sha256"
else
  shasum -a 256 "$base/backup.dump" | cut -d' ' -f1 > "$base/.backup.sha256"
fi
echo "Lab folder ready: $base"
echo "Review $base/bundle, write findings.csv, then protect backup.dump with envelope encryption (see README)."
