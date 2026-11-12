---
id: C02-L14
course: C02
module: C02-M5
title: Disks, partitions and filesystems
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L04]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 LTS (ubu1)", "Rocky Linux 9 (rocky1)", "util-linux 2.39 (lsblk, blkid, findmnt, fdisk, mount, losetup)", "parted 3.6", "gdisk (optional)", "xfsprogs 6.6, e2fsprogs 1.47", "ncdu (optional; Ubuntu universe, EPEL on Rocky)", "Your hypervisor's storage settings (VirtualBox 7.x, Hyper-V or UTM)"]
diagrams: [C02-D10]
labs: [C02-LAB14]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Disks, partitions and filesystems

## 1. Lesson introduction

The Brewbase team wants the shared operations folder (`/srv/brewbase-shared`, built in C02-LAB07) off the system disk. Their reasons are the ones every operations team gives: if users fill the shared folder, the operating system must not run out of space with it; the data should survive a rebuild of the server; and it should be possible to grow it later without touching the OS. The plan is simple to say: "add a 5 GB disk to ubu1 and put the shared folder on it". Doing it safely takes six separate ideas, and missing any one of them produces a classic outage.

Attach the disk, and Linux sees a **block device** but cannot store files on it. Create a **partition table** and a **partition**, and there is still nowhere to put a file. Make a **filesystem**, and the data still has no place in the directory tree until you **mount** it. Mount it by hand, and it disappears at the next reboot unless you add it to **/etc/fstab**. Add it to fstab with the wrong identifier or a typo, and the next reboot drops the server into emergency mode, with nobody able to log in over SSH. This lesson takes you through each layer, with the commands that show it (`lsblk`, `blkid`, `findmnt`) and the commands that change it (`parted`, `mkfs`, `mount`), and finishes with how to measure space and inodes with `df`, `du` and `ncdu`.

Adding, formatting and mounting disks is everyday work for system administrators, and the "server will not boot after a disk change" incident is one of the most common reasons junior administrators reach the console. Doing it carefully is a habit you will use again with cloud volumes (C17-C19), LVM (C02-L15) and Kubernetes persistent volumes (C15).

## 2. Prerequisites

- You can navigate the directory tree and know what `/`, `/srv`, `/etc` and `/dev` are for (C02-L04).
- You know what a filesystem is and why Linux has one tree instead of drive letters (C01-L07).
- You can change a VM's hardware settings in your hypervisor and take a snapshot (C01-L05, C01-L06).
- You can edit a root-owned file with `sudoedit` or `sudo nano` (C02-L03, C02-L06).
- For the lab: `/srv/brewbase-shared` from C02-LAB07 (the lab creates a stand-in if it is missing).

**Self-check:**

1. On Windows, a new disk gets a drive letter. Where does a new disk's data appear on Linux?
2. What is the difference between a file's name and its inode (C01-L07)?
3. Why should you take a snapshot before changing storage on a VM?

## 3. Learning objectives

After this lesson you will be able to:

1. **Identify** block devices, partitions and filesystems with `lsblk`, `blkid` and `findmnt`, and name devices such as `/dev/sda`, `/dev/vda` and `/dev/nvme0n1p1`.
2. **Compare** MBR and GPT partition tables and **partition** a new disk with GPT using `fdisk`, `gdisk` or `parted`.
3. **Create** ext4 and XFS filesystems, explain their differences (including that XFS cannot shrink), and **mount** and unmount them.
4. **Persist** a mount in `/etc/fstab` by UUID with safe options such as `nofail`, and **test** the file with `findmnt --verify` and `mount -a` before rebooting.
5. **Measure** space and inode usage with `df -h`, `df -i`, `du -sh` and `ncdu`.

## 4. Conceptual explanation

### 4.1 From disk to directory: four layers

Storing a file on a new disk needs four layers, each built on the one below (figure C02-D10 in section 5):

| Layer | What it is | Command that shows it | Command that creates it |
|---|---|---|---|
| **Block device** | A device the kernel can read and write in fixed-size blocks: a whole disk | `lsblk` | The hypervisor (attach a virtual disk) or the cloud (attach a volume) |
| **Partition** | A numbered region of a disk, described in the disk's **partition table** | `lsblk`, `fdisk -l` | `fdisk`, `gdisk`, `parted` |
| **Filesystem** | The structure inside a partition that organises files, directories, inodes and free space | `blkid`, `lsblk -f` | `mkfs.ext4`, `mkfs.xfs` |
| **Mount** | The attachment of a filesystem to a directory (the **mount point**) in the single directory tree | `findmnt`, `df` | `mount` (now), `/etc/fstab` (every boot) |

A **block device** is the kernel's view of storage that is read and written in blocks rather than as a stream of characters. Block devices appear as files in `/dev`. Their names tell you how the disk is attached:

