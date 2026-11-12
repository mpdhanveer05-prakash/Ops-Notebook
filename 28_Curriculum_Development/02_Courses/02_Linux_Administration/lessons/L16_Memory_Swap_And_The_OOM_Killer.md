---
id: C02-L16
course: C02
module: C02-M5
title: Memory, swap and the OOM killer
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C02-L10]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 LTS (ubu1), kernel 6.8, procps 4.0", "Rocky Linux 9 (rocky1), kernel 5.14, procps-ng 3.3", "free, vmstat, ps, swapon, mkswap, sysctl", "systemd-run and systemd resource controls (systemd 255 / 252)", "journalctl -k", "smem (optional)", "Python 3 (the lab's memory-eater)"]
diagrams: []
labs: [C02-LAB16]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Memory, swap and the OOM killer

## 1. Lesson introduction

A colleague runs `free -h` on ubu1, sees `free 112Mi` out of `1.9Gi`, and messages the team: "the server is out of memory, we need a bigger VM". Another colleague looks at the same output and says everything is fine. One of them is right, and the difference is one column. Later that week, `brewbase-orders` disappears in the middle of the night; the journal for the service says only `Failed with result 'oom-kill'`. Who killed it, why that process and not another, and would a memory limit have helped or made it worse?

Memory is the resource administrators misread most often. Linux deliberately uses "free" memory as a disk cache, so low "free" is normal; the number that matters is **available**. When memory really runs short, Linux first pushes rarely used pages to **swap**, and if that is not enough, the kernel's **out-of-memory (OOM) killer** chooses a process and kills it to save the system. systemd lets you draw a smaller box around one service with `MemoryMax=`, so the OOM killer acts inside that box instead of picking a victim from the whole server.

This lesson teaches you to read `free`, `/proc/meminfo` and `vmstat` correctly, to find which processes use memory (RSS versus VSZ), to add and tune swap, and to recognise and explain an OOM kill. The next lesson (C02-L17) uses all of it to troubleshoot a service that keeps being killed.

## 2. Prerequisites

- You can list processes with `ps` and `top`, and you know what PID, RSS and VIRT columns are in outline (C02-L10).
- You can run and inspect a systemd service, including `MemoryMax=` (C02-L11), and query the journal (C02-L12).
- You know the difference between RAM, swap and storage, and what a page cache is in outline (C01-L02, C01-L03).
- You can edit fstab safely (C02-L14).

**Self-check:**

1. What is the difference between RAM and swap, and which is faster?
2. In `top`, what is the difference between `RES` and `VIRT`?
3. What does `MemoryMax=256M` in a unit file do?

## 3. Learning objectives

After this lesson you will be able to:

1. **Interpret** `free`, `/proc/meminfo` and `vmstat` output, distinguishing used, free, cached and available memory.
2. **Create** and enable a swap file that persists across reboots, and **tune** `vm.swappiness` with `sysctl.d`, explaining the trade-offs.
3. **Identify** the processes using the most memory by RSS, and **explain** RSS versus VSZ.
4. **Recognise** an OOM-killer event in the kernel log, explain how the victim is chosen (`oom_score`, `oom_score_adj`), and explain how a systemd `MemoryMax=` limit changes which process dies.

## 4. Conceptual explanation

### 4.1 Refresher: physical memory, virtual memory and pages

*Refresher (C01-L03):* every process sees its own **virtual address space**; the kernel maps the parts it actually uses onto **physical memory** (RAM) in fixed-size **pages** (4 KiB on x86-64). Pages that hold a file's contents (program code, libraries, data the process read) are **file-backed**: the kernel can drop them and read them again from disk later. Pages that hold data the process created (its heap and stack) are **anonymous**: they exist nowhere else, so the only way to free their RAM is to write them to **swap**.

Linux also keeps recently read and written file data in RAM, the **page cache**, so the next read is fast. The page cache grows into any RAM that processes are not using and shrinks immediately when they need it. Unused RAM is wasted RAM, so on a healthy server "free" memory is small and the cache is large.

### 4.2 Reading `free`

```bash
# Ubuntu 24.04 and Rocky 9
free -h
```

```text
               total        used        free      shared  buff/cache   available
Mem:           1.9Gi       412Mi       112Mi       1.1Mi       1.4Gi       1.4Gi
Swap:          2.0Gi          0B       2.0Gi
```

| Column | Meaning |
|---|---|
| `total` | RAM the kernel can use (a little less than the VM's 2 GB: firmware and the kernel's own reservations) |
| `used` | Memory in use that is not free and not easily reclaimable cache (the exact formula has changed between procps versions; do not add columns yourself) |
| `free` | RAM holding nothing at all. Small is **normal** |
| `shared` | Memory in `tmpfs` and shared memory segments |
| `buff/cache` | Page cache plus kernel buffers and reclaimable kernel caches: mostly reusable on demand |
| `available` | The kernel's **estimate of how much memory new work can get without swapping**: free plus the cache it can reclaim. **This is the number to watch** |

So the colleague who saw 112Mi free and panicked read the wrong column: 1.4Gi is available. A server is short of memory when **available** is low and keeps falling, and especially when swap activity rises at the same time (section 4.4). `free -h -s 2` repeats every two seconds; `-m` shows MiB.

### 4.3 `/proc/meminfo`, the source

`free` reads `/proc/meminfo`, a text file the kernel generates on every read. The fields worth knowing:

| Field | Meaning |
|---|---|
| `MemTotal`, `MemFree` | Total usable RAM; completely unused RAM |
| `MemAvailable` | The "available" estimate above |
| `Buffers`, `Cached` | Kernel buffers; page cache (file data in RAM) |
| `SwapCached` | Pages that were swapped out and read back, still also in swap |
| `AnonPages` | Anonymous memory of processes (heap, stack): what must go to swap if RAM is short |
| `Shmem` | Shared memory and tmpfs (counted in Cached but **not** freely reclaimable) |
| `SReclaimable` | Kernel slab caches that can be reclaimed (part of buff/cache) |
| `Dirty` | Modified file data not yet written to disk |
| `SwapTotal`, `SwapFree` | Swap size and unused swap |
| `Committed_AS` | How much memory processes have been promised in total, often far more than RAM (section 4.6) |

```bash
grep -E '^(MemTotal|MemFree|MemAvailable|Cached|AnonPages|SwapTotal|SwapFree):' /proc/meminfo
```

Values are in kB (the kernel means KiB).

### 4.4 `vmstat`: memory over time

`free` is a snapshot. `vmstat 1` prints a line every second; the first line is an average since boot, so ignore it.

```text
procs -----------memory---------- ---swap-- -----io---- -system-- ------cpu-----
 r  b   swpd   free   buff  cache   si   so    bi    bo   in   cs us sy id wa st
 1  0      0 114688  41216 1427340    0    0     2     9   95  160  1  1 98  0  0
```

| Column | Meaning |
|---|---|
| `r`, `b` | Processes runnable (waiting for CPU); blocked in uninterruptible sleep (usually waiting for disk) |
| `swpd` | KiB of swap in use |
| `free`, `buff`, `cache` | KiB free, buffers, page cache |
| **`si`, `so`** | KiB per second **swapped in** from disk and **swapped out** to disk |
| `bi`, `bo` | Blocks read from and written to block devices per second |
| `wa` | % of CPU time waiting for I/O |

The memory-pressure signature is **sustained non-zero `si` and `so`**, with `free` and `cache` low and `wa` rising. Some swap *in use* (`swpd` > 0) with `si`/`so` at zero is harmless: rarely used pages were moved out once and nobody needs them back. Newer procps versions (Ubuntu 24.04) add a `gu` (guest) column at the end; ignore it.

### 4.5 Which process uses the memory: RSS and VSZ

Every process has two size figures, and confusing them leads to wrong conclusions:

- **VSZ** (virtual size, `VIRT` in `top`): the size of the process's whole virtual address space, everything it has mapped: code, libraries, reserved but unused heap, memory-mapped files. It is often huge and mostly **not** in RAM. A Java or Go program with VSZ of several gigabytes on a 2 GB server is normal.
- **RSS** (resident set size, `RES` in `top`): the part of the process that is **in RAM right now**, in KiB. This is the number to rank by.

```bash
# Ubuntu 24.04 and Rocky 9
ps -eo pid,user,rss,vsz,comm --sort=-rss | head -n 6
```

```text
    PID USER       RSS    VSZ COMMAND
   2471 brewbase 41380 393712 python3
    812 root     27456 110220 unattended-upgr
    655 root     24320 289972 multipathd
      1 root     13184  22412 systemd
    731 root     12800  33208 systemd-journal
```

`--sort=-rss` sorts by RSS, largest first (the `-` means descending). RSS has one weakness: memory **shared** between processes (libraries, shared memory) is counted in full in each of them, so adding up RSS over-counts. **PSS** (proportional set size) divides each shared page among the processes sharing it. The tool `smem` reports PSS (`sudo apt install smem` on Ubuntu; EPEL on Rocky). For a single service, systemd's view is the most honest: `systemctl status UNIT` shows `Memory:` for the service's whole cgroup, and `systemd-cgtop` ranks services by memory.

### 4.6 Swap: why, how much, and swappiness

**Swap** is disk space used as an overflow for anonymous pages. When RAM is short, the kernel moves pages that have not been used for a while to swap ("swap out") and reads them back when touched ("swap in"). Swap is thousands of times slower than RAM, so heavy swapping makes everything slow; but a modest amount of swap lets the kernel move away memory that is allocated and never touched, and it buys time before the OOM killer acts.

**Swap file or swap partition?** Both work. A **swap file** is easier: no partitioning, resizable, and the default on Ubuntu Server 24.04 (`/swap.img`, sized by the installer). Rocky Linux 9's installer creates a swap **logical volume** (`/dev/mapper/rl-swap`). Create a swap file like this:

```bash
# Ubuntu 24.04 and Rocky 9
sudo fallocate -l 1G /swapfile           # reserve 1 GiB (on some filesystems use: dd if=/dev/zero of=/swapfile bs=1M count=1024)
sudo chmod 600 /swapfile                 # swap can contain any process's memory: root only
sudo mkswap /swapfile                    # write the swap signature
sudo swapon /swapfile                    # use it now
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab   # and at every boot
swapon --show
```

**How much?** There is no universal rule. For servers, a common modern practice is a small amount (from 1 GiB up to the size of RAM for small VMs) as a safety buffer, plus alerting on swap *activity*. Hibernation (laptops) needs swap at least the size of RAM; servers do not hibernate. Some platforms disable swap on purpose: Kubernetes nodes historically required it off, and newer Kubernetes versions support swap only with specific configuration (C15).

**`vm.swappiness`** (0-200, default **60**) tells the kernel how willing it is to swap anonymous memory compared with dropping page cache when it needs to reclaim memory. Lower values (for example 10) prefer dropping cache and keep application memory in RAM longer; higher values swap more eagerly and keep more cache. It does **not** mean "start swapping when memory is X% used". For a server whose applications should stay responsive, 10 is a common choice; databases often document their own recommendation.

```bash
# Ubuntu 24.04 and Rocky 9
sysctl vm.swappiness                                        # read the current value
echo 'vm.swappiness = 10' | sudo tee /etc/sysctl.d/99-swappiness.conf
sudo sysctl -p /etc/sysctl.d/99-swappiness.conf             # apply the file now (sysctl --system applies all)
```

`sysctl -w vm.swappiness=10` changes it until the next reboot only; the file in `/etc/sysctl.d/` makes it permanent.

### 4.7 Overcommit, briefly

Linux lets processes **allocate** more memory than exists (`Committed_AS` can exceed RAM plus swap), because most programs never use all they reserve. This **overcommit** (default policy `vm.overcommit_memory = 0`, a heuristic) is why allocation rarely fails with an error. The consequence: when processes do touch more memory than can be provided, the shortage is discovered late, at the moment a page is needed, and the only way out is to free memory by force. That is the OOM killer's job.

### 4.8 The OOM killer

When the kernel cannot find a free page even after reclaiming cache and swapping out, it invokes the **OOM killer**. It:

1. Computes a **badness** value for each candidate process: roughly the share of RAM plus swap the process uses (its RSS, its swapped-out pages and its page tables), in thousandths of the total, **plus `oom_score_adj`**.
2. Kills the process with the highest badness with SIGKILL (no chance to clean up), and logs it in the kernel log.
3. Frees that process's memory, and the system continues.

`oom_score_adj` (-1000 to +1000) is how administrators and service managers bias the choice: +1000 makes a process the first victim, -1000 exempts it entirely. In a unit file, `OOMScoreAdjust=` sets it for a service. You can read both values per process:

```bash
cat /proc/2471/oom_score /proc/2471/oom_score_adj
```

Worked example (calculated with Python): a VM with 2 GiB RAM and 1 GiB swap (3,072 MiB in total). A process with 1,200 MiB resident, 300 MiB in swap and 3 MiB of page tables uses 1,503 / 3,072 = 0.489 of the total: badness about **489**. With `oom_score_adj = 500` its badness becomes 989 and it is almost certainly chosen; with -500 it is below zero and very unlikely to be chosen. On current kernels, `/proc/PID/oom_score` shows a rescaled form of the same idea, `(1000 + badness) x 2/3`: 992 for the first case, 1326 with +500, 659 with -500. An idle process shows about 666 there. You compare the numbers; you do not need the formula.

The OOM killer leaves clear evidence in the **kernel log** (`journalctl -k`, `dmesg`):

```text
kernel: python3 invoked oom-killer: gfp_mask=0x140dca(GFP_HIGHUSER_MOVABLE|__GFP_COMP|__GFP_ZERO), order=0, oom_score_adj=0
kernel: Out of memory: Killed process 3118 (python3) total-vm:3159524kB, anon-rss:1712340kB, file-rss:2048kB, shmem-rss:0kB, UID:0 pgtables:3420kB oom_score_adj:0
```

The first line names the process that **asked** for memory when none was left (not necessarily the victim); the "Killed process" line names the **victim**, its sizes and its `oom_score_adj`. Between them the kernel prints a long memory report you can usually skip.

### 4.9 systemd memory limits change who dies

On cgroup v2 (both lab distributions; C02-L11), every service runs in its own **cgroup**, and systemd can limit it:

| Setting | Effect |
|---|---|
| `MemoryHigh=` | Soft limit: above it, the kernel reclaims the cgroup's memory aggressively and slows it down |
| `MemoryMax=` | Hard limit: if the cgroup cannot be kept below it, the **OOM killer runs inside that cgroup only** |
| `MemorySwapMax=` | Limit on swap the cgroup may use; `0` means none, so `MemoryMax=` becomes a hard RAM limit |
| `OOMScoreAdjust=` | Sets `oom_score_adj` for the service's processes (affects whole-system OOM choices) |
| `OOMPolicy=` | What systemd does after a process of the unit is OOM-killed; the default `stop` stops the unit, which `Restart=on-failure` can then restart |

The difference in practice:

- **Without a limit**, a leaking service grows until the **whole server** runs out. Everything slows down (swapping), and then the OOM killer picks the process with the highest badness, which is usually the leaking one, but can be your database, or occasionally something like `sshd` if the leak is spread over many small processes.
- **With `MemoryMax=`**, the leak hits the service's own ceiling first. The kernel kills a process **inside that cgroup** (log line `Memory cgroup out of memory: Killed process ...`), the rest of the server never notices, and systemd records **`Result: oom-kill`** for the unit: `brewbase-orders.service: A process of this unit has been killed by the OOM killer.` and `Failed with result 'oom-kill'.`

A limit does not fix a leak; it contains the damage and makes the cause obvious. If swap is available, a cgroup at `MemoryMax=` may swap instead of being killed, which makes it slow rather than dead; `MemorySwapMax=0` turns that off when you want a clean failure.

Some systems also run **systemd-oomd**, a user-space daemon that kills cgroups earlier, based on memory pressure, before the kernel's OOM killer would act. Ubuntu Desktop enables it; on Ubuntu Server 24.04 and Rocky Linux 9 it is not active by default (check with `systemctl status systemd-oomd`). If you see kills logged by `systemd-oomd` rather than the kernel, that is why.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Page cache | File data kept in RAM for speed; reclaimable | Used memory |
| Available memory | Estimate of memory obtainable without swapping | Free memory |
| Anonymous memory | Process data with no file behind it; needs swap to leave RAM | Page cache |
| RSS | Part of a process in RAM now | VSZ (all mapped address space) |
| PSS | RSS with shared pages divided among sharers | RSS |
| Swap | Disk space used as overflow for anonymous pages | Page cache |
| `vm.swappiness` | Preference between swapping anonymous memory and dropping cache | A "start swapping at X%" threshold |
| Overcommit | Allocating more memory than exists, relying on it not all being used | A bug |
| OOM killer | Kernel mechanism that kills a process when memory cannot be found | systemd-oomd (user space) |
| `oom_score_adj` | Bias from -1000 (never kill) to +1000 (kill first) | `nice` (CPU priority) |
| `MemoryMax=` | Hard cgroup memory limit; OOM kill inside the cgroup | `MemoryHigh=` (throttling) |

## 5. Architecture and working principles

What the kernel does as memory demand rises, in order:

1. **Plenty of memory.** New allocations take free pages. Spare RAM fills with page cache; `free` shrinks, `available` stays high.
2. **Free pages run low.** The kernel's reclaim (the `kswapd` thread in the background, or the allocating process itself under pressure) frees memory: it drops clean page cache first (cheap, it can be re-read), writes dirty cache to disk, and swaps out anonymous pages that have not been used recently. `vm.swappiness` sets the balance between the last two.
3. **Swap in use.** As long as swapped-out pages stay unused, nothing slows down. When processes keep touching them, pages move in and out constantly (`si`/`so` high): **thrashing**. The system is still alive but very slow.
4. **Nothing left to reclaim.** RAM is full of memory that cannot be dropped and swap is full (or absent). The allocation cannot be satisfied: the **OOM killer** chooses and kills a victim.

A cgroup with `MemoryMax=` goes through the same stages **inside its own limit**: the kernel reclaims the cgroup's cache, swaps its pages (unless `MemorySwapMax=0`), and finally OOM-kills inside the cgroup. The rest of the machine stays in stage 1.

**Working principles:**

- **Watch available memory and swap activity, not free memory and swap size.**
- **RSS ranks processes; the cgroup total (`systemctl status`) measures a service.**
- **Swap is a buffer, not capacity.** A server that needs swap continuously to do its normal work needs more RAM or less load.
- **Every OOM kill leaves evidence** in the kernel log, and for systemd services, in the unit's result.
- **Limits move the blast radius.** A `MemoryMax=` turns "the whole server falls over" into "one service restarts", which is almost always better, and easier to diagnose.

## 6. Real-world engineering examples

**The "memory is full" ticket.** A monitoring dashboard built on `MemFree` alerts every night when backups read large files and the page cache grows. Engineers learn to ignore the alert, and miss the night a real leak starts. The team rebuilds the alert on `MemAvailable` below 10% plus sustained swap-in activity, and the noise stops. Correct metrics matter more than more metrics (C25).

**The database that was chosen.** A server runs a database and a reporting job. The reporting job occasionally loads a huge result set into memory; one evening it does so while the database is busy, the server runs out of memory, and the OOM killer kills the database, the biggest process, rather than the job that caused the shortage. The fix is twofold: the reporting job runs in its own systemd unit with `MemoryMax=` so it can only hurt itself, and the database gets `OOMScoreAdjust=-500` as a second line of defence.

**The leak that restarted quietly.** A team caps a web service at `MemoryMax=512M` with `Restart=on-failure`. A slow memory leak now produces an OOM kill and a restart every six hours, and users see a few failed requests each time. Nobody notices for weeks, because the service is "always up". The kernel and journal recorded every event (`Result: oom-kill`). The team adds an alert on OOM kills per unit, and the developers fix the leak. A limit contains a problem; somebody still has to read the evidence. That is C02-L17's scenario.

## 7. Technical demonstration

Everything runs on **ubu1 (Ubuntu Server 24.04, 2 GB RAM)**; Rocky Linux is identical unless noted. The lab's memory-eater (`files/eater.py`) allocates memory in 50 MiB steps and writes into every page, so the memory really becomes resident.

> **About the outputs:** the eater's progress lines are from running the script; the kernel, systemd and `free`/`vmstat` lines follow the formats of Linux 6.8, systemd 255 and procps 4.0 but have not been captured from a VM by the authors. Numbers will differ on your VM.

### 7.1 Look before you change anything

```bash
# Ubuntu 24.04 (ubu1)
free -h
swapon --show
sysctl vm.swappiness
```

```text
               total        used        free      shared  buff/cache   available
Mem:           1.9Gi       398Mi       1.1Gi       1.1Mi       524Mi       1.5Gi
Swap:          2.0Gi          0B       2.0Gi
NAME      TYPE SIZE USED PRIO
/swap.img file   2G   0B   -2
vm.swappiness = 60
```

The installer created `/swap.img` (its size depends on your RAM and disk). On rocky1, `swapon --show` lists `/dev/dm-1` (the `rl-swap` logical volume) instead.

### 7.2 Add a swap file and tune swappiness

Use the commands from section 4.6 (`fallocate`, `chmod 600`, `mkswap`, `swapon`, the fstab line, and the `sysctl.d` file), then:

```bash
swapon --show
cat /proc/sys/vm/swappiness
```

```text
NAME      TYPE SIZE USED PRIO
/swap.img file   2G   0B   -2
/swapfile file   1G   0B   -3
10
```

Each swap area has a **priority**; the kernel fills higher priorities first, and areas with equal priority are used in turn. `sudo swapon -p 10 /swapfile` (or `pri=10` in fstab) would make the new file preferred.

### 7.3 Run the eater inside a limit

```bash
# Ubuntu 24.04 and Rocky 9, from the LAB16 folder
sudo systemd-run --wait --unit=lab16-limited -p MemoryMax=200M -p MemorySwapMax=0 \
  /usr/bin/python3 "$PWD/files/eater.py" --target 600 --interval 0.2 --hold 5
journalctl -u lab16-limited --no-pager | tail -n 6
sudo journalctl -k --no-pager | grep -E 'oom-killer|Killed process' | tail -n 2
```

```text
Running as unit: lab16-limited.service; invocation ID: 3d0e...
Finished with result: oom-kill
Main processes terminated with: code=killed/status=KILL
python3[4120]: eater: allocated 100 MiB, VmRSS 109 MiB
python3[4120]: eater: allocated 150 MiB, VmRSS 159 MiB
systemd[1]: lab16-limited.service: A process of this unit has been killed by the OOM killer.
systemd[1]: lab16-limited.service: Main process exited, code=killed, status=9/KILL
systemd[1]: lab16-limited.service: Failed with result 'oom-kill'.
kernel: python3 invoked oom-killer: gfp_mask=0xcc0(GFP_KERNEL), order=0, oom_score_adj=0
kernel: Memory cgroup out of memory: Killed process 4120 (python3) total-vm:233184kB, anon-rss:203520kB, file-rss:6912kB, shmem-rss:0kB, UID:0 pgtables:476kB oom_score_adj:0
```

- The eater reached about 150-200 MiB and was killed: the 200M limit plus Python's own overhead.
- `Memory cgroup out of memory` tells you this was a **limit**, not a whole-server shortage. In the omitted memory report, a line beginning `oom-kill:constraint=CONSTRAINT_MEMCG` names the cgroup (`/system.slice/lab16-limited.service`).
- `vmstat 1` in another terminal shows **no** `si`/`so` during this run: the limit stopped the eater long before the server felt pressure, and `MemorySwapMax=0` forbade swap.

### 7.4 Run it without a limit (lab VM only)

```bash
# Ubuntu 24.04 (ubu1). In a second terminal first: vmstat 1
sudo systemd-run --wait --unit=lab16-unlimited /usr/bin/python3 "$PWD/files/eater.py" --target 5000 --interval 0.2 --hold 5
```

What `vmstat 1` shows as it runs (abridged, example):

```text
 r  b   swpd   free   buff  cache   si    so    bi    bo   in   cs us sy id wa st
 1  0      0 980312  41216 524100    0     0     0     0  310  420 12  9 79  0  0
 1  0      0 101204  10220 141332    0     0   120     0  415  610 14 22 64  0  0
 2  1 412560  92116   1024  60228   88 98304  2310 98400 2210 3190  5 41 20 34  0
 1  3 1890044 90880    512  48112 1200 142000 5210 142100 3120 4410  3 38  8 51  0
```

Free memory goes first, then the cache shrinks (the kernel drops it to make room), then `so` jumps into the tens of thousands of KiB/s as anonymous pages are written to swap, `wa` climbs and everything feels sluggish. When both swap areas are nearly full, the kernel log shows:

```text
kernel: Out of memory: Killed process 4302 (python3) total-vm:3299324kB, anon-rss:1688204kB, file-rss:1792kB, shmem-rss:0kB, UID:0 pgtables:6512kB oom_score_adj:0
```

This time the line says `Out of memory`, not `Memory cgroup out of memory`: the **whole system** ran out, and the OOM killer chose the process with the highest badness, which happened to be the eater. `systemctl show lab16-unlimited -P Result` still prints `oom-kill`, because the victim was in that unit.

### 7.5 Find the biggest processes and check scores

```bash
# Ubuntu 24.04 and Rocky 9
ps -eo pid,user,rss,vsz,comm --sort=-rss | head -n 5
for p in $(pgrep -x sshd | head -n1) $(pgrep -f orders_api.py | head -n1); do
  echo "$p $(cat /proc/$p/comm) oom_score=$(cat /proc/$p/oom_score) adj=$(cat /proc/$p/oom_score_adj)"
done
```

```text
    PID USER       RSS    VSZ COMMAND
   2471 brewbase 41380 393712 python3
    812 root     27456 110220 unattended-upgr
...
903 sshd oom_score=0 adj=-1000
2471 python3 oom_score=668 adj=0
```

On many distributions the SSH daemon's unit sets `OOMScoreAdjust=-1000`, so it is never chosen (shown as `oom_score=0`); check yours. `python3` at 668 is barely above the idle 666: it uses little memory.

## 8. Hands-on lab

The full lab is in [`../labs/LAB16_Watch_Memory_Pressure_Build/README.md`](../labs/LAB16_Watch_Memory_Pressure_Build/README.md). Summary:

- **Objective:** add a 1 GiB swap file, tune `vm.swappiness`, run the memory-eater with and without a systemd `MemoryMax` limit, watch `vmstat` and `free` during each run, and find each OOM event in the journal.
- **Environment and cost:** ubu1 (2 GB RAM); free; about 40 minutes. Snapshot first: the unlimited run deliberately exhausts the VM's memory.
- **Validation:** `check.sh` confirms the swap file is active, mode 600 and in fstab, that `vm.swappiness = 10` is set and persisted, and that the limited run ended with `Result=oom-kill` and a `Memory cgroup out of memory` line in the kernel log. Your short report covers when swap was used and which process was killed in each run, and why.

**Browser practice:** this lesson's page has an in-browser Linux VM where you can read `free`, `/proc/meminfo` and `vmstat` and watch a process being limited, without risking a real server.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | What is really going on | Better |
|---|---|---|
| "Only 100 MB free, the server is out of memory" | Free RAM is used as page cache; normal | Read `available`; look for sustained `si`/`so` |
| Adding up RSS of all processes exceeds RAM | Shared pages are counted in every process | Use PSS (`smem`) or the cgroup total |
| A process with a 3 GB VSZ on a 2 GB server "must be the problem" | VSZ is address space, not RAM | Rank by RSS |
| `swapon: /swapfile: insecure permissions 0644` | Swap file readable by others: any process's memory could leak | `chmod 600` |
| `swapon: /swapfile: swapfile has holes` / `Invalid argument` | Filesystem or file not suitable for a fallocated swap file | Create it with `dd if=/dev/zero`; on Btrfs special steps are needed |
| Swappiness change lost after reboot | Set with `sysctl -w` only | File in `/etc/sysctl.d/`, then `sysctl -p FILE` or `--system` |
| Service "randomly restarts" | OOM kills hidden by `Restart=on-failure` | `systemctl status` (Result), `journalctl -k \| grep -i oom` |
| Kill not logged in the service's journal | The kernel logs OOM kills in the kernel log | `journalctl -k`, `dmesg -T` |
| Service with `MemoryMax=` is very slow but never killed | It is swapping inside its cgroup | Add `MemorySwapMax=0` or `MemoryHigh=` and fix the cause |
| Server unresponsive for minutes, then recovers | Thrashing before an OOM kill | Limits on the big consumers; enough RAM; alert on swap activity |

**Production failures:** whole-server OOM kills that pick the wrong victim (a database instead of a batch job); very large swap areas that let a leak thrash for hours instead of failing fast; disabling the OOM killer for important processes with `-1000` everywhere, which just moves the kill to something else.

**Security note:** swap can contain secrets from any process's memory (keys, passwords). Keep swap files at mode 600, and consider encrypted swap on systems that handle sensitive data.

## 10. Best practices

- **Measure the right things:** alert on `MemAvailable` (for example below 10% for 5 minutes) and on swap-in/out rates, not on `MemFree` or on swap merely being in use.
- **Give every important service a memory limit** (`MemoryMax=`, often with `MemoryHigh=` a little below it) sized from observed peak usage plus headroom, so a leak hits its own ceiling.
- **Protect what must survive:** `OOMScoreAdjust=` negative for the database or the SSH daemon; positive for batch jobs that can be retried.
- **Keep a modest swap** (around 1 GiB to RAM size on small VMs), mode 600, with `vm.swappiness` tuned for the workload (10 is a common server choice), and treat continuous swapping as a capacity problem.
- **Read every OOM kill as an incident:** which process, which mechanism (cgroup or system), how big it was, and why it grew. C02-L17 practises exactly this.
- Know that some platforms manage memory for you (container runtimes and Kubernetes set cgroup limits; C12, C15), and that the same evidence (`oom-kill`, kernel log) applies there.

## 11. Knowledge check

1. **(Multiple choice)** Which `free -h` column best tells you how much memory a new application could use without causing swapping?
   a) `free` b) `used` c) `buff/cache` d) `available`
