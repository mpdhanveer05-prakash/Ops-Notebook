# C02-L17 Practical assignment: hints

<details><summary>Hint 1: the filesystem holding a path</summary>

`findmnt -no TARGET -T PATH` prints the mount point of the filesystem that contains PATH; `df -P PATH` gives its line in a stable format. Use the mount point as the starting point for `du -x`.
</details>

<details><summary>Hint 2: largest directories and most inodes</summary>

`du -x --max-depth=1 MOUNT 2>/dev/null | sort -n | tail -n 6` (the last line is the total) and the same with `--inodes`. Keep `-x` so other filesystems are not counted.
</details>

<details><summary>Hint 3: deleted-but-open files without lsof</summary>

Loop over `/proc/[0-9]*/fd/*`, `readlink` each, keep those ending in ` (deleted)` and starting with the mount point. `stat -L -c %s /proc/PID/fd/N` gives the size. This works on minimal systems where `lsof` is not installed.
</details>

<details><summary>Hint 4: the exit code</summary>

`df --output=pcent,ipcent PATH | tail -n1` prints both percentages; strip the `%` signs and compare with 90. Remember `set -euo pipefail` and that `grep` returns 1 when nothing matches.
</details>

<details><summary>Hint 5: the runbook's decision for OOM kills</summary>

Put the table from lesson section 4.7 in the runbook as a decision step: "growing without bound -> fix; bounded but above limit -> raise deliberately; whole server short -> resources; no limit -> add one".
</details>