| Name | Meaning | Where you see it |
|---|---|---|
| `/dev/sda`, `/dev/sdb`, ... | SCSI-style disks (also SATA and USB); letters in the order the kernel found them | VirtualBox SATA, Hyper-V SCSI, many physical servers |
| `/dev/vda`, `/dev/vdb`, ... | Paravirtualised **virtio** disks | KVM, Proxmox, UTM, Multipass, many clouds |
| `/dev/nvme0n1`, `/dev/nvme1n1` | NVMe controller 0, namespace 1 | Modern laptops, servers, several cloud instance types |
| `/dev/xvda` | Older Xen virtual disks | Older cloud instance types |
| `/dev/loop0` | A **loop device**: a regular file presented as a disk | Snap packages, the C01 brewbase-mini data disk, this lesson's rehearsal mode |

Partitions add a number: `sda1`, `vdb2`. For names that already end in a digit, a `p` separates the partition number: `nvme0n1p1`, `loop0p1`. The letters are assigned in discovery order and **can change** when you add or remove disks; that is why fstab should not use them (section 4.5).

### 4.2 Partition tables: MBR and GPT

A **partition table** is a small data structure at the start of a disk that lists where each partition begins and ends and what it is for. There are two formats:

| | MBR (Master Boot Record, also "msdos" or "dos") | GPT (GUID Partition Table) |
|---|---|---|
| Age | 1983, PC BIOS era | Part of the UEFI specification, 2000s |
| Maximum disk size | 2 TiB with 512-byte sectors (2^32 sectors x 512 bytes) | Effectively unlimited (64-bit sector numbers) |
| Partitions | 4 primary; more only through an "extended" partition holding "logical" ones | 128 by default, all equal |
| Resilience | One copy at the start of the disk | Primary header at the start, **backup at the end**, with checksums |
| Identifiers | A one-byte type code | A type GUID, a unique partition GUID (PARTUUID) and an optional name per partition |

Use **GPT** for every new disk unless something old forces MBR. Both Ubuntu 24.04 and Rocky Linux 9 install on GPT by default on UEFI machines. A data disk does not need to be bootable, so there is no reason to choose MBR.

Three tools edit partition tables:

- **`fdisk`** (util-linux): interactive, menu-driven, handles both MBR and GPT in current versions. Changes are kept in memory until you type `w`.
- **`gdisk`**: an `fdisk`-like tool specialised for GPT, with recovery features for damaged GPT headers. Package `gdisk` on both distributions.
- **`parted`**: interactive or scriptable in one line (`parted -s`). It writes **immediately** on each command, without a final "write" step. Scripts and the lab use it.

**Alignment:** modern disks and virtual disks work best when partitions start on a 1 MiB boundary (sector 2048 with 512-byte sectors). All three tools do this by default; when you give `parted` a start of `1MiB` you are being explicit.

A partition is not required: you *can* create a filesystem on a whole disk (`mkfs.xfs /dev/sdb`). Administrators usually partition anyway, because a partition table tells every tool and every colleague "this disk is in use", while a disk with no table looks empty to some tools and invites a mistake.

### 4.3 Filesystems: ext4 and XFS

A **filesystem** turns a partition (a long row of blocks) into named files and directories. It keeps an **inode** for every file (owner, permissions, timestamps, where the data blocks are; C01-L07), directories that map names to inodes, a record of free space, and a **journal**: a log of pending metadata changes that lets the filesystem recover quickly and consistently after a crash. You create one with a `mkfs.TYPE` command, which overwrites whatever was in the partition.

The two filesystems you will meet on almost every Linux server:

| | ext4 | XFS |
|---|---|---|
| Default on | Ubuntu, Debian | **Rocky Linux, RHEL, AlmaLinux**, Amazon Linux 2023 |
| Grow | Yes, online (mounted) with `resize2fs` | Yes, online with `xfs_growfs` (takes the mount point) |
| Shrink | Yes, but only unmounted (`resize2fs` with a smaller size) | **No. XFS cannot shrink.** To make it smaller you create a new, smaller filesystem and copy the data |
| Inodes | Fixed number set at creation (by default one per 16 KiB of space); can run out (section 4.6) | Allocated dynamically as needed, up to a percentage of space |
| Reserved space | 5% of blocks reserved for root by default (`tune2fs -m` changes it) | No reserved-blocks percentage of this kind |
| Repair tool | `fsck.ext4` (`e2fsck`), filesystem unmounted | `xfs_repair`, filesystem unmounted |
| Minimum size | Very small | xfsprogs 5.19 and later refuse filesystems smaller than 300 MB |

Both are mature, journaled and fast; choose by the rule of least surprise: ext4 on Ubuntu, XFS on Rocky, unless an application's documentation asks for one. The "XFS cannot shrink" rule matters for planning: give an XFS volume the size it needs now and grow it later (LVM makes this easy, C02-L15), rather than giving it everything and hoping to take some back.

```bash
# Ubuntu 24.04 and Rocky 9: create filesystems (DESTROYS existing data on the partition)
sudo mkfs.ext4 -L brewbase-data /dev/sdb1     # -L sets a human-readable label
sudo mkfs.xfs  -L brewbase-data /dev/sdb1     # add -f to overwrite an existing filesystem
```

### 4.4 Mounting