2. **(Multiple choice)** `ps` shows a process with VSZ 4,200,000 KiB and RSS 180,000 KiB on a server with 2 GiB RAM. Which is true?
   a) It uses about 4 GiB of RAM b) It uses about 176 MiB of RAM right now c) It must be swapping d) It will be OOM-killed soon
3. **(Command output)** `vmstat 1` shows `swpd 820000` and `si 0 so 0` for a minute. Is the server short of memory? Explain.
4. **(Practical)** Write the commands to create a 2 GiB swap file at `/swap2`, enable it now and at boot, and set `vm.swappiness` to 10 permanently.
5. **(Conceptual)** Explain what `vm.swappiness` controls and what it does *not* mean.
6. **(Command output)** Which mechanism killed the process in each case, and how can you tell?
   (a) `kernel: Out of memory: Killed process 2210 (java) ...`
   (b) `kernel: Memory cgroup out of memory: Killed process 2210 (java) ...`
7. **(Calculation)** On a VM with 4 GiB RAM and 2 GiB swap, a process has 2,800 MiB resident and 200 MiB in swap (ignore page tables). Roughly what is its OOM badness in thousandths, and what would `oom_score_adj = -300` change?
8. **(Scenario)** `brewbase-orders` (with `MemoryMax=256M`) shows `Result: oom-kill` three times today; the rest of ubu1 is fine. A colleague proposes removing `MemoryMax=` "because it keeps killing the service". What do you answer?

