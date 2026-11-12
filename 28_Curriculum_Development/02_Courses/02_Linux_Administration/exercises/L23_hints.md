# C02-L23 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: capture console text you cannot copy</summary>

Hypervisor consoles often do not support copy and paste. Take a screenshot of the console at each important moment (the emergency prompt, the GRUB edit), and after recovery get the text from `journalctl -b -1` instead. The journal has exactly what was on the screen, with timestamps.
</details>

<details><summary>Hint 2: a safe test fstab line on ubu1</summary>

Generate a UUID that cannot exist with `cat /proc/sys/kernel/random/uuid`, create the mount point (`sudo mkdir -p /mnt/l23test`) and append `UUID=<that uuid> /mnt/l23test ext4 defaults 0 2` to `/etc/fstab` after `sudo cp -p /etc/fstab /etc/fstab.bak`. Run `sudo findmnt --verify` before rebooting: it already warns about it. That warning is exactly what you are training yourself to read.
</details>

<details><summary>Hint 3: getting a root shell on ubu1 when emergency mode refuses you</summary>

If the emergency prompt reports a locked root account, reboot, open the GRUB menu (7.5 made it visible), choose *Advanced options for Ubuntu* → *(recovery mode)* → *root*. Remount read-write first (`mount -o remount,rw /`), then fix fstab.
</details>

<details><summary>Hint 4: proving the nofail variant</summary>

After rebooting with `nofail,x-systemd.device-timeout=5s`, run `systemctl get-default`, `systemctl is-system-running` and `systemctl status mnt-l23test.mount`. The mount unit should not be active, and the boot should reach `multi-user.target`. `systemd-analyze critical-chain` should not show a 90-second wait. Remove the test line afterwards.
</details>
