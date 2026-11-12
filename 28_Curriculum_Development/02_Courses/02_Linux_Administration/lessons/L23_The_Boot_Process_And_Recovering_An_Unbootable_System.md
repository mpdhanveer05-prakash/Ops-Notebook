---
id: C02-L23
course: C02
module: C02-M7
title: The boot process and recovering an unbootable system
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L14, C02-L11]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "GRUB 2 (2.12 on Ubuntu 24.04, 2.06 on Rocky 9)", "systemd 255 / 252 (systemctl, systemd-analyze, journalctl)", "dracut (Rocky) and initramfs-tools (Ubuntu)", "grubby (Rocky)", "util-linux (findmnt, blkid, mount)", "e2fsprogs (mkfs.ext4) for the Part A image", "Your hypervisor's console window"]
diagrams: [C02-D16]
labs: [C02-LAB23]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# The boot process and recovering an unbootable system

## 1. Lesson introduction

A server reboots after routine maintenance and does not come back. SSH times out. On the console there is no login prompt, only a message: "You are in emergency mode... Give root password for maintenance". Nobody knows the root password, because on Rocky Linux the installer let you lock it and everyone uses sudo. The person who changed `/etc/fstab` last night has gone home. This is one of the most stressful situations in Linux administration, and one of the most common interview scenarios, because it tests whether you understand what happens between pressing the power button and seeing a login prompt.

Booting is a relay race with five runners: the **firmware** finds a boot loader, **GRUB** loads a kernel with a command line, the **kernel** and its **initramfs** find the real root filesystem, and **systemd** mounts everything else and starts services until a **target** is reached. Each runner can drop the baton, and each failure looks different on the console. Once you can name the stage that failed, you also know where to intervene: edit the kernel command line in GRUB, stop in the initramfs with `rd.break`, boot into rescue or emergency mode, or pick an older kernel.

**The problem this lesson solves:** you will learn each boot stage and what can break in it, read boot performance and failures with `systemd-analyze` and `journalctl -b`, repair a broken `/etc/fstab` from emergency mode, and regain admin access when the password is lost, on both Ubuntu and Rocky. In the lab, rocky1 will refuse to boot for three reasons at once, and you will bring it back without restoring a snapshot.

## 2. Prerequisites

- Disks, partitions, filesystems, UUIDs and `/etc/fstab`, with `lsblk -f`, `blkid` and `mount` (C02-L14, C02-L15).
- systemd units, `systemctl status`, `enable` and the journal (C02-L11, C02-L12); a persistent journal on both VMs (C02-L12).
- Users, groups, `sudo` and `wheel` (C02-L06); SELinux labels and `restorecon` (C02-L08).
- The C01-L03 boot sequence in outline (firmware, boot loader, kernel, init).
- Opening each VM's console in your hypervisor and taking snapshots (C02-L02).
- Your admin account (shown as `asha`) has a **known password** on both VMs.

**Self-check:**
1. Which file decides which filesystems are mounted at boot, and how does it identify each disk?
2. What is the difference between `systemctl enable` and `systemctl start`?
3. Which command shows the SELinux label of a file?

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** each boot stage (firmware UEFI/BIOS, GRUB 2, kernel and initramfs, systemd and targets) and what failure at each stage looks like.
2. **Analyse** boot time and failed units with `systemd-analyze` and `journalctl -b`, including the previous boot.
3. **Boot** into rescue or emergency mode by editing the kernel command line, and **repair** a broken `/etc/fstab`.
4. **Regain** administrative access when the admin password is lost, on Ubuntu and on Rocky (including the SELinux relabel).

## 4. Conceptual explanation

### 4.1 The boot sequence in one paragraph

When a computer starts, the **firmware** (built into the motherboard, or the virtual motherboard of a VM) tests the hardware and starts a **boot loader** from disk. The boot loader, **GRUB 2** on both lab distributions, shows a menu, loads the chosen **kernel** file and an **initramfs** into memory, and passes the kernel a **command line** of parameters. The kernel initialises the hardware it has built-in drivers for, unpacks the initramfs (a small temporary root filesystem) and runs its init. The initramfs loads the drivers needed to reach the real root filesystem (storage controllers, LVM, encryption), mounts it, and hands control to the real init: **systemd**, process 1. systemd mounts the rest of `/etc/fstab`, starts units in parallel according to their dependencies, and stops when it has reached the **default target**, normally `multi-user.target` on a server. Then a login prompt appears on the console and sshd accepts connections. Diagram C02-D16 (section 5) shows the sequence.

### 4.2 Firmware: UEFI or legacy BIOS, and Secure Boot

| | Legacy BIOS | UEFI |
|---|---|---|
| Era | Original PC firmware | Current standard on servers, PCs and most hypervisors |
| Where the boot loader lives | First sector of the disk (MBR) plus a small gap | A FAT-formatted **EFI system partition** (ESP), mounted at `/boot/efi` |
| Partition table | Usually MBR | GPT |
| Boot order | In firmware setup | In firmware NVRAM entries (`efibootmgr` lists them) |

Check which one a running system used: `[ -d /sys/firmware/efi ] && echo UEFI || echo BIOS`. VirtualBox defaults to BIOS unless "Enable EFI" is ticked; Hyper-V Generation 2 and UTM on Apple Silicon use UEFI.