Answers with explanations: [`../exercises/L16_answers.md`](../exercises/L16_answers.md)

## 12. Practical assignment

**A memory profile and limit proposal for brewbase-orders.**

Using ubu1 with `brewbase-orders` installed (C02-LAB11 or the C02-LAB13 installer):

1. Record a baseline: `free -h`, `swapon --show`, `vmstat 1 10`, and the service's memory from `systemctl status brewbase-orders` and its RSS from `ps`.
2. Generate load for two minutes (for example a loop of `curl -s -X POST -H 'Content-Type: application/json' -d '{"item":"latte"}' http://127.0.0.1:3000/orders` in a shell loop) and record the service's memory every 10 seconds (`systemctl show brewbase-orders -P MemoryCurrent`).
3. Write a one-page **limit proposal**: the observed peak, a proposed `MemoryHigh=` and `MemoryMax=` with your reasoning (headroom), whether to allow swap for this service (`MemorySwapMax=`), and an `OOMScoreAdjust=` value with justification.
4. Apply your proposal as a drop-in (`systemctl edit brewbase-orders`), restart, repeat the load, and show the service stayed healthy (`/healthz` 200, no `oom-kill`).
5. Explain in three sentences how you would detect the next OOM kill of this service without logging in to the server.

**Acceptance criteria:** measurements are real and timestamped; the proposed limits are justified by the data; the drop-in is shown with `systemctl cat`; the load test after the change has no OOM kill; the detection answer names concrete evidence (the unit's Result, the kernel log line, a metric or alert).

Hints (open only after a real attempt): [`../exercises/L16_hints.md`](../exercises/L16_hints.md) · Reference solution (open last): [`../exercises/L16_solution.md`](../exercises/L16_solution.md)

## 13. Lesson summary

- Linux uses spare RAM as **page cache**; low `free` is normal. Watch **`available`** (`MemAvailable`) and swap activity (`vmstat` `si`/`so`).
- `/proc/meminfo` is the source for `free`; `vmstat 1` shows memory, swap and I/O over time.
- Rank processes by **RSS** (in RAM now), not **VSZ** (address space); shared pages make RSS sums over-count (PSS, `smem`).
- A **swap file**: `fallocate`/`dd`, `chmod 600`, `mkswap`, `swapon`, fstab line. `vm.swappiness` (default 60) balances swapping against dropping cache; persist it in `/etc/sysctl.d/`.
- When memory cannot be found, the **OOM killer** kills the process with the highest badness (its share of RAM plus swap, biased by `oom_score_adj`) and logs `Out of memory: Killed process ...` in the kernel log.
- **`MemoryMax=`** confines the OOM killer to one service's cgroup (`Memory cgroup out of memory`, `Result: oom-kill`), protecting the rest of the server; `MemorySwapMax=0` makes the limit hard.

## 14. Further learning

Optional. This lesson is complete without these.

- [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) (Brendan Gregg): the memory sections and tool maps put `free`, `vmstat` and the page cache into a wider performance method (C02-L22, C22).
- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): `systemd.resource-control` defines `MemoryHigh=`, `MemoryMax=` and `MemorySwapMax=` precisely.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "Swap" page covers swap files, priorities and swappiness across distributions.
