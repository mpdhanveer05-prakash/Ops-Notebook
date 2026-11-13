#!/usr/bin/env bash
# C16-LAB07 reference solution: replaces user-data.yaml with the fixed version and writes an incident note.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab07}"
PUB="$(cut -d' ' -f1,2 "$LAB_DIR/id_lab.pub")"
sed "s|@PUBKEY@|$PUB|" "$HERE/files/user-data.fixed.tmpl" > "$LAB_DIR/user-data.yaml"
cat > "$LAB_DIR/incident-note.md" <<'N'
# Incident note: brewbase-web first boot failed

## Symptom
The Brewbase page did not load on the new VM; the console showed a login prompt but no web service.

## Cause
Three faults: (1) the nginx write_files entry had its `content:` key indented one space too few, so cloud-init could not parse the user-data and skipped all of it; (2) user brewops carried an old laptop's public key, so SSH was refused; (3) nginx was configured to listen on 127.0.0.1 only.

## Fix
Re-indented the entry, replaced the key with the one in id_lab.pub, and set `listen 80 default_server;` (plus the IPv6 line). Relaunched the VM from the corrected file.

## Prevention
Run the offline validator (and `cloud-init schema --config-file`) before every launch; review user-data in pull requests; test the page from outside the VM, not only from localhost.
N
echo "Applied the fixed user-data and wrote incident-note.md in $LAB_DIR"
