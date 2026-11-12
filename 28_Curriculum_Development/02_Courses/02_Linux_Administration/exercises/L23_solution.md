# C02-L23 Practical assignment: reference solution

Open only after you have a complete answer of your own. Outputs are examples in the formats of systemd 255 (Ubuntu 24.04) and 252 (Rocky 9); your UUIDs and times differ.

## Runbook excerpt: "A server does not boot"

| Console shows | Stage | First action |
|---|---|---|
| "No bootable device" / VM boot menu | Firmware | Check the VM's disk and boot order in the hypervisor |
| `grub>` / `grub rescue>` | GRUB | Type `normal`; otherwise rescue media and reinstall GRUB |
| `(initramfs)` (Ubuntu), `dracut:/#` (Rocky) | initramfs | Check `root=` in GRUB (`e`); try the previous kernel |
| "Timed out waiting for device ..." then emergency prompt | systemd, fstab | fstab procedure below |
| "Failed to load default target" then rescue prompt | systemd, default target | `systemctl set-default multi-user.target` |
| Boots, but every login refused (Rocky) | SELinux labels | `rd.break`, `touch /.autorelabel` |

**Reach GRUB.** ubu1 (both): menu visible for 5 s after `GRUB_TIMEOUT_STYLE=menu`, `GRUB_TIMEOUT=5`, `sudo update-grub`; otherwise hold Shift (BIOS) or press Esc (UEFI). rocky1 (Rocky): menu shown for 5 s.

**One-off target (both).** Menu → `e` → append `systemd.unit=emergency.target` (or `rescue.target`) to the `linux` line → `Ctrl+X`. Needs the root password.

**rd.break (Rocky).** `e` → append ` rd.break` → `Ctrl+X` → `mount -o remount,rw /sysroot` → `chroot /sysroot` → repairs → `touch /.autorelabel` → `exit` → `exit`.

**Recovery mode (Ubuntu).** *Advanced options for Ubuntu* → *(recovery mode)* → *root* → `mount -o remount,rw /` → repairs → `reboot`. Fallback: `e`, replace `ro` with `rw`, add `init=/bin/bash`, `Ctrl+X`, repairs, `sync`, `exec /sbin/init`.

**Previous kernel (both).** Ubuntu: *Advanced options for Ubuntu* → older version. Rocky: older entry in the main menu. Making it default: see C02-L23 section 4.9 and record a known issue.

**fstab repair (both).** `journalctl -xb | grep -iE 'fail|timed out'` → `lsblk -f`; `blkid` → `mount -o remount,rw /` → `cp -p /etc/fstab /etc/fstab.bak-$(date +%F)` → fix (correct UUID, comment out, or add `nofail,x-systemd.device-timeout=10s`) → `systemctl daemon-reload` → `mount -a` → `findmnt --verify` → `systemctl default` or `reboot`.

## Rehearsal evidence (ubu1, example)

```text
$ journalctl -b -1 -p err --no-pager
Nov 12 14:02:41 ubu1 systemd[1]: dev-disk-by\x2duuid-6b1e....device: Job dev-disk-by\x2duuid-6b1e....device/start timed out.
Nov 12 14:02:41 ubu1 systemd[1]: Timed out waiting for device dev-disk-by\x2duuid-6b1e....device - /dev/disk/by-uuid/6b1e....
Nov 12 14:02:41 ubu1 systemd[1]: Dependency failed for mnt-l23test.mount - /mnt/l23test.
Nov 12 14:02:41 ubu1 systemd[1]: Dependency failed for local-fs.target - Local File Systems.
$ systemctl --failed --no-legend
$
```

With `nofail,x-systemd.device-timeout=5s`: `systemctl get-default` → `multi-user.target`; `systemctl is-system-running` → `degraded` (the test mount unit is failed) or `running`, depending on whether the mount unit is recorded as failed; either way the boot completed. `systemd-analyze` showed userspace about 5 s longer than usual instead of 90 s.

## Incident note (example)

```text
Symptom   14:01 ubu1 did not come back after reboot; console: emergency prompt, "root account is locked".
Stage     systemd local mounts (fstab).
Evidence  journalctl -b -1 (after recovery): timed out waiting for UUID 6b1e..., dependency failed for local-fs.target.
Cause     Test fstab entry for a non-existent disk, without nofail (deliberate rehearsal).
Fix       Recovery mode -> root shell -> remount rw -> fstab line commented -> daemon-reload, mount -a,
          findmnt --verify -> reboot. Clean boot 14:12.
Prevent   Data mounts always UUID + nofail + device timeout; mount -a and findmnt --verify after every fstab edit.
```

## Marking notes

- Exact keys matter (`e`, `Ctrl+X`, Shift/Esc); a runbook that says "edit GRUB" without them fails the "runs as written" criterion.
- The Rocky procedure must include `touch /.autorelabel`.
- Evidence must come from the journal of the failed boot (`-b -1`), not from memory.
