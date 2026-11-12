# C02-L14 Practical assignment: reference solution

Open only after your own attempt. Outputs are examples in the formats of Rocky Linux 9; your names, sizes and UUIDs differ.

## Change plan (written before execution)

```text
Change: add 5 GB data disk to rocky1, mounted at /srv/rocky-data          Window: lab, 30 min
Before state: lsblk -f, df -hT, cat /etc/fstab saved to ~/change-before.txt
1 Identify   lsblk -f -> the 5G disk with no partitions and no FSTYPE (expected /dev/sdb); sudo blkid /dev/sdb prints nothing
2 Partition  sudo parted -s /dev/sdb mklabel gpt mkpart rocky-data xfs 1MiB 100%   -> lsblk shows sdb1
3 Filesystem sudo mkfs.xfs -L rocky-data /dev/sdb1                                  -> blkid shows TYPE="xfs"
4 Mount pt   sudo mkdir -p /srv/rocky-data
5 fstab      sudo cp -a /etc/fstab /etc/fstab.bak
             UUID=<blkid -s UUID -o value /dev/sdb1> /srv/rocky-data xfs defaults,nofail 0 0
6 Test       sudo findmnt --verify; sudo systemctl daemon-reload; sudo mount -a; findmnt /srv/rocky-data
             sudo restorecon -Rv /srv/rocky-data
7 Reboot     sudo reboot; findmnt /srv/rocky-data
Rollback (reverse): sudo cp -a /etc/fstab.bak /etc/fstab; sudo systemctl daemon-reload;
             sudo umount /srv/rocky-data; sudo wipefs -a /dev/sdb1 /dev/sdb; detach disk in hypervisor
```

## Execution highlights

```bash
# Rocky Linux 9
sudo findmnt --verify
```
```text
Success, no errors or warnings detected
```

Boot with the disk detached:

```bash
systemctl --failed
findmnt /srv/rocky-data || echo "not mounted"
```
```text
  UNIT                     LOAD   ACTIVE SUB    DESCRIPTION
● srv-rocky\x2ddata.mount  loaded failed failed /srv/rocky-data
not mounted
```

(Depending on timing, the unit may instead be listed as inactive with a "Dependency failed"/"Timed out waiting for device" message in `journalctl -b`; either way the system reached `multi-user.target` and SSH worked.) After re-attaching and booting, `findmnt /srv/rocky-data` shows `/dev/sdb1 xfs`.

## Inode explanation

`df -i /srv/rocky-data` shows a total of about 2.6 million inodes for a 5 GiB XFS filesystem: XFS allocates inodes on demand and reports the maximum allowed (by default up to 25% of the space, at 512 bytes per inode). An ext4 filesystem of 5 GiB would have a fixed 327,680 inodes (5 GiB / 16 KiB), created up front and never more.

## Marking notes

- The plan must precede the execution and include rollback commands.
- Deduct for device names in fstab, missing `nofail`, or rebooting without `findmnt --verify`/`mount -a`.
- On Rocky, `restorecon` is expected (SELinux labels for a new mount point).
