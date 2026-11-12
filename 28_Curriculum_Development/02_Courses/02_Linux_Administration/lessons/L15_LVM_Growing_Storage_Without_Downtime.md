---
id: C02-L15
course: C02
module: C02-M5
title: LVM - growing storage without downtime
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C02-L14]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 LTS (ubu1) with lvm2 2.03.16", "Rocky Linux 9 (rocky1) with lvm2", "e2fsprogs 1.47 (resize2fs), xfsprogs 6.6 (xfs_growfs)", "growpart (cloud-guest-utils on Ubuntu, cloud-utils-growpart on Rocky)", "Two extra 5 GB virtual disks"]
diagrams: [C02-D11]
labs: [C02-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# LVM - growing storage without downtime

## 1. Lesson introduction

Friday, 16:30. An alert says `/var/log/brewbase` on ubu1 is 95% full and growing about 1% an hour. The filesystem sits on a partition of a 5 GB disk, exactly as you built in C02-L14. What now? A partition cannot easily grow past the end of its disk. You could add a bigger disk, create a new filesystem, stop the application, copy the logs across, change fstab and start everything again: an outage, a risky copy and a late evening.

With the **Logical Volume Manager (LVM)** the same situation takes two commands and no downtime: `vgextend` adds a new disk to a pool of storage, and `lvextend -r` makes the volume and its filesystem bigger while the application keeps writing. LVM puts a flexible layer between disks and filesystems, so that filesystems are no longer tied to the size and number of physical disks.

You already use LVM: the Ubuntu Server installer put ubu1's root filesystem on a logical volume, and Rocky Linux 9's installer did the same. In this lesson you learn the three LVM layers, build a volume group of your own, grow it online twice, and claim the space the Ubuntu installer deliberately left unused. Growing storage live is also skill validation C02-SV3.

## 2. Prerequisites

- You can identify disks with `lsblk`, create ext4 and XFS filesystems, and mount by fstab with `nofail` (C02-L14).
- You know that ext4 can grow online and XFS cannot shrink (C02-L14).
- You can add a virtual disk to a VM in your hypervisor (C02-L14 section 4.7).

**Self-check:**

1. Why does `/dev/sdb1` usually not grow when you make `/dev/sdb` bigger?
2. Which command grows a mounted ext4 filesystem? A mounted XFS one?
3. What does `nofail` do in fstab?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** physical volumes, volume groups, logical volumes and physical extents, and why they decouple filesystems from disks.
2. **Inspect** an LVM setup with `pvs`, `vgs`, `lvs` and `pvdisplay`.
3. **Create** a volume group and a logical volume (`pvcreate`, `vgcreate`, `lvcreate -L` / `-l 100%FREE`) and put a filesystem on it.
4. **Grow** a logical volume and its filesystem online with `lvextend -r`, from free extents and after `vgextend` with a new disk, and explain `resize2fs` versus `xfs_growfs`.
5. **Claim** the unused space in Ubuntu Server's default `ubuntu-vg`, and grow a disk, its partition (`growpart`) and its PV (`pvresize`).
6. **Explain** what LVM snapshots and RAID are for and where they are taught in depth.

## 4. Conceptual explanation

### 4.1 The problem LVM solves

Without LVM, the chain is rigid: **disk → partition → filesystem**. A filesystem can only be as big as its partition; a partition can only be as big as the free space after it on one disk. Growing means moving partitions, or adding a disk and splitting data across two filesystems.

LVM inserts a pool in the middle: **disks → pool → volumes → filesystems**. Disks pour their space into the pool; volumes take what they need from the pool, from any disk; and volumes can take more later, while mounted. LVM is part of the Linux kernel's **device mapper**, which builds virtual block devices out of pieces of real ones, plus the `lvm2` user-space tools.

### 4.2 The three layers and the extent

| Layer | Abbreviation | What it is | Created with | Shown with |
|---|---|---|---|---|
| **Physical volume** | PV | A disk or partition that LVM has initialised (a small label and metadata area at the start) | `pvcreate` | `pvs`, `pvdisplay` |
| **Volume group** | VG | A named pool made of one or more PVs | `vgcreate`, grown with `vgextend` | `vgs`, `vgdisplay` |
| **Logical volume** | LV | A block device carved out of a VG; you put a filesystem (or swap) on it | `lvcreate`, grown with `lvextend` | `lvs`, `lvdisplay` |

Inside a VG, space is managed in fixed-size chunks called **physical extents (PEs)**, 4 MiB by default. A PV is a row of extents; an LV is a list of extents, which need not be next to each other and can come from different PVs. That is the whole trick: growing an LV just means appending free extents to its list.

Worked numbers (checked with Python): a 5 GiB disk is 5,120 MiB. LVM reserves the first 1 MiB for its label and metadata, leaving 5,119 MiB, which holds **1,279** whole 4 MiB extents (5,116 MiB). `pvs` reports that as `<5.00g`: the `<` means "slightly less than".

### 4.3 Device names for logical volumes

An LV in VG `vg_data` named `lv_logs` appears in two equivalent ways:

- `/dev/vg_data/lv_logs` (a symlink LVM creates), and
- `/dev/mapper/vg_data-lv_logs` (the device-mapper name: `VG-LV`).

Hyphens inside names are doubled in the mapper name so the separator stays unambiguous: Ubuntu's `ubuntu-vg`/`ubuntu-lv` becomes `/dev/mapper/ubuntu--vg-ubuntu--lv`, which is what `df` shows for ubu1's root.

Unlike `/dev/sdb1`, these names are **stable**: they come from names you chose, not from discovery order. That is why fstab entries for LVs commonly use the mapper path instead of a UUID; both are correct.

### 4.4 Growing: three ways to get more extents

An LV can only grow into **free extents in its own VG**. There are three ways to have free extents:

1. **They are already there.** You created the LV smaller than the VG (good practice), or the installer did.
2. **Add a disk:** `pvcreate /dev/sdd` then `vgextend vg_data /dev/sdd`. The VG now has more extents.
3. **Grow an existing disk:** enlarge the virtual disk in the hypervisor (or the cloud volume), grow the partition that holds the PV with **`growpart`**, then tell LVM with **`pvresize`**.

Then grow the LV **and its filesystem**:

```bash
sudo lvextend -r -L +2G vg_data/lv_logs        # add 2 GiB
sudo lvextend -r -l +100%FREE vg_data/lv_logs  # add every free extent in the VG
```

- `-L` takes a size (`-L 8G` absolute, `-L +2G` relative); `-l` takes extents or percentages (`-l +100%FREE`, `-l 60%VG`).
- `-r` (`--resizefs`) grows the filesystem in the same step, using the right tool for its type: `resize2fs` for ext4, `xfs_growfs` for XFS. Without `-r` the LV is bigger but the filesystem is not, and `df` shows no change: the most common LVM surprise. You can fix that afterwards with `sudo resize2fs /dev/vg_data/lv_logs` or `sudo xfs_growfs /var/log/brewbase` (XFS takes the **mount point**).

Both ext4 and XFS grow **while mounted and in use**: no unmount, no service stop. That is the "without downtime" in this lesson's title.

### 4.5 Shrinking is different

Shrinking is the dangerous direction. XFS cannot shrink at all. ext4 can, but only unmounted, and the filesystem must shrink **before** the LV (`lvreduce -r` does both in the right order). Shrink the LV first and you cut off the end of a filesystem. In practice: allocate modestly, keep free extents in the VG, and grow when needed.

### 4.6 Ubuntu's default layout leaves free space on purpose

The Ubuntu Server installer's guided LVM layout creates `ubuntu-vg` on the main partition, but sizes `ubuntu-lv` (root) to only part of it. For volume groups between about 20 GB and 200 GB it uses roughly **half**; ubu1's 25 GB disk gives a VG of about 23 GB with a root LV of about 11.5 GB. The reasoning, as described by Ubuntu developers in its bug tracker: free extents make it possible to add volumes or snapshots later, and growing is easy while shrinking is not. Many people never notice and run out of space with 11 GB unused. Claiming it is one command:

```bash
sudo lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv
```

Whether you should claim all of it depends on your plan; on a lab VM with one root filesystem, yes. Rocky Linux 9's installer allocates the whole VG (`rl`) to its volumes (`rl-root`, `rl-swap` and sometimes `rl-home`), so there is usually nothing to claim there.

### 4.7 Snapshots and RAID, in outline

- **LVM snapshots.** `lvcreate -s -L 1G -n lv_logs_snap vg_data/lv_logs` creates a point-in-time view of an LV, using **copy-on-write**: before a block of the original changes, its old content is copied into the snapshot's space. A snapshot is useful for a consistent backup of a busy volume or a quick rollback before an upgrade. It is **not a backup**: it lives in the same VG on the same disks, it fills up and becomes invalid if more changes happen than its size allows, and it slows writes while it exists. Remove it when done (`lvremove`).
- **RAID.** LVM can mirror or stripe LVs (`lvcreate --type raid1 ...`), and Linux also has `mdadm` software RAID beneath LVM. RAID protects against a **disk failure**, not against deletion or corruption, and is also not a backup.

Both topics belong to infrastructure engineering: C24-L07 (storage fundamentals and RAID) and C24-L08 (volume management on Linux and Windows) teach them in depth, along with backup engineering.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Physical volume (PV) | A disk or partition initialised for LVM | A partition (a PV can be one) |
| Volume group (VG) | A pool of extents from one or more PVs | A RAID array |
| Logical volume (LV) | A virtual block device taken from a VG | A filesystem (it holds one) |
| Physical extent (PE) | The unit of allocation in a VG, 4 MiB by default | A filesystem block (usually 4 KiB) |
| `lvextend -r` | Grow an LV and its filesystem together | `lvextend` alone (filesystem unchanged) |
| `resize2fs` / `xfs_growfs` | The ext4 / XFS grow tools (`xfs_growfs` takes the mount point) | `fsck` |
| `growpart` | Grows a partition to fill the space after it | `pvresize` (tells LVM the PV grew) |
| Snapshot | Copy-on-write point-in-time view of an LV | A backup |
| Device mapper | Kernel feature that builds virtual block devices; LVM uses it | Multipath (another user of it) |

## 5. Architecture and working principles

```mermaid
%% C02-D11 LVM layers from disks to filesystems
flowchart BT
    subgraph DISKS["Block devices"]
        SDC["/dev/sdc (5 GB)"]
        SDD["/dev/sdd (5 GB, added later)"]
    end
    subgraph PVS["Physical volumes (pvs)"]
        PV1["PV /dev/sdc<br/>1279 extents x 4 MiB"]
        PV2["PV /dev/sdd<br/>1279 extents x 4 MiB"]
    end
    subgraph VG["Volume group vg_data (vgs): one pool of extents"]
        USED["allocated extents"]
        FREE["free extents"]
    end
    subgraph LVS["Logical volumes (lvs)"]
        LV["lv_logs<br/>/dev/vg_data/lv_logs"]
    end
    FS["ext4 filesystem<br/>mounted at /var/log/brewbase"]
    SDC -- pvcreate --> PV1
    SDD -- "pvcreate + vgextend" --> PV2
    PV1 --> USED
    PV2 --> USED
    PV1 --> FREE
    PV2 --> FREE
    USED --> LV
    FREE -. "lvextend -r takes free extents" .-> LV
    LV -- "mkfs.ext4, mount" --> FS
```

*Figure C02-D11: the LVM layers between disks and the filesystem that this lesson and its lab build.*

1. `pvcreate` turns each disk into a physical volume, a row of 4 MiB extents (1,279 on a 5 GiB disk).
2. `vgcreate` pools the extents of `/dev/sdc` into `vg_data`; later `vgextend` adds those of `/dev/sdd` to the same pool.
3. `lvcreate` builds `lv_logs` from some of the pool's extents; the rest stay free.
4. A filesystem on the LV is mounted at `/var/log/brewbase`; applications see only that directory.
5. `lvextend -r` appends free extents (from either disk) to the LV and grows the filesystem, while it stays mounted.

*Alt text: Two disks, sdc and sdd, each become an LVM physical volume divided into 4 MiB extents. Both physical volumes are pooled in the volume group vg_data. The logical volume lv_logs is built from extents taken from either disk, holds an ext4 filesystem and is mounted at /var/log/brewbase; unallocated extents in the group are free space that lvextend can add to the volume while it stays mounted.*

**Working principles:**

- **LVM metadata describes the mapping** (which extents of which PV make up which LV). It is stored on every PV of the VG, and a copy of each change is kept in `/etc/lvm/backup` and `/etc/lvm/archive`.
- **An LV spanning two disks fails if either disk fails.** Pooling adds capacity, not redundancy; that is RAID's job (C24).
- **The filesystem does not know about LVM.** It sees a block device that got bigger; growing it is a separate step, which `-r` performs for you.
- **Free extents are a strategy.** Keeping some unallocated space in a VG lets you grow any volume quickly and leaves room for snapshots.

## 6. Real-world engineering examples

**The Friday log volume.** A payments team's application server logs to a dedicated LV. One afternoon a noisy dependency makes the logs grow ten times faster than usual and an alert fires at 90%. Because the team keeps 30% of the VG unallocated, the on-call engineer runs one `lvextend -r -L +20G`, the alert clears in seconds, and the root cause (the noisy dependency, plus missing log rotation) is handled on Monday without time pressure. The incident note's prevention item is a rotation policy (C02-L12), not more disk.

**The cloud volume that grew but did not.** An engineer increases a cloud VM's disk from 50 GB to 100 GB in the provider's console and is surprised that `df` still shows 50 GB. Each layer had to be told: `growpart` for the partition, `pvresize` for LVM and `lvextend -r` for the LV and filesystem. Cloud images often do the first steps automatically at boot through cloud-init's growpart module, which is why it sometimes "just works" for the root disk and not for data disks.

**The snapshot that filled up.** A team takes an LVM snapshot of a database volume before a major upgrade, sized at 5 GB, and forgets it. Over the next week the database changes more than 5 GB of blocks, the snapshot becomes invalid, and writes slowed down all week because of copy-on-write. The lessons: snapshots are short-lived tools, monitor their usage (`lvs` shows `Data%`), and real backups go elsewhere (C24).

## 7. Technical demonstration

The demonstration runs on **ubu1 (Ubuntu Server 24.04)** with two new 5 GB disks attached as `/dev/sdc` and `/dev/sdd` (`/dev/sdb` is the data disk from C02-LAB14). Without spare disks, follow along in the lab's rehearsal mode (two 1 GiB loop devices).

> **About the outputs:** extent counts and sizes were calculated and checked with Python. Output layouts follow lvm2 2.03.16 and e2fsprogs 1.47 on Ubuntu 24.04 but have not been captured from a VM by the authors. Rocky Linux 9 ships a newer lvm2 whose `lvextend -r` messages are worded differently ("File system ext4 found on ...") with the same result.

### 7.1 Look at the existing LVM setup

```bash
# Ubuntu 24.04 (ubu1)
sudo pvs
sudo vgs
sudo lvs
```

```text
  PV         VG        Fmt  Attr PSize   PFree
  /dev/sda3  ubuntu-vg lvm2 a--  <23.00g <11.50g
  VG        #PV #LV #SN Attr   VSize   VFree
  ubuntu-vg   1   1   0 wz--n- <23.00g <11.50g
  LV        VG        Attr       LSize  Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert
  ubuntu-lv ubuntu-vg -wi-ao---- 11.50g
```

- `PFree`/`VFree` <11.50g: the space the installer left unallocated (section 4.6).
- `#PV #LV #SN`: number of physical volumes, logical volumes and snapshots in the VG.
- In the LV `Attr`, `w` is writeable, `i` inherited allocation policy, `a` active, `o` open (mounted). `pvdisplay /dev/sda3` and `lvdisplay` show the same in long form, including `PE Size 4.00 MiB` and extent counts.

### 7.2 Build vg_data and lv_logs

```bash
# Ubuntu 24.04 and Rocky 9
lsblk -f /dev/sdc /dev/sdd                     # both empty: no children, no FSTYPE
sudo pvcreate /dev/sdc
sudo vgcreate vg_data /dev/sdc
sudo lvcreate -n lv_logs -L 3G vg_data
sudo vgs vg_data; sudo lvs vg_data
```

```text
  Physical volume "/dev/sdc" successfully created.
  Volume group "vg_data" successfully created
  Logical volume "lv_logs" created.
  VG      #PV #LV #SN Attr   VSize  VFree
  vg_data   1   1   0 wz--n- <5.00g <2.00g
  LV      VG      Attr       LSize Pool Origin Data%  Meta%  Move Log Cpy%Sync Convert
  lv_logs vg_data -wi-a----- 3.00g
```

3 GiB is 768 extents; 1,279 - 768 = 511 extents (2,044 MiB, shown as `<2.00g`) stay free. We used the whole disk as a PV without partitioning it; both styles are common (a partition of type "Linux LVM" works too). `-l 60%VG` instead of `-L 3G` would size by percentage, as the lab does.

Filesystem, mount and fstab:

```bash
# Ubuntu 24.04 and Rocky 9
sudo mkfs.ext4 -q -L brewbase-logs /dev/vg_data/lv_logs
sudo mkdir -p /var/log/brewbase                 # if it holds files already, copy them in after mounting
sudo mount /dev/vg_data/lv_logs /var/log/brewbase
echo '/dev/mapper/vg_data-lv_logs /var/log/brewbase ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab
sudo findmnt --verify && sudo systemctl daemon-reload
df -h /var/log/brewbase
```

```text
Filesystem                   Size  Used Avail Use% Mounted on
/dev/mapper/vg_data-lv_logs  2.9G   24K  2.8G   1% /var/log/brewbase
```

### 7.3 The volume is nearly full

The lab provides a writer (one log line every 0.2 seconds, errors recorded outside the volume) and a fill script. Start the writer as a temporary systemd unit, then fill:

```bash
# Ubuntu 24.04 and Rocky 9, from the LAB15 folder
sudo systemd-run --unit=lab15-writer /usr/bin/bash "$PWD/files/writer.sh" /var/log/brewbase
sudo bash files/fill.sh /var/log/brewbase 95
```

```text
Running as unit: lab15-writer.service; invocation ID: ...
Filesystem                   Size  Used Avail Use% Mounted on
/dev/mapper/vg_data-lv_logs  2.9G  2.7G  141M  95% /var/log/brewbase
```

`fill.sh` reads `df -B1` (bytes) and computes how much to add so that used / (used + available) reaches 95%, then reserves it instantly with `fallocate`. The writer keeps appending; its error file stays empty.

### 7.4 Grow online, first from free extents

```bash
# Ubuntu 24.04 and Rocky 9
sudo lvextend -r -l +100%FREE vg_data/lv_logs
df -h /var/log/brewbase
```

```text
  Size of logical volume vg_data/lv_logs changed from 3.00 GiB (768 extents) to <5.00 GiB (1279 extents).
  Logical volume vg_data/lv_logs successfully resized.
resize2fs 1.47.0 (5-Feb-2023)
Filesystem at /dev/mapper/vg_data-lv_logs is mounted on /var/log/brewbase; on-line resizing required
old_desc_blocks = 1, new_desc_blocks = 1
The filesystem on /dev/mapper/vg_data-lv_logs is now 1309696 (4k) blocks long.

Filesystem                   Size  Used Avail Use% Mounted on
/dev/mapper/vg_data-lv_logs  4.9G  2.7G  2.1G  57% /var/log/brewbase
```

- LVM changed the LV size first; then `-r` ran `resize2fs` on the **mounted** filesystem ("on-line resizing"). 1,279 extents x 4 MiB = 5,116 MiB = 1,309,696 blocks of 4 KiB.
- Usage fell from 95% to about 57% with no unmount; the writer never noticed. (The `df` figures here are estimates from the ext4 layout; yours will be close.)
- For XFS the same command runs `xfs_growfs` instead.

### 7.5 Add the second disk and grow again

```bash
# Ubuntu 24.04 and Rocky 9
sudo pvcreate /dev/sdd
sudo vgextend vg_data /dev/sdd
sudo vgs vg_data
sudo lvextend -r -l +100%FREE vg_data/lv_logs
sudo pvs; df -h /var/log/brewbase
```

```text
  Physical volume "/dev/sdd" successfully created.
  Volume group "vg_data" successfully extended
  VG      #PV #LV #SN Attr   VSize VFree
  vg_data   2   1   0 wz--n- 9.99g <5.00g
  Size of logical volume vg_data/lv_logs changed from <5.00 GiB (1279 extents) to 9.99 GiB (2558 extents).
  ...
  PV         VG        Fmt  Attr PSize   PFree
  /dev/sda3  ubuntu-vg lvm2 a--  <23.00g <11.50g
  /dev/sdc   vg_data   lvm2 a--   <5.00g      0
  /dev/sdd   vg_data   lvm2 a--   <5.00g      0
Filesystem                   Size  Used Avail Use% Mounted on
/dev/mapper/vg_data-lv_logs  9.8G  2.7G  6.7G  29% /var/log/brewbase
```

The LV now spans two disks: its first 1,279 extents are on `sdc`, the next 1,279 on `sdd`. `sudo lvs -o +devices vg_data` shows that mapping. Check the writer:

```bash
systemctl is-active lab15-writer; tail -n 1 /var/log/brewbase/writer.log; cat /var/tmp/c02-lab15-writer.err
```

```text
active
2026-11-12T16:52:10.412873551 order-log line 3127 xxxxxxxx...
```

The error file is empty: no write failed during either resize.

### 7.6 Claim the free space in ubuntu-vg

```bash
# Ubuntu 24.04 (ubu1)
df -h /
sudo lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv
df -h /
```

```text
Filesystem                         Size  Used Avail Use% Mounted on
/dev/mapper/ubuntu--vg-ubuntu--lv   12G  4.6G  6.1G  43% /
  Size of logical volume ubuntu-vg/ubuntu-lv changed from 11.50 GiB (2944 extents) to <23.00 GiB (5887 extents).
  ...
/dev/mapper/ubuntu--vg-ubuntu--lv   23G  4.6G   17G  22% /
```

The root filesystem grew while the system ran on it. (Your extent counts depend on your disk size.)

### 7.7 When the disk itself grows: growpart and pvresize

On cloud VMs you more often enlarge an existing disk than add one. Suppose ubu1's 25 GB disk is enlarged to 35 GB in the hypervisor (VirtualBox: Virtual Media Manager; Hyper-V: Edit Disk > Expand; with the VM off for most hypervisors). After booting:

```bash
# Ubuntu 24.04 (Rocky: sudo dnf install -y cloud-utils-growpart)
lsblk /dev/sda                       # sda is 35G, sda3 still 23G
sudo growpart /dev/sda 3             # grow partition 3 into the free space after it (note the space)
sudo pvresize /dev/sda3              # tell LVM the PV is bigger
sudo vgs ubuntu-vg                   # VFree grows by ~10 GiB
sudo lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv
```

```text
CHANGED: partition=3 start=4198400 old: size=48228352 end=52426751 new: size=69201887 end=73400286
  Physical volume "/dev/sda3" changed
  1 physical volume(s) resized or updated / 0 physical volume(s) not resized
```

`growpart` is in package `cloud-guest-utils` on Ubuntu (installed on server images) and `cloud-utils-growpart` on Rocky. It only grows the **last** partition into free space directly after it.

### 7.8 A snapshot, in outline

```bash
# Ubuntu 24.04 and Rocky 9 (needs free extents in vg_data; add a disk or leave space first)
sudo lvcreate -s -L 500M -n lv_logs_snap vg_data/lv_logs
sudo lvs vg_data                     # Origin column shows lv_logs; Data% shows how full the snapshot is
sudo lvremove -y vg_data/lv_logs_snap
```

In this lab all extents are allocated, so `lvcreate -s` fails with `Volume group "vg_data" has insufficient free space`: another reason to keep some free extents. C24-L08 covers snapshots, thin provisioning and their backup uses properly.

## 8. Hands-on lab

The full lab is in [`../labs/LAB15_The_Log_Volume_Is_Nearly_Full/README.md`](../labs/LAB15_The_Log_Volume_Is_Nearly_Full/README.md). Summary:

- **Objective:** create `vg_data` from a new disk with `lv_logs` mounted at `/var/log/brewbase`, fill it to 95% with the provided generator, then grow it online twice (free extents, then a second disk with `vgextend`) while a writer keeps running; finally claim the free space in `ubuntu-vg`.
- **Environment and cost:** ubu1 with two extra 5 GB virtual disks; free; about 45 minutes. Rehearsal mode uses two 1 GiB loop devices (what CI runs; the `ubuntu-vg` step is skipped where there is no `ubuntu-vg`).
- **Validation:** `check.sh` confirms both PVs in `vg_data`, no free extents left, `lv_logs` the size of the whole VG with a filesystem that grew with it, usage below 80%, an fstab entry with `nofail`, the writer still running with no recorded write errors and a fresh last line, and (on ubu1) no unused extents in `ubuntu-vg`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `lvextend` succeeded but `df` shows the old size | Forgot `-r`, so the filesystem was not grown | `sudo resize2fs /dev/VG/LV` (ext4) or `sudo xfs_growfs MOUNTPOINT` (XFS) |
| `Insufficient free space: N extents needed, but only M available` | Not enough free extents in the VG | `vgs` to see VFree; add a disk (`vgextend`) or grow the PV |
| `Device /dev/sdd excluded by a filter` or `Can't open /dev/sdd exclusively` | The device has a signature, partitions, or is in use | `lsblk -f`; if it is truly unused, `sudo wipefs -a /dev/sdd` |
| VirtualBox disk enlarged but `pvs` unchanged | Partition and PV not told | `growpart DISK N`, then `pvresize PARTITION` |
| `lvcreate` asks `WARNING: ext4 signature detected ... Wipe it? [y/n]` | Old filesystem remains in that area of the disk | Answer after checking; scripts use `-y` or `--wipesignatures y` |
| Mount missing after reboot | fstab line forgotten or wrong mapper name | `ls /dev/mapper/`; fix fstab, `findmnt --verify` |
| LV unusable after one disk failed | An LV spanning disks fails with any of them | Restore from backup; use RAID for redundancy (C24) |
| Tried to shrink XFS | XFS cannot shrink | Create a smaller LV, copy the data, swap mounts |

**Dangerous commands to respect:** `lvreduce` without `-r` (cuts the filesystem), `vgremove`/`lvremove` (destroys data; they ask for confirmation unless `-y`), `pvcreate` on the wrong device. As with partitions, inspect (`lsblk -f`, `pvs`) immediately before every change.

## 10. Best practices

- **Allocate modestly and grow on demand.** Leave free extents in each VG (for example 20-30%) so any volume can grow in seconds and snapshots are possible.
- **Separate volumes for data, logs and the OS**, so a log flood cannot fill the root filesystem; name VGs and LVs by purpose (`vg_data`, `lv_logs`).
- **Always grow with `-r`**, and monitor usage so growth is planned, not an emergency; growth without a root-cause look (rotation, retention) only delays the next alert.
- **Record the layout** (`pvs`, `vgs`, `lvs -o +devices`) in your lab inventory or runbook; LVM keeps metadata backups in `/etc/lvm/backup`.
- **Do not confuse pooling with protection:** spanning disks increases the blast radius of a disk failure. Use RAID for redundancy and real backups for recovery (C24).
- On cloud VMs, grow the provider's disk, then `growpart`, `pvresize`, `lvextend -r`, in that order.

## 11. Knowledge check

1. **(Multiple choice)** Which command adds a new disk's space to an existing volume group?
   a) `lvextend` b) `vgextend` c) `pvresize` d) `resize2fs`
