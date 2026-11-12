# C02-LAB22 Which resource is the bottleneck?

> Lesson: [C02-L22 Monitoring resources and Linux performance tools](../../lessons/L22_Monitoring_Resources_And_Linux_Performance_Tools.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft (scripts not yet run on the course VMs)

## Objective

Enable sysstat collection on ubu1, then run four provided workloads, W1 to W4. One is CPU-bound, one memory-bound, one disk-bound and one mixed (two resources at once), in an order you are not told. Watch each with the live tools, name its limiting resource with supporting numbers, and write a one-page resource report from the sar recordings.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS); rocky1 works the same way. Free. The VM keeps working throughout: the memory workload runs inside a systemd scope limited to 128 MiB of RAM, disk workloads write at most a few hundred MiB under `~/lab22/tmp` and delete it, and every workload stops by itself after 60 seconds.

## Prerequisites

- C02-L22 read, especially sections 4.2-4.8 and 7.
- Two SSH sessions to ubu1 (one runs the workload, the other watches).
- About 1 GiB of free disk space (`df -h ~`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| sysstat | 12.6 (Ubuntu 24.04), 12.5 (Rocky 9) | `sar`, `iostat`, `mpstat`, `pidstat`; timers `sysstat-collect.timer`, `sysstat-summary.timer` |
| procps | 4.0.4 (Ubuntu), 3.3.17 (Rocky) | `uptime`, `top`, `vmstat`, `free` |
| stress-ng | From the Ubuntu archive (EPEL on Rocky if needed) | Load generator |
| systemd-run | systemd 255 / 252 | Runs the memory workload in a scope with `MemoryMax=128M` |

## What you will build (sketch)

```text
terminal 1: bash files/workload.sh Wn ──► stress-ng (60 s) ──► CPU / RAM+swap / disk
                     └─ sar -o ~/lab22/Wn.sa 1 60   (per-second recording)
terminal 2: uptime · top (press 1) · vmstat 1 · mpstat -P ALL 1 · pidstat 1 · iostat -xz 1 · free -h
background: sysstat-collect.timer ──► /var/log/sysstat/saDD (every 10 minutes)
result:     ~/lab22/answers.txt (W1=...) + ~/lab22/report.md (numbers from sar -f)
```

## Steps

### Step 1: set up and enable history

```bash
# ubu1
cd ~/c02-labs/LAB22_Which_Resource_Is_The_Bottleneck
bash setup.sh
sudo systemctl enable --now sysstat
systemctl list-timers 'sysstat*' --no-pager
```

```text
== 1/3 packages: sysstat (sar, iostat, mpstat, pidstat) and stress-ng
sysstat version 12.6.1
stress-ng, version 0.17...
== 2/3 swap
NAME      TYPE SIZE USED PRIO
/swap.img file   2G   0B   -2
== 3/3 work directory /home/asha/lab22
...
NEXT                        LEFT  LAST PASSED UNIT                  ACTIVATES
Thu 2026-11-12 11:10:00 UTC 7min  -    -      sysstat-collect.timer sysstat-collect.service
...
```

Why: background collection gives you history for later questions ("what happened at 03:00?") and for P01's weekly report. If `swapon --show` printed nothing, `setup.sh` created a 1 GiB lab swap file (the memory workload needs swap to show its typical signature).

### Step 2: look at the idle baseline

```bash
# ubu1, terminal 2
uptime; nproc; free -h; vmstat 1 5; iostat -xz 1 2
```

Write down the normal values: load, `us`/`id`, `r`, `b`, `si`/`so`, the main disk's `%util`. You will compare everything with this.

### Step 3: run and observe each workload

For each of W1, W2, W3, W4 in turn:

```bash
# ubu1, terminal 1
bash files/workload.sh W1
```

```text
== W1: running for 60s, recording to /home/asha/lab22/W1.sa
== W1 finished. Read the recording with: sar -u -f /home/asha/lab22/W1.sa  (also -r, -W, -q, -d -p, -n DEV)
```

While it runs, in terminal 2 go through the "first minute" of section 9 of the lesson: `uptime`, `vmstat 1 5`, `mpstat -P ALL 1 3`, `pidstat 1 3`, `iostat -xz 1 3`, `free -h`. Note the numbers that change compared with the baseline. Do not read `files/workload.sh` until you have written your answers: its comments name the workloads.

### Step 4: decide, with numbers

Use the decision order of lesson section 4.8: swap activity first, then CPU, then disk, then network. Write one line per workload to `~/lab22/answers.txt`, using `cpu`, `memory`, `disk` or `network`, joined with `+` when two resources are saturated:

```text
W1=...
W2=...
W3=...
W4=...
```

### Step 5: the resource report from sar

For each recording, read the averages:

```bash
# ubu1
for w in W1 W2 W3 W4; do echo "== $w"; sar -u -f ~/lab22/$w.sa | tail -n 1; sar -q -f ~/lab22/$w.sa | tail -n 1; \
  sar -W -f ~/lab22/$w.sa | tail -n 1; sar -d -p -f ~/lab22/$w.sa | grep Average | grep -v loop; done
```

`bash files/sar_summary.sh ~/lab22/W1.sa` prints the same averages as `name=value` lines if you prefer. Write `~/lab22/report.md`: a table with one row per workload (CPU busy %, iowait %, run queue, swap pages/s, busiest disk `%util`, your verdict) and a short paragraph explaining how the numbers led to each verdict, especially for the memory workload (why it is not "disk") and the mixed one.

## Validation

```bash
bash check.sh
```

```text
PASS sysstat: sysstat-collect.timer is enabled and active
PASS sysstat: today's daily data file exists
PASS recording: W1.sa readable by sar
PASS recording: W2.sa readable by sar
PASS recording: W3.sa readable by sar
PASS recording: W4.sa readable by sar
PASS answer: W1 = ...
PASS answer: W2 = ...
PASS answer: W3 = ...
PASS answer: W4 = ...
PASS report: W1 has supporting numbers
PASS report: W2 has supporting numbers
PASS report: W3 has supporting numbers
PASS report: W4 has supporting numbers
All checks passed.
```

A wrong answer prints a FAIL line with a hint, not the right answer: look at the recording again. `solution.sh` is a reference that runs the four workloads for 30 s each and decides from the sar data with simple thresholds; read it after you have passed.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `workload.sh`: `ERROR: run setup.sh first` | sysstat or stress-ng missing | `bash setup.sh` |
| `sar: Cannot open /var/log/sysstat/saDD` | Collection not enabled or no sample yet today | `sudo systemctl enable --now sysstat`; the daily file appears at the next sample (or after `sudo systemctl restart sysstat`) |
| "today's daily data file" FAIL right after enabling | First 10-minute sample not taken yet | Wait up to 10 minutes, or `sudo systemctl restart sysstat` |
| W3 shows no swapping | No swap on the system, or swap full | `swapon --show`; re-run `setup.sh` (it adds a lab swap file when there is none) |
| The disk workloads barely show on `%util` | Very fast host storage absorbs the writes | Watch `w_await`, `aqu-sz`, `b` and `wa` too; the signature is still there in relative terms |
| VM becomes sluggish during a workload | Expected for 60 seconds | It ends by itself; `pkill stress-ng` stops it early |

## Cleanup

`bash cleanup.sh` removes `~/lab22` and the lab swap file if `setup.sh` created one; `bash check.sh --cleaned` confirms. Keep sysstat collecting: P01's weekly report and the C02-L22 assignment use its history.

## Stretch goals

1. Run W2 with `nice -n 19` alongside W1 and explain the `%nice` column.
2. Run any workload while watching `cat /proc/pressure/{cpu,memory,io}` once per second (`watch -n1 'cat /proc/pressure/*'`) and relate PSI to what vmstat shows.
3. Write a fifth workload that saturates the **network** between ubu1 and rocky1 (for example `iperf3` from the distribution repositories) and identify it with `sar -n DEV 1`.
