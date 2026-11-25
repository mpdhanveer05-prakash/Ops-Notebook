---
id: C24-L08
title: "Volume management on Linux and Windows"
course: C24
module: C24-M3
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A full disk at 2am is a production incident. This lesson covers extending volumes and migrating disks without stopping services — LVM on Linux (thin pools, online extension, pvmove) and Storage Spaces on Windows Server — and choosing between file systems based on workload requirements.

## 2. Prerequisites

- C24-L07: Storage fundamentals and RAID
- C02-L15: LVM and filesystem management (refresher)
- C03-L06: Windows Server storage management

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Extend, migrate and snapshot volumes online with LVM, including thin pools and pvmove
2. Build Storage Spaces pools with mirror and parity resiliency and extend virtual disks on Windows Server
3. Choose a file system (XFS, ext4, NTFS, ReFS) for a workload and justify the choice
4. Recover a service from a full volume without downtime

## 4. Conceptual explanation

### LVM concepts refresher

LVM (Logical Volume Manager) adds an abstraction layer between physical disks and file systems:
- **PV** (Physical Volume): a disk or partition (`/dev/sdb`, `/dev/sdc`)
- **VG** (Volume Group): one or more PVs pooled together (`vg-data`)
- **LV** (Logical Volume): a slice of a VG exposed as a block device (`/dev/vg-data/lv-postgres`)

LVM allows online extension, snapshot and migration of storage without unmounting file systems (for most operations).

### Extending a logical volume online

```bash
# Scenario: /dev/vg-data/lv-postgres is full; a new disk /dev/sdd is available

# Step 1: Create a PV on the new disk
pvcreate /dev/sdd

# Step 2: Add the new PV to the existing VG
vgextend vg-data /dev/sdd

# Step 3: Extend the LV (using all free space)
lvextend -l +100%FREE /dev/vg-data/lv-postgres

# Step 4: Extend the filesystem (online, no unmount needed)
xfs_growfs /mnt/postgres        # XFS: online, in place
# OR:
resize2fs /dev/vg-data/lv-postgres  # ext4: online if mounted

# Verify
df -h /mnt/postgres
lvdisplay /dev/vg-data/lv-postgres
```

**XFS cannot be shrunk** (only grown). ext4 can be shrunk but requires unmounting. Plan LV sizes conservatively and grow as needed.

### pvmove: migrating data off a disk online

`pvmove` moves LV extents from one PV to another while the LV stays online. Use this to evacuate a failing disk or move to faster storage.

```bash
# Move all extents off /dev/sdb to other PVs in the VG
pvmove /dev/sdb

# Monitor progress (pvmove runs in the background)
watch -n 2 pvs

# Or move a specific LV
pvmove --name /dev/vg-data/lv-postgres /dev/sdb

# After pvmove completes, remove the PV from the VG
vgreduce vg-data /dev/sdb
pvremove /dev/sdb
# Now the disk can be physically replaced
```

**pvmove is online:** services continue reading and writing the LV; no downtime. The move can be interrupted (power failure during pvmove) and resumed with `pvmove --abort` to roll back or `pvmove` again to resume.

### LVM thin pools

A thin pool is an LVM pool from which many thin volumes can be allocated. Each thin volume has a virtual size; actual disk space is allocated only as data is written (overcommit). This is how VM image stores work at scale.

```bash
# Create a thin pool (20 GB pool in vg-data)
lvcreate -L 20G --thinpool tp-vms vg-data

# Create thin volumes in the pool
lvcreate -V 10G --thin vg-data/tp-vms --name vm1-disk
lvcreate -V 10G --thin vg-data/tp-vms --name vm2-disk
# Total virtual allocation: 20 GB; actual pool: 20 GB (no overcommit yet)

# Monitor pool usage
lvs -a vg-data
# LV       Pool        Type   Data%
# vm1-disk tp-vms      thin   12.50
# vm2-disk tp-vms      thin   8.00
# tp-vms            thin-pool  10.25

# Alert threshold: pool > 80% full
# (configure with lvm.conf activation/thin_pool_autoextend_threshold)
```

**Thin pool overcommit risk:** If total writes exceed pool capacity, the pool runs out of space and all thin volumes are suspended (I/O errors). Set `thin_pool_autoextend_threshold = 70` in `/etc/lvm/lvm.conf` to automatically extend the pool.

### LVM snapshots

LVM snapshots copy-on-write: only changed blocks are saved. Useful for pre-maintenance backups.

```bash
# Create a snapshot of lv-postgres (snapshot size = maximum changed data before delete)
lvcreate -L 2G --snapshot --name lv-postgres-snap /dev/vg-data/lv-postgres

# Mount the snapshot for backup
mount -o ro /dev/vg-data/lv-postgres-snap /mnt/snap-backup
rsync -a /mnt/snap-backup/ /backup/postgres-$(date +%Y%m%d)/
umount /mnt/snap-backup

# Delete snapshot when done
lvremove /dev/vg-data/lv-postgres-snap
```