2. **(Multiple choice)** After `sudo lvextend -L +5G vg_data/lv_logs` (no `-r`), `df -h` shows no change. Why?
   a) LVM needs a reboot b) The filesystem was not grown c) The VG has no free extents d) `df` caches sizes
3. **(Conceptual)** Explain physical volumes, volume groups, logical volumes and extents, and how they let a filesystem become larger than any one disk.
4. **(Calculation)** A VG is made of two 5 GiB disks used whole as PVs (1,279 extents each, 4 MiB extents). How many extents does `lvcreate -l 100%FREE` give an LV, and how many MiB is that?
5. **(Command output)** `vgs` shows `ubuntu-vg 1 1 0 wz--n- <48.00g <24.00g`. What does this tell you about the server, and what single command would you run to give root all of it?
6. **(Practical)** A cloud VM's root disk was enlarged from 30 GB to 50 GB. The root filesystem is ext4 on `ubuntu-vg/ubuntu-lv`, whose PV is `/dev/sda3`. List the commands, in order, to make the extra space usable without a reboot.
7. **(Scenario)** A colleague wants to take an LVM snapshot of the database volume "as our backup" and keep it for a month. Give three reasons this is a bad plan and what to do instead.
8. **(Scenario)** You need to make an XFS logical volume smaller to free space for another volume. What are your options?

