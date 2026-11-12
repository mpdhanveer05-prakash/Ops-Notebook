# C02-L15 Practical assignment: reference solution

Open only after your own attempt. Example for rocky1 with new disks `/dev/sdb` and `/dev/sdc` (check yours with `lsblk -f`). Outputs are examples.

```bash
# Rocky Linux 9
lsblk -f /dev/sdb /dev/sdc
sudo pvcreate /dev/sdb
sudo vgcreate vg_app /dev/sdb
sudo lvcreate -n lv_uploads -L 2G vg_app
sudo mkfs.xfs -L uploads /dev/vg_app/lv_uploads
sudo mkdir -p /srv/uploads
echo '/dev/mapper/vg_app-lv_uploads /srv/uploads xfs defaults,nofail 0 0' | sudo tee -a /etc/fstab
sudo findmnt --verify && sudo systemctl daemon-reload && sudo mount -a
sudo restorecon -Rv /srv/uploads

sudo systemd-run --unit=uploads-writer /usr/bin/bash ~/c02-labs/LAB15_The_Log_Volume_Is_Nearly_Full/files/writer.sh /srv/uploads
sudo bash ~/c02-labs/LAB15_The_Log_Volume_Is_Nearly_Full/files/fill.sh /srv/uploads 90

sudo lvextend -r -L +1G vg_app/lv_uploads
sudo lvs -o +devices vg_app; df -h /srv/uploads

sudo pvcreate /dev/sdc
sudo vgextend vg_app /dev/sdc
sudo lvextend -r -l +100%FREE vg_app/lv_uploads
sudo lvs -o +devices vg_app; df -h /srv/uploads

systemctl is-active uploads-writer; tail -n1 /srv/uploads/writer.log; cat /var/tmp/c02-lab15-writer.err
```

Expected shape of `lvs -o +devices` after the second grow: two segments, `/dev/sdb(0)` and `/dev/sdc(0)`, showing that the LV spans both disks.

**Written answers.** `-r` called **`xfs_growfs`**, which takes the **mount point** (`xfs_growfs /srv/uploads`), not the device. The volume cannot be shrunk back to 2 GiB because **XFS has no shrink operation**; the only route is a new, smaller LV and a copy.

**Cleanup:**

```bash
sudo systemctl stop uploads-writer
sudo umount /srv/uploads
sudo sed -i '\#^/dev/mapper/vg_app-lv_uploads #d' /etc/fstab && sudo systemctl daemon-reload
sudo lvremove -y vg_app/lv_uploads
sudo vgremove -y vg_app
sudo pvremove /dev/sdb /dev/sdc
lsblk -f /dev/sdb /dev/sdc            # no FSTYPE: the LVM labels are gone
```

## Marking notes

- Zero writer errors and a recent last line are required.
- `df` must show the size after each grow; if a learner forgot `-r`, `xfs_growfs /srv/uploads` afterwards is acceptable if explained.
- Accept a UUID-based fstab entry as an alternative to the mapper path.
