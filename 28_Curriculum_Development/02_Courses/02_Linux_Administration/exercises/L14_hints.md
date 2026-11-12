# C02-L14 Practical assignment: hints

<details><summary>Hint 1: what belongs in the change plan</summary>

One line per step, each with the command and how you will know it worked. Identification: "the disk is the 5G one with no children and no FSTYPE in `lsblk -f`". Rollback goes in reverse order: remove the fstab line (restore `/etc/fstab.bak`), `daemon-reload`, `umount`, `wipefs -a` the disk, detach it in the hypervisor.
</details>

<details><summary>Hint 2: XFS on Rocky</summary>

XFS is the default on Rocky, so `mkfs.xfs -L rocky-data /dev/sdb1` needs no extra package. Use `0 0` for the last two fstab fields: XFS does not use boot-time fsck.
</details>

<details><summary>Hint 3: proving nofail</summary>

After booting without the disk, look at `systemctl --failed`, `journalctl -b -u 'srv-rocky\x2ddata.mount'` and `findmnt /srv/rocky-data` (prints nothing). Show also that you could log in over SSH. If you are nervous, take a snapshot before detaching.
</details>

<details><summary>Hint 4: the inode figure</summary>

ext4 fixes its inode count when the filesystem is created (by default one per 16 KiB); XFS creates inodes on demand and reports a ceiling based on a share of the space. Compute the ext4 figure for 5 GiB yourself to compare.
</details>
