---
id: C24-L07
title: "Storage fundamentals and RAID"
course: C24
module: C24-M3
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Storage is the layer enterprises lose the most sleep over: a failed disk at the wrong time destroys data. This lesson covers the metrics that describe storage performance, the RAID levels that protect against disk failure, and software RAID in Linux with mdadm — including the most important exercise: simulating a drive failure and rebuilding the array.

## 2. Prerequisites

- C24-L02: Designing and building the lab estate
- C02-L14: Linux disk management and filesystems

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare block, file and object storage and the metrics that describe them (IOPS, throughput, latency, queue depth)
2. Compare RAID 0, 1, 5, 6 and 10 on capacity, performance, fault tolerance and rebuild risk
3. Build, monitor, degrade and rebuild software RAID arrays with mdadm
4. Measure storage performance with fio and interpret the results

## 4. Conceptual explanation

### Storage types

**Block storage:** Presents raw sectors to the OS. The OS manages the file system (ext4, XFS, NTFS). Examples: local disks, SANs (iSCSI, Fibre Channel), VM virtual disks. Best for: databases, VMs (maximum performance; OS controls I/O).

**File storage (NAS):** A file system managed by a storage server, accessed via NFS or SMB. The client does not manage the file system. Examples: NFS shares, SMB shares, NFS-backed Kubernetes PVs. Best for: shared home directories, file servers, application data shared across servers.

**Object storage:** Flat namespace of objects (key → data + metadata). No directory hierarchy (paths are part of the key). Accessed via HTTP/S API (usually S3-compatible). Examples: AWS S3, Azure Blob Storage, MinIO, Ceph RADOS Gateway. Best for: images, backups, logs, ML datasets, content that must survive indefinitely without a file system.

### Storage performance metrics

| Metric | What it measures | Typical targets |
|---|---|---|
| **IOPS** | Input/output operations per second | OLTP database: 10,000–100,000 IOPS; file server: 500–2,000 IOPS |
| **Throughput** | Data transferred per second (MB/s) | Backup: 500 MB/s; sequential DB scan: 2–5 GB/s (NVMe) |
| **Latency** | Time for a single I/O to complete | NVMe local: 50–200 µs; SAN iSCSI: 0.5–2 ms; HDD: 5–15 ms |
| **Queue depth** | Number of I/Os in flight simultaneously | HDDs prefer low queue depth (8–16); NVMe handles 32–64+ |

**IOPS vs throughput:** IOPS is relevant for many small random reads/writes (databases, VMs). Throughput is relevant for large sequential reads/writes (backup, analytics). A cheap HDD can do 150 MB/s throughput but only 100–150 IOPS (physical seek time limits small I/Os).

### HDD vs SATA SSD vs NVMe SSD

| Type | Typical IOPS | Throughput | Latency | Capacity cost | Endurance |
|---|---|---|---|---|---|
| 7200 RPM HDD | 100–200 | 150–200 MB/s | 5–15 ms | Very low | High (no write limit) |
| SATA SSD | 50,000–100,000 | 550 MB/s (SATA limit) | 50–200 µs | Medium | TBW (Total Bytes Written) limit |
| NVMe (PCIe 4.0) | 500,000–1,000,000 | 7,000 MB/s | 20–100 µs | Higher | TBW limit |

**Write endurance (SSD):** Each NAND flash cell can only be written a finite number of times. Manufacturers rate SSDs in TBW (Total Bytes Written). A 1 TB datacenter SSD may be rated 2 PBW (petabytes). Write amplification (the ratio of writes to the flash vs writes from the host) reduces effective endurance.

### RAID levels

RAID (Redundant Array of Independent Disks) distributes data across multiple disks for performance and/or fault tolerance.

| RAID | Disks min | Usable capacity | Read IOPS | Write penalty | Fault tolerance | Use case |
|---|---|---|---|---|---|---|
| **RAID 0** | 2 | 100% (n × disk) | n× | None | None (1 disk fails = all data lost) | Performance only; never for data you care about |
| **RAID 1** | 2 | 50% | 2× (some controllers) | 1× | 1 disk failure (n-1 for n-disk mirror) | OS disks, small critical volumes |
| **RAID 5** | 3 | (n-1)/n × total | Good | 4 I/Os per write (read-modify-write for parity) | 1 disk failure | General-purpose; watch rebuild time |
| **RAID 6** | 4 | (n-2)/n × total | Good | Higher than RAID 5 | 2 simultaneous disk failures | Larger arrays where rebuild time is long |
| **RAID 10** | 4 | 50% | Excellent (striped mirrors) | 1× | 1 disk per mirror set | Databases; best combination of performance and protection |

