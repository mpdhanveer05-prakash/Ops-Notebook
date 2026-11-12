---
id: C02-L22
course: C02
module: C02-M7
title: Monitoring resources and Linux performance tools
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L16, C02-L14]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "procps (uptime, top, vmstat, free): 4.0.4 on Ubuntu 24.04, 3.3.17 on Rocky 9", "sysstat (sar, iostat, mpstat, pidstat): 12.6 on Ubuntu 24.04, 12.5 on Rocky 9", "htop (optional)", "iproute2 (ss, ip -s)", "stress-ng from the distribution repositories (EPEL on Rocky if AppStream lacks it)", "systemd-run (systemd 255 / 252)"]
diagrams: []
labs: [C02-LAB22]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Monitoring resources and Linux performance tools

## 1. Lesson introduction

"Orders are slow since this morning." It is the vaguest ticket an engineer receives and one of the most common. The server is up, the service answers, nothing is in the error log, but each request takes three seconds instead of thirty milliseconds. Somewhere a resource is running out: the CPUs are all busy, memory is so short that the kernel keeps moving pages to disk and back, the disk is queueing writes, or the network link is full. Each of those has a different fix, and guessing wrong wastes hours: adding CPUs does nothing for a saturated disk, and buying faster disks does nothing for a server that is swapping because one process leaks memory.

Linux tells you which resource is the problem, if you know where to look. A handful of standard tools (`uptime`, `top`, `vmstat`, `mpstat`, `pidstat`, `iostat`, `sar`, `ss` and `ip -s`) read the kernel's counters and show utilisation and queueing for each resource, live and, with sysstat collection, for the past days too.

**The problem this lesson solves:** you will learn what load average and the CPU states really measure, how to read memory, disk and network numbers without the common misreadings, how to keep a history so you can answer "what happened at 03:00?", and how to decide, with numbers, which of CPU, memory, disk or network limits a workload. In the lab, four synthetic workloads run on your server and you name the bottleneck of each from the evidence.

## 2. Prerequisites

- You can list and inspect processes with `ps` and `top`, and you know process states such as running (R) and uninterruptible sleep (D) (C02-L10).
- You know the difference between RAM, page cache and swap, and can read `free -h` (C02-L16).
- You know your disks, partitions and filesystems (`lsblk`, `df -h`) (C02-L14).
- systemd basics: enabling units and timers, `systemctl list-timers` (C02-L11); cgroup v2 memory limits on services (C02-L11, L16).
- ubu1 and rocky1 running, each with 2 vCPUs and 2 GB RAM (C02-L02).

**Self-check:**
1. In `free -h`, which column tells you how much memory programs can still get without swapping: `free` or `available`?
2. What does a process in state `D` wait for?
3. How many vCPUs does your ubu1 have, and which command tells you?

## 3. Learning objectives

After this lesson you will be able to:

1. **Interpret** load average, CPU states (user, system, iowait, steal, idle) and run-queue length, relative to the number of CPUs.
2. **Measure** disk and network activity with `iostat`, `sar` and `ss`/`ip -s`, and relate the numbers to symptoms.
3. **Collect** historical resource data with sysstat and **produce** a resource report from it.
4. **Identify** which of CPU, memory, disk or network limits a workload under synthetic load, with supporting numbers.

## 4. Conceptual explanation

### 4.1 Four resources, three questions

A server has four resources that requests compete for: **CPU** (time on a processor), **memory** (RAM), **disk** (storage I/O) and **network** (bandwidth and connections). For each, ask three questions:

- **Utilisation:** how busy is it? (CPU 85% busy; disk busy 95% of the time.)
- **Saturation:** is work *waiting* for it? (Processes queueing for a CPU; I/O requests queueing for the disk; memory so short that pages are swapped.)
- **Errors:** is it failing? (Disk I/O errors in the kernel log; dropped packets on an interface.)

Saturation is what users feel: a resource at 100% with nothing waiting is merely well used; a resource with a growing queue makes everything that needs it slow. This three-question checklist is a simplified form of the **USE method** (Utilisation, Saturation, Errors). The method itself, with its full checklist and its place in performance engineering, is taught in C22-L14; here you learn the Linux tools that answer each question.

| Resource | Utilisation | Saturation | Errors |
|---|---|---|---|
| CPU | `%usr + %sys` in `top`, `mpstat`, `sar -u` | Run queue (`vmstat r`, `sar -q runq-sz`) above the CPU count; load average | Rare (machine-check errors in the kernel log) |
| Memory | `used` vs `available` in `free`; `%memused` in `sar -r` | Swapping (`vmstat si/so`, `sar -W`), OOM kills (`journalctl -k`) | Allocation failures in application logs |
| Disk | `%util` in `iostat -x`, `sar -d` | `aqu-sz` (queue), `r_await`/`w_await` (latency), `%iowait` | I/O errors in `journalctl -k` |
| Network | Throughput in `sar -n DEV`, `ip -s link` vs link speed | Drops and retransmits (`ip -s link`, `ss -ti`, `nstat`) | `errors`, `dropped` in `ip -s link`, `sar -n EDEV` |

### 4.2 Load average and the number of CPUs

```bash
uptime
nproc
```