**Secure Boot**, in outline: with Secure Boot on, UEFI firmware only starts boot loaders signed by a trusted key. Ubuntu and Rocky boot through a small signed program called **shim**, which then verifies GRUB and the kernel, so a tampered boot loader or kernel is refused. `mokutil --sb-state` shows whether it is enabled. It matters in troubleshooting when third-party kernel modules (some drivers, VirtualBox guest additions) refuse to load because they are unsigned. The trust chain itself belongs to security courses (C21); here you only need to recognise it.

### 4.3 GRUB 2: menu, command line and configuration

GRUB shows a menu of boot entries (usually the newest kernel first, older kernels, and on Ubuntu a "recovery mode" entry). Each entry loads a kernel (`/boot/vmlinuz-VERSION`), an initramfs and a **kernel command line**, for example:

```text
linux /vmlinuz-6.8.0-48-generic root=/dev/mapper/ubuntu--vg-ubuntu--lv ro
```

`root=` tells the initramfs which device holds the real root filesystem, and `ro` mounts it read-only at first (systemd remounts it read-write after checking it). Anything else on that line is a parameter for the kernel, the initramfs or systemd.

**Editing the command line for one boot** is the main recovery tool: at the menu, select an entry, press `e`, move to the line starting with `linux`, add or change parameters, and boot with `Ctrl+X` (or `F10`). The change applies to that boot only. Getting to the menu:

- **Rocky 9** shows the menu for 5 seconds by default.
- **Ubuntu Server 24.04** hides it (`GRUB_TIMEOUT_STYLE=hidden`, `GRUB_TIMEOUT=0`). Press and hold **Shift** while a BIOS VM starts, or press **Esc** repeatedly as a UEFI VM starts (once; a second Esc can drop you to the GRUB prompt, where `normal` returns to the menu). If the VM boots too fast, set `GRUB_TIMEOUT_STYLE=menu` and `GRUB_TIMEOUT=5` in `/etc/default/grub` while it still works, and regenerate.

**Permanent changes** go into `/etc/default/grub` and are then compiled into GRUB's real configuration file. The command differs:

| | Ubuntu 24.04 | Rocky Linux 9 |
|---|---|---|
| Settings | `/etc/default/grub` (`GRUB_CMDLINE_LINUX_DEFAULT`, `GRUB_TIMEOUT`, `GRUB_DEFAULT`) | `/etc/default/grub` |
| Regenerate | `sudo update-grub` (a wrapper around `grub-mkconfig -o /boot/grub/grub.cfg`) | `sudo grub2-mkconfig -o /boot/grub2/grub.cfg` (both BIOS and UEFI: on Rocky 9 the file on the ESP is a small stub that loads this one) |
| Boot entries | Generated into `grub.cfg` | One file per kernel in `/boot/loader/entries/` (Boot Loader Specification); change arguments with **`grubby`**, e.g. `sudo grubby --update-kernel=ALL --args="..."`, `sudo grubby --default-kernel` |

Never edit `grub.cfg` by hand: the next kernel update regenerates it and your change disappears.

**Other boot loaders.** Some distributions and cloud images use **systemd-boot**, a simpler UEFI-only boot manager that reads entry files instead of a generated script. Neither lab distribution uses it by default; the idea (an entry with a kernel, an initramfs and a command line) is the same.

### 4.4 Kernel and initramfs

The kernel file (`vmlinuz-...`) and its matching **initramfs** (`initrd.img-...` on Ubuntu, `initramfs-....img` on Rocky) live in `/boot`. The initramfs exists because the kernel's built-in drivers cannot reach every possible root device: the root filesystem may be on LVM, RAID, an encrypted volume or a network disk, which needs tools and modules that live... on the root filesystem. The initramfs breaks that circle by carrying a minimal set of them.

It is built by **dracut** on Rocky and **initramfs-tools** on Ubuntu, automatically whenever a kernel is installed. Rebuild it when you change something it contains (storage drivers, LVM or crypt configuration): `sudo dracut -f` (Rocky, current kernel) or `sudo update-initramfs -u` (Ubuntu).

Failures here look like this on the console: the kernel prints its messages and then waits, ending in a **dracut emergency shell** (Rocky) or an **`(initramfs)` BusyBox prompt** (Ubuntu), usually with a message that the root device could not be found. Typical causes: a wrong `root=` parameter, a renamed volume group, a missing storage driver, or a corrupted root filesystem.


### 4.5 systemd and targets

A **target** is a systemd unit that groups other units into a state the system can be in. The ones that matter for booting:

| Target | What is running | Use |
|---|---|---|
| `multi-user.target` | Everything for a networked, multi-user system without graphics | Default on servers |
| `graphical.target` | `multi-user.target` plus a display manager | Default on desktops |
| `rescue.target` | Local filesystems mounted, a root shell on the console, no network services | Repairs that need the filesystems (the old "single-user mode") |
| `emergency.target` | Almost nothing: root filesystem (often read-only), a root shell on the console | Repairs when even local mounts fail |

The **default target** is whatever the symlink `/etc/systemd/system/default.target` points to.

```bash
systemctl get-default                          # show it
sudo systemctl set-default multi-user.target   # change it (rewrites the symlink)
sudo systemctl isolate rescue.target           # switch now (stops everything not needed: do it on the console)
```

