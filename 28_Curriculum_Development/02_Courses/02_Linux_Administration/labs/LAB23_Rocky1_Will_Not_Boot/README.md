# C02-LAB23 rocky1 will not boot

> Lesson: [C02-L23 The boot process and recovering an unbootable system](../../lessons/L23_The_Boot_Process_And_Recovering_An_Unbootable_System.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft (scripts not yet run on the course VMs)

## Objective

rocky1 has three faults: an `/etc/fstab` entry for a disk that no longer exists (without `nofail`), a default target pointing at a misspelt unit, and an unknown root password with your account removed from `wheel`. Using the hypervisor console, GRUB and the initramfs shell, restore a normal boot to `multi-user.target`, your sudo rights and correct SELinux labels, without restoring a snapshot. Then write an incident note.

- **Part A, offline rehearsal (scripted).** On ubu1 you repair an image of "rocky1's root filesystem" that contains the same faults, exactly as you will from the `rd.break` chroot. This part is what the project's automated tests run.
- **Part B, the real rocky1.** The same faults on the real VM, with reboots, GRUB editing and SELinux relabelling.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) for Part A; rocky1 (Rocky Linux 9) with its **console** for Part B. Free. Part B changes rocky1's boot configuration: **take a snapshot of rocky1 first** (`before-lab23`) and do not restore it to "fix" the lab.

## Prerequisites

