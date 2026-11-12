# C02-L17 Knowledge check: answers

1. **b) `df -i`.** "No space left on device" with plenty of free blocks points to inode exhaustion. `free -h` (a) is about memory; `du -sh /` (c) measures bytes, not inodes; `lsof +L1` (d) explains space that `du` cannot see, but here `df` itself shows space is free.

2. **b) `sudo lsof +L1`.** It lists open files whose link count is 0: deleted but still held open, so their blocks are still allocated. `du` (a) cannot see deleted files at all; `tune2fs -l` (c) shows filesystem parameters; `journalctl --disk-usage` (d) only measures the journal.

3. Process 1201 (`nginx`, user `www-data`) has descriptor 5 open for writing on `access.log.1`, which was deleted (link count 0); the file still holds 4,294,967,296 bytes (4 GiB). Probably the log was rotated and then removed while nginx kept writing to it. Recover without reboot: (1) make nginx reopen its logs (`sudo systemctl reload nginx` or the reopen signal its logrotate `postrotate` uses); (2) restart nginx in a quiet moment; (3) as a bridge, truncate through the descriptor: `sudo truncate -s 0 /proc/1201/fd/5`. Afterwards fix rotation so it reloads nginx after rotating.

4. ext4 reserves a percentage of blocks (5% by default) that only root (or a configured user/group) may use. When ordinary users see 100%, root can still write: log in, run `sudo`, let root-owned daemons such as journald keep working, and clean up. Temporarily lowering the reserve (`tune2fs -m 1`) can even free space in an emergency, to be restored afterwards. XFS has no equivalent per-filesystem root reserve, so a full XFS filesystem is full for root too, which makes recovery harder.

5. ```bash
   # (a) directories with most files, staying on one filesystem
   sudo du --inodes -x /srv/sessions | sort -n | tail -n 5
   # (b) check first, then delete files older than 2 days matching sess_*
   sudo find /srv/sessions -xdev -type f -name 'sess_*' -mtime +2 | head
   sudo find /srv/sessions -xdev -type f -name 'sess_*' -mtime +2 | wc -l
   sudo find /srv/sessions -xdev -type f -name 'sess_*' -mtime +2 -delete
   df -i /srv/sessions
   ```
   Safe because: restricted to one filesystem (`-xdev`), to regular files, to the expected name pattern and to age; previewed before deleting; `find -delete` avoids "Argument list too long". (`-mtime +2` means modified more than 2 full days ago.)

6. Recommend **fixing the cause, not raising the limit**. Steady growth under constant load is a leak (or an unbounded cache): a 1 GiB limit only delays each kill and, if the leak continues, eventually lets one service consume most of the server. Keep `MemoryMax=256M` (it is protecting the server), find the change that started the growth (settings, release, traffic pattern; here `ORDERS_CACHE_MODE=unbounded`), fix or roll it back, add `MemoryHigh=` as an early brake and an alert on OOM kills. Raise the limit only if measurements show a bounded peak above the current limit.

7. (1) Put the reporting job in its own unit (or a systemd slice) with `MemoryMax=` (and `MemoryHigh=`), so that it is OOM-killed inside its own cgroup instead of exhausting the server. (2) Protect the database with a negative `OOMScoreAdjust=` (for example -500) so that, if the whole server does run out, it is not the first choice. Also acceptable: schedule the job away from busy periods, or reduce its memory use, and alert on swap activity and `MemAvailable`.

8. Any three, with a concrete form:
   - Rotation: `/etc/logrotate.d/APP` with `daily`, `rotate 7`, `maxsize 100M`, `compress`, and `copytruncate` or a `postrotate` reload; tested with `logrotate -d`.
   - Separate filesystem: an LV for `/var/log/APP` (`lvcreate`, fstab with `nofail`; C02-L15) so logs cannot fill `/var`.
   - Monitoring: alert at 80% and 90% for space **and** inodes on `/var`, and on growth rate.
   - Journal cap: `SystemMaxUse=500M` in `/etc/systemd/journald.conf` (or a drop-in) if the journal is persistent.
   - Application: default log level `info`, with a procedure to switch debug logging off after investigations.