**RAID 5 write penalty:** Each write requires: read the existing data stripe, read the existing parity, calculate new parity, write new data, write new parity. That is 4 I/Os per write. Under heavy random write workloads this is a significant overhead.

**URE (Unrecoverable Read Error):** Modern HDDS have a URE rate of ~10^14 bits (1 unrecoverable error per 100 TB read). A RAID 5 rebuild reads the entire array. For a 6-disk array with 2 TB disks (10 TB total), the probability of a URE during rebuild is ~10%. If a URE occurs during rebuild, the rebuild fails and the array is lost. RAID 6 (can tolerate one more failure) or frequent backups mitigate this risk.

### mdadm: Linux software RAID

```bash
# Create a RAID 1 array from two disks (/dev/sdb and /dev/sdc)
mdadm --create /dev/md0 --level=1 --raid-devices=2 /dev/sdb /dev/sdc

# Create a RAID 5 array from three disks
mdadm --create /dev/md1 --level=5 --raid-devices=3 /dev/sdb /dev/sdc /dev/sdd

# Monitor rebuild progress
watch -n 2 cat /proc/mdstat
# Example output during rebuild:
# md0 : active raid1 sdb[0] sdc[1]
#       2097152000 blocks super 1.2 [2/2] [UU]
#       [====>................]  resync = 23.5% (247296/1048576) finish=5.4min

# Save RAID configuration (run after any changes)
mdadm --detail --scan >> /etc/mdadm/mdadm.conf
update-initramfs -u   # Ubuntu
dracut --force        # Rocky Linux

# Detailed array status
mdadm --detail /dev/md0

# Check array health
cat /proc/mdstat
```

### Simulating disk failure and rebuild

```bash
# Mark a disk as faulty (simulates hardware failure)
mdadm /dev/md0 --fail /dev/sdc

# Check status (should show [_U] or [U_] - one disk missing)
cat /proc/mdstat
mdadm --detail /dev/md0  # State: degraded

# Remove the faulty disk from the array
mdadm /dev/md0 --remove /dev/sdc

# Hot-add a replacement disk
mdadm /dev/md0 --add /dev/sde

# Monitor rebuild
watch -n 5 cat /proc/mdstat
# State should return to: [UU] (fully synced)
```

### SMART monitoring

SMART (Self-Monitoring, Analysis and Reporting Technology) provides early warning of disk failure:
```bash
# Install smartmontools
apt install smartmontools  # Ubuntu
dnf install smartmontools  # Rocky Linux

# Check a disk's health
smartctl -a /dev/sdb

# Key attributes to watch:
# ID 5: Reallocated Sectors Count (> 0 is a warning sign)
# ID 187: Reported Uncorrectable Errors
# ID 197: Current Pending Sector Count
# ID 198: Uncorrectable Sector Count

# Start a short self-test
smartctl -t short /dev/sdb

# Configure email alerts (smartmontools daemon)
# /etc/smartd.conf:
DEVICESCAN -a -o on -S on -n standby,q \
  -s (S/../.././02|L/../../6/03) \
  -m admin@brewbase.local -M exec /usr/share/smartmontools/smartd-runner
```

### fio: storage benchmarking

```bash
# Install fio
dnf install fio  # Rocky Linux

# Random read IOPS test (database simulation)
fio --name=random-read-iops \
    --filename=/dev/sdb \  # or a file: --filename=/mnt/test/fio-test
    --bs=4k \              # 4K block size (typical database I/O)
    --iodepth=64 \
    --runtime=30 \
    --rw=randread \
    --direct=1 \           # bypass page cache
    --group_reporting

# Sequential write throughput (backup simulation)
fio --name=seq-write-throughput \
    --filename=/mnt/data/fio-seq \
    --bs=1M \
    --iodepth=32 \
    --runtime=30 \
    --rw=write \
    --direct=1 \
    --group_reporting

# Mixed workload (70% read, 30% write)
fio --name=mixed-workload \
    --filename=/mnt/data/fio-mixed \
    --bs=4k --iodepth=16 --runtime=60 \
    --rw=randrw --rwmixread=70 \
    --direct=1 --group_reporting
```

**Reading fio output:**
```
Jobs: 1 (f=1): [r(1)][100.0%][r=234MiB/s][r=59.9k IOPS][eta 00m:00s]
  read: IOPS=59.1k, BW=231MiB/s (242MB/s)(6929MiB/30008msec)
    lat (usec): min=15, max=4274, avg=1081.78, stdev=413.21
```
Key numbers: IOPS (59k), throughput (231 MiB/s), average latency (1,082 µs), max latency (4,274 µs).

## 5. Architecture and working principles

