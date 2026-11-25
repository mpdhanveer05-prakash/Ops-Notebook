---
id: C24-L09
title: "Networked storage: iSCSI, NFS, SMB and object stores"
course: C24
module: C24-M3
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Networked storage connects many servers to shared disks and file systems. iSCSI presents block devices over Ethernet (a software SAN). NFS and SMB share file systems across the network. Object storage (S3 API) provides scalable, durable data at rest. This lesson configures each from a Linux storage server and connects both Linux and Windows clients.

## 2. Prerequisites

- C24-L08: Volume management on Linux and Windows
- C04 Networking (network fundamentals, VLANs, IP routing)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare SAN and NAS architectures and iSCSI, Fibre Channel, NFS and SMB 3 protocols
2. Configure a Linux iSCSI target with targetcli and connect Linux and Windows initiators with multipath
3. Export NFS shares with appropriate security and mount them persistently
4. Explain object storage (S3 API, erasure coding, immutability) and choose a maintained self-hosted option

## 4. Conceptual explanation

### SAN vs NAS

| Property | SAN (Storage Area Network) | NAS (Network-Attached Storage) |
|---|---|---|
| Protocol | iSCSI, Fibre Channel (block) | NFS, SMB/CIFS (file) |
| Client sees | A raw block device (like a local disk) | A directory tree |
| File system | Client manages (formats the LUN) | Server manages |
| Shared write | Only one client at a time (unless VMFS/OCFS2) | Multiple clients simultaneously |
| Performance | Higher (direct block I/O) | Lower (file system overhead) |
| Use case | VM storage, databases, clustered file systems | Home directories, shared code, application data |

**Fibre Channel (FC):** A dedicated SAN fabric using FC switches and HBAs. High performance (32/64/128 Gbps) and low latency; expensive. Used in enterprises with large VM estates. Concepts: WWNs (World Wide Names, like MAC addresses for HBAs), zoning (access control at the FC switch). This lesson focuses on iSCSI (Ethernet-based, no dedicated hardware needed).

**iSCSI:** SCSI protocol encapsulated in TCP/IP. The target (server) exports LUNs; the initiator (client) connects and uses them as block devices. iSCSI runs over standard Ethernet (10 GbE or 25 GbE recommended for production).

### iSCSI terminology

| Term | Meaning |
|---|---|
| **Target** | The storage server (exports LUNs) |
| **Initiator** | The client (connects to and uses LUNs) |
| **IQN** (iSCSI Qualified Name) | Unique identifier for targets and initiators: `iqn.YYYY-MM.reversed-domain:optional-name` |
| **LUN** (Logical Unit Number) | A storage unit exported by the target (like a disk partition) |
| **CHAP** | Challenge Handshake Authentication Protocol — authenticates initiator to target |
| **Portal** | An IP:port combination on the target that accepts iSCSI connections |

### Configuring a Linux iSCSI target with targetcli

```bash
# Install targetcli
dnf install targetcli  # Rocky Linux
apt install targetcli-fb  # Ubuntu

# Launch targetcli shell
targetcli

# In the targetcli interactive shell:
# 1. Create a backstore (a block device)
/backstores/block create name=lun0-orders dev=/dev/vg-storage/lv-iscsi

# 2. Create a target
/iscsi create iqn.2026-01.io.brewbase:storage01

# 3. Create a LUN (link the backstore to the target)
/iscsi/iqn.2026-01.io.brewbase:storage01/tpg1/luns create /backstores/block/lun0-orders

# 4. Configure CHAP authentication
/iscsi/iqn.2026-01.io.brewbase:storage01/tpg1/acls create iqn.2026-01.io.brewbase:orders01
/iscsi/iqn.2026-01.io.brewbase:storage01/tpg1/acls/iqn.2026-01.io.brewbase:orders01 set auth userid=brewer password=SuperSecretPassw0rd

# 5. Enable the target on the storage network interface
/iscsi/iqn.2026-01.io.brewbase:storage01/tpg1/portals create 10.0.2.10 3260

# 6. Save and exit
saveconfig
exit

# Allow iSCSI port through firewall
firewall-cmd --add-port=3260/tcp --permanent
firewall-cmd --reload
```