`uptime` prints three **load averages**: over roughly the last 1, 5 and 15 minutes. On Linux, the load is the number of tasks that are **runnable** (running on a CPU or waiting for one) **plus** tasks in **uninterruptible sleep** (state `D`, usually waiting for disk or NFS I/O). The three values are exponentially damped moving averages, which is why the 15-minute value reacts slowly.

A load number means nothing without the CPU count (`nproc`):

| CPUs | Load 1-min | Reading |
|---|---|---|
| 2 | 0.5 | Mostly idle |
| 2 | 2.0 | About fully used, little waiting |
| 2 | 6.0 | Three tasks for every CPU: heavy queueing *or* many tasks stuck in `D` state |
| 8 | 6.0 | Busy but not saturated |

Divide load by CPUs: about 1.0 per CPU means "fully used", well above means waiting. Because Linux counts `D`-state tasks, a high load with idle CPUs points at **I/O**, not CPU: check `vmstat`'s `b` column and `%iowait`. Compare the three values to see the trend: `4.10, 2.05, 0.80` is rising (something started recently); `0.80, 2.05, 4.10` is falling.

### 4.3 Where CPU time goes: the CPU states

Every tick of every CPU is accounted to one state. `top` shows them on its `%Cpu(s)` line, `mpstat` and `sar -u` as columns:

| State | `top` | `mpstat`/`sar` | Meaning | High value suggests |
|---|---|---|---|---|
| user | `us` | `%usr`/`%user` | Running application code | Application doing real work (or spinning) |
| nice | `ni` | `%nice` | User code of processes with lowered priority | Background batch jobs |
| system | `sy` | `%sys`/`%system` | Running kernel code for processes (system calls) | Lots of I/O calls, context switches, small reads/writes |
| idle | `id` | `%idle` | Nothing to do | Spare CPU capacity |
| iowait | `wa` | `%iowait` | Idle **while** some I/O was outstanding | Processes waiting for disk; the CPU itself is free |
| hardware/software interrupts | `hi`, `si` | `%irq`, `%soft` | Handling device interrupts and deferred work | Very high network packet rates |
| steal | `st` | `%steal` | The hypervisor gave this vCPU's time to someone else | An overloaded host; you cannot fix it inside the VM |

Three points that trip people up:

- **iowait is a kind of idle.** The CPU could have run something; it had nothing runnable because the work was waiting for I/O. High `%iowait` is a disk clue, not a CPU problem, and it can drop to zero when another CPU-bound process soaks up the idle time even though the disk is still slow.
- **Averages hide single CPUs.** On a 4-CPU server, one single-threaded process using a whole CPU shows as about 25% busy overall. Press `1` in `top`, or use `mpstat -P ALL 1`, to see each CPU. If one CPU is at 100% and the application is single-threaded, the application *is* CPU-limited even though the server looks three-quarters idle.
- **steal matters on VMs and clouds.** Your lab VMs share the host's CPUs with each other and with the host. Steal time is CPU your VM wanted but did not get. A few percent is normal; sustained double digits mean the host is overcommitted (C01-L06 explained this from the hypervisor side).

### 4.4 The run queue and vmstat

`vmstat 1` prints one line per second (the first line is the average since boot; ignore it):

| Column | Meaning |
|---|---|
| `r` | Runnable tasks (running or waiting for a CPU). Persistently above the CPU count = CPU saturation |
| `b` | Tasks in uninterruptible sleep (usually I/O) |
| `swpd`, `free`, `buff`, `cache` | Memory in KiB: swap used, free, buffers, page cache |
| `si`, `so` | Memory swapped **in** from and **out** to disk per second. Sustained non-zero = memory saturation |
| `bi`, `bo` | Blocks read from and written to block devices per second |
| `in`, `cs` | Interrupts and context switches per second |
| `us sy id wa st` (`gu` on Ubuntu 24.04) | CPU states as in 4.3; `gu` is time running guest VMs (Ubuntu's newer procps shows it, Rocky 9's does not) |

vmstat is the quickest single view: one glance tells you whether processes queue for CPU (`r`), wait for I/O (`b`, `wa`), or the system is swapping (`si`, `so`).

### 4.5 Memory: available, not free

C02-L16 taught the memory model; for performance work, three readings matter:

- **`available`** in `free -h` (and `kbavail` in `sar -r`) estimates how much memory new work can get without swapping, counting reclaimable page cache. Low `free` with high `available` is healthy: Linux uses spare RAM as disk cache.
- **Swap activity, not swap usage,** shows pressure. `swpd` (or `Swap used`) can stay non-zero for days after a past spike and mean nothing. `si`/`so` (vmstat) or `pswpin/s`/`pswpout/s` (`sar -W`) above zero **continuously** means the kernel is moving pages to and from disk right now: every access to a swapped page waits for the disk.
- **OOM kills** (`journalctl -k | grep -i 'out of memory'`) mean memory ran out completely, for the system or for a cgroup with a `MemoryMax=` limit (C02-L16, C02-L17).

Memory pressure often *looks* like a disk problem: swapping produces disk I/O and `%iowait`. Always check `si`/`so` before blaming the disk. Newer kernels also offer **pressure stall information** in `/proc/pressure/{cpu,memory,io}`: the percentage of time tasks were stalled waiting for each resource; `cat /proc/pressure/memory` is a quick saturation reading on both lab distributions.