```mermaid
graph TD
    DISK1["Physical disk 1\n(/dev/sdb)"]
    DISK2["Physical disk 2\n(/dev/sdc)"]
    DISK3["Physical disk 3\n(/dev/sdd)"]
    MD1["Software RAID 5\n(/dev/md1)\n(2 data + 1 parity)"]
    FS["XFS filesystem\n(/mnt/data)"]
    APP["Application\n(reads/writes files)"]

    DISK1 & DISK2 & DISK3 --> MD1 --> FS --> APP

    style MD1 fill:#1565c0,color:#fff
    style APP fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The RAID 5 rebuild that never finished:** A storage server had a 4-disk RAID 5 array, each disk 4 TB. One disk failed; a hot spare started rebuilding. After 36 hours (reading 12 TB of data), a second disk had a URE at 85% of the rebuild. The array was declared lost. The backups were 2 days old. Data loss: 2 days of transactions. Post-incident: moved to RAID 6 (tolerates 2 simultaneous failures); smaller arrays (3 TB disks, 6-disk array) to reduce rebuild time; tested restores monthly.

**The SMART warning that was ignored:** A storage admin noticed `Reallocated Sectors Count = 7` on a production disk and decided to "monitor it." 3 months later, the count was 2,847 and the disk failed without warning. The array degraded; the backup was corrupt (the exclusion list had grown over 18 months to exclude the most important directories). Post-incident: any disk with reallocated sectors > 0 is replaced within 30 days; backup exclusion lists are reviewed monthly.

**The fio test that revealed the wrong storage tier:** An engineer provisioned a VM with a "fast" SAN LUN for a PostgreSQL database. The database was slow. Running fio showed: 2,000 IOPS at 4K random read — the SAN LUN was on a NLSAS (near-line SAS, 7200 RPM HDD) tier, not the SSD tier as expected. The provisioning form had a default that engineers rarely changed. Fix: fio benchmark on every new storage volume before production use.

## 7. Technical demonstration

```bash
# Full broken-environment diagnosis

# Check RAID status
cat /proc/mdstat
# md0 : active raid1 sdb[0]
#       2097152000 blocks super 1.2 [2/1] [U_]  <- one disk missing

mdadm --detail /dev/md0
# State: degraded

# Check SMART on remaining disk for health
smartctl -a /dev/sdb | grep -E "Reallocated|Pending|Uncorrectable"

# Identify available replacement disk
lsblk -d | grep -v loop  # list block devices
# sdb  8:16   0  10G  0 disk  <- in array
# sde  8:64   0  10G  0 disk  <- new disk (no partitions)

# Wipe any old superblock from the new disk
mdadm --zero-superblock /dev/sde

# Add replacement to array
mdadm /dev/md0 --add /dev/sde

# Monitor rebuild
watch -n 5 cat /proc/mdstat

# Verify filesystem integrity after rebuild
fsck -n /dev/md0  # read-only check (do not use if mounted)
# Or for XFS (always run while unmounted):
xfs_repair -n /dev/md0

