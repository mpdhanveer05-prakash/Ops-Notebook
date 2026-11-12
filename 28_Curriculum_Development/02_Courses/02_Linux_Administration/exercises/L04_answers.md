# C02-L04 Knowledge check: answers

1. **b) `/usr/local/bin`.** It is on every user's PATH and is reserved for software the local administrator installs, so package updates never touch it. `/usr/bin` belongs to the package manager; `/tmp` may be cleaned; `/root` is root's private home.

2. **c) `/var/log/messages`.** `/var/log/syslog` is the Debian/Ubuntu name. Both families also keep the systemd journal (C02-L12).

3. `b`: a **block device** (a disk). `rw-rw----`: the owner (`root`) and the group (`disk`) may read and write; others have no access. `1`: one name (link count). `root disk`: owner and group. `8, 16`: **major** number 8 (the SCSI/SATA disk driver) and **minor** number 16 (the second disk, `sdb`; `sda` is 8, 0) instead of a size. `Nov 12 08:54`: last modification time (device files are created at boot). `/dev/sdb`: the name.

4. Within one filesystem, `mv` only changes **directory entries**: the name is removed from one directory and added to another, pointing to the same inode; no data is copied. Another filesystem has its own inodes and blocks, so `mv` must **copy** all 20 GB and then delete the original.

5. `findmnt -T /var/lib/postgresql` (or `df -hT /var/lib/postgresql`). Both report the filesystem that contains the path, found by the longest matching mount point.

6. `/proc/self` is a symbolic link the kernel resolves to the `/proc/<PID>` directory of **whichever process is looking at it**. When `head` opens `/proc/self/status`, "self" is `head`, so the file describes `head` and its first line is `Name: head`. (The same command with `cat` would print `Name: cat`.)

7. There is only one copy. Since the `/usr` merge, `/bin` is a **symbolic link** to `usr/bin`, so `/bin/ls` and `/usr/bin/ls` are the same file reached by two paths (`ls -ld /bin` shows the link; `ls -li /bin/ls /usr/bin/ls` shows the same inode). Deleting "one set" would delete the commands, and could make the system unbootable.

8. The filesystem has run out of **inodes**: every file needs one, and millions of tiny files can use them all while space remains. Confirm with `df -i path` (look for `IUse%` at or near 100%). C02-L17 practises the fix.

9. From `/etc/ssh`: `../../var/log/auth.log` (up to `/etc`, up to `/`, then down). After `cd ../../var/log`, `cd -` takes you back to `/etc/ssh` (an absolute `cd /etc/ssh` also works).