### Connecting a Linux iSCSI initiator

```bash
# Install open-iscsi
dnf install iscsi-initiator-utils  # Rocky Linux
apt install open-iscsi             # Ubuntu

# Set the initiator IQN (must match the ACL on the target)
echo "InitiatorName=iqn.2026-01.io.brewbase:orders01" > /etc/iscsi/initiatorname.iscsi

# Discover targets on the storage server
iscsiadm --mode discoverydb --type sendtargets --portal 10.0.2.10 --discover
# Output: 10.0.2.10:3260,1 iqn.2026-01.io.brewbase:storage01

# Log in with CHAP
iscsiadm --mode node --targetname iqn.2026-01.io.brewbase:storage01 \
  --portal 10.0.2.10:3260 \
  --op update --name node.session.auth.authmethod --value CHAP
iscsiadm --mode node --targetname iqn.2026-01.io.brewbase:storage01 \
  --op update --name node.session.auth.username --value brewer
iscsiadm --mode node --targetname iqn.2026-01.io.brewbase:storage01 \
  --op update --name node.session.auth.password --value SuperSecretPassw0rd

iscsiadm --mode node --targetname iqn.2026-01.io.brewbase:storage01 \
  --portal 10.0.2.10:3260 --login

# Verify: a new block device appears
lsblk  # look for /dev/sdb (the iSCSI LUN)

# Persistent login (reconnect on reboot)
iscsiadm --mode node --targetname iqn.2026-01.io.brewbase:storage01 \
  --portal 10.0.2.10:3260 \
  --op update --name node.startup --value automatic

systemctl enable iscsid
```

### Multipath I/O (dm-multipath)

Multipath provides redundancy and load balancing when a client has multiple paths to the same storage (two iSCSI network interfaces, two storage controllers). If one path fails, the other continues. Required for HA in enterprise SANs.

```bash
# Install multipath tools
dnf install device-mapper-multipath

# Enable and configure
systemctl enable --now multipathd

# Discover multipath devices (after connecting iSCSI with two portals)
multipath -ll
# mpath0 (3600000000000000) dm-0 LIO-ORG,lun0-orders
#   size=20G features='1 queue_if_no_path' hwhandler='0' wp=rw
#   |-+- policy='service-time 0' prio=1 status=active
#   | `- 7:0:0:0 sdb 8:16 active ready running
#   `-+- policy='service-time 0' prio=1 status=enabled
#     `- 8:0:0:0 sdc 8:32 active ready running
```

### Connecting a Windows Server iSCSI initiator

```powershell
# Windows iSCSI Initiator is built-in (service: MSiSCSI)
Start-Service msiscsi
Set-Service -Name msiscsi -StartupType Automatic

# Set initiator IQN (optionally, default is auto-generated)
# Modify via: iSCSI Initiator Properties > Configuration tab

# Discover and connect
$portal = "10.0.2.10"
$targetIqn = "iqn.2026-01.io.brewbase:storage01"

# Add portal
iscsicli AddTargetPortal $portal 3260 $null $null $null $null $null $null
# Or via PowerShell iSCSI module (Windows Server 2016+):
New-IscsiTargetPortal -TargetPortalAddress $portal

# Log in
Connect-IscsiTarget -NodeAddress $targetIqn `
  -AuthenticationType ONEWAYCHAP `
  -ChapUsername "brewer" -ChapSecret "SuperSecretPassw0rd" `
  -IsPersistent $true

# Verify
Get-Disk | Where-Object FriendlyName -like "*LIO-ORG*"
# Initialize and format via diskpart or PowerShell
Initialize-Disk -Number 1 -PartitionStyle GPT
New-Partition -DiskNumber 1 -AssignDriveLetter -UseMaximumSize
Format-Volume -DriveLetter E -FileSystem NTFS -NewFileSystemLabel "iSCSI-Data"
```

### NFS: file storage for Linux clients