# Save updated config
mdadm --detail --scan > /etc/mdadm/mdadm.conf
```

## 8. Hands-on lab

**Lab C24-LAB07: The file server array is degraded** (broken-environment lab)

Build RAID 1 and RAID 5 arrays from virtual disks, measure them with fio, and set up SMART monitoring. A fault script then:
1. Fails a RAID member disk
2. Corrupts the mdadm configuration
3. Fills the remaining volume to 100%

**Success criteria:**
- RAID 1 and RAID 5 arrays rebuilt and healthy (`[UU]` in `/proc/mdstat`)
- mdadm.conf restored and persistent across reboot
- Volume expanded or space reclaimed to below 80%
- fio results recorded for RAID 1 vs RAID 5 at 4K random read

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Not saving mdadm.conf after array creation | Array not assembled on reboot (devices renamed) | Always run `mdadm --detail --scan >> /etc/mdadm/mdadm.conf` after any array change |
| RAID 5 for large arrays with large disks | URE during rebuild causes array loss | Use RAID 6 for arrays > 4 TB total; keep rebuild time < 24 hours by using smaller disks |
| Hot spare not configured | Degraded array stays degraded until manual intervention | Add a hot spare to RAID 5/6 arrays: `mdadm /dev/md1 --add-spare /dev/sdg` |
| Running fio with `--direct=0` | fio measures page cache, not disk; results misleadingly high | Always use `--direct=1` to bypass page cache |

## 10. Best practices

1. **RAID 6 for arrays with > 4 TB total or > 3 TB per disk** — URE probability during RAID 5 rebuild is too high with large disks.
2. **SMART monitoring for every disk** — alert on `Reallocated Sectors > 0`; replace within 30 days.
3. **Save mdadm.conf after every change** — arrays must reassemble on reboot; a corrupt or missing config leaves data inaccessible.
4. **fio benchmark every new storage volume** — verify you are on the correct storage tier before production use.
5. **RAID is not a backup** — a RAID 5 array protects against one drive failure; it does not protect against: deletion, corruption, ransomware, site failure, or software bugs.

## 11. Knowledge check

1. RAID 6 is preferred over RAID 5 for arrays with large (4 TB+) disks because:
   a) RAID 6 is faster than RAID 5
   b) Rebuilding a RAID 5 array requires reading all remaining disks; a 4 TB disk at 150 MB/s takes ~7 hours; during that 7 hours, a URE (1 in ~10^14 bits) on a 4 TB disk has a ~12% probability of occurring; if a URE occurs during rebuild, the rebuild fails and data is lost; RAID 6 tolerates one additional failure during the rebuild
   c) RAID 5 is slower than RAID 6 for read operations
   d) RAID 6 uses less disk space than RAID 5

2. The RAID 5 write penalty (4 I/Os per write) affects workloads with:
   a) Large sequential writes (like backups)
   b) Random small writes — each random 4K write requires: read the old data block, read the parity block, compute new parity, write new data block, write new parity block (4 I/Os); this overhead is proportionally small for large sequential I/Os (fewer I/O operations per MB) but significant for OLTP databases with thousands of small random writes per second; RAID 10 or RAID 1 avoids this penalty
   c) Read-only workloads
   d) Workloads on NVMe SSDs (parity overhead is negligible)

3. `mdadm /dev/md0 --fail /dev/sdc` followed by `mdadm /dev/md0 --remove /dev/sdc` is used to:
   a) Permanently delete the RAID array
   b) Simulate a disk failure and cleanly remove the failed disk from the array; `--fail` marks the disk as failed (the array enters degraded state but continues operating); `--remove` removes the failed disk from the array's device list; a hot spare then automatically starts rebuilding, or a new disk can be added with `--add`; this sequence is also used before physically replacing a disk in a hot-swap bay
   c) Replace a disk without taking the array offline
   d) Check the RAID parity for consistency errors

4. SMART attribute "Reallocated Sectors Count" > 0 indicates:
   a) The disk has been used for more than 3 years
   b) The disk firmware has found sectors it cannot read reliably and has remapped data to spare sectors in the reserved area; a non-zero count is an early warning that the disk is wearing out; it does not mean failure is imminent, but the count trending upward over days/weeks indicates accelerating degradation; replace the disk within 30 days when this attribute is non-zero
   c) The RAID array needs to be rebuilt
   d) The disk's temperature is above the safe operating range

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Bash monitoring script that runs on the Brewbase storage server and: (a) checks all RAID arrays with `cat /proc/mdstat` and reports any that are degraded; (b) runs `smartctl -a` on each physical disk and reports any with `Reallocated Sectors > 0` or `Pending Sectors > 0`; (c) reports pool usage (`df -h`) and alerts if any filesystem is > 80% full. The script should produce a JSON output suitable for a monitoring system to ingest.
2. Run three fio tests on the same volume: (a) 4K random read, iodepth=64, 30 seconds; (b) 1M sequential write, iodepth=4, 30 seconds; (c) 4K random write, iodepth=64, 30 seconds. Produce a table comparing IOPS, throughput and average latency for each test. Explain why the results differ.
3. Research ZFS as an alternative to mdadm. How does ZFS implement RAID (RAIDZ1, RAIDZ2, RAIDZ3)? What is copy-on-write and how does it make ZFS snapshots more efficient than mdadm snapshots? What are the hardware requirements for ZFS in production? Write a 400-word comparison of mdadm vs ZFS for a file server use case.

## 13. Lesson summary

Block storage is the highest-performance choice for databases and VMs; file storage (NFS/SMB) for shared data; object storage for scalable, durable large data. Storage performance is characterised by IOPS (small random I/Os), throughput (large sequential I/Os) and latency (single-I/O round-trip time). RAID protects against disk failure at the cost of capacity: RAID 1 (mirror), RAID 5 (single parity, write penalty), RAID 6 (double parity, safer for large disks), RAID 10 (striped mirror, best for databases). mdadm manages Linux software RAID; `/proc/mdstat` shows health; arrays must be persisted in mdadm.conf for reboot resilience. URE probability during RAID 5 rebuild is a real risk with modern large disks — RAID 6 is safer. SMART monitoring provides early disk failure warning. fio benchmarks actual storage performance before production use.

## 14. Further learning

- [mdadm documentation](https://raid.wiki.kernel.org/index.php/A_guide_to_mdadm)
- [smartmontools](https://www.smartmontools.org/)
- [fio documentation](https://fio.readthedocs.io/)
- [RAID calculator](https://www.raid-calculator.com/) — capacity and fault tolerance
