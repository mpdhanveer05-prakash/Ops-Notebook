# C02-LAB14 Add a data disk to ubu1

> Lesson: [C02-L14 Disks, partitions and filesystems](../../lessons/L14_Disks_Partitions_And_Filesystems.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

Attach a new 5 GB virtual disk to ubu1, partition it with GPT, create an XFS filesystem, mount it at `/srv/brewbase-data` by UUID with `nofail`, move the shared directory `/srv/brewbase-shared` (C02-LAB07) onto it, and reboot. Success: after the reboot `findmnt` shows the mount and `check.sh` finds every shared file with its owner, group and permissions intact.

## Environment and cost

ubu1 (Ubuntu Server 24.04) and your hypervisor. Free; the new disk uses at most 5 GB on the host (dynamically allocated). **Take a snapshot `before-lab14` first** (C01-L06): storage changes are where mistakes are expensive.

**Rehearsal mode:** if you want to practise first, or cannot add a disk, run the scripts without `LAB14_DISK`: they use a 1 GiB file attached as a loop device (`/dev/loopN`, partitions `/dev/loopNp1`). Every step is the same except the hypervisor and the reboot; a loop device does not come back after a reboot, so the reboot test needs the real disk. CI uses rehearsal mode.

## Prerequisites

- C02-L14 sections 4 and 7.
- `/srv/brewbase-shared` from C02-LAB07. If it is missing, `setup.sh` creates a small stand-in (group `ops`, mode 2770, two files).

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | util-linux 2.39, parted 3.6, xfsprogs 6.6 (installed by `setup.sh` if missing) |
| Rocky Linux | 9 | Same commands; add `restorecon` (SELinux) |
| Hypervisor | VirtualBox 7.x, Hyper-V or UTM | To create and attach the 5 GB disk |

## What you will build (sketch)

```text
/dev/sdb (5 GB, new) ── GPT ── /dev/sdb1 ── XFS "brewbase-data" (UUID=...)
                                               │ mounted at /srv/brewbase-data (fstab: UUID=..., nofail)
                                               └── shared/   <── /srv/brewbase-shared (symlink)
```

## Steps

### Step 1: attach the disk (host)

Shut ubu1 down. Add a new 5 GB, dynamically allocated disk on the SATA (VirtualBox), SCSI (Hyper-V) or VirtIO (UTM) controller, as in lesson section 4.7. Boot ubu1.

### Step 2: find it and register it with the lab

```bash
# Ubuntu 24.04 (ubu1)
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
cd ~/c02-labs/LAB14_Add_A_Data_Disk_To_Ubu1
LAB14_DISK=/dev/sdb bash setup.sh          # use YOUR disk name; omit LAB14_DISK for rehearsal mode
```

```text
setup: ready. Disk to use: /dev/sdb  (real mode)
NAME SIZE TYPE FSTYPE MOUNTPOINTS
sdb    5G disk
Shared directory to move: /srv/brewbase-shared (3 entries recorded)
```

`setup.sh` refuses a disk that has partitions or any signature, and records the shared directory's current owners, groups, modes and sizes so `check.sh` can prove the move changed nothing.

### Step 3: partition with GPT

Use `sudo fdisk /dev/sdb` (`g`, `n`, Enter three times, `p`, `w`) or `sudo parted -s /dev/sdb mklabel gpt mkpart brewbase-data xfs 1MiB 100%`. Check with `lsblk /dev/sdb`: you should see `sdb1` of about 5G.

### Step 4: create XFS and mount it by hand

```bash
lsblk -f /dev/sdb
sudo mkfs.xfs -L brewbase-data /dev/sdb1
sudo mkdir -p /srv/brewbase-data
sudo mount /dev/sdb1 /srv/brewbase-data && findmnt /srv/brewbase-data
```

### Step 5: persist it in /etc/fstab by UUID, and test

```bash
sudo cp -a /etc/fstab /etc/fstab.bak
uuid=$(sudo blkid -s UUID -o value /dev/sdb1)
echo "UUID=$uuid /srv/brewbase-data xfs defaults,nofail 0 0" | sudo tee -a /etc/fstab
sudo umount /srv/brewbase-data
sudo findmnt --verify && sudo systemctl daemon-reload && sudo mount -a
findmnt /srv/brewbase-data
```

Expected: `Success, no errors or warnings detected` and the mount line. Do not continue until both appear.

### Step 6: move the shared directory

```bash
sudo cp -a /srv/brewbase-shared /srv/brewbase-data/shared
sudo diff -r /srv/brewbase-shared /srv/brewbase-data/shared && echo identical
sudo rm -rf /srv/brewbase-shared
sudo ln -s /srv/brewbase-data/shared /srv/brewbase-shared
ls -ld /srv/brewbase-shared /srv/brewbase-data/shared
```

On rocky1 add `sudo restorecon -Rv /srv/brewbase-data`.

### Step 7: check, reboot, check again

```bash
bash check.sh
sudo reboot
# after logging in again:
findmnt /srv/brewbase-data
cd ~/c02-labs/LAB14_Add_A_Data_Disk_To_Ubu1 && bash check.sh
```

## Validation

`check.sh` re-runs itself with `sudo`. Expected after the reboot:

```text
PASS /dev/sdb has a GPT partition table
PASS /srv/brewbase-data is mounted from /dev/sdb1
PASS /srv/brewbase-data is XFS
PASS /dev/sdb1 is a partition of /dev/sdb
PASS fstab entry uses UUID=
PASS fstab entry has nofail
PASS fstab UUID matches the mounted partition
PASS findmnt --verify accepts the entry
PASS /srv/brewbase-shared now lives on the data disk (/srv/brewbase-data/shared)
PASS all 3 entries kept their names, owners, groups, modes and sizes
All checks passed. If this is the real disk: reboot, then run check.sh again.
```

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup: /dev/sdb is not empty` | Wrong disk, or a disk reused from another lab | Check `lsblk -f`; for a reused lab disk only: `sudo wipefs -a /dev/sdb` |
| No new disk in `lsblk` | Attached to the wrong VM or controller, or VM not restarted | Check the hypervisor settings; boot again |
| `mkfs.xfs: /dev/sdb1 appears to contain an existing filesystem` | The partition was used before | Make sure it is the right one, then `-f` |
| ubu1 stops in emergency mode after the reboot | An fstab mistake without `nofail` | Console login, `sudo cp /etc/fstab.bak /etc/fstab`, reboot; see C02-L23 |
| `check.sh` reports differences after the move | Copied without `-a`, or files changed meanwhile | Compare with `diff`; copy again with `cp -a` |
| Rehearsal mode: mount missing after reboot | Loop devices are not recreated at boot | Expected; `nofail` let the boot continue. Run `cleanup.sh` |

## Cleanup

Keep the disk for later labs (C02-LAB17 and the C02-SV1 specification use a data disk). To undo the lab, for example after rehearsal mode:

```bash
bash cleanup.sh                       # real disk: filesystem stays on it unless LAB14_WIPE=yes
bash check.sh --cleaned
```

`cleanup.sh` copies the shared directory back to `/srv/brewbase-shared`, unmounts the disk, removes the lab's fstab lines, and detaches the rehearsal loop device. Detach and delete the virtual disk in the hypervisor if you no longer need it.

## Stretch goals

- Repeat on rocky1 with the change-record assignment from the lesson.
- Replace the symlink with a bind mount line in fstab (`/srv/brewbase-data/shared /srv/brewbase-shared none bind,nofail 0 0`) and explain when a bind mount is preferable.
- Create an ext4 filesystem on a second loop device and compare `df -i` and `df -h` with the XFS one.