**Mounting** attaches a filesystem to a directory, the **mount point**. From that moment, the directory's contents are the filesystem's contents; whatever was in the directory before is hidden (not deleted) until you unmount. Linux has one tree: the root filesystem is mounted at `/`, and every other filesystem is mounted somewhere inside it (C01-L07).

```bash
# Ubuntu 24.04 and Rocky 9
sudo mkdir -p /srv/brewbase-data                 # the mount point is an ordinary empty directory
sudo mount /dev/sdb1 /srv/brewbase-data          # attach (the type is detected automatically)
findmnt /srv/brewbase-data                       # what is mounted here, from where, how
sudo umount /srv/brewbase-data                   # detach ("umount", without the first n)
```

`umount` fails with `target is busy` when a process has a file open on the filesystem or a shell's current directory is inside it; `findmnt` and `lsof +f -- /srv/brewbase-data` (or `fuser -vm`) show who. Mount **options** change behaviour: `ro` (read-only), `noexec` (never execute programs from here), `nosuid`, `nodev`; `defaults` means the usual read-write set.

### 4.5 /etc/fstab: mounts that survive a reboot

A `mount` command lasts until the next reboot. To mount at every boot, add a line to **`/etc/fstab`** (filesystem table). On systemd systems, a generator turns each line into a `.mount` unit at boot and whenever you run `systemctl daemon-reload`. Each line has six fields:

```text
# <source>                                 <mount point>       <type> <options>         <dump> <pass>
UUID=3f2c7d1e-8a4b-4c1f-9d2e-5b6a7c8d90e9  /srv/brewbase-data  xfs    defaults,nofail   0      0
```

| Field | Meaning | Advice |
|---|---|---|
| source | Which filesystem: `UUID=...`, `LABEL=...`, `PARTUUID=...` or a device name | Use **`UUID=`**: it is stored inside the filesystem and does not change when disks are re-ordered. Device names like `/dev/sdb1` can swap between boots |
| mount point | Where it appears | Must exist |
| type | `ext4`, `xfs`, `swap`, ... | Must match the filesystem (`blkid` shows it) |
| options | Comma-separated mount options | `defaults,nofail` for data disks |
| dump | Legacy backup flag | `0` |
| pass | Order for `fsck` at boot: `0` never, `1` the root filesystem, `2` others | `2` for ext4 data disks; `0` for XFS (XFS checks itself when mounted; its boot-time `fsck` does nothing) |

**`nofail`** is the most important safety option for anything that is not needed to boot. Without it, if the disk is missing or its UUID changed, systemd waits for the device (90 seconds by default) and then stops in **emergency mode**: a root shell on the console only, with no network services and no SSH. With `nofail`, the boot continues and only that mount is missing, which you can fix over SSH. Use it for every data disk; never on `/`.

**Test before you reboot.** Three commands catch nearly every fstab mistake:

```bash
# Ubuntu 24.04 and Rocky 9
sudo findmnt --verify          # parses fstab, checks sources exist, types match, mount points exist
sudo systemctl daemon-reload   # let systemd regenerate its mount units from the edited file
sudo mount -a                  # mount everything in fstab that is not mounted yet; errors show now, not at boot
```

If you edit fstab and run `mount -a` without `daemon-reload`, util-linux reminds you: `mount: (hint) your fstab has been modified, but systemd still uses the old version; use 'systemctl daemon-reload' to reload.` The reminder matters: at boot and for `systemctl` operations, systemd uses its generated units, not your file directly.

Before editing, copy the file (`sudo cp -a /etc/fstab /etc/fstab.bak`) and keep a second SSH session open. Lesson C02-L23 shows how to recover a server that does stop in emergency mode because of fstab.

### 4.6 Measuring space and inodes

Two different things can run out on a filesystem: **blocks** (space for data) and, on ext4, **inodes** (one per file or directory). Four tools answer "how full, and by what?":

| Command | Answers | Notes |
|---|---|---|
| `df -h` | Size, used, available and use% per mounted filesystem, in human units | `-h` powers of 1024 (G = GiB); `-H` powers of 1000; `df -h /path` shows the filesystem holding that path; `-T` adds the type |
| `df -i` | Inodes: total, used, free, use% | XFS reports a large dynamic total; on ext4 a full inode table gives "No space left on device" even when `df -h` shows space |
| `du -sh DIR` | Space used by the files under DIR | `-s` summary, `-h` human units; `du -h --max-depth=1 DIR \| sort -h` ranks subdirectories; add `-x` to stay on one filesystem |
| `ncdu DIR` | An interactive, sortable `du` | `sudo apt install ncdu` (Ubuntu universe); on Rocky it is in EPEL (`dnf install epel-release` first); use `ncdu -x /` to stay on one filesystem |

`df` asks the filesystem (fast, exact for the whole filesystem); `du` walks the files (slow on large trees, and blind to space held by deleted-but-open files). When the two disagree, there is something to investigate; C02-L17 is about exactly that.

On ext4, `df` "Avail" is smaller than "Size minus Used" because of the **reserved blocks** (5% by default; 256 MiB on a 5 GiB filesystem). Ordinary users cannot use them; root can, which keeps a full disk recoverable.

### 4.7 Adding a virtual disk in the hypervisor