```bash
# Install NFS server
dnf install nfs-utils   # Rocky Linux
apt install nfs-kernel-server  # Ubuntu

# Create the export directory
mkdir -p /exports/brewbase-share
chown nobody:nobody /exports/brewbase-share
chmod 755 /exports/brewbase-share

# Configure exports (/etc/exports)
# /path client(options)
echo "/exports/brewbase-share 10.0.1.0/24(rw,sync,no_subtree_check,root_squash)" >> /etc/exports

# Apply and start
exportfs -arv
systemctl enable --now nfs-server
firewall-cmd --add-service=nfs --permanent && firewall-cmd --reload

# Client: mount the NFS share
mount -t nfs 10.0.2.10:/exports/brewbase-share /mnt/brewbase-share

# Persistent mount (/etc/fstab)
echo "10.0.2.10:/exports/brewbase-share /mnt/brewbase-share nfs defaults,_netdev 0 0" >> /etc/fstab
```

**NFS export options:**
- `rw`: read-write; `ro`: read-only
- `sync`: writes confirmed after data hits disk (safe); `async`: writes confirmed before disk (faster, risky on crash)
- `root_squash`: root on client maps to `nobody` on server (security default); `no_root_squash`: root is root (only for trusted clients)
- `sec=krb5`: Kerberos authentication (requires AD/Kerberos infrastructure; enterprise NFS security)

### SMB 3: Windows file sharing

Windows Server exports SMB shares; both Windows and Linux clients can connect.

```powershell
# Windows Server: create an SMB share
New-SmbShare -Name "BrewbaseData" -Path "D:\BrewbaseData" `
    -FullAccess "BREWBASE\Domain Admins" `
    -ChangeAccess "BREWBASE\orders-team"

# SMB 3 multichannel: automatically uses multiple NICs for higher throughput
# Enable on the server (default on Windows Server 2012+)
Set-SmbServerConfiguration -EnableMultiChannel $true
```

SMB 3.0 Continuous Availability (CA): allows SMB clients to survive a server failover without disconnecting (requires a Windows Server Failover Cluster with Cluster Shared Volumes). Used for Hyper-V VMs stored on SMB shares.

### Object storage and S3 API

Object storage uses a simple key-value model: `bucket/key → data + metadata`. Access is via HTTP REST API (GET, PUT, DELETE).

**Key concepts:**
- **Bucket**: a namespace for objects; names are globally unique in AWS S3
- **Key**: the full object path/name
- **Version**: with versioning enabled, every PUT creates a new version; DELETE adds a delete marker
- **Object lock**: WORM (Write Once Read Many); prevents deletion for a retention period
- **Erasure coding**: instead of full replicas, data is split into chunks with parity, stored across drives/nodes; a subset can reconstruct the full data (similar to RAID 6, but across nodes)

**MinIO community edition change:** MinIO changed its licence from Apache 2.0 to AGPL in 2021 and in 2024 made several commercial features subscription-only. For production self-hosted S3-compatible storage, evaluate: MinIO (AGPL), Ceph RADOS Gateway (GPL), SeaweedFS. For labs, MinIO community edition works well.

```bash
# Run MinIO for lab purposes (single-node, not for production)
docker run -p 9000:9000 -p 9001:9001 \
  -e MINIO_ROOT_USER=admin -e MINIO_ROOT_PASSWORD=BrewbaseS3pw1! \
  -v /mnt/data:/data \
  quay.io/minio/minio server /data --console-address ":9001"

# Install mc (MinIO client)
curl -sO https://dl.min.io/client/mc/release/linux-amd64/mc
chmod +x mc && mv mc /usr/local/bin/

# Configure mc
mc alias set brewbase-s3 http://10.0.1.50:9000 admin BrewbaseS3pw1!

# Create a bucket and upload a file
mc mb brewbase-s3/backups
mc cp /etc/hostname brewbase-s3/backups/test.txt
mc ls brewbase-s3/backups
```

## 5. Architecture and working principles

