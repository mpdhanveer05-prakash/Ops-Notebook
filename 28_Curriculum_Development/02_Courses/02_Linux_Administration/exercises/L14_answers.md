# C02-L14 Knowledge check: answers

1. **b) `UUID=3f2c...`.** The UUID is stored inside the filesystem, so it follows the filesystem whichever order the disks are found in. `/dev/sdb1` (a, d) depends on discovery order. `/dev/disk/by-path/...` (c) is stable only as long as the disk stays on the same controller port; moving it changes the path.

2. **b) ext4 can be grown online but shrunk only when unmounted.** XFS cannot be shrunk at all (a). GPT allows 128 partitions by default (c is MBR's limit). MBR is limited to 2 TiB with 512-byte sectors (d).

3. **`nvme1n1` is the new disk**: it is a whole disk (`TYPE disk`) with no partitions and no filesystem, while `nvme0n1` holds `/boot/efi` and `/`. Its first partition will be **`nvme1n1p1`**: names ending in a digit get a `p` before the partition number.

4. `nofail` tells systemd that this mount is not required for the boot to succeed. If the device is missing, the boot continues without it and the failure is logged (the mount unit is marked failed). Without `nofail`, the mount is required by `local-fs.target`; systemd waits for the device (90 seconds by default) and then enters **emergency mode**, a console-only root shell with no network services, so SSH is unavailable.

5. Example (Ubuntu 24.04 or Rocky 9):
   ```bash
   lsblk -f /dev/vdb                                   # confirm: right size, no children, no FSTYPE
   sudo parted -s /dev/vdb mklabel gpt mkpart logs ext4 1MiB 100%
   sudo mkfs.ext4 -L logs /dev/vdb1
   sudo mkdir -p /var/log/brewbase
   uuid=$(sudo blkid -s UUID -o value /dev/vdb1)
   sudo cp -a /etc/fstab /etc/fstab.bak
   echo "UUID=$uuid /var/log/brewbase ext4 defaults,nofail 0 2" | sudo tee -a /etc/fstab
   sudo findmnt --verify
   sudo systemctl daemon-reload
   sudo mount -a
   findmnt /var/log/brewbase
   ```
   If `/var/log/brewbase` already contains files, move them away first and back afterwards, or they are hidden under the mount. Then reboot in a maintenance window and check `findmnt` again. Pass `2` because it is ext4 (checked after the root filesystem).

6. Check **inodes**: `df -i /srv/cache`. If `IUse%` is 100%, the filesystem has no free inodes, so no new files can be created, although blocks are free. Typical cause: an application writing huge numbers of tiny files (cache entries, sessions) on ext4, whose inode count is fixed when the filesystem is created. Find where with `sudo du --inodes -x /srv/cache | sort -n | tail` (or `find /srv/cache -xdev -type f | cut -d/ -f1-4 | sort | uniq -c | sort -n | tail`). C02-L17 covers the clean-up.

7. **The files are not gone; they are hidden** under the new mount. Mounting a filesystem on a directory shows the filesystem's (empty) contents instead of the directory's. Fix: `sudo umount /srv/brewbase-shared` (the files reappear), mount the new disk somewhere else (for example `/mnt/new`), copy the data with `cp -a` or `rsync -aAX`, verify, then mount the disk at the final place (and free the space taken by the hidden originals by deleting them while the disk is unmounted).

8. Any one of: space held by **files that were deleted while a process still had them open** (`du` cannot see them; `lsof +L1` can); files **hidden under a mount point**; directories `du` could not read (run it with `sudo`); ext4's reserved blocks and filesystem metadata are counted by `df` but are not files; `du` skipping other filesystems is the opposite case (`-x`). C02-L17 practises finding which one applies.
