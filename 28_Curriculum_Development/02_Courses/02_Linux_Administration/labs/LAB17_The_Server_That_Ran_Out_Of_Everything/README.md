# C02-LAB17 The server that ran out of everything

> Lesson: [C02-L17 Troubleshooting full disks and memory exhaustion](../../lessons/L17_Troubleshooting_Full_Disks_And_Memory_Exhaustion.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft

## Objective

A setup script fills the filesystem of `/var/log/brewbase` with an unrotated log held open by a running process, exhausts the inodes of the cache volume `/var/cache/brewbase`, and makes `brewbase-orders` leak memory until it is OOM-killed, again and again. Starting only from "orders fail intermittently and the server is slow", restore space and inodes **without rebooting**, stabilise the service, and add rotation and limits. Success: `check.sh` confirms at least 20% free space, free inodes, a healthy service for 10 minutes, and the new logrotate and memory settings.

## Environment and cost

ubu1 (Ubuntu Server 24.04). Free. **Snapshot `before-lab17` first.** In the default ("real") mode the lab fills ubu1's **root filesystem** for ordinary users (root keeps ext4's reserved 5%, so you can still work with `sudo`): that is the realistic version, and other non-root programs on ubu1 may complain while it is full. If you prefer, run `LAB17_SAFE=yes bash setup.sh` and `/var/log/brewbase` gets its own 1 GiB filesystem instead (CI uses this mode). The cache volume is always a small loop-mounted filesystem.

## Prerequisites

- C02-L17 (all of it), C02-L16 (OOM evidence), C02-L14 (df, du, inodes), C02-L13 (the service routine), C02-L12 (logrotate).
- `lsof` is useful: preinstalled on Ubuntu Server; on Rocky `sudo dnf install -y lsof`.

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | systemd 255, logrotate 3.21, lsof 4.95, coreutils 9.4 |
| Rocky Linux | 9 | Same scripts; root filesystem is XFS (no reserved blocks, so real mode leaves nothing for root either: prefer `LAB17_SAFE=yes`) |
| `files/` | course stub | `orders_api.py` (same as LAB13, plus cache options), `tracer.py`, `install.sh` |

## What you will build (sketch)

```text
brewbase-orders (MemoryMax=256M) ── writes ──► /var/log/brewbase/orders.log      (filesystem full)
       │  ORDERS_CACHE_MODE=unbounded         /var/cache/brewbase/order-*.json   (no inodes left)
       └─ OOM-killed every ~30 s
brewbase-tracer ── holds open ──► /var/log/brewbase/trace.log (huge) + trace.log.1 (deleted, still open)
```

## Steps

### Step 1: break the server

```bash
# Ubuntu 24.04 (ubu1)
cd ~/c02-labs/LAB17_The_Server_That_Ran_Out_Of_Everything
bash setup.sh                     # or: LAB17_SAFE=yes bash setup.sh
```

It takes about a minute and ends with ticket BB-2231. Note the time; start your incident timeline.

### Step 2: reproduce and triage

Reproduce both symptoms (`curl /healthz` several times; a `POST /orders` as in lesson section 7.1), then do the 60-second triage from lesson section 4.1: `uptime`, `df -h`, `df -i`, `free -h`, `systemctl --failed`, `journalctl -p err -b -n 30`. Write down every resource that is short.

### Step 3: disk space

Find what fills the filesystem (`du`), compare with `df`, and look for deleted-but-open files (`sudo lsof +L1`). Find out what the holding process is before you act (`systemctl status PID`). Recover the space safely, without deleting anything you have not identified.

### Step 4: inodes

Find the directory with the huge file count (`sudo du --inodes -x /var/cache/brewbase | sort -n | tail`) and decide what is safe to remove. Remove it with `find ... -delete`, not `rm *`.

### Step 5: memory

Use `systemctl status brewbase-orders`, `journalctl -u brewbase-orders` and `sudo journalctl -k | grep -i 'killed process'` to prove the OOM pattern, then find the setting that changed (`/etc/brewbase/orders.env`). Fix the cause, keep `MemoryMax=256M`, add `MemoryHigh=` with a drop-in, reset and restart.

### Step 6: prevention

Add a logrotate policy for `/var/log/brewbase/*.log` (test with `sudo logrotate -d`) and an age rule for the render cache (`/etc/tmpfiles.d/`), as in lesson section 7.6.

### Step 7: verify and wait

Check both symptoms are gone, then wait 10 minutes (the service must not be restarted in that time) and run `bash check.sh`. Finish the incident note.

## Validation

```text
PASS filesystem of /var/log/brewbase has 52% free
PASS no deleted files under /var/log/brewbase are held open
PASS the forgotten tracer is stopped
PASS /var/cache/brewbase inodes 2% used
PASS cache mode is bounded
PASS MemoryMax is set (256 MiB)
PASS MemoryHigh is set (192 MiB)
PASS brewbase-orders has been up 611s without a restart (>= 600s)
PASS service memory is 47 MiB
PASS GET /healthz -> 200
PASS POST /orders -> 201 (log and cache writes work)
PASS logrotate policy /etc/logrotate.d/brewbase covers /var/log/brewbase and parses
All checks passed. Finish the incident note.
```

`check.sh` re-runs itself with `sudo` (it inspects other users' open files). `LAB17_STABLE=120 bash check.sh` shortens the wait for a practice run; the lab requires the full 600 seconds.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| You deleted `trace.log` but `df` still shows the disk full | The tracer still holds it (and `trace.log.1`) open | `sudo lsof +L1`; stop the holder, or truncate through `/proc/PID/fd/N` |
| `rm: Argument list too long` in the cache | Thousands of names expanded by `*` | `find DIR -name 'render-*.tmp' -delete` |
| `sudo` itself fails with "No space left on device" | You are on Rocky (XFS) in real mode: no reserved blocks | Work in another session that is already root, free space first; next time use `LAB17_SAFE=yes` |
| `check.sh` says uptime too short | You restarted the service, or it was killed again | Check `journalctl -k` for new kills; wait 10 minutes |
| The service still OOM-kills after your fix | The env change was not picked up | `sudo systemctl restart brewbase-orders` after editing the env file; check `ORDERS_CACHE_MODE` |
| `logrotate -d` errors | Typo, or permissions on `/var/log/brewbase` (logrotate refuses insecure parents) | Read the message; add `su brewbase brewbase` to the policy if it complains about the parent directory |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

`cleanup.sh` removes the tracer, unmounts the lab filesystems, removes the lab's `brewbase-orders` installation (restoring your own from C02-LAB11 if it was backed up) and the lab's logrotate and tmpfiles files.

## Stretch goals

- Repeat with `LAB17_SAFE=yes` on rocky1 and compare `df` behaviour on XFS (no reserved blocks).
- Write a 10-line script that prints the top five directories by size and by inode count for a given filesystem, and the deleted-but-open files on it.
- Force a rotation (`sudo logrotate -f /etc/logrotate.d/brewbase`) and show the compressed files and that the service kept writing.