On the kernel command line you can choose a different target for one boot: `systemd.unit=rescue.target` or `systemd.unit=emergency.target` (the short forms `rescue` and `emergency` also work).

Two behaviours explain most "stuck at an emergency prompt" situations:

- **A failed local mount stops the boot.** Every line in `/etc/fstab` becomes a `.mount` unit that `local-fs.target` requires. If a listed device does not appear, systemd waits (90 seconds by default), marks the mount failed, and because `local-fs.target` cannot be reached, it starts `emergency.target` instead.
- **An unloadable default target.** If `default.target` points at a unit that does not exist (a typo), systemd logs that it failed to load the default target and falls back to `rescue.target`.

Both rescue and emergency mode ask for the **root password** before giving you a shell ("Give root password for maintenance"). If root's password is unknown, or root is **locked** (the default on Ubuntu, and a common installer choice on Rocky), the prompt either rejects you or says the root account is locked. That is the moment for the methods in section 4.8.

### 4.6 Looking at boots: systemd-analyze and journalctl -b

| Question | Command |
|---|---|
| How long did the last boot take, per stage? | `systemd-analyze` (firmware, loader, kernel, initrd, userspace) |
| Which units took longest? | `systemd-analyze blame` |
| Which chain of units delayed reaching the target? | `systemd-analyze critical-chain` (time after `@` = when the unit became active; after `+` = how long it took to start) |
| Is a unit file valid? | `systemd-analyze verify UNIT` |
| What went wrong in this boot? | `journalctl -b -p err` (errors and worse), `systemctl --failed` |
| What went wrong in the **previous** boot? | `journalctl -b -1 -p err`, `journalctl -b -1 -e` (jump to its end) |
| Which boots does the journal know? | `journalctl --list-boots` |

`journalctl -b -1` only works if the journal is **persistent** (stored in `/var/log/journal`, set up in C02-L12). After an emergency-mode boot that you fixed, `journalctl -b -1` is how you collect evidence for the incident note: the timeout, the dependency failures and the exact unit names. `blame` is often misread: a unit that took long may simply have waited for something else (a network-wait unit is the usual example); `critical-chain` shows what really delayed the target.

### 4.7 Repairing /etc/fstab from emergency mode

The most common unbootable server is a bad `/etc/fstab` line: a disk removed or replaced, a UUID typo, a wrong filesystem type, a network share that is not reachable at boot. Once you have a root shell (by root password, or with the methods in 4.8):

1. **Look before you change.** `journalctl -xb | grep -iE 'fail|timed out'` names the unit (for example `srv-archive.mount`). `lsblk -f` and `blkid` show which devices and UUIDs really exist. Compare them with `cat /etc/fstab`.
2. **Make the root filesystem writable.** In emergency mode it may be read-only: `mount -o remount,rw /`.
3. **Copy before you edit:** `cp -p /etc/fstab /etc/fstab.bak-$(date +%F)`.
4. **Fix the line:** correct the UUID, comment the line out, or, for disks that are allowed to be missing, add **`nofail`** (the boot continues without it) and optionally `x-systemd.device-timeout=10s` (wait 10 s instead of 90).
5. **Test without rebooting:** `systemctl daemon-reload` (regenerates the mount units from fstab), then `mount -a` (mounts everything in fstab; an error here would have been an error at boot) and `findmnt --verify` (checks fstab for problems).
6. **Continue or reboot:** `systemctl default` continues to the default target; `systemctl reboot` proves the fix survives a clean boot.

Prevention, which is also an interview answer: mount data disks **by UUID with `nofail`** (C02-L14), and always run `sudo mount -a` and `sudo findmnt --verify` after editing fstab, before the next reboot does it for you.

### 4.8 Regaining access when the admin password is lost

Whoever can edit the kernel command line on the console can become root. That is not a bug: it is how administrators recover machines, and it is why console access (and, in data centres, physical access) must be protected. GRUB passwords and full-disk encryption are the controls that close this path; they are named here and belong to fleet hardening in C24.

**Rocky Linux 9: `rd.break`.** Adding `rd.break` to the kernel command line makes the initramfs stop just before handing over to the real system, with the real root filesystem mounted **read-only at `/sysroot`**, and give you a shell without asking for a password.

1. Reboot, select the normal kernel entry, press `e`, add ` rd.break` at the end of the `linux` line, press `Ctrl+X`. (If no prompt appears on the VM window, add `console=tty0` as well.)
2. At the `switch_root:/#` prompt (press Enter if asked): `mount -o remount,rw /sysroot`
3. `chroot /sysroot` (now `/` is the real system and its tools work).
4. Repair: `passwd` (set a new root password, or lock it again with `passwd -l root` when you are done), `usermod -aG wheel asha`, fix `/etc/fstab`, `systemctl set-default multi-user.target` (systemctl can change links inside a chroot).
5. **`touch /.autorelabel`**: you changed files while SELinux was not running, so `/etc/shadow` and the other edited files may carry wrong labels, and SELinux would then refuse logins after boot. The relabel runs at the next boot, takes a few minutes and reboots once by itself.
6. `exit` (leave the chroot), `exit` (continue booting).

Two version notes. On Rocky/RHEL **9.0** the initramfs asked for the root password even with `rd.break`; later 9.x dracut updates restored the old behaviour, and on 9.0 the workaround is the "rescue" kernel entry. And instead of a full relabel you can run `restorecon -v` on exactly the files you changed after booting, if you are sure you know them all; the full relabel is the safe default.