```mermaid
graph TD
    STOR["brew-storage01\n(Rocky Linux 9)\n10.0.2.10"]
    ISCSI["targetcli\n(iSCSI LUN)"]
    NFS["nfs-server\n(file shares)"]
    ORDERS["brew-orders01\n(iSCSI initiator + dm-multipath)"]
    WEB01["brew-web01\n(NFS client)"]
    WIN01["brew-win01\n(Windows iSCSI + SMB)"]

    STOR --> ISCSI & NFS
    ISCSI --> ORDERS & WIN01
    NFS --> WEB01

    style STOR fill:#1565c0,color:#fff
    style ORDERS fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The CHAP password in plaintext in a script:** A team configured iSCSI initiators with a Bash script that included the CHAP credentials in plaintext. The script was committed to a shared Git repository. An auditor found the credentials in the repo's history 2 years later. The storage LUN was accessible to anyone who had the credentials — including the script's Git history. Fix: use Ansible Vault or the system's iSCSI configuration file (which stores credentials securely) rather than command-line arguments.

**The NFS mount that blocked a server reboot:** A server had an NFS share mounted at `/mnt/brewbase-data` without the `_netdev` option in `/etc/fstab`. During a maintenance reboot, the network was not yet up when the mount was attempted. The server hung at boot waiting for the NFS mount to time out (default 2 minutes). Post-incident: all NFS mounts in `/etc/fstab` include `_netdev` (wait until network is up) and `timeo=5` (fail fast if the server is unreachable) options.

**The object storage that wasn't immutable:** A company's backup system stored backups in a self-hosted MinIO instance. The company was hit by ransomware; the attackers gained admin credentials and deleted all backup objects before encrypting the production data. The MinIO instance did not have object lock (WORM) enabled, so deletions succeeded. Post-incident: backup bucket configured with object lock set to Governance mode with a 90-day retention; the admin key for the object lock configuration stored in an offline vault.

## 7. Technical demonstration

```bash
# Diagnose: iSCSI LUN connected but no block device visible

# Step 1: Check if iSCSI service is running
systemctl status iscsid

# Step 2: Check iSCSI sessions
iscsiadm --mode session
# Error: No active sessions -> not logged in

# Step 3: Check if target is discoverable
iscsiadm --mode discoverydb --type sendtargets --portal 10.0.2.10 --discover
# If this times out: check network connectivity to storage network
ping -c 3 10.0.2.10

# If ping fails: check VM NIC configuration (storage network attached?)
ip link show | grep eth  # list NICs
ip addr  # check if storage NIC has an IP

# Step 4: Log in
iscsiadm --mode node --targetname iqn.2026-01.io.brewbase:storage01 \
  --portal 10.0.2.10:3260 --login