A new disk for a VM is a new **virtual disk file** on the host, attached to a disk controller of the VM. Shut the VM down first: hot-adding is possible on some controllers, but a powered-off change is simpler and safer for a lab.

| Hypervisor | Where | Appears in the guest as |
|---|---|---|
| VirtualBox 7.x | VM Settings > Storage > SATA controller > "Adds hard disk" > Create > VDI, dynamically allocated, 5 GB | `/dev/sdb` |
| Hyper-V | VM Settings > SCSI Controller > Hard Drive > Add > New > VHDX, dynamically expanding, 5 GB | `/dev/sdb` |
| UTM | VM > Edit > Drives > New > Interface VirtIO, 5 GB | `/dev/vdb` |

"Dynamically allocated" means the file on the host grows as the guest writes, up to 5 GB. Check the name the guest really gives the disk with `lsblk`; never assume.

### 4.8 Swap partitions, in outline

A partition can also hold **swap** instead of a filesystem: overflow space for memory pages (C01-L03). Its type is "Linux swap"; it is prepared with `mkswap /dev/sdX2`, switched on with `swapon`, and persisted in fstab with type `swap` and mount point `none`. Ubuntu 24.04's installer uses a swap **file** (`/swap.img`) instead, and Rocky Linux 9 uses a swap logical volume. C02-L16 teaches swap, and why a swap file is usually the easier choice today.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Block device | A device read and written in fixed-size blocks, shown in `/dev` | A partition (a region of one) |
| Partition table | The map at the start of a disk listing partitions (MBR or GPT) | The partitions themselves |
| GPT | Modern partition table: 128 partitions, huge disks, backup header | UEFI (the firmware that usually boots from it) |
| Filesystem | The structure that organises files, inodes and free space in a partition | The partition |
| Journal (filesystem) | A log of pending metadata changes for fast crash recovery | The systemd journal (logs) |
| Mount point | The directory where a filesystem is attached | The device |
| UUID | A unique identifier stored in the filesystem, used in fstab | PARTUUID (stored in the GPT entry) |
| `nofail` | fstab option: boot continues if this filesystem is missing | `noauto` (do not mount at boot at all) |
| Inode exhaustion | No free inodes: no new files, even with free space | A full disk |
| Loop device | A file presented as a block device | A real disk |

## 5. Architecture and working principles

```mermaid
%% C02-D10 Disk, partition, filesystem and mount point
flowchart LR
    subgraph HW["Block devices (lsblk)"]
        SDA["/dev/sda<br/>first disk"]
        SDB["/dev/sdb<br/>new 5 GB disk"]
    end
    subgraph PT["Partition table: GPT"]
        SDB1["/dev/sdb1<br/>partition, 1 MiB to end"]
    end
    subgraph FS["Filesystem (blkid)"]
        XFS["XFS, label brewbase-data<br/>UUID=3f2c...e9"]
    end
    subgraph TREE["One directory tree (findmnt)"]
        ROOT["/  (root filesystem on sda)"]
        SRV["/srv"]
        DATA["/srv/brewbase-data<br/>mount point"]
        ROOT --> SRV --> DATA
    end
    FSTAB["/etc/fstab<br/>UUID=3f2c...e9 /srv/brewbase-data xfs defaults,nofail 0 0"]
    SDA -. "holds" .-> ROOT
    SDB --> SDB1 --> XFS
    XFS -- "mount" --> DATA
    FSTAB -. "at every boot" .-> DATA
```

*Figure C02-D10: the four layers between a new disk and a directory you can use.*

1. The hypervisor attaches a new virtual disk; the kernel creates the block device `/dev/sdb`.
2. A GPT partition table on `sdb` describes one partition, `sdb1`, from 1 MiB to the end of the disk.
3. `mkfs.xfs` writes an XFS filesystem into `sdb1`, with a label and a UUID.
4. `mount` attaches that filesystem at `/srv/brewbase-data`, a directory in the same tree as the root filesystem on `sda`.
5. The fstab line names the filesystem by UUID, so systemd mounts it again at every boot, and `nofail` lets the boot continue if the disk is ever missing.

*Alt text: A new virtual disk sdb carries a GPT partition table with one partition sdb1; sdb1 holds an XFS filesystem identified by a UUID; an fstab line naming that UUID tells the system to attach the filesystem at the directory /srv/brewbase-data in the single Linux directory tree, next to the root filesystem that lives on the first disk.*

**Working principles:**

- **Each layer has its own identifier.** Device names (`sdb`) belong to discovery order; PARTUUIDs to the partition table; UUIDs and labels to the filesystem. Choose the most stable one for configuration: the filesystem UUID.
- **Creation is destructive, inspection is not.** `lsblk`, `blkid`, `findmnt`, `df` change nothing. `parted mklabel`, `mkfs` and `wipefs` destroy what was there. Always run an inspection command on the exact device name immediately before a destructive one.
- **Boot reads fstab through systemd.** A broken line is a boot problem, not a mount problem; `nofail` and testing turn it back into a small problem.
- **Space and inodes are separate budgets.** A filesystem is full when either runs out.