**Ubuntu 24.04: recovery mode or `init=/bin/bash`.**

- **Recovery mode:** in GRUB choose *Advanced options for Ubuntu*, then the *(recovery mode)* entry. The recovery menu offers *root - Drop to root shell prompt*; on a default install (root locked) it gives a root shell after you press Enter. Then `mount -o remount,rw /`, and repair: `passwd asha`, `usermod -aG sudo asha`, fix `/etc/fstab`; finally `reboot`.
- **`init=/bin/bash`:** edit the normal entry, replace `ro` with `rw` and add `init=/bin/bash` to the `linux` line, and boot. The kernel runs a shell as process 1 instead of systemd, with nothing else started. Make your changes, run `sync`, then `exec /sbin/init` to continue booting (or `reboot -f`). Use it when recovery mode is unavailable.
- Ubuntu uses AppArmor, which needs no relabel after such edits.

**Emergency mode without a password.** On systemd systems, adding `systemd.setenv=SYSTEMD_SULOGIN_FORCE=1` together with `systemd.unit=emergency.target` asks the emergency shell not to require a password even when root is locked. Behaviour varies between distributions and versions, so treat `rd.break` (Rocky) and recovery mode (Ubuntu) as the primary methods.

### 4.9 Keeping and booting an older kernel

A kernel update occasionally breaks something: a driver, a VM integration, a third-party module. Both distributions keep previous kernels so you can boot one from the GRUB menu:

| | Ubuntu 24.04 | Rocky Linux 9 |
|---|---|---|
| How many kept | The running kernel and the previous one survive `apt autoremove` | `installonly_limit=3` in `/etc/dnf/dnf.conf` (three kernels) |
| Boot an older one once | GRUB → *Advanced options for Ubuntu* → older version | Choose the older entry in the menu |
| Make it the default | `GRUB_DEFAULT` in `/etc/default/grub` (an entry title, or `saved` with `grub-set-default`), then `update-grub` | `sudo grubby --set-default /boot/vmlinuz-VERSION`; check with `grubby --default-kernel` |
| List installed kernels | `dpkg -l 'linux-image-*' \| grep ^ii` | `rpm -q kernel` |

Pinning an old kernel is a temporary workaround that gives up the security fixes of the new one. Record it as a known issue with a review date (C02-L25).

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Firmware (UEFI/BIOS) | Code on the (virtual) motherboard that starts the boot loader | The operating system |
| EFI system partition | FAT partition holding UEFI boot loaders, mounted at `/boot/efi` | `/boot` |
| Secure Boot | UEFI only runs signed boot code (shim, GRUB, kernel) | Disk encryption |
| GRUB 2 | The boot loader: menu, kernel, initramfs, command line | The kernel |
| Kernel command line | Parameters for the kernel, initramfs and systemd (`root=`, `ro`, `rd.break`, `systemd.unit=`) | Shell commands |
| initramfs | Temporary root filesystem that finds and mounts the real root | `/boot` itself |
| Target | systemd unit grouping a system state (`multi-user`, `rescue`, `emergency`) | Runlevels, their older equivalent |
| `default.target` | Symlink naming the target to reach at boot | `multi-user.target` itself |
| `nofail` | fstab option: do not fail the boot if this device is missing | `noauto` (do not mount at boot at all) |
| `rd.break` | Stop in the initramfs with the real root at `/sysroot` | `rescue.target` |
| Autorelabel | SELinux relabelling of all files at the next boot (`/.autorelabel`) | `restorecon` on chosen files |

## 5. Architecture and working principles

### 5.1 The sequence

```mermaid
%% C02-D16 Linux boot sequence from power-on to login
sequenceDiagram
    autonumber
    participant FW as Firmware (UEFI / BIOS)
    participant GR as GRUB 2 (boot loader)
    participant K as Linux kernel
    participant IR as initramfs (early userspace)
    participant SD as systemd (PID 1)
    participant U as Login (getty / sshd)
    FW->>FW: power-on self test, find boot device
    FW->>GR: load GRUB (EFI system partition, or MBR on BIOS)
    Note over GR: menu + kernel command line<br/>press e to edit (rd.break, systemd.unit=..., init=/bin/bash)
    GR->>K: load vmlinuz + initramfs, pass command line (root=..., ro, ...)
    K->>K: initialise CPUs, memory, drivers built in
    K->>IR: unpack initramfs, run its init (systemd in the initramfs)
    IR->>IR: load storage drivers, assemble LVM, find root=
    Note over IR: rd.break stops here:<br/>real root mounted read-only at /sysroot
    IR->>SD: mount real root, switch_root, exec /sbin/init (systemd)
    SD->>SD: read units, mount /etc/fstab entries (local-fs.target)
    Note over SD: missing fstab device without nofail:<br/>local-fs.target fails, systemd starts emergency.target
    SD->>SD: sysinit.target, basic.target, services in parallel
    SD->>U: reach default.target (multi-user.target on servers)
    Note over SD: default.target unloadable:<br/>falls back to rescue.target
    U-->>U: login prompt on console, SSH accepts connections
```

*Figure C02-D16: the boot sequence from power-on to a login prompt, with the points where recovery methods stop it.*