Answers with explanations: [`../exercises/L15_answers.md`](../exercises/L15_answers.md)

## 12. Practical assignment

**Grow storage live on rocky1 (rehearsal for C02-SV3).**

On rocky1, where the filesystem is XFS and the default VG is `rl`:

1. Attach two new 5 GB disks. Create `vg_app` on the first, and an **XFS** LV `lv_uploads` of 2 GiB mounted at `/srv/uploads` with an fstab entry using the mapper path and `nofail`.
2. Start a writer (the lab's `writer.sh` works) and fill the volume to 90% with `fill.sh`.
3. Grow `lv_uploads` by 1 GiB with `-L +1G`, then add the second disk and grow it to use 100% of the VG. Record `lvs -o +devices` after each step.
4. Show the writer's error file is empty and its last line is recent.
5. Answer in writing: which tool did `-r` call on XFS, what argument does that tool take, and why could you not shrink `lv_uploads` back to 2 GiB?
6. Clean up: stop the writer, unmount, remove the fstab line, `lvremove`, `vgremove`, `pvremove`, and show `lsblk -f` with the disks empty.

**Acceptance criteria:** all outputs are real and from rocky1; the writer has zero errors across both grows; `df -h` after each grow shows the new size; the fstab entry passes `findmnt --verify`; the written answers are correct; cleanup leaves no LVM signatures on the two disks.

Hints (open only after a real attempt): [`../exercises/L15_hints.md`](../exercises/L15_hints.md) · Reference solution (open last): [`../exercises/L15_solution.md`](../exercises/L15_solution.md)

## 13. Lesson summary

- LVM pools disks into **volume groups** of 4 MiB **extents** (from **physical volumes**) and hands out **logical volumes**, so filesystems are no longer tied to one disk's size.
- `pvs`, `vgs`, `lvs` (and the `display` variants) show the layout; `pvcreate`, `vgcreate`, `lvcreate -L/-l` build it.
- Grow with **`lvextend -r`**: it grows the LV and then the filesystem (`resize2fs` for ext4, `xfs_growfs` for XFS) while mounted.
- More extents come from free space already in the VG, from **`vgextend`** with a new disk, or from a bigger disk via **`growpart`** and **`pvresize`**.
- Ubuntu Server's installer leaves roughly half of `ubuntu-vg` free; `lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv` claims it.
- Shrinking is risky (XFS cannot shrink at all); snapshots are short-lived copy-on-write views and RAID protects against disk failure, but neither is a backup (C24-L07, C24-L08).

## 14. Further learning

Optional. This lesson is complete without these.

- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Configuring and managing logical volumes" for RHEL 9 covers LVM in depth, including RAID, thin provisioning and snapshots, and applies directly to Rocky Linux 9.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "LVM" page is a compact, distribution-neutral reference with many worked examples.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): storage and LVM how-tos for Ubuntu Server.