### 4.6 Disk: iostat -x

`iostat -xz 1` (sysstat) shows extended statistics per device every second, hiding idle devices (`-z`). The columns to read first:

| Column | Meaning | Healthy on a lab VM |
|---|---|---|
| `r/s`, `w/s` | Read and write requests completed per second (IOPS) | Depends on workload |
| `rkB/s`, `wkB/s` | Throughput in KiB/s | Depends on workload |
| `r_await`, `w_await` | Average time per request in ms, **including queueing** | A few ms for virtual SSD-backed disks; tens to hundreds = trouble |
| `aqu-sz` | Average number of requests in the queue | Below 1 means little queueing |
| `%util` | Percentage of time the device had at least one request in progress | Near 100% for long periods = busy |

`%util` needs care. For a single spinning disk, 100% means saturated. Devices that serve many requests in parallel (SSDs, NVMe, virtual disks backed by them, RAID) can be "100% utilised" and still accept more work, because the counter only says *something* was in flight. Confirm saturation with **latency** (`await` rising) and **queue** (`aqu-sz` growing), and with what the application feels. The first report of `iostat` without an interval is the average since boot; use an interval and read from the second report on (or `-y` to skip the first).

### 4.7 Network: ss and ip -s

Network bottlenecks on servers are less common than CPU, memory or disk, but they happen: a backup saturating a 1 Gbit/s link, or packet drops from a misconfigured interface.

| Question | Command | Look for |
|---|---|---|
| How many connections, in which states? | `ss -s` · `ss -tan state established \| wc -l` | Sudden growth; many `TIME-WAIT` or `SYN-RECV` |
| Per-connection details (round-trip time, retransmits) | `ss -ti dst 192.168.56.12` | `retrans:` counts rising; high `rtt:` |
| Interface counters | `ip -s link show dev enp0s8` | Bytes and packets; **`errors`** and **`dropped`** that keep rising |
| Throughput over time | `sar -n DEV 1` · `sar -n EDEV 1` | `rxkB/s`/`txkB/s` near the link speed; error columns |

Link speed of a virtual NIC is often reported as a nominal value; what matters in practice is whether throughput flattens at a ceiling while users wait. Protocol-level analysis (TCP behaviour, packet captures) belongs to C04.

### 4.8 Deciding which resource limits a workload

Put the readings together in a fixed order. This is the reasoning the lab expects (and its solution script encodes):