## 6. Real-world engineering examples

**The device name that moved.** A database server has two data disks mounted in fstab as `/dev/sdb1` and `/dev/sdc1`. After a hardware change the controller enumerates the disks in a different order; the server boots, mounts the logs disk on the data directory and vice versa, and the database refuses to start with confusing errors about missing files. Nothing was lost, but the outage lasted until someone compared `blkid` labels with the mount points. The fix was a one-line change per entry to `UUID=`; the prevention was a configuration-management rule that rejects `/dev/sd*` names in fstab.

**The detached volume and emergency mode.** A team detaches a no-longer-needed cloud volume from an instance and forgets its fstab line. At the next maintenance reboot the instance waits for the device, gives up, and stops in emergency mode; because SSH never starts, the only way in is the cloud provider's serial console, which the on-call engineer has never used. With `nofail` on the line, the instance would have booted with one missing mount and an error in the journal. The team now adds `nofail` to every non-root entry and alerts on failed mount units.

**The partition on the wrong disk.** An engineer partitions what they believe is a new empty disk and gets `Re-reading the partition table failed: Device or resource busy`. They had typed `sda` instead of `sdb`. The busy error saved them: the kernel refused to forget the partitions in use. The team adopts a rule: run `lsblk -f /dev/X` immediately before any `parted`, `mkfs` or `wipefs`, and compare the size and the empty `FSTYPE` column with what you expect.

## 7. Technical demonstration

This demonstration runs on **ubu1 (Ubuntu Server 24.04)** with a new 5 GB disk attached as `/dev/sdb` (section 4.7). Rocky Linux differences are noted. Without a spare disk you can follow along with the lab's rehearsal mode, which uses a 1 GiB loop device instead (your device is then `/dev/loop0` or similar and partitions are `loop0p1`).

> **About the outputs:** sizes and partition positions were calculated from the GPT rules and checked with Python; the command output layouts follow util-linux 2.39 and xfsprogs 6.6 on Ubuntu 24.04 but have not been captured from a VM by the authors. Your UUIDs, sizes of the system disk and device numbers differ.

### 7.1 Find the new disk

```bash
# Ubuntu 24.04 (ubu1), after attaching the disk and booting
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
```

```text
NAME                      SIZE TYPE FSTYPE      MOUNTPOINTS
sda                        25G disk
├─sda1                      1M part
├─sda2                      2G part ext4        /boot
└─sda3                     23G part LVM2_member
  └─ubuntu--vg-ubuntu--lv  11.5G lvm  ext4        /
sdb                         5G disk
```

- `sda` is the system disk from the installer: a tiny BIOS boot partition, `/boot`, and an LVM physical volume holding the root logical volume (C02-L15 explains why it is only about half the size of `sda3`). On a UEFI VM you will see an EFI system partition (`vfat`, `/boot/efi`) instead of the 1M partition.
- `sdb` is 5G, has **no children and no FSTYPE**: it is the new, empty disk. Those two facts, plus the size, are how you recognise it.

`lsblk -f` shows filesystems, labels and UUIDs; `sudo blkid` shows the same from the on-disk signatures:

```bash
sudo blkid /dev/sdb || echo "no signature on /dev/sdb"
```

```text
no signature on /dev/sdb
```

`blkid` prints nothing and exits non-zero for a device with no recognisable signature: another confirmation that it is empty.

### 7.2 Partition it with GPT

Interactively with `fdisk` (the most common tool you will see in documentation):

```bash
# Ubuntu 24.04 and Rocky 9
sudo fdisk /dev/sdb
```

```text
Command (m for help): g                       <- create a new empty GPT partition table
Created a new GPT disklabel (GUID: ...).
Command (m for help): n                       <- new partition
Partition number (1-128, default 1):          <- Enter
First sector (2048-10485726, default 2048):   <- Enter (1 MiB aligned)
Last sector, +/-sectors or +/-size{K,M,G,T,P} (2048-10485726, default 10483711): <- Enter (whole disk)
Created a new partition 1 of type 'Linux filesystem' and of size 5 GiB.
Command (m for help): p                       <- print, to check before writing
Command (m for help): w                       <- write and exit; nothing changed on disk until now
The partition table has been altered.
```

The same in one non-interactive line with `parted`, which is what scripts use (each `parted` command writes immediately):

```bash
sudo parted -s /dev/sdb mklabel gpt mkpart brewbase-data xfs 1MiB 100%
sudo parted -s /dev/sdb unit MiB print
```

```text
Model: ATA VBOX HARDDISK (scsi)
Disk /dev/sdb: 5120MiB
Sector size (logical/physical): 512B/512B
Partition Table: gpt

Number  Start    End      Size     File system  Name           Flags
 1      1.00MiB  5119MiB  5118MiB               brewbase-data
```

The disk has 10,485,760 sectors of 512 bytes. GPT keeps its backup table in the last 33 sectors, so the last usable sector is 10,485,726; ending the partition on a 1 MiB boundary gives 5,118 MiB, just under 5 GiB. In `parted`, `xfs` after `mkpart` only sets a hint; it does **not** create a filesystem. `gdisk /dev/sdb` works like `fdisk` with `o` (new GPT), `n`, `p`, `w`.

