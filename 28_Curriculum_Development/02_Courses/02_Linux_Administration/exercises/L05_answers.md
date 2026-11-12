# C02-L05 Knowledge check: answers

1. **b) `cp -a`.** Archive mode copies recursively and keeps permissions, ownership, timestamps and symbolic links. `cp -r` copies recursively but resets metadata; `mv` moves; `-i` only asks before overwriting.

2. **c) Nothing, silently.** The shell expands `*` to `-rf`, so the command becomes `rm -rf` with no file operands. `-f` suppresses the "missing operand" error, so `rm` exits 0 and removes nothing. (In a directory with other entries, the same `rm *` would delete all of them recursively and keep `-rf`.)

3. A **hard link** is a second directory entry for the same inode; a **symbolic link** is a small file containing a path. Use a **symlink** for `current`: it can point to a directory (hard links cannot), it can be re-pointed by an atomic rename, and `ls -l` shows clearly which release is live.

4. `current` is a **dangling** symlink: its target `releases/20261112-1` no longer exists. `readlink -f /srv/app/current` shows the missing target, `ls /srv/app/releases` shows it is absent, and `find /srv/app -xtype l` lists the link as dangling.

5. List: `sudo find /var/log -type f -size +100M -mtime +7 -print`. Delete after reading the list: `sudo find /var/log -type f -size +100M -mtime +7 -delete` (with `-delete` last). For log files a service still writes, prefer rotation (C02-L12) to deletion.

6. `cmd > out.log 2>&1` sends stdout to the file, then stderr to the same place: both in the file. `cmd 2>&1 > out.log` first points stderr at the terminal (where stdout was then) and only afterwards moves stdout to the file, so errors still appear on screen.

7. Any two: **hidden directories** that `*` does not match (check `sudo du -sh /srv/.[!.]* /srv/*/.[!.]*` or `sudo find /srv -size +100M`); data **outside `/srv`** on the same filesystem (`sudo du -xh --max-depth=1 / | sort -h`); **deleted files still held open** by a process (`sudo lsof +L1`, C02-L17); data hidden **under a mount point** (C02-L14).

8. For Windows: `zip -r menu.zip releases/20261112-2/public`. For the Linux backup: `tar -czf release-20261112-2.tar.gz releases/20261112-2` (or `--zstd`), run with `sudo` if needed so all files are readable; tar keeps permissions and owners.

9. Press **Esc** (twice to be sure) to return to Normal mode, then type `:q!` and Enter. That quits without writing, so `/etc/hosts` is unchanged. (`u` would also undo edits, but `:q!` is the guaranteed exit.)

10. With `rm` then `ln -s` there is a moment when `current` does not exist, so requests arriving then fail; if `ln` fails, the site stays down. Creating `current.new` first and renaming it over `current` with `mv -T` replaces the link in one atomic operation: every request sees either the old or the new release.