1. **Memory first:** continuous swap-in/out (`si`/`so`, `pswpin/s`/`pswpout/s` well above zero), or OOM kills → **memory**. Disk activity and iowait during swapping are side effects; adding disk speed would only make swapping less painful.
2. **CPU:** `us + ni + sy` near 100% (on average, or on the CPUs the workload can use) and run queue above the CPU count → **CPU**.
3. **Disk:** `%util` high **and** `await`/`aqu-sz` rising, often with `%iowait` and `D`-state tasks → **disk**.
4. **Network:** throughput at the link's ceiling, or drops/retransmits rising → **network**.
5. **More than one:** a workload can saturate two resources at once (the lab's "mixed" workload does). Say so, with numbers for each.
6. **None of them:** if nothing is saturated but the application is slow, the limit is elsewhere: locks, a slow downstream service, a database query. That is application performance work (C22, C25).

Then find **who**: `pidstat 1` (CPU per process), `pidstat -d 1` (disk per process), `pidstat -r 1` (memory and page faults per process), or `top` sorted by memory (`M`) or CPU (`P`).

### 4.9 History with sysstat and sar

Live tools answer "what is happening now?". Most incidents are reported later: "it was slow at 03:00". **sysstat** keeps history: a collector (`sadc`, run by `sa1`) samples the kernel's counters into one binary file per day, and **`sar`** reports from those files.

| | Ubuntu 24.04 | Rocky Linux 9 |
|---|---|---|
| Collection | systemd timer `sysstat-collect.timer` (every 10 minutes), daily summary `sysstat-summary.timer` | Same timers |
| Enable | `sudo systemctl enable --now sysstat` (pulls in the timers); check `systemctl list-timers 'sysstat*'` | Same |
| Data files | `/var/log/sysstat/saDD` (DD = day of month) | `/var/log/sa/saDD` |
| Retention | `HISTORY` in `/etc/sysstat/sysstat` | `HISTORY` in `/etc/sysconfig/sysstat` |

**What changed:** older Ubuntu and Debian guides say "set `ENABLED="true"` in `/etc/default/sysstat`" and rely on a cron job. On Ubuntu 24.04 the systemd timers do the collecting and that file alone does not switch them on; on fresh 24.04 installs the timers are usually already enabled by systemd presets, while upgraded systems may not have them. Check with `systemctl is-enabled sysstat-collect.timer` rather than trusting a guide.

Useful reports (add `-f FILE` for another day's file, `-s 03:00:00 -e 04:00:00` for a time window):

| Report | Shows |
|---|---|
| `sar -u` | CPU states (`%user %nice %system %iowait %steal %idle`) |
| `sar -q` | Run queue (`runq-sz`), number of tasks, load averages, `blocked` |
| `sar -r` | Memory (`kbavail`, `%memused`, `kbcached`, ...) |
| `sar -W` | Swapping (`pswpin/s`, `pswpout/s`) |
| `sar -d -p` | Per-disk `tps`, throughput, `aqu-sz`, `await`, `%util` (`-p` prints device names) |
| `sar -n DEV` / `-n EDEV` | Per-interface throughput / errors and drops |

You can also record a focused, high-resolution sample yourself: `sar -o FILE 1 60 >/dev/null` writes one sample per second for a minute into `FILE` (sar asks its collector for all activities when saving), and `sar -u -f FILE` reads it back. The lab's workload script does exactly this.

### 4.10 Generating controlled load: stress-ng

To learn what a saturated resource looks like, or to test that monitoring and limits work, you need load you control. **stress-ng** runs "stressors" for a fixed time: `--cpu N` (busy loops on N workers), `--vm N --vm-bytes SIZE` (allocate and touch memory), `--hdd N` (write and read files), `--io N`, and hundreds more, each with `--timeout`. Run it only on machines you own, with a timeout, and confine memory tests in a cgroup (`systemd-run --scope -p MemoryMax=...`) so the rest of the system is safe. It is a test tool; never leave it running.

### 4.11 When to graph instead

Command-line tools are for investigating one server now, or one day's history. When you run several servers, need alerts, or want to compare this week with last month, you **graph** the same counters: an exporter such as the Prometheus node exporter publishes CPU, memory, disk and network metrics, a time-series database stores them, and dashboards and alerts sit on top. That stack is C25 (C25-L05 for the node exporter). The meaning of each number stays exactly what you learn here.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Utilisation | How busy a resource is | Saturation |
| Saturation | Work queueing for a resource | High utilisation alone |
| Load average | Damped average of runnable plus uninterruptible tasks over ~1/5/15 min | CPU percentage |
| Run queue (`r`) | Tasks running or waiting for a CPU | Load average (which also counts `D`-state tasks) |
| iowait | Idle CPU time while I/O was outstanding | CPU busy time |
| steal | vCPU time the hypervisor gave to others | iowait |
| Swap activity (`si`/`so`) | Pages moving between RAM and swap now | Swap used (`swpd`), which can be old |
| `%util` | Share of time a device had I/O in progress | Proof of saturation on parallel devices |
| `await` | Average time per I/O including queueing | Device service time |
| sysstat / sar | Background collector of counters / its report tool | `iostat` (a live sysstat tool) |
| USE method | Utilisation, saturation, errors per resource (owned by C22-L14) | A tool |

## 5. Architecture and working principles

### 5.1 Where the numbers come from

Every tool in this lesson reads counters that the kernel keeps and publishes as text files under `/proc` (and `/sys`). The tools differ only in which files they read, how often, and how they present the differences between two readings.

```text
 kernel counters (always running, cheap)        tools that read them
 ───────────────────────────────────────        ─────────────────────────────────────────────
 /proc/loadavg      load averages, tasks   ───► uptime, top (header), sar -q
 /proc/stat         CPU time per state     ───► top, mpstat, vmstat (us sy id wa st), sar -u
 /proc/meminfo      memory, cache, swap    ───► free, top, vmstat, sar -r
 /proc/vmstat       paging, swapping       ───► vmstat (si so), sar -W, sar -B
 /proc/diskstats    I/O per block device   ───► iostat, vmstat (bi bo), sar -d
 /proc/net/dev      bytes/packets per NIC  ───► ip -s link, sar -n DEV
 /proc/<pid>/...    per-process counters   ───► top, ps, pidstat
 /proc/pressure/*   stall time (PSI)       ───► cat, monitoring agents
                                                 sadc (every 10 min) ──► /var/log/sysstat or /var/log/sa ──► sar -f
```

Most counters only ever increase ("CPU time spent in user mode since boot", "sectors written since boot"). A tool reads them twice, subtracts, and divides by the interval. That is why `vmstat`, `iostat` and `mpstat` print an average-since-boot first line, and why every rate needs an interval.

The arithmetic is simple enough to do yourself. This script computes the CPU busy percentage the way `top` does:

```python
#!/usr/bin/env python3
"""cpu_busy.py - CPU busy % over one second, read from /proc/stat (the same counters top and mpstat use)."""
import time


def read_cpu(path="/proc/stat"):
    with open(path) as f:
        fields = f.readline().split()[1:]   # "cpu  user nice system idle iowait irq softirq steal guest guest_nice"
    values = [int(v) for v in fields[:8]]  # user..steal; guest time is already counted inside user
    idle = values[3] + values[4]           # idle + iowait: time the CPU had nothing to run
    return idle, sum(values)


idle1, total1 = read_cpu()
time.sleep(1)
idle2, total2 = read_cpu()
busy = 100 * (1 - (idle2 - idle1) / (total2 - total1))
print(f"CPU busy over the last second: {busy:.1f}%")
```

Worked example with two real-format samples, one second apart: `cpu 1000 0 200 5000 100 0 10 0 0 0` then `cpu 1180 0 210 5008 100 0 12 0 0 0`. The totals of the first eight fields grow by 200 ticks (180 user + 10 system + 8 idle + 2 softirq); idle plus iowait grew by 8. Busy = 100 × (1 − 8/200) = **96.0%**, which is what the script prints for these samples. (Counters are in clock ticks, usually 100 per second per CPU, so 200 ticks in one second means two CPUs.)

### 5.2 Working principles

- **Rates need intervals.** One reading of a cumulative counter tells you nothing about now. Use `vmstat 1`, `iostat -xz 1`, `mpstat 1`, and discard the first line.
- **Normalise by capacity.** Load per CPU; busy per CPU (`mpstat -P ALL`); throughput against the device's or link's realistic maximum.
- **Queues explain latency.** For disks, the average queue is roughly requests per second × average wait: 200 writes/s with `w_await` 25 ms gives about 200 × 0.025 = **5** requests queued, which matches an `aqu-sz` of about 5. A growing queue means each new request waits behind more others.
- **Look for saturation, then for the process.** First decide which resource is short (section 4.8), then use `pidstat` or `top` to find who uses it.
- **Observing costs little, but not nothing.** All these tools are safe on production servers at 1-second intervals; avoid running dozens of them in tight loops.

## 6. Real-world engineering examples

**The "CPU problem" that was a disk.** A reporting server's load average reaches 12 on 4 CPUs every night, and someone proposes doubling the CPUs. `vmstat 1` during the slow period shows `r` at 1-2, `b` at 10, `wa` at 60% and `us` at 10%; `iostat -xz 1` shows the data disk at 100% `%util` with `w_await` over 200 ms. The load was blocked tasks waiting for a slow disk, not CPU demand. Moving the reports' temporary files to a separate, faster volume fixed it; more CPUs would have changed nothing.

**The slow API that was swapping.** An API's latency triples after a release. CPU is 30% busy and the disk shows steady writes, so the team suspects the database. `sar -W` for the last hour shows `pswpin/s` and `pswpout/s` in the hundreds since the deployment, and `pidstat -r 1` shows the new version's resident memory growing. A cache size setting had been raised beyond what the server's RAM allowed. Reverting it stopped the swapping; the disk writes were the swap traffic.

**The noisy neighbour.** A small cloud VM becomes erratically slow although nothing changed inside it. `top` shows `st` at 25-40% during the slow periods, and `sar -u` from the previous days shows the same pattern at the same hours. Nothing inside the VM can fix steal time; the team moves the workload to an instance type with dedicated CPUs. The evidence from `sar` made the case in five minutes.

## 7. Technical demonstration

Everything runs on **ubu1** (Ubuntu 24.04, 2 vCPUs, 2 GB RAM); the same commands work on rocky1 after `sudo dnf install -y sysstat` (and stress-ng). Open **two terminals** (two SSH sessions): one to create load, one to watch.

> **About the outputs:** column layouts follow procps 4.0.4 and sysstat 12.6 on Ubuntu 24.04 (Rocky's older procps has no `gu` column), but these runs have not yet been made on the course VMs by the authors. Numbers are illustrative and will differ on your machine; some wide outputs are trimmed (`...`).

### 7.1 Install the tools and start history collection

```bash
# ubu1
sudo apt install -y sysstat stress-ng
sudo systemctl enable --now sysstat
systemctl list-timers 'sysstat*' --no-pager
```

```text
NEXT                        LEFT     LAST PASSED UNIT                   ACTIVATES
Thu 2026-11-12 10:30:00 UTC 6min     -    -      sysstat-collect.timer  sysstat-collect.service
Fri 2026-11-13 00:07:00 UTC 13h      -    -      sysstat-summary.timer  sysstat-summary.service

2 timers listed.
```

From now on, `sadc` records a sample every 10 minutes into `/var/log/sysstat/saDD`. History starts now; there is no way to collect it retroactively, which is why the lab's first step is enabling it.

### 7.2 A CPU-bound load

Terminal 1:

```bash
# ubu1, terminal 1: two busy workers for two minutes
stress-ng --cpu 2 --timeout 120s
```

Terminal 2:

```bash
# ubu1, terminal 2
uptime; nproc
vmstat 1 5
```

```text
 10:25:14 up 31 min,  2 users,  load average: 1.96, 0.88, 0.37
2
procs -----------memory---------- ---swap-- -----io---- -system-- -------cpu-------
 r  b   swpd   free   buff  cache   si   so    bi    bo   in   cs us sy id wa st gu
 0  0      0 912340  41020 812300    0    0    12    20   80  140  3  1 96  0  0  0
 2  0      0 911900  41020 812310    0    0     0     0  520  310 99  1  0  0  0  0
 3  0      0 911900  41020 812310    0    0     0     0  515  305 99  1  0  0  0  0
 2  0      0 911900  41020 812310    0    0     0    16  522  320 98  2  0  0  0  0
 2  0      0 911900  41020 812310    0    0     0     0  518  301 99  1  0  0  0  0
```

The first `vmstat` line is the since-boot average; skip it. `r` is 2-3 on 2 CPUs (busy, a little queueing when the shell or vmstat itself runs), `us` is about 99, `id` and `wa` are 0, no swapping (`si`, `so` = 0), no disk traffic. Load 1.96 against `nproc` 2 is "fully used". This is what a **CPU-limited** system looks like.

Which processes? Per CPU and per process:

```bash
# ubu1, terminal 2
mpstat -P ALL 1 1
pidstat 1 1
```

```text
10:25:31     CPU    %usr   %nice    %sys %iowait    %irq   %soft  %steal  %guest  %gnice   %idle
10:25:32     all   99.00    0.00    1.00    0.00    0.00    0.00    0.00    0.00    0.00    0.00
10:25:32       0   99.00    0.00    1.00    0.00    0.00    0.00    0.00    0.00    0.00    0.00
10:25:32       1   99.00    0.00    1.00    0.00    0.00    0.00    0.00    0.00    0.00    0.00
...
10:25:33      UID       PID    %usr %system  %guest   %wait    %CPU   CPU  Command
10:25:34     1000      3120   99.00    0.00    0.00    0.00   99.00     0  stress-ng-cpu
10:25:34     1000      3121   98.00    1.00    0.00    1.00   99.00     1  stress-ng-cpu
```

`pidstat`'s `%wait` is the time a task was runnable but waiting for a CPU: per-process CPU saturation. Now repeat with **one** worker (`stress-ng --cpu 1 --timeout 60s`): `vmstat` shows about 50% `us` and 50% `id`, which looks like spare capacity, while `mpstat -P ALL` shows one CPU at 100%. A single-threaded program in that state is CPU-limited even though the server is half idle.

### 7.3 A disk-bound load

```bash
# ubu1, terminal 1: two writers, every write synchronous
mkdir -p ~/perf-demo && stress-ng --hdd 2 --hdd-bytes 128M --hdd-opts dsync --temp-path ~/perf-demo --timeout 90s
```

```bash
# ubu1, terminal 2
vmstat 1 3
iostat -xz 1 2
```

```text
procs -----------memory---------- ---swap-- -----io---- -system-- -------cpu-------
 r  b   swpd   free   buff  cache   si   so    bi    bo   in   cs us sy id wa st gu
 0  2      0 890120  41100 830400    0    0     0  6120  910 1850  1  4 47 48  0  0
 0  2      0 889800  41100 830500    0    0     0  6240  925 1880  1  4 46 49  0  0
...
Device   r/s   rkB/s ... w/s    wkB/s  ... w_await ... aqu-sz  %util
sda      0.00   0.00 ... 1530.00 6130.00 ...    1.30 ...   1.99  99.60
```

`b` = 2 (the two writers in uninterruptible sleep), `wa` near 50% while `us` is almost zero, `bo` (blocks out) steady. `iostat` shows the disk busy almost all the time (`%util` near 100) with about two requests queued (`aqu-sz` ≈ 2, one per writer). Check it with the queue rule from section 5.2: 1,530 writes/s × 1.30 ms ≈ 1.99 requests in flight. With synchronous small writes, the limit is how fast the virtual disk confirms each write: a **disk-limited** workload. Load average climbs too, though the CPUs are mostly idle, because `D`-state tasks count.

### 7.4 Memory pressure, safely

To create memory pressure without endangering the VM, give the workload its own memory limit:

```bash
# ubu1, terminal 1: needs 384 MiB but may only keep 128 MiB in RAM
sudo systemd-run --scope -p MemoryMax=128M stress-ng --vm 1 --vm-bytes 384M --vm-keep --timeout 90s
```

```bash
# ubu1, terminal 2
vmstat 1 3
cat /proc/pressure/memory
```

```text
procs -----------memory---------- ---swap-- -----io---- -system-- -------cpu-------
 r  b   swpd   free   buff  cache   si   so    bi    bo   in   cs us sy id wa st gu
 1  1 265400 905100  41200 820100 9800 10240 9800 10260 4100 5200  4 12 46 38  0  0
 0  1 271200 904800  41200 820100 10120 9960 10120 9980 4150 5310  3 13 45 39  0  0
...
some avg10=72.50 avg60=41.20 avg300=10.30 total=52183942
full avg10=70.10 avg60=39.80 avg300=9.90 total=50211735
```

`si` and `so` are in the thousands of KiB/s every second: pages are going out to swap and coming straight back. `bi`/`bo` and `wa` are high too, *because of* the swapping. The memory pressure line says that in the last 10 seconds some task was stalled waiting for memory 72.5% of the time. This is a **memory-limited** workload, even though the disk looks busy: a faster disk would only make the swapping slightly less slow. (Here the limit is the cgroup's `MemoryMax`; on a real server the same picture appears when the whole system runs short. `free -h` would still show plenty of RAM available outside the cgroup.)

### 7.5 Network counters

```bash
# ubu1
ss -s
ip -s link show dev enp0s8
```

```text
Total: 172
TCP:   7 (estab 2, closed 0, orphaned 0, timewait 0)
...
3: enp0s8: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP mode DEFAULT group default qlen 1000
    link/ether 08:00:27:5e:1a:c4 brd ff:ff:ff:ff:ff:ff
    RX:  bytes packets errors dropped  missed   mcast
       3489120   21340      0       0       0       5
    TX:  bytes packets errors dropped carrier collsns
       2104552   15872      0       0       0       0
```

Interface names differ by hypervisor (`enp0s8` is VirtualBox's second adapter). The numbers to watch over time are `errors` and `dropped`: run the command twice and compare. For throughput per second, `sar -n DEV 1 5`.

### 7.6 Reading history

After the timers have run for a while (or with a file you recorded yourself):

```bash
# ubu1: today's CPU and swapping history, and a one-minute focused recording
sar -u | tail -n 4
sar -o ~/perf-demo/sample.sa 1 60 >/dev/null & stress-ng --cpu 2 --timeout 55s; wait
sar -u -f ~/perf-demo/sample.sa | tail -n 1
sar -q -f ~/perf-demo/sample.sa | tail -n 1
```

```text
10:30:01        all      2.10      0.00      0.90      0.20      0.00     96.80
10:40:01        all     41.30      0.00      3.20     12.70      0.00     42.80
10:50:01        all      1.40      0.00      0.70      0.10      0.00     97.80
Average:        all     14.93      0.00      1.60      4.33      0.00     79.13
Average:        all     91.57      0.00      1.12      0.03      0.00      7.28
Average:            2       168      1.86      0.94      0.42         0
```

Each history line is the average over the 10 minutes before it, so the 10:40 line contains both demonstrations, blurred together: a reason to record focused samples during an investigation. The focused recording's `Average:` lines (91.57% user; a run queue of 2 on 2 CPUs) are what the lab's report uses. Clean up the demo files with `rm -rf ~/perf-demo`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB22_Which_Resource_Is_The_Bottleneck/README.md`](../labs/LAB22_Which_Resource_Is_The_Bottleneck/README.md). Summary:

- **Objective:** enable sysstat collection, run four provided workloads (W1-W4: one CPU-bound, one memory-bound, one disk-bound, one mixed, in an order you do not know), name the limiting resource of each from your observations, and write a one-page resource report from the sar recordings.
- **Environment and cost:** ubu1 (tier `local-vm`; rocky1 works too); free; about 75 minutes. The memory workload runs inside a cgroup with a 128 MiB limit, so it cannot exhaust the VM.
- **You will:** run `setup.sh` (installs sysstat and stress-ng, makes sure swap exists), enable collection, then for each workload run `bash files/workload.sh Wn` in one terminal while you watch with `uptime`, `top`, `vmstat 1`, `mpstat -P ALL 1`, `pidstat 1`, `iostat -xz 1` in another. Each run is recorded with `sar` into `~/lab22/Wn.sa`.
- **Validation:** `check.sh` confirms collection is enabled, all four recordings exist, your answers in `~/lab22/answers.txt` are right and `~/lab22/report.md` has numbers for each workload.

**Browser practice:** this lesson's page has an in-browser Linux terminal exercise: a busy process is running and you find it with `top`, `vmstat`-style tools and `/proc`. It practises the reading; the lab adds disks, swap and sar history.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it misleads | Better |
|---|---|---|
| Reading the first line of `vmstat` or `iostat` as "now" | It is the average since boot | Use an interval and ignore the first report (or `iostat -y`) |
| "Load is 4, the server is overloaded" | Meaningless without the CPU count, and it includes `D`-state tasks | Load ÷ `nproc`; check `b` and `wa` |
| "Only 25% CPU, so CPU is not the problem" | One single-threaded process can be maxing one of four CPUs | `mpstat -P ALL 1`, `top` then `1` |
| "Free memory is 80 MB, we need more RAM" | Free excludes reclaimable cache | Look at `available` and at `si`/`so` |
| "Swap used is 600 MB, the server is swapping" | Old pages can stay in swap for days | Only *current* `si`/`so` or `sar -W` rates matter |
| "%iowait is high, the CPUs are overloaded" | iowait is idle time with I/O pending | Look at the disk: `iostat -x` `await`, `aqu-sz` |
| "%util is 100%, the SSD is saturated" | Parallel devices can be 100% busy and still have headroom | Check `await` and `aqu-sz` trends |
| "Disk is slow" during swapping | The I/O is the swap traffic | Check `si`/`so` first |
| `sar` prints "Cannot open /var/log/sysstat/saDD: No such file or directory" | Collection not enabled, or not run yet today | `systemctl enable --now sysstat`; wait for the first 10-minute sample, or record with `sar -o` |
| High `st` (steal) | The hypervisor is overcommitted | Reduce load on the host (fewer VMs running), or another instance type in the cloud |

**Production habits that cause trouble:** running heavy diagnostic loops (`watch -n 0.1 ...`) on an already overloaded server; leaving `stress-ng` or test loads running; reading a 10-minute sar average and missing a 30-second spike; tuning kernel parameters before identifying the bottleneck.

**Debugging procedure (the "first minute"):** `uptime` → `vmstat 1 5` → `mpstat -P ALL 1 3` → `pidstat 1 3` → `iostat -xz 1 3` → `free -h` → `sar -n DEV 1 3` → `journalctl -k -n 50` (OOM kills, I/O errors). Decide with section 4.8, then find the process.

## 10. Best practices

- **Enable sysstat on every server you build** (P01 requires it). The cost is tiny and history answers "what happened at 03:00?".
- **Know your baseline.** Run the first-minute commands on a healthy server and keep the output; "normal" numbers make abnormal ones obvious.
- **Record evidence while it happens:** `sar -o FILE 1 300 >/dev/null &` at the start of an investigation gives you per-second data to quote in the incident note.
- **State numbers with their context:** "load 6.2 on 2 CPUs", "`w_await` 180 ms at `%util` 100", not "the server is busy".
- **Limit before you stress.** Test loads get a timeout and, for memory, a cgroup limit.
- **Move to graphs and alerts when there is more than one server** (C25), and to a structured method (USE, C22-L14) for complex cases.

## 11. Knowledge check

1. **(Multiple choice)** ubu1 has 2 CPUs. `uptime` shows `load average: 5.80, 5.40, 3.10`, and `vmstat 1` shows `r` = 0-1, `b` = 5, `us` = 3, `wa` = 70. What is the most likely bottleneck?
   a) CPU b) Memory c) Disk I/O d) Network
2. **(Multiple choice)** Which reading proves memory saturation *right now*?
   a) `free` shows 90 MiB free b) `swpd` is 700 MB c) `si` and `so` are non-zero in every line of `vmstat 1` d) `buff/cache` is 1.2 GiB
3. **(Conceptual)** Explain what `%iowait` measures, and why a high value is not a reason to add CPUs.
4. **(Practical)** Write the commands to (a) enable sysstat's background collection on Rocky or Ubuntu, (b) show today's swapping history, (c) show CPU usage between 03:00 and 04:00 from yesterday's file on ubu1 (assume yesterday was the 11th).
5. **(Scenario)** A 4-CPU server shows 25% `us` overall. Users say the batch job is slow. What do you run to check whether the job is CPU-limited, and what output would confirm it?
6. **(Scenario)** `iostat -xz 1` on an NVMe-backed VM shows `%util` 100, `w_await` 0.4 ms, `aqu-sz` 0.9. A colleague says the disk is saturated. Do you agree? Explain with the numbers.
7. **(Calculation)** A disk serves 400 reads/s and 100 writes/s with an average `await` of 12 ms. Roughly how many requests are queued or in service on average? What would you expect if `await` doubled at the same request rate?
8. **(Conceptual)** Name the three questions of the method this lesson uses for each resource, and the course that teaches the full method.

Answers with explanations: [`../exercises/L22_answers.md`](../exercises/L22_answers.md)

## 12. Practical assignment

**Build a weekly resource report for ubu1 from sar history.**

**Context.** Project P01 asks for a weekly report of disk, CPU and login activity. In this assignment you produce the resource part from real sysstat history.

**Requirements.**

1. Leave sysstat collecting on ubu1 for at least **three days** of normal use (keep the VM running for some hours each day; run brewbase-orders and the lab workloads now and then so there is something to see).
2. Write a short Bash script `resource-report.sh` (C02-L24 introduces scripting; a sequence of commands with headings is enough) that prints, for **each day available** in `/var/log/sysstat/`: average and maximum CPU busy %, maximum run queue, minimum `kbavail` (memory available), total swap-in/out activity (any non-zero interval), and maximum `%util` of the main disk.
3. Run it and save the output as `resource-report-<date>.md`.
4. Add a paragraph of interpretation: for each resource, "fine", "watch" or "act", with the number that justifies it and your threshold.
5. Identify the busiest 10-minute interval of the period and explain what was running then (use `last`, your notes or the journal: `journalctl --since ... --until ...`).

**Acceptance criteria.**

- The report covers at least three days and every number comes from `sar -f` on the daily files.
- Thresholds are stated and applied consistently (for example "CPU busy > 80% sustained for 30 minutes = act").
- The busiest interval is identified with its time and a cause backed by evidence.
- The script runs without errors on ubu1 and does not need root (sar files are world-readable on Ubuntu; use `sudo` only if your system differs, and say so).

Hints (open only after a real attempt): [`../exercises/L22_hints.md`](../exercises/L22_hints.md) · Reference solution (open last): [`../exercises/L22_solution.md`](../exercises/L22_solution.md)

## 13. Lesson summary

- For each resource ask about **utilisation, saturation and errors**; saturation (queues, waiting, swapping) is what users feel. The full USE method is C22-L14.
- **Load average** counts runnable *and* uninterruptible tasks; compare it with `nproc`. High load with idle CPUs means I/O.
- CPU time splits into **us, sy, ni, id, wa, hi, si, st**; iowait is idle time, steal is time the hypervisor took; look **per CPU** for single-threaded limits.
- **vmstat** gives the one-glance view (`r`, `b`, `si`/`so`, `us sy id wa st`); **mpstat** and **pidstat** split CPU per core and per process; **iostat -xz** shows disk `await`, `aqu-sz`, `%util`; **ss -s** and **ip -s link** show connections, errors and drops.
- Memory pressure appears as **swap activity** (and PSI), often disguised as disk load; check it first.
- **sysstat** keeps history (`sysstat-collect.timer`, `/var/log/sysstat` or `/var/log/sa`); **sar** reports it (`-u -q -r -W -d -n DEV`, `-f`, `-s/-e`); `sar -o FILE 1 N` records focused evidence.
- **stress-ng** creates controlled load; confine it. Graphs and alerts (Prometheus node exporter) are C25.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) (Brendan Gregg): the observability-tools diagrams and the "60-second analysis" checklist extend this lesson's first-minute procedure; C22 builds on the same author's USE method.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): its "sysstat" and "Improving performance" pages are clear, distribution-neutral references for the tools used here.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the RHEL 9 "Monitoring and managing system status and performance" guide covers sysstat, PCP and tuning on Rocky-compatible systems.
- [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) (SadServers): several scenarios are "the server is slow" problems that need exactly these tools.