1. The firmware tests the hardware and finds a boot device.
2. It loads GRUB from the EFI system partition (UEFI) or the start of the disk (BIOS).
3. GRUB shows its menu; here you can press `e` and change the kernel command line for one boot.
4. GRUB loads the kernel and initramfs and passes the command line.
5. The kernel initialises the hardware it has drivers for.
6. It unpacks the initramfs and runs its init.
7. The initramfs loads storage drivers, assembles LVM and finds the device named by `root=`. With `rd.break`, it stops here with the real root at `/sysroot`.
8. It mounts the real root and hands over to systemd as process 1.
9. systemd mounts the filesystems in `/etc/fstab`. A missing device without `nofail` makes `local-fs.target` fail, and systemd starts `emergency.target`.
10. It starts the remaining units in parallel.
11. It reaches `default.target`; if that link points at a unit that cannot be loaded, it falls back to `rescue.target`.
12. A login prompt appears and sshd accepts connections.

*Alt text: A sequence diagram of a Linux boot. Firmware (UEFI or BIOS) loads GRUB 2, GRUB loads the kernel and initramfs with a command line, the initramfs finds and mounts the real root filesystem and hands over to systemd, which mounts the filesystems in /etc/fstab and starts units until the default target is reached and a login prompt appears. Notes mark where rd.break, emergency mode and rescue mode stop the sequence.*

### 5.2 What you see, where it failed, where to intervene

| Console shows | Failed stage | Intervene with |
|---|---|---|
| Firmware message "No bootable device", or a VM boot-device list | Firmware / boot loader not found | Hypervisor boot order, attached disk, reinstall GRUB from rescue media |
| `grub>` or `grub rescue>` prompt | GRUB cannot find its configuration or modules | `normal` (if the menu exists), or rescue media and `grub-install` / `grub2-install` |
| Kernel messages then `(initramfs)` (Ubuntu) or `dracut:/#` (Rocky) | Initramfs cannot find the root device | Check `root=` in GRUB, boot an older kernel, rebuild the initramfs |
| "Timed out waiting for device", "Dependency failed for local-fs.target", emergency prompt | systemd: an fstab mount | Section 4.7 |
| "Failed to load default target", rescue prompt | systemd: `default.target` | `systemctl set-default multi-user.target` |
| Normal boot, but login refused | Authentication: password, PAM, SELinux labels | Section 4.8, relabel |

### 5.3 Working principles

- **Locate the stage first.** The last lines on the console tell you which runner dropped the baton; the fix lives in that stage.
- **Command-line edits are temporary; files are permanent.** Use GRUB edits to get in, then make the real fix in files (`/etc/fstab`, `/etc/default/grub` plus regeneration, `default.target`).
- **Change the minimum, then prove it with a clean reboot.** A system that only boots with special parameters is not fixed.
- **Collect evidence after the fact:** `journalctl -b -1` on the next good boot shows exactly what failed in the bad one.
- **Respect SELinux:** offline edits on Rocky need `/.autorelabel` or targeted `restorecon`.

## 6. Real-world engineering examples

**The disk that was returned.** A team detaches an old data volume from a VM to save money, but nobody removes its line from `/etc/fstab`. Weeks later a kernel update triggers the first reboot since then, and the VM stops in emergency mode. The cloud provider's serial console shows "Timed out waiting for device" for the old UUID. Because the image locks root, the engineer uses the provider's rescue procedure (attach the disk to a helper VM, mount it, comment the line out). The prevention items: data volumes always mounted with `nofail`, a review of fstab when detaching volumes, and a monthly test reboot so surprises arrive in daylight.

**The kernel that broke the network.** After an automatic update, a fleet of on-premises servers boots a new kernel whose driver for a particular network card misbehaves. The servers are reachable only through their management consoles. The team selects the previous kernel in GRUB on one server, confirms the network works, then sets it as default with `grubby --set-default` on the rest while waiting for a fixed kernel, recording the pin with an expiry date. Keeping older kernels installed (`installonly_limit`) is what made this a one-hour incident.

**The relabel nobody did.** An administrator resets a forgotten root password on a RHEL-family server with `rd.break`, but skips `touch /.autorelabel`. The server boots, yet nobody can log in, not even with the new password: `/etc/shadow` was rewritten without its SELinux label, so the login programs are denied access to it. A second trip through `rd.break` to create `/.autorelabel` fixes it. The team's runbook now has the relabel step in bold.

## 7. Technical demonstration

The demonstration is safe: you look at each stage on running systems, then practise reaching GRUB, rescue paths and `rd.break` **without changing anything**. **Take a snapshot of both VMs first** (`before-l23-demo`).

> **About the outputs:** formats follow systemd 255 (Ubuntu 24.04) and 252 (Rocky 9) and GRUB 2.12/2.06, but these commands have not yet been run on the course VMs by the authors. Kernel versions, UUIDs, times and device names will differ on your VMs.

### 7.1 Firmware, boot loader and command line of the running system

```bash
# ubu1 and rocky1
[ -d /sys/firmware/efi ] && echo UEFI || echo BIOS
cat /proc/cmdline
ls /boot
```

