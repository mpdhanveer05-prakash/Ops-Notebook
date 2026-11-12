# C02-L15 Knowledge check: answers

1. **b) `vgextend`.** It adds a physical volume to a volume group (`vgextend vg_data /dev/sdd`). `lvextend` (a) grows a logical volume using space already in the VG; `pvresize` (c) tells LVM that an existing PV got bigger; `resize2fs` (d) grows an ext4 filesystem.

2. **b) The filesystem was not grown.** `lvextend` without `-r` enlarges only the block device; the ext4 filesystem inside still has its old size, which is what `df` reports. Fix: `sudo resize2fs /dev/vg_data/lv_logs` (or for XFS `sudo xfs_growfs MOUNTPOINT`), or use `-r` next time. No reboot is needed (a); (c) would have made `lvextend` fail; `df` does not cache (d).

3. A **physical volume** is a disk or partition initialised for LVM and divided into **extents** (4 MiB by default). A **volume group** pools the extents of one or more PVs. A **logical volume** is a block device made of a list of extents from the VG, which may come from any PV in it. Because an LV's extents can come from several disks, a filesystem on it can be larger than any single disk, and it can grow by adding extents (from a new disk added with `vgextend`) while mounted.

4. **2,558 extents** (1,279 x 2) x 4 MiB = **10,232 MiB** (just under 10 GiB; `lvs` shows `9.99g`).

5. The VG is about 48 GiB with about 24 GiB free and one LV: the Ubuntu Server installer's guided LVM layout, which gives the root LV roughly half of the VG. To give root all of it: `sudo lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv`.

6. In order, all online:
   ```bash
   lsblk /dev/sda                                   # confirm the disk shows the new size
   sudo growpart /dev/sda 3                         # grow partition 3 into the new space
   sudo pvresize /dev/sda3                          # grow the PV to the partition's new size
   sudo lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv  # grow LV and ext4 filesystem
   df -h /
   ```
   If the guest does not see the larger disk yet, a rescan (`echo 1 | sudo tee /sys/class/block/sda/device/rescan`) or a reboot is needed first.

7. Any three: a snapshot lives in the **same volume group on the same disks**, so a disk failure or a deleted VG loses it with the original; it is **copy-on-write**, so a month of changes will fill it and it then becomes **invalid**; it **slows writes** to the origin while it exists; it is not tested, catalogued, or stored off-site like a backup; restoring from it rolls back the whole volume. Instead: use a real backup tool that copies data elsewhere (C24), and use a snapshot only briefly, for example to take a consistent backup or before a risky upgrade, then remove it.

8. XFS cannot be shrunk. Options: create a new, smaller LV (XFS or another filesystem), copy the data across (`cp -a`, `rsync -aAX`, or `xfsdump`/`xfsrestore`) during a maintenance window, switch the mount (fstab) to the new LV, verify, then remove the old LV to free its extents. Plan sizes so this is rarely needed: allocate modestly and grow later.
