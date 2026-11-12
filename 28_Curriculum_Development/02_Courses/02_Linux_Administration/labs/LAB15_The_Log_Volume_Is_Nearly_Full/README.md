# C02-LAB15 The log volume is nearly full

> Lesson: [C02-L15 LVM - growing storage without downtime](../../lessons/L15_LVM_Growing_Storage_Without_Downtime.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

Create `vg_data` from a new disk with an `lv_logs` volume mounted at `/var/log/brewbase`, fill it to 95% with a provided generator, then grow it online twice, first from free extents and then by adding a second disk with `vgextend`, while a writer process keeps running. Finally claim the free space in `ubuntu-vg`. Success: `df` shows the new sizes and the writer never failed.

## Environment and cost

ubu1 (Ubuntu Server 24.04) with **two new 5 GB virtual disks** (for example `/dev/sdc` and `/dev/sdd`; `/dev/sdb` is the C02-LAB14 data disk). Free. Snapshot `before-lab15` first.

**Rehearsal mode:** run the scripts without `LAB15_DISKS` to use two 1 GiB loop devices instead (what CI does). The `ubuntu-vg` step runs only where `ubuntu-vg` exists.

If `/var/log/brewbase` already holds logs (from C02-LAB13), mounting a new volume there would hide them. Copy them onto the new volume after mounting (step 3 shows how); `cleanup.sh` copies them back.

## Prerequisites

- C02-L15 sections 4 and 7; C02-L14 (fstab, `nofail`).
- Disks attached as in C02-L14 section 4.7.

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | lvm2 2.03.16, e2fsprogs 1.47 (`setup.sh` installs lvm2 if missing) |
| Rocky Linux | 9 | Same commands; newer lvm2 prints different `lvextend -r` messages |
| `files/writer.sh` | course script | Appends a line every 0.2 s; records failed writes in `/var/tmp/c02-lab15-writer.err` |
| `files/fill.sh` | course script | `fill.sh DIR PERCENT`: reserves space with `fallocate` until `df` shows PERCENT% |

## What you will build (sketch)

```text
/dev/sdc ─┐                     ┌─ lv_logs (ext4) ── /var/log/brewbase ◄── lab15-writer (every 0.2 s)
          ├─ vg_data (pool) ────┤
/dev/sdd ─┘  (added in step 6)  └─ free extents → lvextend -r
/dev/sda3 ── ubuntu-vg ── ubuntu-lv (/) + ~half free → lvextend -r (step 7)
```

## Steps

### Step 1: register the disks

```bash
# Ubuntu 24.04 (ubu1)
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
cd ~/c02-labs/LAB15_The_Log_Volume_Is_Nearly_Full
LAB15_DISKS="/dev/sdc /dev/sdd" bash setup.sh       # omit LAB15_DISKS for rehearsal mode
```

`setup.sh` refuses disks that are not empty and prints which disk to use first. Below, `D1` and `D2` stand for the two disks it printed.

### Step 2: PV, VG and LV

```bash
sudo pvcreate D1
sudo vgcreate vg_data D1
sudo lvcreate -n lv_logs -l 60%VG vg_data
sudo pvs; sudo vgs; sudo lvs
```

Why 60%: the remaining 40% stays free for the first online grow.

### Step 3: filesystem, mount, fstab

```bash
sudo mkfs.ext4 -L brewbase-logs /dev/vg_data/lv_logs
sudo mkdir -p /var/log/brewbase /var/lib/c02-lab15/old-logs
sudo cp -a /var/log/brewbase/. /var/lib/c02-lab15/old-logs/       # keep any existing logs
sudo mount /dev/vg_data/lv_logs /var/log/brewbase
sudo cp -a /var/lib/c02-lab15/old-logs/. /var/log/brewbase/
echo '/dev/mapper/vg_data-lv_logs /var/log/brewbase ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab
sudo findmnt --verify && sudo systemctl daemon-reload
df -h /var/log/brewbase
```

### Step 4: start the writer and fill to 95%

```bash
: | sudo tee /var/tmp/c02-lab15-writer.err
sudo systemd-run --unit=lab15-writer /usr/bin/bash "$PWD/files/writer.sh" /var/log/brewbase
sudo bash files/fill.sh /var/log/brewbase 95
```

Watch it in a second terminal: `watch -n1 'df -h /var/log/brewbase; tail -n1 /var/log/brewbase/writer.log'`.

### Step 5: first grow, from free extents

```bash
sudo vgs vg_data
sudo lvextend -r -l +100%FREE vg_data/lv_logs
df -h /var/log/brewbase
```

### Step 6: second grow, with the second disk

```bash
sudo pvcreate D2
sudo vgextend vg_data D2
sudo lvextend -r -l +100%FREE vg_data/lv_logs
sudo lvs -o +devices vg_data
df -h /var/log/brewbase
```

### Step 7: claim the free space in ubuntu-vg

```bash
sudo vgs ubuntu-vg
sudo lvextend -r -l +100%FREE ubuntu-vg/ubuntu-lv
df -h /
```

### Step 8: prove the writer never failed

```bash
systemctl is-active lab15-writer
tail -n 1 /var/log/brewbase/writer.log
cat /var/tmp/c02-lab15-writer.err           # must be empty
bash check.sh
```

## Validation

`check.sh` re-runs itself with `sudo`. Expected (rehearsal mode shows loop devices and smaller sizes):

```text
PASS volume group vg_data exists
PASS vg_data has both disks as PVs (/dev/sdc /dev/sdd )
PASS no free extents left in vg_data: lv_logs uses all of it
PASS lv_logs is 10232 MiB, the whole VG
PASS /var/log/brewbase is mounted from lv_logs
PASS the filesystem grew with the volume (10008 MiB)
PASS /var/log/brewbase is 29% used
PASS fstab mounts /var/log/brewbase at boot with nofail
PASS the writer is still running
PASS the writer recorded no write errors
PASS writer.log was written 0s ago
PASS ubuntu-vg has no unused extents (root LV claimed the space)
All checks passed.
```

(Filesystem sizes are approximate; ext4 keeps some space for its own metadata.)

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `df` unchanged after `lvextend` | `-r` forgotten | `sudo resize2fs /dev/vg_data/lv_logs` |
| `Can't open D2 exclusively` / `excluded by a filter` | The disk has old signatures or is in use | `lsblk -f D2`; if it is the right, unused disk: `sudo wipefs -a D2` |
| `Insufficient free space` | No free extents left | `sudo vgs`; add the second disk first |
| `check.sh`: writer recorded errors | The volume filled to 100% before you grew it, or it was unmounted | Read the error file's timestamps; grow sooner; run `cleanup.sh` and repeat |
| Old brewbase logs missing | Mounted over a non-empty directory without copying | `sudo umount`, copy, mount again (step 3) |
| `ubuntu-vg` not found | You are on rocky1 (VG `rl`) or did not use the default layout | Skip step 7; `check.sh` skips it too |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

`cleanup.sh` stops the writer, unmounts, copies earlier logs back, removes the fstab line, `lv_logs`, `vg_data` and the PV labels, and detaches rehearsal loop devices. The space claimed in `ubuntu-vg` stays with the root filesystem (growing is not undone). Detach the two disks in the hypervisor if you do not need them; C02-LAB17 does not use them.

## Stretch goals

- Repeat with XFS (`mkfs.xfs`) and note which grow tool `-r` calls.
- Leave 1 GiB free and take a snapshot of `lv_logs`; watch its `Data%` rise while the writer runs, then remove it.
- Time C02-SV3 for yourself: the whole procedure from a 95% alert to a persisted, grown volume in under 40 minutes.