```text
BIOS
BOOT_IMAGE=/vmlinuz-6.8.0-48-generic root=/dev/mapper/ubuntu--vg-ubuntu--lv ro
config-6.8.0-45-generic  initrd.img-6.8.0-45-generic  vmlinuz-6.8.0-45-generic  grub
config-6.8.0-48-generic  initrd.img-6.8.0-48-generic  vmlinuz-6.8.0-48-generic  ...
```

That is ubu1 on a VirtualBox VM without EFI: two kernels installed, each with its initramfs, and the command line GRUB passed to the running one. On rocky1 you will see `initramfs-5.14.0-...el9.x86_64.img` files, `loader/entries/` and a `root=/dev/mapper/rl-root ro` command line with extra parameters such as `rd.lvm.lv=rl/root`, which tell dracut which logical volumes to activate.

### 7.2 How long did booting take, and what delayed it?

```bash
# rocky1
systemd-analyze
systemd-analyze blame | head -n 5
systemd-analyze critical-chain
```

```text
Startup finished in 1.402s (kernel) + 2.218s (initrd) + 7.351s (userspace) = 10.972s
multi-user.target reached after 7.320s in userspace.
3.104s NetworkManager-wait-online.service
1.211s dnf-makecache.service
  842ms firewalld.service
  611ms kdump.service
  402ms tuned.service
The time when unit became active or started is printed after the "@" character.
The time the unit took to start is printed after the "+" character.

multi-user.target @7.320s
└─brewbase-orders.service @7.301s +18ms
  └─network-online.target @7.290s
    └─NetworkManager-wait-online.service @4.183s +3.104s
      └─NetworkManager.service @4.010s +165ms
        └─network-pre.target @4.002s
...
```

`blame` lists `dnf-makecache` as slow, but it runs in the background and delays nothing. `critical-chain` shows the real delay: brewbase-orders waits for `network-online.target`, which waits 3.1 s for NetworkManager to declare the network up. That is fine on a server; the point is to read the chain, not the list. On a UEFI VM the first line also shows `(firmware)` and `(loader)` times.

### 7.3 Previous boots and their errors

```bash
# rocky1 (persistent journal from C02-L12)
journalctl --list-boots | tail -n 3
journalctl -b -1 -p err --no-pager | tail -n 5
```

```text
 -2 4f0c1e2a9b7d4c1f8e3a2b1c0d9e8f7a Tue 2026-11-10 08:58:12 UTC Tue 2026-11-10 18:20:03 UTC
 -1 a1b2c3d4e5f60718293a4b5c6d7e8f90 Wed 2026-11-11 09:01:44 UTC Wed 2026-11-11 17:45:10 UTC
  0 0f1e2d3c4b5a69788796a5b4c3d2e1f0 Thu 2026-11-12 08:55:30 UTC Thu 2026-11-12 10:31:02 UTC
-- No entries --
```

`-1` is the boot before the current one. "No entries" at priority `err` means the previous boot had no errors. In the lab, this command on the first good boot after your repair shows the emergency-mode failure in detail.

### 7.4 Targets

```bash
# ubu1 and rocky1
systemctl get-default
ls -l /etc/systemd/system/default.target
```

```text
multi-user.target
lrwxrwxrwx. 1 root root 41 Nov  2 10:12 /etc/systemd/system/default.target -> /usr/lib/systemd/system/multi-user.target
```

The default target is just a symlink. A typo in its target is enough to send the next boot to rescue mode, which is one of the lab's faults.

### 7.5 Making the Ubuntu GRUB menu reachable

On ubu1 the menu is hidden. Make it visible for 5 seconds, permanently:

```bash
# ubu1 (Ubuntu 24.04)
sudo cp -p /etc/default/grub /etc/default/grub.bak
sudo sed -i 's/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/; s/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=5/' /etc/default/grub
diff /etc/default/grub.bak /etc/default/grub
sudo update-grub
```

```text
< GRUB_TIMEOUT_STYLE=hidden
< GRUB_TIMEOUT=0
---
> GRUB_TIMEOUT_STYLE=menu
> GRUB_TIMEOUT=5
Sourcing file `/etc/default/grub'
Generating grub configuration file ...
Found linux image: /boot/vmlinuz-6.8.0-48-generic
Found initrd image: /boot/initrd.img-6.8.0-48-generic
Found linux image: /boot/vmlinuz-6.8.0-45-generic
Found initrd image: /boot/initrd.img-6.8.0-45-generic
done
```

Reboot ubu1 from its console (`sudo reboot`) and watch the menu appear. Open *Advanced options for Ubuntu* to see both kernels and their recovery-mode entries, then press `Esc` and let the default boot. (On rocky1 the same change is `sudo grub2-mkconfig -o /boot/grub2/grub.cfg` after editing `/etc/default/grub`, but its menu is already visible.)

### 7.6 Practise `rd.break` on rocky1 without changing anything

From rocky1's console: reboot, at the GRUB menu press `e` on the first entry, go to the end of the line starting with `linux`, type ` rd.break`, press `Ctrl+X`.

```text
Entering emergency mode. Exit the shell to continue.
Type "journalctl" to view system logs.
You might want to save "/run/initramfs/rdsosreport.txt" to a USB stick or /boot
after mounting them and attach it to a bug report.

