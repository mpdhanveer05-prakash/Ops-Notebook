# C02-L15 Practical assignment: hints

<details><summary>Hint 1: XFS on an LV</summary>

`sudo mkfs.xfs -L uploads /dev/vg_app/lv_uploads`. Remember XFS needs at least 300 MB with current xfsprogs; 2 GiB is fine. In fstab use `/dev/mapper/vg_app-lv_uploads /srv/uploads xfs defaults,nofail 0 0`.
</details>

<details><summary>Hint 2: running the writer and filler on rocky1</summary>

Copy the LAB15 `files/` folder to rocky1 (for example with `scp -r`, C02-L19, or from your course folder) and run `sudo systemd-run --unit=uploads-writer /usr/bin/bash /path/to/writer.sh /srv/uploads`, then `sudo bash fill.sh /srv/uploads 90`. The error file is `/var/tmp/c02-lab15-writer.err`.
</details>

<details><summary>Hint 3: the two grows</summary>

First `sudo lvextend -r -L +1G vg_app/lv_uploads` (free extents already exist because the LV is 2 GiB of about 5 GiB). Then `pvcreate` and `vgextend` the second disk and `lvextend -r -l +100%FREE`. `sudo lvs -o +devices vg_app` shows on which disks the extents live.
</details>

<details><summary>Hint 4: the written answers</summary>

Look at the output of `lvextend -r`: it names the tool. Check `man xfs_growfs` for whether it wants the device or the mount point.
</details>

<details><summary>Hint 5: cleanup order</summary>

Stop the writer unit, `umount`, remove the fstab line and `daemon-reload`, then `lvremove`, `vgremove`, `pvremove` each disk, then `lsblk -f` and `sudo wipefs /dev/sdX` (without `-a`, it only lists signatures).
</details>