### 7.3 Create a filesystem and mount it

```bash
# Ubuntu 24.04 and Rocky 9
lsblk -f /dev/sdb                      # last look before a destructive command
sudo mkfs.xfs -L brewbase-data /dev/sdb1
sudo blkid /dev/sdb1
sudo mkdir -p /srv/brewbase-data
sudo mount /dev/sdb1 /srv/brewbase-data
findmnt /srv/brewbase-data
```

```text
NAME   FSTYPE FSVER LABEL UUID FSAVAIL FSUSE% MOUNTPOINTS
sdb
└─sdb1
meta-data=/dev/sdb1              isize=512    agcount=4, agsize=327552 blks
...
/dev/sdb1: LABEL="brewbase-data" UUID="3f2c7d1e-8a4b-4c1f-9d2e-5b6a7c8d90e9" BLOCK_SIZE="512" TYPE="xfs" PARTLABEL="brewbase-data" PARTUUID="..."
TARGET             SOURCE    FSTYPE OPTIONS
/srv/brewbase-data /dev/sdb1 xfs    rw,relatime,attr2,inode64,logbufs=8,logbsize=32k,noquota
```

- `mkfs.xfs` prints its geometry (allocation groups, block size, log). If the partition already had a filesystem it refuses and asks for `-f`: a useful safety stop. `mkfs.ext4` instead asks "Proceed anyway? (y,N)".
- `blkid` now shows two different identifiers: **UUID** (in the filesystem) and **PARTUUID** (in the GPT entry), plus the filesystem LABEL and the GPT PARTLABEL `parted` set.
- On ext4 you would see `TYPE="ext4"` and mount options `rw,relatime`.

### 7.4 Persist the mount by UUID, and test it

```bash
# Ubuntu 24.04 and Rocky 9
sudo cp -a /etc/fstab /etc/fstab.bak
uuid=$(sudo blkid -s UUID -o value /dev/sdb1); echo "$uuid"
echo "UUID=$uuid /srv/brewbase-data xfs defaults,nofail 0 0" | sudo tee -a /etc/fstab
sudo umount /srv/brewbase-data          # unmount, so the next step proves fstab works on its own
sudo findmnt --verify
sudo systemctl daemon-reload
sudo mount -a
findmnt /srv/brewbase-data
```

```text
3f2c7d1e-8a4b-4c1f-9d2e-5b6a7c8d90e9
UUID=3f2c7d1e-8a4b-4c1f-9d2e-5b6a7c8d90e9 /srv/brewbase-data xfs defaults,nofail 0 0
Success, no errors or warnings detected
TARGET             SOURCE    FSTYPE OPTIONS
/srv/brewbase-data /dev/sdb1 xfs    rw,relatime,attr2,inode64,logbufs=8,logbsize=32k,noquota
```

- `blkid -s UUID -o value` prints only the UUID: safer than copying it by hand.
- `tee -a` appends as root (a plain `sudo echo ... >> /etc/fstab` fails, because the redirection runs in your unprivileged shell; C02-L06).
- `findmnt --verify` with no errors, then `mount -a` mounting it from fstab alone, is your proof that the line will work at boot.

Typical `findmnt --verify` complaints, and what they mean: `unreachable source: UUID=...` (typo in the UUID, or the disk is missing), `target does not exist` (mount point not created), `type xfs does not match with on-disk ext4` (wrong type field). Fix and verify again **before** rebooting.

A real reboot is the final test: `sudo reboot`, log in, `findmnt /srv/brewbase-data`.

### 7.5 Move data onto the new filesystem, keeping permissions

```bash
# Ubuntu 24.04 and Rocky 9
ls -ld /srv/brewbase-shared
sudo cp -a /srv/brewbase-shared /srv/brewbase-data/shared     # -a: recursive, keep owners, modes, times, ACLs
sudo diff -r /srv/brewbase-shared /srv/brewbase-data/shared && echo "contents identical"
sudo rm -rf /srv/brewbase-shared
sudo ln -s /srv/brewbase-data/shared /srv/brewbase-shared       # old path keeps working
ls -ld /srv/brewbase-shared /srv/brewbase-data/shared
```

```text
drwxrws--T+ 2 root ops 4096 Nov 10 14:02 /srv/brewbase-shared
contents identical
lrwxrwxrwx  1 root root  25 Nov 12 10:31 /srv/brewbase-shared -> /srv/brewbase-data/shared
drwxrws--T+ 2 root ops   61 Nov 10 14:02 /srv/brewbase-data/shared
```

The directory kept its owner, group, setgid and sticky bits and its ACL (the `+`). The size column differs (4096 on ext4, 61 on XFS) because each filesystem stores directories differently; that is not a change in content. The symlink keeps old paths working; a **bind mount** in fstab is the alternative when software must not see a symlink. On **Rocky Linux**, finish with `sudo restorecon -Rv /srv/brewbase-data` so SELinux labels match the new location (C02-L08).

### 7.6 Measure space and inodes