# Step 5: Verify LUN is visible
lsblk  # /dev/sdb should appear
```

## 8. Hands-on lab

**Lab C24-LAB09: Shared storage for the Brewbase data centre**

Build a Rocky Linux storage server exporting an iSCSI LUN with CHAP and an NFS share on the dedicated storage network. Connect a Windows Server initiator with MPIO and a Linux client with multipath, and mount the NFS share persistently.

**Success criteria:**
- iSCSI LUN is accessible from both Linux and Windows initiators
- Multipath configured on Linux (`multipath -ll` shows two paths)
- MPIO enabled on Windows (`Get-MSDSMGlobalDefaultLoadBalancePolicy`)
- NFS share mounted persistently on Linux (`_netdev` in fstab); survives reboot
- Write test: a 1 GB file written from Linux client and readable from storage server

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| iSCSI traffic on the management network | Storage I/O competes with management traffic; potential security exposure | Always put iSCSI on a dedicated VLAN/network (10.0.2.0/24); check with `iscsiadm --mode session --print=3` |
| NFS mount without `_netdev` in fstab | Server hangs on boot waiting for network-dependent mount | Always use `nfs defaults,_netdev 0 0` for NFS fstab entries |
| CHAP credentials in scripts/logs | Credentials leak via Git/log files | Store CHAP credentials only in `/etc/iscsi/nodes/*/default`; never in scripts |
| Object storage without object lock | Ransomware can delete backups | Enable object lock (WORM) on all backup buckets; test deletion attempt after enabling |

## 10. Best practices

1. **Dedicated storage network** — iSCSI and NFS traffic on a separate VLAN with jumbo frames (MTU 9000) for throughput
2. **Always use CHAP for iSCSI** — an unauthenticated iSCSI LUN is accessible to any host on the storage network
3. **Multipath for all iSCSI initiators** — a single path failure causes I/O errors without multipath; with multipath, the second path takes over
4. **`_netdev` and `timeo` options for all NFS mounts** — prevents boot hang and reduces recovery time when the NFS server is temporarily unreachable
5. **Object lock (WORM) for backup buckets** — the first thing ransomware attacks is the backup; object lock prevents deletion even with admin credentials

## 11. Knowledge check

1. iSCSI differs from NFS in that:
   a) iSCSI is slower than NFS
   b) iSCSI presents a raw block device to the initiator (the client formats the file system); NFS presents a file system managed by the server (the client mounts a directory); iSCSI gives the client control over the file system (best for databases); NFS shares data between multiple clients simultaneously (best for shared file access)
   c) NFS requires a Fibre Channel switch
   d) iSCSI only works on Windows

2. The `root_squash` NFS export option is a security measure that:
   a) Prevents any client from mounting the share
   b) Maps the root user (UID 0) on NFS clients to the `nobody` user (UID 65534) on the NFS server; without this option, a client's root user has root access to the NFS server's files; with `root_squash` (the default), a client root cannot overwrite files owned by other users on the server
   c) Requires Kerberos authentication
   d) Encrypts data in transit between client and server

3. dm-multipath on a Linux iSCSI initiator with two network paths provides:
   a) Higher disk IOPS by splitting the LUN across two paths
   b) Path redundancy: if one network interface or switch fails, dm-multipath fails over to the other path; requests already in-flight may be retried but new requests continue; without multipath, a path failure causes the iSCSI block device to disappear, resulting in I/O errors and filesystem corruption if the device was mounted
   c) Automatic encryption of iSCSI traffic
   d) CHAP authentication for both paths

4. Object storage with S3 object lock (WORM) differs from a standard S3 bucket in that:
   a) WORM buckets store data more efficiently
   b) Object lock prevents deletion or overwrite of objects until a specified retention period expires, even by the account owner or admin; this is enforced at the storage level; a ransomware attacker with the admin key can still delete objects in a standard bucket (no lock), but cannot delete locked objects until the retention period expires; this is the minimum protection for backup data
   c) WORM buckets automatically replicate to a secondary region
   d) Object lock requires a commercial S3 licence

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a targetcli automation script (using the `targetcli-fb` Python API or a here-doc approach) that creates three iSCSI LUNs from three LVM logical volumes, creates one target, creates ACLs for three initiators, and sets CHAP credentials for each from a Ansible Vault-encrypted variables file. The script must be idempotent.
2. Write a performance comparison: mount the same NFS share on a Linux client twice — once with `sync` option and once with `async` — and run fio (4K random write, 60 seconds) on each mount. Record IOPS and throughput. Explain the trade-off between performance and data safety in NFS sync vs async mounts.
3. Research Ceph as a self-hosted unified storage platform. What storage protocols does Ceph support (block, file, object)? What is the minimum number of nodes and OSDs for a production Ceph cluster? How does Ceph handle disk failures (CRUSH algorithm)? Write a comparison of Ceph vs MinIO for a Brewbase deployment that needs both block storage for VMs and object storage for backups.

## 13. Lesson summary

iSCSI presents block devices over Ethernet using the initiator/target model; targetcli configures Linux targets; dm-multipath provides path redundancy for Linux initiators; Windows uses the built-in iSCSI Initiator with MPIO. NFS exports file systems; `root_squash` and `sec=krb5` provide access control; `_netdev` and `timeo` options prevent boot hang. SMB 3 provides Windows-native file sharing with multichannel bandwidth aggregation. Object storage (S3 API) stores objects via HTTP with versioning, object lock and erasure coding; MinIO is the most common self-hosted option. All networked storage belongs on a dedicated VLAN; iSCSI requires CHAP authentication; backup object storage requires object lock (WORM) to protect against ransomware.

## 14. Further learning

- [targetcli documentation](https://github.com/open-iscsi/targetcli-fb)
- [open-iscsi documentation](https://github.com/open-iscsi/open-iscsi)
- [Linux NFS HOWTO](https://linux-nfs.org/wiki/index.php/Main_Page)
- [MinIO documentation](https://min.io/docs/minio/linux/index.html)
