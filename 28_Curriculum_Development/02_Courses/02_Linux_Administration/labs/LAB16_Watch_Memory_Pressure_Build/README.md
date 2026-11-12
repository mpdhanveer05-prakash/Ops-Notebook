# C02-LAB16 Watch memory pressure build

> Lesson: [C02-L16 Memory, swap and the OOM killer](../../lessons/L16_Memory_Swap_And_The_OOM_Killer.md) · Tier: `local-vm` · Cost: free · About 40 minutes · Status: draft

## Objective

Add a 1 GiB swap file, tune `vm.swappiness`, then run a provided memory-eater twice: once inside a systemd `MemoryMax` limit and once without any limit. Watch `free` and `vmstat` during each run and find each resulting OOM event in the journal. Success: a short report showing when swap was used, which process was killed in each case and why.

## Environment and cost

ubu1 (Ubuntu Server 24.04, 2 GB RAM as built in C02-LAB02). Free. The unlimited run makes ubu1 very slow for a minute or two and ends with the kernel killing the eater; nothing else should be harmed, but **take a snapshot `before-lab16`** and close other work on the VM first. Do not run the unlimited part on a machine you care about.

The lab's swap file is called `/swapfile-lab16` so it never collides with the installer's `/swap.img` or a `/swapfile` you created yourself.

## Prerequisites

- C02-L16 sections 4 and 7; C02-L11 (systemd resource controls).
- Two SSH sessions or terminals on ubu1 (one to run, one to watch).

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS, kernel 6.8, systemd 255, procps 4.0 | `free`, `vmstat`, `ps` |
| Rocky Linux | 9, kernel 5.14, systemd 252, procps-ng 3.3 | Same commands; on XFS the script falls back to `dd` if `swapon` rejects a fallocated file |
| `files/eater.py` | course script | `--target MiB`, `--step MiB`, `--interval s`, `--hold s`; touches every page it allocates |

## What you will build (sketch)

```text
RAM (about 1.9 GiB usable) + swap (/swap.img + /swapfile-lab16, 1 GiB)
  run 1: lab16-limited.service  MemoryMax=200M MemorySwapMax=0  -> cgroup OOM kill at ~200 MiB
  run 2: lab16-unlimited.service (no limit)                     -> RAM fills, swap fills, global OOM kill
watch:  free -h -s 1   |   vmstat 1   |   journalctl -k -f
```

## Steps

### Step 1: record the starting point

```bash
# Ubuntu 24.04 (ubu1)
cd ~/c02-labs/LAB16_Watch_Memory_Pressure_Build
bash setup.sh
```

Copy the `free -h` and `swapon --show` output into your report as "before".

### Step 2: add the swap file

```bash
sudo fallocate -l 1G /swapfile-lab16
sudo chmod 600 /swapfile-lab16
sudo mkswap /swapfile-lab16
sudo swapon /swapfile-lab16
echo '/swapfile-lab16 none swap sw 0 0' | sudo tee -a /etc/fstab
swapon --show; free -h
```

If `swapon` says the file has holes (possible on some filesystems), recreate it with `sudo dd if=/dev/zero of=/swapfile-lab16 bs=1M count=1024` and repeat `chmod`, `mkswap`, `swapon`.

### Step 3: set vm.swappiness persistently

```bash
sysctl vm.swappiness
echo 'vm.swappiness = 10' | sudo tee /etc/sysctl.d/99-c02-swappiness.conf
sudo sysctl -p /etc/sysctl.d/99-c02-swappiness.conf
```

### Step 4: run 1, inside a limit

In terminal B start watching: `vmstat 1`. In terminal A:

```bash
sudo systemd-run --wait --unit=lab16-limited -p MemoryMax=200M -p MemorySwapMax=0 \
  /usr/bin/python3 "$PWD/files/eater.py" --target 600 --interval 0.2 --hold 5
```

```text
Running as unit: lab16-limited.service; invocation ID: ...
Finished with result: oom-kill
Main processes terminated with: code=killed/status=KILL
Service runtime: 1.1s
...
```

Then collect the evidence: `systemctl status lab16-limited --no-pager`, `journalctl -u lab16-limited --no-pager | tail`, `sudo journalctl -k --no-pager | grep -i -A2 'oom' | tail -n 20`. Note: did `vmstat` show any `si`/`so` activity? Why not?

### Step 5: run 2, without a limit (lab VM only)

Terminal B: `free -h -s 1` (or `vmstat 1`). Terminal C (optional): `sudo journalctl -k -f`. Terminal A:

```bash
sudo systemd-run --wait --unit=lab16-unlimited /usr/bin/python3 "$PWD/files/eater.py" --target 5000 --interval 0.2 --hold 5
```

Watch `available` fall, `buff/cache` shrink, then `Swap used` rise and `si`/`so` jump, until the kernel kills the eater. Record the times. Then collect the same evidence as in step 4.

### Step 6: write the report

Half a page: before/after `free`; when swap started to be used in run 2 (and why not in run 1); for each run which process was killed, by which mechanism (cgroup limit or whole system), the key kernel log line, and the systemd `Result`. `bash solution.sh` produces a reference report in `/var/lib/c02-lab16/report.txt` if you want to compare afterwards.

## Validation

```bash
bash check.sh
```

```text
PASS /swapfile-lab16 is active (1024 MiB)
PASS /swapfile-lab16 has mode 600
PASS /etc/fstab activates /swapfile-lab16 at boot
PASS vm.swappiness is 10 now
PASS vm.swappiness=10 is persisted in /etc/sysctl.d
PASS lab16-limited ended with Result=oom-kill
PASS the kernel log shows a memory-cgroup OOM kill
All checks passed. Add your observations (free, vmstat) to the report.
```

The unlimited run is not checked by the script (it is the part CI cannot do); your report is the evidence for it.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup: /swapfile-lab16 already exists` | Left over from an earlier attempt not made by this lab's scripts | `sudo swapoff /swapfile-lab16; sudo rm /swapfile-lab16` |
| `swapon: ... insecure permissions 0644` | `chmod 600` skipped | `sudo chmod 600 /swapfile-lab16` |
| Run 1 never gets killed, just slows | `MemorySwapMax=0` missing, so the cgroup swaps instead | Add `-p MemorySwapMax=0` |
| `Failed to start transient service unit: Unit lab16-limited.service already exists` | The failed unit from the last run is still loaded | `sudo systemctl reset-failed lab16-limited` |
| ubu1 unresponsive for minutes in run 2 | Heavy swapping before the kill (thrashing) | Wait; it ends with the kill. If stuck over 5 minutes, power-cycle the VM and use the snapshot |
| SSH session dropped in run 2 | Very rare: the OOM killer chose another process | Note it in the report: a reason for limits on services |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

`cleanup.sh` turns off and deletes `/swapfile-lab16`, removes its fstab line and the sysctl file, restores the original `vm.swappiness`, and clears the eater units. Keep the snapshot until you have finished C02-LAB17.

## Stretch goals

- Repeat run 1 without `MemorySwapMax=0` and with `MemoryHigh=150M` added; describe how the behaviour changes.
- Run the eater with `-p OOMScoreAdjust=-900` in run 2 alongside a second eater with the default; which one dies?
- Compare `ps -o pid,rss,vsz,comm` of the eater with `smem -k` (install `smem`) for the same process.