switch_root:/#
```

Look around without changing anything:

```bash
# rocky1, in the rd.break shell
mount | grep sysroot
ls /sysroot/etc/fstab
exit
```

```text
/dev/mapper/rl-root on /sysroot type xfs (ro,relatime,attr2,inode64,logbufs=8,logbsize=32k,noquota)
/sysroot/etc/fstab
```

The real root is mounted **read-only** at `/sysroot`. `exit` continues the normal boot. You now know the path the lab will need, and that it works on your VM (if it asks for a root password instead, see the 9.0 note in 4.8).

### 7.7 Kernels you could fall back to

```bash
# rocky1
rpm -q kernel
sudo grubby --default-kernel
grep installonly_limit /etc/dnf/dnf.conf
# ubu1
dpkg -l 'linux-image-*' | grep ^ii | awk '{print $2, $3}'
```

```text
kernel-5.14.0-503.14.1.el9_5.x86_64
kernel-5.14.0-503.21.1.el9_5.x86_64
/boot/vmlinuz-5.14.0-503.21.1.el9_5.x86_64
installonly_limit=3
linux-image-6.8.0-45-generic 6.8.0-45.45
linux-image-6.8.0-48-generic 6.8.0-48.48
linux-image-generic 6.8.0.48.48
```

Two kernels on each VM: if the newest breaks, the previous one is one menu choice away.

## 8. Hands-on lab

The full lab is in [`../labs/LAB23_Rocky1_Will_Not_Boot/README.md`](../labs/LAB23_Rocky1_Will_Not_Boot/README.md). Summary:

- **Objective:** bring rocky1 back to a normal boot into `multi-user.target`, with your sudo rights restored and SELinux enforcing with correct labels, after three faults: an fstab entry for a missing disk without `nofail`, a misspelt default target, and an unknown root password plus your account removed from `wheel`.
- **Environment and cost:** rocky1 with its hypervisor console (tier `local-vm`); ubu1 for Part A; free; about 75 minutes.
- **Part A, offline rehearsal (scripted, about 20 minutes):** `setup.sh` builds a small image of "rocky1's root filesystem" with the same faults and evidence files (`blkid` output, console messages). You mount it on ubu1 with a loop device and repair it as you would from the `rd.break` chroot; `check.sh` verifies the repaired image. Nothing on ubu1's own boot configuration changes.
- **Part B, the real thing (about 55 minutes):** `files/break_rocky1.sh` applies the faults to rocky1; you reboot, read the console, use GRUB and `rd.break`, repair, relabel and prove a clean boot.
- **Validation:** `files/check_rocky1.sh` on rocky1 checks sudo, default target, system state, fstab safety, SELinux mode and labels; then you write an incident note.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Ubuntu boots straight through, no menu | Hidden menu, fast VM | Hold Shift (BIOS) / press Esc (UEFI) at power-on; make the menu visible (7.5) |
| GRUB edit "did nothing" | Edited the wrong line, or booted with Enter instead of `Ctrl+X` | Parameters go on the line starting with `linux`; boot with `Ctrl+X` or `F10` |
| `rd.break` shell: "Read-only file system" | Forgot to remount | `mount -o remount,rw /sysroot` before `chroot` |
| `passwd` in the chroot: "Authentication token manipulation error" | `/sysroot` still read-only | Remount read-write, then retry |
| After `rd.break`, login refused although the password is right | No SELinux relabel | `rd.break` again and `touch /.autorelabel`, or boot with `enforcing=0` once, run `restorecon -Rv /etc`, reboot |
| Emergency prompt says the root account is locked | Root locked; sulogin cannot authenticate | `rd.break` (Rocky), recovery mode or `init=/bin/bash` (Ubuntu) |
| Boot hangs 90 s then emergency mode, again | fstab still lists the missing device; `systemctl daemon-reload` not run before testing | Fix fstab, `daemon-reload`, `mount -a`, `findmnt --verify` |
| `systemctl set-default` fails in the chroot | Unit name typo, or running in the initramfs instead of the chroot | `chroot /sysroot` first; or `ln -sfn /usr/lib/systemd/system/multi-user.target /etc/systemd/system/default.target` |
| Fixed system boots only with your GRUB edit | The real fix was never written to a file | Make the change permanent (files), reboot without edits |
| `init=/bin/bash` on Ubuntu: `reboot` does nothing | No systemd running to handle it | `sync`, then `exec /sbin/init` or `reboot -f` |

**Beginner mistakes:** restoring the snapshot instead of repairing (in a real outage there is no snapshot, or it loses data); deleting `/etc/fstab` lines without a copy; disabling SELinux permanently "because the relabel takes long"; leaving `GRUB_TIMEOUT=0` on servers you may need to rescue.

**Production risks:** editing fstab without `mount -a`; detaching disks without updating fstab; kernel updates never followed by a reboot until an emergency forces one (C02-L25); consoles that nobody has credentials for.

## 10. Best practices

- **Every data mount by UUID, with `nofail`** unless the system truly cannot work without it; test fstab changes with `mount -a` and `findmnt --verify` immediately.
- **Keep the console usable:** a visible GRUB menu with a short timeout on lab and on-premises servers; known, stored credentials for console access; the cloud provider's serial or rescue console tested once before you need it.
- **Persistent journal on every server**, so `journalctl -b -1` can explain a failed boot.
- **Keep at least one older kernel**, and reboot after kernel updates in a planned window, not by surprise.
- **Rehearse recovery:** do `rd.break` or recovery mode once on a calm day. In an outage you want muscle memory, not a search engine.
- **Protect the boot path in production:** GRUB password, disk encryption and physical/console access control (C24).
- **Write the incident note:** symptom on the console, the stage that failed, the evidence from `journalctl -b -1`, each fix, and the prevention item.

## 11. Knowledge check

1. **(Multiple choice)** Which stage has failed if the console shows `dracut:/#` after kernel messages, with a warning that `/dev/mapper/rl-root` does not exist?
   a) Firmware b) GRUB c) initramfs d) systemd after switching root