**Snapshot size:** If the snapshot fills up (more data changed than the snapshot LV can hold), the snapshot is invalidated. Size the snapshot at 20–30% of the original LV for short-duration backups.

### File system comparison

| File system | OS | Grows online | Shrinks online | Max file size | Use case |
|---|---|---|---|---|---|
| **XFS** | Linux | Yes (`xfs_growfs`) | No | 8 EiB | Large files, databases, high-concurrency workloads |
| **ext4** | Linux | Yes (`resize2fs`) | Yes (unmounted) | 16 TiB | General purpose, well-understood, widest tool support |
| **NTFS** | Windows | Yes | Requires reboot | 16 EiB (theoretical) | Windows desktops and servers, general purpose |
| **ReFS** | Windows Server | Yes | No | 35 PiB | Integrity streams, large files, Storage Spaces + ReFS = auto-repair |

**ReFS advantage:** ReFS integrity streams maintain a checksum of all data. When Storage Spaces detects a bit-rot error on one mirror member, it uses the other member to silently repair it and writes a correct copy. This makes the combination of Storage Spaces + ReFS self-healing. ReFS has no fsck equivalent (not needed); NTFS requires `chkdsk`.

**ReFS limitation:** Cannot be used as a system volume (Windows must boot from NTFS). Cannot store VSS snapshots (uses Hyper-V production checkpoints instead, via RCT — Resilient Change Tracking).

### Storage Spaces on Windows Server

Storage Spaces is Windows Server's software-defined storage layer (conceptually similar to LVM + mdadm). It creates virtual disks from pools of physical disks.

**Key concepts:**
- **Pool**: a collection of physical disks (`New-StoragePool`)
- **Virtual disk**: a logical disk with a resiliency type (`New-VirtualDisk`)
  - `Mirror`: data mirrored across 2 (two-way) or 3 (three-way) disks
  - `Parity`: RAID 5-equivalent (single parity); RAID 6-equivalent with 3-way parity
  - `Simple`: RAID 0 (no protection; maximum performance/capacity)
- **Volume**: a file system on the virtual disk

```powershell
# Create a Storage Spaces pool from 3 unallocated disks
$disks = Get-PhysicalDisk -CanPool $true
New-StoragePool -FriendlyName "BrewbasePool" `
    -StorageSubSystemFriendlyName "Windows Storage*" `
    -PhysicalDisks $disks

# Create a two-way mirror virtual disk (RAID 1 equivalent)
New-VirtualDisk -StoragePoolFriendlyName "BrewbasePool" `
    -FriendlyName "DataVolume" `
    -ResiliencySettingName Mirror `
    -Size 100GB `
    -ProvisioningType Thin

# Format and mount
Initialize-Disk -FriendlyName "DataVolume" -PartitionStyle GPT
New-Partition -DiskFriendlyName "DataVolume" -AssignDriveLetter -UseMaximumSize
Format-Volume -FileSystem ReFS -DriveLetter D -NewFileSystemLabel "BrewbaseData"

# Extend a virtual disk
Resize-VirtualDisk -FriendlyName "DataVolume" -Size 200GB
Resize-Partition -DriveLetter D -Size (Get-PartitionSupportedSize -DriveLetter D).SizeMax
```

### Recovering from a full volume (zero downtime)

```bash
# Linux: volume full at 2am
# Step 1: Identify the full volume
df -h | grep -E "9[0-9]%|100%"

# Step 2: Check if it's an LVM volume
lsblk /dev/vg-data/lv-postgres

# Step 3: Can we extend it immediately?
vgdisplay vg-data | grep "Free PE"  # Is there free space in the VG?

# If yes: extend immediately (see above)
lvextend -l +50%FREE /dev/vg-data/lv-postgres
xfs_growfs /mnt/postgres

# If no free space in VG: buy time
# - Delete logs, temp files, old backups
find /mnt/postgres -name "*.log" -mtime +7 -delete
# - Move large files to another volume
mv /mnt/postgres/archive/ /mnt/archive/

# Step 4: Then procure/add a disk and do a proper pvmove
```

```powershell
# Windows: volume full at 2am
# Step 1: Identify full volume
Get-Volume | Where-Object { ($_.SizeRemaining / $_.Size) -lt 0.1 }

# Step 2: If Storage Spaces, extend the virtual disk
Resize-VirtualDisk -FriendlyName "DataVolume" -Size 300GB

# Step 3: Extend the partition
$partition = Get-Partition -DriveLetter D
$maxSize = (Get-PartitionSupportedSize -DriveLetter D).SizeMax
Resize-Partition -DriveLetter D -Size $maxSize

# If no Storage Spaces capacity: add a physical disk to the pool first
$newDisk = Get-PhysicalDisk -CanPool $true | Select-Object -First 1
Add-PhysicalDisk -StoragePoolFriendlyName "BrewbasePool" -PhysicalDisks $newDisk
```