- C02-L23 read, especially sections 4.5, 4.7, 4.8 and the `rd.break` practice in 7.6 (do it once before this lab).
- Your rocky1 admin account (shown as `asha`) has a known password and is in `wheel`.
- A persistent journal on rocky1 (C02-L12), so `journalctl -b -1` works after recovery.
- The lab folder is on ubu1 (`~/c02-labs`) and `files/` is copied to rocky1 (`scp -r ~/c02-labs/LAB23_Rocky1_Will_Not_Boot/files rocky1:lab23-files`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Rocky Linux | 9.x (9.1 or later for `rd.break` without a password) | GRUB 2.06, dracut, systemd 252, SELinux enforcing |
| Ubuntu Server | 24.04 LTS (Part A host) | e2fsprogs (`mkfs.ext4 -d`), util-linux (`mount -o loop`, `losetup`) |
| Hypervisor console | VirtualBox 7.x, Hyper-V, UTM | Keyboard access during boot |

## What you will build (sketch)

```text
Part A (ubu1)                                   Part B (rocky1 console)
~/lab23/rocky1-root.img (ext4, 16 MB)           power on ─► GRUB (e: add rd.break) ─► initramfs
   └─ sudo mount -o loop ─► /mnt/rocky1-root                  └─ switch_root:/# remount rw /sysroot, chroot
        etc/fstab           (missing disk)                         etc/fstab, default.target, wheel, passwd
        etc/systemd/system/default.target (typo)                   touch /.autorelabel ─► exit, exit
        etc/group           (wheel without asha)      ─► relabel, reboot ─► multi-user.target ─► check_rocky1.sh
        root/evidence/      (blkid.txt, boot-messages.txt)
```

## Steps

### Part A: offline rehearsal on ubu1

**Step 1: build the broken image.**

```bash
# ubu1
cd ~/c02-labs/LAB23_Rocky1_Will_Not_Boot
bash setup.sh
```

```text
=== Ticket OPS-3402 =============================================================
"rocky1 stopped at an emergency prompt after last night's maintenance and nobody
 knows the root password. Asha's sudo is gone too. We have attached rocky1's root
 filesystem to this rescue machine as /home/asha/lab23/rocky1-root.img.
 Make it bootable to multi-user.target with Asha's admin rights restored."
=================================================================================
Mount it:   sudo mkdir -p /mnt/rocky1-root && sudo mount -o loop /home/asha/lab23/rocky1-root.img /mnt/rocky1-root
```

**Step 2: mount, read the evidence, repair.** Mount the image as shown. Read `/mnt/rocky1-root/root/evidence/boot-messages.txt` and `blkid.txt`, compare with `/mnt/rocky1-root/etc/fstab`, follow `/mnt/rocky1-root/etc/systemd/system/default.target`, and look at `/mnt/rocky1-root/etc/group`. Fix each fault with the narrowest change (copy files before editing). Remember the last step of any offline repair on a SELinux system. Inside the image, symlink targets are paths *as rocky1 sees them* (`/usr/lib/systemd/system/...`), not paths under `/mnt`.

**Step 3: unmount and check.**

```bash
# ubu1
sudo umount /mnt/rocky1-root
bash check.sh
```

```text
PASS fstab: every active entry exists on rocky1 or has nofail
PASS fstab: root filesystem entry still present
PASS default target: default.target -> /usr/lib/systemd/system/multi-user.target
PASS admin: asha is in wheel
PASS admin: account asha still exists
PASS selinux: /.autorelabel requests a relabel at next boot
All checks passed. Now do Part B on the real rocky1.
```

### Part B: the real rocky1

**Step 4: break it.** On rocky1, as asha, with the snapshot taken:

```bash
# rocky1
sudo bash ~/lab23-files/break_rocky1.sh --i-have-a-snapshot
sudo systemctl reboot
```

**Step 5: watch the console.** Note what appears, with times. Expect a long wait (about 90 seconds) and then a prompt for the root password, which nobody knows. Decide which method from lesson section 4.8 gets you a root shell.

**Step 6: repair from the initramfs.** In the root shell (after `chroot /sysroot`), repair all three faults with lasting file changes, set a root password you store in your password manager (or lock root again), and request a relabel. Continue booting and let the relabel finish (it reboots once by itself).

**Step 7: verify and collect evidence.** Log in on the console or over SSH as asha:

```bash
# rocky1
bash ~/lab23-files/check_rocky1.sh
journalctl --list-boots | tail -n 4
journalctl -b -2 -p err --no-pager | tail -n 10     # the failed boot (count back from the current one)
```

```text
PASS admin: sudo works for asha
PASS admin: asha is in wheel
PASS boot: default target is multi-user.target
PASS boot: multi-user.target is active now
PASS boot: system state is running (no failed units)
PASS fstab: / (/dev/mapper/rl-root) is safe at boot
PASS fstab: /boot (UUID=...) is safe at boot
PASS fstab: none (/dev/mapper/rl-swap) is safe at boot
PASS selinux: enforcing
PASS selinux: no relabel pending
PASS selinux: labels on the files you edited are correct
All checks passed. Finish your incident note.
```

Because of the relabel reboot, the failed boot is usually `-2` or `-3`; `--list-boots` shows which.

**Step 8: incident note.** Symptom on the console, the stage that failed for each fault, evidence lines from the journal of the failed boot, each fix, and one prevention item per fault. Compare with `sudo cat /root/.lab23-faults` only at the end.

## Validation

| Script | Where | What it proves |
|---|---|---|
| `bash check.sh` | ubu1 (Part A) | The image's fstab is safe, `default.target` resolves to `multi-user.target`, asha is in wheel, `/.autorelabel` exists; the image is unmounted |
| `bash check.sh --cleaned` | ubu1 | `cleanup.sh` removed the image and mount point |
| `bash files/check_rocky1.sh` | rocky1 (Part B) | sudo works, default and active target, no failed units, every fstab entry exists or has `nofail`, SELinux enforcing, no pending relabel, correct labels on edited files |

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Part A `check.sh`: "the image is still mounted" | You did not unmount | `sudo umount /mnt/rocky1-root` |
| Part A: default target still fails although the link "looks right" | Link points to `/mnt/rocky1-root/usr/...` (a host path) | Use the path as rocky1 sees it: `/usr/lib/systemd/system/multi-user.target` |
| Part B: `rd.break` asks for a root password | Rocky 9.0 initramfs | Update dracut first next time; now use the rescue kernel entry with `rd.break` |
| Part B: no `switch_root:/#` prompt on the VM window | Output goes to another console | Add `console=tty0` to the command line too |
| Part B: boots, but asha's password is rejected | No relabel, or it was interrupted | `rd.break`, `chroot /sysroot`, `touch /.autorelabel`, reboot and wait |
| Part B: `sudo` still denied after `usermod -aG wheel` | Old login session without the new group | Log out and in again |
| `check_rocky1.sh`: system state `degraded` | Another unit failed (perhaps `srv-archive.mount` if you added `nofail` but the unit is still marked failed) | `systemctl --failed`; `sudo systemctl reset-failed` after fixing the cause |

## Cleanup

- Part A: `bash cleanup.sh`, then `bash check.sh --cleaned`.
- Part B: remove the `/srv/archive` directory if unused, `/root/fstab.before-lab23` and `/root/.lab23-faults` once your note is written. Delete the snapshot when you are confident rocky1 is healthy.

## Stretch goals

1. Repeat Part B but recover with `systemd.unit=emergency.target systemd.setenv=SYSTEMD_SULOGIN_FORCE=1` instead of `rd.break`, and record whether it works on your Rocky version.
2. On ubu1, practise `init=/bin/bash` and recovery mode to reset asha's password (snapshot first).
3. Install a second kernel on rocky1 if only one is present, make the older one default with `grubby`, prove it with `uname -r`, then restore the newest as default.