2. **(Multiple choice)** After a reboot, rocky1 shows "Dependency failed for local-fs.target" and an emergency prompt. What is the most likely cause?
   a) A typo in `default.target` b) An `/etc/fstab` entry whose device is missing c) A wrong root password d) An unsigned kernel with Secure Boot on
3. **(Conceptual)** Explain the difference between `rescue.target` and `emergency.target`, and give a situation where only emergency mode works.
4. **(Practical)** Write the exact sequence of commands, from the GRUB menu to the final `exit`, to reset root's password on Rocky Linux 9 and keep SELinux working.
5. **(Practical)** Which two commands show (a) the chain of units that delayed reaching the default target in the current boot and (b) the error messages from the previous boot?
6. **(Scenario)** You must add a USB backup disk to `/etc/fstab` on a server that is often rebooted without it attached. Write the fstab line (UUID `3f2a...`, ext4, mounted at `/backup`) and explain each option you chose.
7. **(Scenario)** ubu1's latest kernel loses its network card after an update. How do you boot the previous kernel once, and what must you write down if you make it the default?
8. **(Conceptual)** Why is "anyone with console access can become root" acceptable on a lab VM, and which two controls limit it in production?

Answers with explanations: [`../exercises/L23_answers.md`](../exercises/L23_answers.md)

## 12. Practical assignment

**Write and rehearse a boot-recovery runbook for ubu1 and rocky1.**

**Context.** Your team wants a one-page runbook that an on-call engineer can follow when a server does not boot, plus proof that it works on both lab distributions.

**Requirements.**

1. A table "console shows → stage → first action" with at least six rows (section 5.2 is the starting point; use the exact wording you saw on your VMs).
2. Step-by-step procedures, with exact keys and commands, for: reaching the GRUB menu on each VM; booting into `rescue.target` or `emergency.target` for one boot; `rd.break` on Rocky (including the relabel); recovery mode and `init=/bin/bash` on Ubuntu; booting an older kernel.
3. An "fstab repair" procedure ending with `mount -a` and `findmnt --verify`.
4. **Rehearsal on ubu1:** with a snapshot taken, add a test fstab line for a non-existent UUID **without** `nofail`, reboot, recover using only your runbook, and capture `journalctl -b -1 -p err` from the next good boot. Then repeat with `nofail,x-systemd.device-timeout=5s` and show that the boot continues.
5. A short incident note for the rehearsal.

**Acceptance criteria.**

- Every command in the runbook is marked Ubuntu, Rocky or both, and runs as written.
- The rehearsal evidence shows the timeout and dependency-failure lines from the failed boot and a clean `systemctl --failed` after the fix.
- The `nofail` variant boots to `multi-user.target` with the test mount reported as failed or inactive, not as a boot failure.
- No step disables SELinux or AppArmor permanently.

Hints (open only after a real attempt): [`../exercises/L23_hints.md`](../exercises/L23_hints.md) · Reference solution (open last): [`../exercises/L23_solution.md`](../exercises/L23_solution.md)

## 13. Lesson summary

- Boot is a relay: **firmware (UEFI/BIOS) → GRUB 2 → kernel + initramfs → systemd → default target**. The console's last lines tell you which runner failed.
- GRUB's **kernel command line** can be edited for one boot (`e`, then `Ctrl+X`); permanent changes go in `/etc/default/grub` plus `update-grub` (Ubuntu) or `grub2-mkconfig`/`grubby` (Rocky).
- The **initramfs** finds the real root; failures end at `(initramfs)` or `dracut:/#`.
- systemd mounts **`/etc/fstab`** (a missing device without `nofail` sends the boot to **emergency.target**) and reaches **`default.target`** (an unloadable link falls back to **rescue.target**); `systemctl get-default`/`set-default` manage it.
- `systemd-analyze` (`blame`, `critical-chain`) and `journalctl -b`, `-b -1` explain slow and failed boots.
- Repair fstab: remount rw, copy, fix (`nofail`), `daemon-reload`, `mount -a`, `findmnt --verify`.
- Lost admin password: **`rd.break` + chroot + `touch /.autorelabel`** on Rocky; **recovery mode** or **`init=/bin/bash`** on Ubuntu.
- Keep an **older kernel** to fall back to, and record any pin as a known issue.

## 14. Further learning

Optional. Our lesson is complete without these.

- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): the `bootup(7)` and `systemd.special(7)` man pages describe the boot targets and their order exactly as systemd implements them.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the RHEL 9 guides on managing the boot loader with `grubby` and on changing and resetting the root password apply directly to Rocky Linux 9.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): reference for GRUB settings, kernels and recovery on Ubuntu Server.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "Arch boot process", "GRUB" and "fstab" pages explain each stage in more depth, mostly independent of distribution.