## 5. Architecture and working principles

```mermaid
graph TD
    PV1["/dev/sdb\n(PV 1)"]
    PV2["/dev/sdc\n(PV 2)"]
    PV3["/dev/sdd\n(PV 3, new)"]
    VG["vg-data\n(Volume Group)"]
    LV1["lv-postgres\n(LV: 50 GB)"]
    LV2["lv-logs\n(LV: 10 GB)"]
    FS1["XFS\n(/mnt/postgres)"]
    FS2["ext4\n(/mnt/logs)"]

    PV1 & PV2 & PV3 --> VG
    VG --> LV1 & LV2
    LV1 --> FS1
    LV2 --> FS2

    style VG fill:#1565c0,color:#fff
    style FS1 fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The pvmove that saved the failing disk:** A storage server showed SMART pre-failure warnings on `/dev/sdb` (rapidly increasing reallocated sectors). The disk held 80% of the LVM volume group. Rather than wait for the disk to fail, the engineer ran `pvmove /dev/sdb` over a weekend. The move completed in 11 hours (online, no service impact). The disk was physically replaced. Post-incident: SMART monitoring alert for reallocated sectors > 0 added to all disks; pvmove used as the standard disk replacement procedure.

**The thin pool that ran out of space:** A team configured a 50 GB thin pool for 10 VMs with 20 GB virtual disks each (200 GB total virtual allocation). Initially, actual usage was 15 GB. Over 6 months, actual usage grew. No monitoring was configured. When the pool hit 100%, all 10 VMs simultaneously had I/O errors and their filesystems were corrupted. Data loss in 4 VMs. Post-incident: thin_pool_autoextend_threshold = 70 configured; Prometheus alert on `lvm_thin_pool_data_percent > 75`.

**The ReFS self-repair:** A Windows file server running Storage Spaces + ReFS detected a bit-rot error (a data block on one mirror member had changed without a write operation — a hardware fault). ReFS integrity streams found the checksum mismatch, read the correct data from the other mirror member, and rewrote the corrupted block — silently, with no data loss and no administrator intervention. The event log recorded the repair. Without ReFS integrity streams, the error would have been invisible until someone accessed the corrupted file.

## 7. Technical demonstration

```bash
# Full scenario: Brewbase database volume full; extend online

# Initial state: PostgreSQL running, /mnt/postgres at 98%
psql -c "SELECT pg_database_size('brewbase_orders');"
# pg_database_size: 48 GiB

# Identify LVM layout
lvdisplay /dev/vg-data/lv-postgres | grep -E "LV|Size"
vgdisplay vg-data | grep -E "Free|Size"
# Free PE / Size: 0 / 0 -> VG is full

# Add new disk (attached by hypervisor)
lsblk | grep disk  # find the new disk: sdd

pvcreate /dev/sdd
vgextend vg-data /dev/sdd

# Extend LV by 20 GB
lvextend -L +20G /dev/vg-data/lv-postgres

# Extend XFS filesystem (no unmount needed)
xfs_growfs /mnt/postgres

