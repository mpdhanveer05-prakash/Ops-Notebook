#!/usr/bin/env bash
# C13-LAB05 reference solution: overlays the fixed files, regenerates the lock file for three platforms, writes notes.md.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab05}"
. "$HERE/files/lib.sh"
find_tools
for d in f1_cycle f2_foreach f3_constraints f4_lockfile f5_types f6_partial; do
  cp -a "$HERE/files/fixed/$d/." "$LAB_DIR/$d/"
done
# F3: the module cache from the failed init is stale
rm -rf "$LAB_DIR/f3_constraints/.terraform"
# F4: remove the bad lock file and record checksums for the platforms the team uses
rm -rf "$LAB_DIR/f4_lockfile/.terraform" "$LAB_DIR/f4_lockfile/.terraform.lock.hcl"
(cd "$LAB_DIR/f4_lockfile" && "$TF" init -input=false -no-color >/dev/null && \
  "$TF" providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64 >/dev/null)

cat > "$LAB_DIR/notes.md" <<'ZZNOTES'
# Notes on the six failed jobs

## F1 dependency cycle
Symptom: Error: Cycle with terraform_data.api and terraform_data.db. Cause: each resource read the other's output, so neither could be created first. Fix: the database no longer reads the API's output; the API reads the database's. Why safe: no information was lost, the database never needed the API address.

## F2 for_each keys known only after apply
Symptom: Invalid for_each argument, keys derived from resource attributes that cannot be determined until apply. Cause: the set keys contained a random_id that exists only after apply. Fix: literal keys orders and inventory, with the random suffix moved into the file name value. Why safe: the number of instances is now known at plan time.

## F3 provider constraint conflict
Symptom: init cannot find a random provider release matching both constraints. Cause: the root asks for ~> 3.5 and the legacy module for < 3.0, which no release satisfies. Fix: relax the module to >= 3.0 after checking it works with 3.x. Why safe: planned and applied with the newer provider.

## F4 lock file checksums
Symptom: init fails because the package does not match the checksums in the lock file. Cause: the lock file was written on another platform, so it lacked a checksum for this one. Fix: delete the lock file, run init, then providers lock for linux, mac and windows platforms. Why safe: the lock file only records what the registry serves.

## F5 type mismatch
Symptom: Invalid value for input variable ports, element 1 must be a number. Cause: terraform.tfvars had the string "http" in a list of numbers. Fix: use numeric ports. Why safe: the variable type documents the contract.

## F6 half-applied run
Symptom: local-exec provisioner error exit status 1, and the next plan wants to replace terraform_data.bootstrap. Cause: the bootstrap command checked for a flag file that nothing creates, so the resource was created but marked tainted and the resource after it was never created. Fix: the command now creates the flag; a normal apply replaces the tainted resource and creates the remaining file. State then holds all resources untainted.
ZZNOTES
echo "Fixes installed and notes.md written in $LAB_DIR. Now run: bash check.sh"
