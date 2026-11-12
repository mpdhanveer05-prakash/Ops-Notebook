#!/usr/bin/env bash
# C02-LAB04 setup: run as learner on ubu1 and on rocky1 (no sudo needed).
# Creates ~/c02-lab04 (or $C02_LAB04_DIR) with map-<hostname>.txt (12 items to locate) and differences.md.
# Re-running keeps files you have already edited.
set -euo pipefail
LAB="${C02_LAB04_DIR:-$HOME/c02-lab04}"
host=$(hostname -s)

if [[ -e "$LAB" && ! -e "$LAB/.c02-lab04" ]]; then
  echo "FAIL $LAB exists but was not created by this lab; move it away first." >&2
  exit 1
fi
mkdir -p "$LAB"
touch "$LAB/.c02-lab04"

map="$LAB/map-$host.txt"
if [[ -e "$map" ]]; then
  echo "kept   $map (already exists)"
else
  cat > "$map" <<'TXT'
# C02-LAB04 filesystem map for THIS host. For each item write:  key=PATH|TYPE|OWNER
#   PATH  absolute path (starts with /)
#   TYPE  one of: regular directory link block character socket pipe   (what ls -l / stat says for PATH itself)
#   OWNER the owning user name of PATH itself (ls -ld or stat -c %U)
# 1  The SSH server's main configuration file
sshd_config=?
# 2  The general system log as a text file (the name differs between the two families)
system_log=?
# 3  The kernel image that is running now (the file in /boot whose name ends in the output of uname -r)
kernel=?
# 4  The status file, in /proc, of the process that reads it (hint: a link that always means "me")
self_status=?
# 5  The device file of the filesystem mounted at /  (as findmnt reports it)
root_device=?
# 6  The directory holding installed packages' documentation (README files, changelogs)
docs_dir=?
# 7  The world-writable scratch directory
temp_dir=?
# 8  The file that identifies the distribution and version
os_release=?
# 9  The Bash program itself
bash_program=?
# 10 The top-level directory for essential commands, as it exists after the /usr merge
bin_dir=?
# 11 The "black hole" device that discards everything written to it
null_device=?
# 12 Any socket under /run (find one with: find /run -maxdepth 3 -type s)
run_socket=?
TXT
  echo "copied $map"
fi

if [[ ! -e "$LAB/differences.md" ]]; then
  printf '# Ubuntu vs Rocky: where the two maps differ\n\n| Item | ubu1 | rocky1 | Why |\n|---|---|---|---|\n' > "$LAB/differences.md"
fi
echo "Lab ready. Fill in $map, then run: bash check.sh"