# Verify PostgreSQL is still healthy
psql -c "SELECT 1;"
df -h /mnt/postgres
# Size: 69G  Used: 48G  Avail: 21G  Use%: 70%
```

## 8. Hands-on lab

**Lab C24-LAB08: Grow the database volume without stopping Brewbase**

While a load script writes to PostgreSQL on an LVM volume, add a disk, extend the volume online and migrate data off an old disk with pvmove. On Windows Server, build a mirrored Storage Spaces pool and extend its volume.

**Success criteria:**
- PostgreSQL reports 0 write errors during the online LVM extension (monitored by the load script)
- pvmove completes successfully; old disk removed from VG
- Windows Storage Spaces mirror volume at correct capacity
- Both file systems report correct size with `df -h` / PowerShell

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Extending LV but not the filesystem | Volume extension succeeds; df shows old size; applications still fail with ENOSPC | After `lvextend`, always run `xfs_growfs <mount>` or `resize2fs <device>` |
| Thin pool overcommit without monitoring | All thin volumes suspended simultaneously on overcommit | Set `thin_pool_autoextend_threshold = 70` in lvm.conf; alert on pool > 75% |
| pvmove to a disk with insufficient free space | pvmove fails partway through, leaving LV in partially-moved state | Check `pvdisplay` free space on target PV before starting pvmove |
| Creating Storage Spaces on disks with existing partitions | `New-StoragePool` fails (disks not "can pool") | Reset disks: `Get-Disk | Where-Object CanPool -eq $false | Reset-PhysicalDisk` (caution: destroys data) |

## 10. Best practices

1. **Keep VGs at ≤ 80% full** — leave headroom for emergency extensions; alert at 75%.
2. **pvmove before disk failure, not after** — SMART warnings are the signal to run pvmove while the disk still works.
3. **Thin pools need monitoring** — a thin pool with no alerting will fill unexpectedly; configure autoextend + a Prometheus alert.
4. **ReFS + Storage Spaces for Windows file servers** — the combination provides self-healing block integrity with no fsck required.
5. **Test extensions on non-production first** — `xfs_growfs` and `resize2fs` are safe, but test on a copy before running on the production database volume.

## 11. Knowledge check

1. `pvmove /dev/sdb` while a PostgreSQL database is writing to an LV on `/dev/sdb` will:
   a) Corrupt the database due to concurrent writes during the move
   b) Migrate the LV's physical extents from `/dev/sdb` to other PVs in the VG while the LV stays online and readable/writable; LVM redirects writes to both old and new locations during the move; the LV never unmounts; the database continues operating; this is the correct procedure for evacuating a failing disk
   c) Fail because `/dev/sdb` is in use
   d) Require a PostgreSQL checkpoint before proceeding

2. XFS cannot be shrunk because:
   a) XFS uses a different block size than ext4
   b) XFS allocates metadata structures (B-trees for inodes, free space) across the entire filesystem from creation; there is no mechanism to relocate these to a smaller footprint; ext4's design allows offline shrink because its metadata is more centrally located; for XFS, the solution to reducing size is to backup, recreate, and restore
   c) Linux kernel does not support online filesystem operations
   d) XFS requires a minimum of 4 GB to operate

3. Storage Spaces with Mirror resiliency and ReFS filesystem provides self-healing because:
   a) Windows automatically backs up ReFS volumes hourly
   b) ReFS writes a checksum of every block when it is written; when Storage Spaces reads a block and the checksum does not match the data (bit-rot), it reads the correct copy from the other mirror member and rewrites the corrupted block; this is transparent to applications; no administrator action is required; without ReFS integrity streams, bit-rot would be silently returned to the application
   c) Storage Spaces runs fsck in the background
   d) ReFS volumes are automatically deduplicated

4. A thin LVM pool reaching 100% utilisation causes:
   a) The thin volumes are automatically extended using free space in the VG
   b) All thin volumes provisioned from the pool are immediately suspended (I/O halted) until space is freed; the kernel reports "device-mapper: thin: ... io is not permitted on this error snapshot" in dmesg; applications see I/O errors; to recover: extend the pool (`lvextend -L +20G --poolmetadatasize +1G vg/pool`) or delete large snapshots
   c) The pool writes data to a temporary overflow area
   d) Only writes fail; reads continue from the existing data

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Bash script that monitors all LVM volume groups and thin pools and produces a report showing: VG name, PV count, total size, used size, free size, and % used for each VG; thin pool data % and metadata % for each thin pool. Alert (exit non-zero and print an alert line) if any VG is > 75% full or any thin pool data or metadata is > 70%.
2. Write a PowerShell script that checks all Storage Spaces pools and virtual disks for health status (OperationalStatus and HealthStatus), reports any degraded components, and shows free space. If any pool has less than 20% free space, print an alert.
3. Research the difference between LVM snapshots and ZFS snapshots in terms of performance overhead. LVM snapshots have a performance cost even when not being read — why? ZFS snapshots have no I/O overhead at creation — why? Under what production circumstances are LVM snapshots safe to use, and when should you use an alternative (like a database-native backup)?

## 13. Lesson summary

LVM provides online volume management: add disks to VGs, extend LVs and their file systems without unmounting, migrate data off failing disks with pvmove, and overcommit storage with thin pools (with appropriate monitoring). XFS and ext4 are both production-grade Linux file systems; XFS excels at large-file and high-concurrency workloads but cannot shrink. Storage Spaces on Windows Server provides RAID-equivalent resiliency for virtual disks; ReFS + Storage Spaces enables self-healing block integrity. Full volumes are production incidents handled online: extend LV first, then grow the filesystem in-place (XFS) or online (ext4). Thin pools must be monitored — 100% utilisation suspends all thin volumes simultaneously.

## 14. Further learning

- [LVM2 reference manual](https://man7.org/linux/man-pages/man8/lvm.8.html)
- [Red Hat LVM guide](https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/9/html/configuring_and_managing_logical_volumes/index)
- [Storage Spaces PowerShell reference](https://learn.microsoft.com/en-us/powershell/module/storage/)
- [ReFS overview](https://learn.microsoft.com/en-us/windows-server/storage/refs/refs-overview)
