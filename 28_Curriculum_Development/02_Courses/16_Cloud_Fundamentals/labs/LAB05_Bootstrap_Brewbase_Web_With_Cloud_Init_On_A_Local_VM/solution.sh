#!/usr/bin/env bash
# C16-LAB05 reference solution: writes the completed user-data and the notes file.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab05}"
PUB="$(cut -d' ' -f1,2 "$LAB_DIR/id_lab.pub")"
sed "s|@PUBKEY@|$PUB|" "$HERE/files/user-data.solution.tmpl" > "$LAB_DIR/user-data.yaml"
cat > "$LAB_DIR/notes.md" <<'N'
# LAB05 notes

## Sizing
web: 200 requests/s x 0.5 ms CPU = 100 ms of CPU per second = 0.1 vCPU; memory about 0.6 GB with the OS.
A small burstable size with 2 GB of memory is enough because the VM is idle most of the day and the baseline covers the average.
orders-api at the same peak would also fit a small general-purpose size; postgres is chosen by memory first.

## Billing
Running: compute, boot disk and public address all bill.
Stopped: compute stops, the boot disk and any reserved public address keep billing.
Deleted: everything stops only if the disk, snapshots and reserved address are also deleted.

## Metadata
A plain GET to the mock returned 401; the PUT-then-GET flow returned the instance id. Tokens stop a simple SSRF GET from reading metadata.
N
echo "Wrote $LAB_DIR/user-data.yaml and $LAB_DIR/notes.md"
