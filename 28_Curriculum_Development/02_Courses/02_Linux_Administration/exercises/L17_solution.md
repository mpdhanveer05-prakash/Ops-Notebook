# C02-L17 Practical assignment: reference solution

Open only after your own attempt. The incident note for LAB17 is shown in lesson section 7.7; the runbook follows sections 4.1-4.8. This page gives a reference helper script and marking notes.

## space-report.sh (read-only)

```bash
#!/usr/bin/env bash
# space-report.sh PATH - read-only space, inode and deleted-open-file report for the filesystem holding PATH.
# Exit 0 if space and inodes are both below 90%, 1 otherwise, 2 on usage error. Run as root for full results.
set -euo pipefail
path=${1:?usage: space-report.sh PATH}
mnt=$(findmnt -no TARGET -T "$path")
echo "== Filesystem holding $path: $mnt"
df -h "$mnt" | tail -n1
df -i "$mnt" | tail -n1
echo "== Largest directories under $mnt (this filesystem only)"
du -xh --max-depth=1 "$mnt" 2>/dev/null | sort -h | tail -n 6
echo "== Directories with most inodes"
du -x --inodes --max-depth=1 "$mnt" 2>/dev/null | sort -n | tail -n 6
echo "== Deleted files still held open on this filesystem"
found=0
for fd in /proc/[0-9]*/fd/*; do
  t=$(readlink "$fd" 2>/dev/null) || continue
  [[ $t == *' (deleted)' ]] || continue
  file=${t% (deleted)}
  [[ $(findmnt -no TARGET -T "$(dirname "$file")" 2>/dev/null || true) == "$mnt" ]] || continue
  pid=${fd#/proc/}; pid=${pid%%/*}
  size=$(stat -L -c %s "$fd" 2>/dev/null || echo "?")
  echo "pid $pid ($(cat "/proc/$pid/comm" 2>/dev/null)) fd ${fd##*/}: $file, $size bytes"
  found=1
done
((found)) || echo "(none)"
read -r space inodes < <(df --output=pcent,ipcent "$mnt" | tail -n1 | tr -d '%')
[[ $inodes == - ]] && inodes=0
echo "== Space ${space}%, inodes ${inodes}%"
(( space < 90 && inodes < 90 ))
```

Notes: the script only reads (`df`, `du`, `findmnt`, `readlink`, `stat`); the last line's arithmetic test provides the exit status. Some filesystems report inode usage as `-`, handled above. `dirname` of a deleted file's former path still works because only the name was removed. Run as root to see every process's descriptors.

## Expected test outputs (example)

During the broken LAB17 round (real mode):

```text
== Filesystem holding /var/log/brewbase: /
/dev/mapper/ubuntu--vg-ubuntu--lv   23G   22G     0 100% /
...
== Deleted files still held open on this filesystem
pid 3305 (python3) fd 3: /var/log/brewbase/trace.log.1, 9395240960 bytes
== Space 100%, inodes 3%
$ echo $?
1
```

After the fix: the deleted-file section prints `(none)`, `Space 22%`, and `echo $?` prints `0`.

## Marking notes

- The script must be read-only (no `rm`, `truncate`, `>` to files other than standard output).
- It must stay on one filesystem (`-x`) and detect the deleted-but-open file in the broken round.
- The runbook must contain `df -i`, `lsof +L1` (or the `/proc` method), "truncate, do not delete active logs", and the limit/fix/resources decision.
