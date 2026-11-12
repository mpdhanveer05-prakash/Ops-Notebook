# C02-L23 Knowledge check: answers

1. **c) initramfs.** The kernel has started (its messages are on screen) and handed over to the initramfs, which cannot find the root device named on the command line, so dracut drops to its emergency shell. Firmware (a) and GRUB (b) already did their jobs; systemd on the real root (d) never started. Next checks: the `root=` and `rd.lvm.lv=` parameters in GRUB (`e`), `lvm vgscan`/`lvs` from the dracut shell to see whether the volume group exists under another name, and whether an older kernel boots.

2. **b) An `/etc/fstab` entry whose device is missing.** Each fstab line is a mount unit required by `local-fs.target`; when a device does not appear within the timeout, the mount fails, `local-fs.target` fails, and systemd starts `emergency.target`. A `default.target` typo (a) sends the boot to *rescue* mode with "Failed to load default target". A wrong password (c) does not stop booting. A Secure Boot problem (d) stops much earlier, before the kernel runs.

3. **`rescue.target`** brings up a minimal system with local filesystems mounted (`sysinit.target`) and a root shell, but no network services; **`emergency.target`** gives a root shell with almost nothing started, the root filesystem possibly read-only, and no other mounts. **Only emergency mode works** when the local mounts themselves fail, for example an fstab entry for a missing disk: rescue mode needs `local-fs.target`, so it would hit the same failure. (Both need the root password or one of the methods in 4.8.)

4. GRUB menu → highlight the normal kernel → `e` → at the end of the `linux` line add ` rd.break` → `Ctrl+X`. Then:
   ```text
   mount -o remount,rw /sysroot
   chroot /sysroot
   passwd                 # new root password (or another account: passwd asha)
   touch /.autorelabel
   exit
   exit
   ```
   The relabel runs on the next boot and reboots once. Without `touch /.autorelabel`, `/etc/shadow` can be left with the wrong SELinux label and logins fail. (On Rocky 9.0 only, use the rescue kernel entry because `rd.break` asked for the root password there.)

5. (a) `systemd-analyze critical-chain` (optionally followed by a unit name). (b) `journalctl -b -1 -p err` (needs a persistent journal). `systemd-analyze blame` alone is not the answer to (a): it lists durations, not what actually delayed the target.

6. `UUID=3f2a...  /backup  ext4  defaults,nofail,x-systemd.device-timeout=10s  0  2`. **UUID** identifies the disk whatever device name it gets. **`nofail`** lets the boot continue when the disk is absent (the mount is simply not active). **`x-systemd.device-timeout=10s`** waits 10 seconds instead of 90 for the device, so boots without it are not slow. **`0 2`**: no dump; fsck after the root filesystem. Test with `sudo systemctl daemon-reload && sudo mount -a && findmnt /backup` while the disk is attached, and `sudo findmnt --verify`. (An alternative for removable media is `noauto,x-systemd.automount`, which mounts on first access.)

7. **Once:** at the GRUB menu choose *Advanced options for Ubuntu* and the previous kernel (not its recovery entry). **Default:** set `GRUB_DEFAULT` to that entry (or `GRUB_DEFAULT=saved` plus `sudo grub-set-default "<entry>"`) and run `sudo update-grub`. **Write down:** in the server's known-issues list and the incident note: which kernel is pinned, why (symptom, evidence), who decided, the date, the review date or the condition to remove the pin (a fixed kernel version), and that the server is missing the newer kernel's security fixes meanwhile. Also make sure the old kernel is not removed by `apt autoremove`.

8. **On a lab VM** the console is only reachable by you, through your own hypervisor, so console access already implies full control of the machine; being able to recover it is the point of the lesson. **In production**, anyone who can reach the console (data-centre staff, a compromised management interface, a cloud user with console rights) could do the same. Two controls: a **GRUB password** (stops editing the command line or choosing entries without it) and **full-disk encryption** (stops reading or changing the root filesystem without the key), together with restricting physical and console access itself.