```bash
# Ubuntu 24.04 and Rocky 9
df -hT /srv/brewbase-data /
df -i /srv/brewbase-data /
sudo du -sh /srv/brewbase-data/shared /var/log
sudo du -h --max-depth=1 -x /var | sort -h | tail -n 5
```

```text
Filesystem                        Type  Size  Used Avail Use% Mounted on
/dev/sdb1                         xfs   5.0G  130M  4.9G   3% /srv/brewbase-data
/dev/mapper/ubuntu--vg-ubuntu--lv ext4   12G  4.6G  6.1G  43% /
Filesystem                         Inodes IUsed   IFree IUse% Mounted on
/dev/sdb1                         2620416     6 2620410    1% /srv/brewbase-data
/dev/mapper/ubuntu--vg-ubuntu--lv  753664 81234  672430   11% /
8.0K    /srv/brewbase-data/shared
...
```

Read the second line carefully. `df -h` rounds sizes **up**, so `12G` is really about 11.3 GiB (an 11.5 GiB volume minus ext4's own metadata). Size minus Used is then about 6.7 GiB, yet Avail shows 6.1G: the missing ~0.6 GiB is ext4's 5% **reserved blocks** (5% of 11.5 GiB is about 589 MiB), which only root may use. On the root filesystem the inode total is fixed at creation: 11.5 GiB / 16 KiB per inode = 753,664 inodes. The XFS line's inode total is only a ceiling (by default up to 25% of the space may hold inodes) that is used as files are created. Values are examples; your `Used` figures differ.

For an interactive view, `sudo ncdu -x /var` lets you walk directories sorted by size with the arrow keys and quit with `q`.

**Rocky Linux 9 differences:** the system disk is usually `/dev/sda` (VirtualBox) with partitions for `/boot` (xfs), and an LVM volume group `rl` holding `rl-root` (xfs) and `rl-swap`; the root filesystem is XFS, so `df -i` shows its large dynamic inode total. `ncdu` needs EPEL. Everything else in this demonstration is identical.

## 8. Hands-on lab

The full lab is in [`../labs/LAB14_Add_A_Data_Disk_To_Ubu1/README.md`](../labs/LAB14_Add_A_Data_Disk_To_Ubu1/README.md). Summary:

- **Objective:** attach a new 5 GB virtual disk to ubu1, partition it with GPT, create an XFS filesystem, mount it at `/srv/brewbase-data` by UUID with `nofail`, move `/srv/brewbase-shared` onto it and prove it all survives a reboot.
- **Environment and cost:** ubu1 and your hypervisor (tier `local-vm`); free; about 45 minutes. A rehearsal mode uses a 1 GiB loop-device disk, so you can practise first (it is also what CI runs).
- **Validation:** `check.sh` confirms the GPT table, the XFS mount, a `UUID=` fstab line with `nofail` that `findmnt --verify` accepts, and that every file of the shared directory kept its owner, group, mode and size. Run it again after the reboot.

**Browser practice:** this lesson's page offers a Linux VM in the browser with a second virtual disk, where you can partition, format and mount without a hypervisor. It does not persist across reboots; the lab does.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `mkfs` or `parted` changed the wrong disk | Device name assumed, not checked | Always `lsblk -f /dev/X` immediately before; check size and empty FSTYPE. Restore from snapshot/backup |
| `Re-reading the partition table failed: Device or resource busy` | The disk (or a partition) is in use, often because it is the wrong disk | Stop; check `lsblk` and `findmnt` |
| `mount: wrong fs type, bad option, bad superblock` | No filesystem yet (`mkfs` forgotten), or wrong `-t` | `blkid DEVICE`; create the filesystem |
| `umount: target is busy` | A process or a shell is using the filesystem | `cd /`; `sudo lsof +f -- MOUNTPOINT` or `sudo fuser -vm MOUNTPOINT` |
| Files "vanished" after mounting | They are hidden under the mount point, not deleted | `umount`, move them, mount again |
| Server stops in emergency mode after reboot | fstab line with wrong UUID, missing disk, typo, without `nofail` | Console login, fix fstab (C02-L23); in future use `nofail` and test with `findmnt --verify` + `mount -a` |
| `mount -a` hint about systemd using the old version | fstab edited, units not regenerated | `sudo systemctl daemon-reload` |
| `No space left on device` but `df -h` shows space | Inodes exhausted (ext4) | `df -i`; find directories with huge file counts (C02-L17) |
| `mkfs.xfs: ... too small` | xfsprogs refuses filesystems below 300 MB | Use a bigger partition or ext4 |
| Permission denied on Rocky after moving data | SELinux labels from the old location | `sudo restorecon -Rv /srv/brewbase-data` |

**Security mistakes:** mounting data disks without `nodev,nosuid` where untrusted users write (consider them for shared data); world-writable mount point directories; forgetting that a disk you detach still holds data (wipe or encrypt disks that leave your control).

## 10. Best practices

- **Identify, then act:** inspection command on the exact device right before any destructive command; a snapshot before storage work on VMs.
- **GPT, 1 MiB alignment, one partition per data disk** (or LVM on the whole disk, C02-L15), with a meaningful label.
- **fstab by `UUID=`**, `nofail` on everything except the system filesystems, `0 0` for XFS and `0 2` for ext4 data disks.
- **Test fstab without rebooting** (`findmnt --verify`, `daemon-reload`, `mount -a`), then reboot in a maintenance window and verify.
- Keep application data, logs and the OS on **separate filesystems** so one cannot fill the others; monitor space **and inodes** (alert well before 90%).
- Prefer ext4 on Ubuntu and XFS on Rocky unless an application says otherwise; size XFS for now and grow later, because it cannot shrink.

## 11. Knowledge check

1. **(Multiple choice)** Which fstab source is most robust against disks being enumerated in a different order?
   a) `/dev/sdb1` b) `UUID=3f2c...` c) `/dev/disk/by-path/...` d) `sdb1`
2. **(Multiple choice)** Which statement is true?
   a) XFS can be shrunk online b) ext4 can be grown online but shrunk only when unmounted c) GPT allows only four primary partitions d) MBR supports disks of any size
3. **(Command output)** `lsblk` shows `nvme1n1 20G disk` with no children, and `nvme0n1` with partitions `nvme0n1p1` (`/boot/efi`) and `nvme0n1p2` (`/`). Which device is the new disk, and what will its first partition be called?
4. **(Conceptual)** Explain what `nofail` does, and what happens at boot without it if the disk is missing.
5. **(Practical)** Write the commands to partition `/dev/vdb` with one GPT partition, create an ext4 filesystem labelled `logs`, and mount it by UUID at `/var/log/brewbase` persistently, including the tests you run before rebooting.
6. **(Scenario)** `df -h /srv/cache` shows 40% used, but the application logs `No space left on device` when creating files. What do you check, and what is the likely cause?
7. **(Scenario)** You mounted a new disk on `/srv/brewbase-shared` without moving the data first, and the team says all their files are gone. Are they? What happened, and how do you fix it?
8. **(Conceptual)** `du -sh /` adds up to 4 GB but `df -h /` says 9 GB used. Give one reason a `du` total can be smaller than `df` used (C02-L17 goes deeper).

Answers with explanations: [`../exercises/L14_answers.md`](../exercises/L14_answers.md)

## 12. Practical assignment

**A storage change record for rocky1.**

Repeat the lab's core on **rocky1**, where the defaults differ, and document it as a change record a colleague could approve before you touch a production server.

Requirements:

1. Attach a new 5 GB disk to rocky1. Before changing anything, record `lsblk -f`, `df -hT` and `cat /etc/fstab` (the "before" state).
2. Write a short **change plan** (before executing): device identification method, partition layout, filesystem type and why, mount point, the exact fstab line, the tests before reboot, and a **rollback** plan (how to undo each step).
3. Execute it: GPT, one partition, XFS with label `rocky-data`, mount at `/srv/rocky-data` by UUID with `nofail`.
4. Prove the `nofail` behaviour: shut down, detach the disk in the hypervisor, boot, and show that rocky1 boots normally and what `systemctl status 'srv-rocky\x2ddata.mount'` (the unit name systemd derives from the path; `systemd-escape -p --suffix=mount /srv/rocky-data` prints it) (or `systemctl --failed`) reports. Re-attach and show the mount returns.
5. Record the "after" state and `df -i` for the new filesystem, and explain in two sentences why the inode figure looks so different from an ext4 filesystem of the same size.

**Acceptance criteria:** the plan exists before the execution log; the fstab line uses `UUID=` and `nofail` and `findmnt --verify` reports no errors; the detached-disk boot reaches a login prompt and SSH works; rollback steps are concrete commands; all outputs are real, from rocky1.

Hints (open only after a real attempt): [`../exercises/L14_hints.md`](../exercises/L14_hints.md) · Reference solution (open last): [`../exercises/L14_solution.md`](../exercises/L14_solution.md)

## 13. Lesson summary

- New storage passes through four layers: **block device, partition (in a partition table), filesystem, mount point**; `lsblk`, `blkid` and `findmnt` show each.
- Device names (`sda`, `vda`, `nvme0n1p1`) depend on the controller and discovery order and can change; filesystem **UUIDs** do not.
- Use **GPT** for new disks; `fdisk`/`gdisk` interactively, `parted -s` in scripts; check the device before every destructive command.
- **ext4** (Ubuntu default) grows online and shrinks offline; **XFS** (Rocky default) grows online and **cannot shrink**.
- Persist mounts in **/etc/fstab by UUID with `nofail`**, then test with `findmnt --verify`, `systemctl daemon-reload` and `mount -a` before rebooting.
- `df -h` and `df -i` show space and inodes per filesystem; `du -sh` and `ncdu` show what uses the space; ext4 reserves 5% for root.

## 14. Further learning

Optional. This lesson is complete without these.

- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "Partitioning", "fstab" and "File systems" pages are thorough, mostly distribution-neutral references.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the RHEL 9 storage guides cover XFS, partitioning and persistent mounts exactly as they apply to Rocky Linux 9.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): storage how-tos for Ubuntu Server, including the installer's default layout.
