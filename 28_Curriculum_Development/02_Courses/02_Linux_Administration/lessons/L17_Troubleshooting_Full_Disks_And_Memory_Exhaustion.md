---
id: C02-L17
course: C02
module: C02-M5
title: Troubleshooting full disks and memory exhaustion
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L15, C02-L16]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 LTS (ubu1)", "Rocky Linux 9 (rocky1)", "df, du, find, lsof 4.95, truncate (coreutils 9.4)", "tune2fs (e2fsprogs 1.47)", "journalctl, systemctl (systemd 255 / 252)", "logrotate 3.21, systemd-tmpfiles", "The course orders-api stub and tracer in labs/LAB17_The_Server_That_Ran_Out_Of_Everything/files"]
diagrams: []
labs: [C02-LAB17]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Troubleshooting full disks and memory exhaustion

## 1. Lesson introduction

"Orders fail intermittently and the server is slow." That is the whole ticket. You log in to ubu1 and every second command behaves oddly: a tab completion prints `cannot create temp file for here-document: No space left on device`; `df -h` says the root filesystem is 100% used, but when you add up the big directories with `du` they come to barely half of it; a cache directory refuses new files although its filesystem is only 3% full; and `brewbase-orders` restarts every half-minute with `Result: oom-kill`. Three different resources are exhausted at once, and each has a trap that catches people who act before they look.

Running out of disk space, inodes or memory is among the most frequent production incidents on any Linux server, and among the most commonly asked troubleshooting interview scenarios. The fixes are usually small. The damage comes from **dangerous clean-up**: deleting a log a process still holds open (which frees nothing), deleting a database file because it was "the biggest thing", or rebooting a server that would have recovered with one command, losing the evidence and sometimes the data.

This lesson gives you a method for each resource: how to locate what is consuming space or inodes, how to recover space held by deleted-but-open files without a reboot, how to diagnose a service repeatedly killed for memory and choose between a limit, a fix and more resources, and how to write the incident note that makes it the last time.

## 2. Prerequisites

- `df`, `du`, inodes, ext4 reserved blocks and mount points (C02-L14).
- LVM and how to grow a volume online (C02-L15): sometimes the right fix is more space.
- `free`, `vmstat`, OOM kill evidence and `MemoryMax=` (C02-L16).
- The service-diagnosis routine and incident notes (C02-L13); logrotate and journal size limits (C02-L12).
- Signals and `/proc/PID/fd` (C02-L10).

**Self-check:**

1. What does `df -i` show that `df -h` does not?
2. Which kernel log line tells you a process was killed because its systemd service hit `MemoryMax=`?
3. What does `copytruncate` do in a logrotate policy?

## 3. Learning objectives

After this lesson you will be able to:

1. **Locate** what is consuming disk space or inodes on a full filesystem using `df`, `du` and `find`.
2. **Explain** `df`/`du` discrepancies and **recover** space held by deleted-but-open files without rebooting (`lsof +L1`, `/proc/PID/fd`).
3. **Distinguish** safe from dangerous clean-up, including ext4 reserved blocks and journal and log sizes.
4. **Diagnose** a service repeatedly killed for memory from `systemctl status` and `journalctl -k`, and **choose** between a limit, a fix and more resources.
5. **Write** an incident note with prevention actions (rotation, monitoring thresholds, limits).

## 4. Conceptual explanation

### 4.1 Triage: which resource is exhausted?

"Slow and failing" can be CPU, memory, disk space, inodes or I/O. Before investigating one, spend one minute checking all of them, read-only:

```bash
# Ubuntu 24.04 and Rocky 9: 60-second resource triage
uptime                                  # load averages: is the CPU queue long?
df -h                                   # space per filesystem
df -i                                   # inodes per filesystem
free -h                                 # memory and swap
systemctl --failed                      # failed units
journalctl -p err -b -n 30 --no-pager   # recent errors from everything, this boot
```

Each exhausted resource has typical symptoms:

| Resource | Typical symptoms |
|---|---|
| Disk space | `No space left on device` (error `ENOSPC`); writes fail; services fail to start or to log; databases refuse writes; package installs fail; shell here-documents and tab completion fail; journald stops writing |
| Inodes | **The same message**, `No space left on device`, while `df -h` shows free space |
| Memory | Slowness (swapping, `si`/`so` in `vmstat`), then processes killed: `Result: oom-kill`, `Out of memory: Killed process` in `journalctl -k` |

Note the overlap: "No space left on device" means "the filesystem cannot allocate what you asked for", which can be blocks **or** inodes. Always check both.

### 4.2 What fills disks

The usual causes, roughly in order of frequency on servers:

1. **Logs** that are not rotated, rotated without removal, or produced at debug level (C02-L12).
2. **The systemd journal**, if persistent and without a size limit (`journalctl --disk-usage`; `SystemMaxUse=` in `journald.conf`). By default journald caps itself at 10% of the filesystem (and at most 4 GiB), so it is rarely the only cause, but it adds up.
3. **Caches and temporary files**: package caches (`/var/cache/apt`, `/var/cache/dnf`), application caches, core dumps (`/var/lib/systemd/coredump`), forgotten exports and backups.
4. **Containers and images** (`/var/lib/docker`, C12) on hosts that run them.
5. **Data** that simply grew: databases, uploads. Then the fix is more space (C02-L15) and a capacity plan, not deletion.

### 4.3 When `df` and `du` disagree

`df` asks the filesystem how many blocks are allocated; `du` walks the directory tree and adds up the files it can see. They measure different things, so a difference is a clue:

| `df` used > `du` total because... | How to confirm | Fix |
|---|---|---|
| **Deleted files still open.** A file is only really removed when its last link **and** its last open file descriptor are gone. `rm` removes the name; a process that has the file open keeps the blocks allocated, and `du` can no longer see them | `sudo lsof +L1` (open files with fewer than 1 link: deleted), or `ls -l /proc/*/fd 2>/dev/null \| grep deleted` | Restart or reload the process so it closes the file; or truncate the file through `/proc/PID/fd/N` (section 4.4) |
| **Files hidden under a mount point** (written before a filesystem was mounted over the directory) | Bind-mount the parent elsewhere and look: `sudo mount --bind / /mnt/rootview; sudo du -sh /mnt/rootview/var/log/brewbase` | Unmount the upper filesystem in a window, move or delete the hidden files |
| **Reserved blocks and metadata** (ext4 keeps 5% for root) | `sudo tune2fs -l /dev/... \| grep -i 'reserved block count'` | Normal; do not "fix" |
| **`du` lacked permission** to read some directories | Run `du` with `sudo` | |

The first is the classic: someone deletes a 4 GB log to fix a full disk, `df` does not change, and they conclude the deletion "did not work" and start deleting other things.

### 4.4 Recovering space held by a deleted-but-open file

`lsof` lists open files; `+L1` selects those whose link count is below 1:

```text
COMMAND  PID     USER   FD   TYPE DEVICE   SIZE/OFF NLINK   NODE NAME
python3 3305 brewbase    3w   REG  252,0 5368709120     0 262201 /var/log/brewbase/trace.log.1 (deleted)
```

`FD 3w` is file descriptor 3, opened for writing; `SIZE/OFF` is the size (5 GiB here); `NLINK 0` and `(deleted)` confirm the name is gone. There are three ways to get the space back, in order of preference:

1. **Make the process close it, properly.** If it is a service that should be running, the normal mechanism is a log reopen: many daemons reopen their logs on `systemctl reload` or `SIGHUP`, which is what logrotate's `postrotate` scripts trigger. Otherwise restart the service.
2. **Stop the process**, if it should not be running at all (a forgotten debug tool). When it exits, its descriptors close and the space is freed.
3. **Truncate it through `/proc`** when you can do neither right now (a critical process you cannot restart): `sudo truncate -s 0 /proc/3305/fd/3` (or `: | sudo tee /proc/3305/fd/3`). The process keeps writing into an empty file. Use this as a bridge until you can fix the cause.

To empty a large log that is **not** deleted and still being written, truncate it in place (`sudo truncate -s 0 FILE`) instead of deleting it: the space is freed immediately and the writer carries on. Deleting it would only make the space disappear into a deleted-but-open file.

### 4.5 Inode exhaustion

On ext4, the number of inodes is fixed when the filesystem is created (C02-L14). Millions of tiny files (session files, cache entries, mail queues, a runaway job creating a file per request) can use them all while the disk is nearly empty. `df -i` shows `IUse% 100%`. To find where:

```bash
sudo du --inodes -x /var/cache/brewbase | sort -n | tail -n 5     # directories by file count
sudo find /var/cache/brewbase -xdev -type f -mtime +1 | wc -l     # how many older than a day
```

`du --inodes` counts inodes instead of bytes; `-x` stays on one filesystem. Remove with `find ... -delete`: `rm dir/*` fails with `Argument list too long` when the shell expands hundreds of thousands of names, and `find` also lets you restrict by name pattern and age (`-name 'render-*.tmp' -mtime +1`). XFS creates inodes dynamically and rarely runs out, but it can when the filesystem is nearly full of data.

### 4.6 Safe and dangerous clean-up

| Usually safe (after confirming) | Dangerous |
|---|---|
| Rotated and compressed old logs (`*.gz`, `*.1`) of known applications | Deleting a log a process has open (frees nothing; the file is gone for later diagnosis) |
| Package caches: `sudo apt clean`, `sudo dnf clean all` | Deleting anything under `/var/lib` (databases, package state) "because it is big" |
| Journal: `sudo journalctl --vacuum-size=200M` (keeps the newest) | `rm -rf /var/log/*` (removes directories services expect; breaks logging) |
| Stale temporary and cache files, identified by name and age, that the application regenerates | Deleting files by size alone without knowing what they are |
| Truncating (not deleting) an active log you have copied or no longer need | Rebooting to "free space": loses evidence, and a full disk is still full after the reboot |
| Core dumps you have examined or do not need: `coredumpctl list`, then remove | `chmod`/`chown` changes to "make space" (they do not) |

**ext4 reserved blocks** deserve a note. By default 5% of an ext4 filesystem is reserved for root, so when ordinary users see 100% full, root still has room to log in, run `sudo`, and clean up. You can reduce the reservation in an emergency (`sudo tune2fs -m 1 /dev/mapper/ubuntu--vg-ubuntu--lv` frees four of the five percent instantly), but that only borrows the safety margin: put it back after the incident. XFS (Rocky's default) has no such reserve, so a full XFS root is harder to work on.

### 4.7 Repeated OOM kills: limit, fix or more resources?

A service that keeps being OOM-killed shows a pattern you know from C02-L16:

- `systemctl status UNIT`: `Result: oom-kill` (or `activating (auto-restart) (Result: oom-kill)` between restarts); `systemctl show UNIT -p NRestarts` counts automatic restarts.
- `journalctl -u UNIT`: `A process of this unit has been killed by the OOM killer.`
- `journalctl -k`: `Memory cgroup out of memory: Killed process PID (...) ... anon-rss:...` when a `MemoryMax=` limit was hit; `Out of memory:` when the whole server ran out.
- Memory growing steadily between kills (`systemctl status` `Memory:` line, `systemd-cgtop`).

Then decide which of three responses fits the evidence:

| Evidence | Response |
|---|---|
| Memory grows without bound under constant load, usually after a change (release, setting) | **Fix** the cause (roll back the change, correct the setting, report the leak). Keep the limit: it is what kept the rest of the server alive |
| Memory rises with load and levels off, but the level is above the limit; the limit was a guess | **Raise the limit** deliberately, based on measured peak plus headroom (C02-L16 assignment) |
| The whole server is short: several services together need more than RAM, swap is busy | **More resources** (RAM, or move a service elsewhere), and limits so one service cannot starve the rest |
| No limit at all; the whole server thrashed and the kernel killed something | **Add a limit** first (`MemoryMax=`, `MemoryHigh=`), then investigate as above |

"Remove the limit" is almost never right: it converts a one-service problem into a whole-server problem.

### 4.8 Prevention: rotation, thresholds and limits

Every exhaustion incident should end with at least one prevention action from this list:

- **Rotation and retention:** a logrotate policy for every application log (`daily`, `rotate N`, `compress`, `maxsize`, and `copytruncate` or a `postrotate` reload; C02-L12); `SystemMaxUse=` for a persistent journal.
- **Ageing of temporary data:** `systemd-tmpfiles` rules (`/etc/tmpfiles.d/*.conf`) that delete files older than an age in cache directories; application-side cache limits.
- **Separation:** logs, caches and data on their own filesystems or LVs, so one cannot fill the others (C02-L14, C02-L15).
- **Monitoring thresholds:** alert on space **and** inodes (for example warning at 80%, critical at 90%), on the *rate* of growth, on `MemAvailable`, and on OOM kills or restarts per unit (C25 builds these).
- **Limits:** `MemoryMax=`/`MemoryHigh=` on services; quotas for user data where appropriate.
- **Hygiene:** remove debugging tools and temporary services when an investigation ends.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| `ENOSPC` | "No space left on device": no free blocks **or** no free inodes | Always meaning "disk full of data" |
| Deleted-but-open file | A file with no name left, kept alive by an open descriptor | A deleted file (fully freed) |
| `lsof +L1` | List open files with link count below 1 (deleted) | `lsof` without filters |
| Truncate | Set a file's size to 0 in place, freeing its blocks | Delete |
| Inode exhaustion | No free inodes; new files fail despite free space | A full disk |
| Reserved blocks | ext4 blocks only root may use (5% by default) | Space used by files |
| Repeated OOM kill | A service killed for memory again and again, restarted by systemd | A one-off crash |
| tmpfiles rule | A `systemd-tmpfiles` line that creates, cleans or ages files | logrotate |
| Prevention action | A change that stops the incident recurring or detects it earlier | The fix |

## 5. Architecture and working principles

How a file's space is tied to names and descriptors explains the most confusing part of disk incidents:

1. A file's data blocks belong to its **inode**. A **name** (directory entry) points to the inode; the inode's **link count** says how many names do.
2. A process that opens the file gets a **file descriptor** pointing to the same inode; the kernel counts open references too.
3. `rm` removes a name and lowers the link count. The kernel frees the inode and its blocks only when the link count is 0 **and** no process has it open.
4. So a deleted log held open by a running process keeps all its blocks: `df` (which asks the filesystem) counts them; `du` (which walks names) cannot see them. `/proc/PID/fd/N` is still a path to the inode, which is why truncating through it works.

For memory, the chain is the one from C02-L16: a leak grows the cgroup's memory; at `MemoryHigh=` the kernel throttles it; at `MemoryMax=` the kernel OOM-kills a process in the cgroup; systemd records `oom-kill` and `Restart=on-failure` starts it again, and the cycle repeats until the cause is removed.

**Working principles:**

- **Check every resource before fixing one.** Incidents often have more than one exhausted resource, and one can cause another (a full disk stops log rotation; memory pressure slows disk I/O).
- **Identify before you delete.** Know what a file is, who writes it, and whether it is open before removing it.
- **Truncate active files; delete inactive ones.**
- **Free space is a symptom fix; growth is the cause.** Always ask what will fill it again, and when.
- **Never remove the guard rail that contained the damage.** Limits, reserved blocks and separate filesystems are why the server is still reachable.

## 6. Real-world engineering examples

**The log deleted twice.** An API server alerts at 98% disk. The on-call engineer finds a 30 GB `app.log`, deletes it, and sees no change in `df`. Assuming the alert is wrong, they delete old release directories, which breaks rollback. `lsof +L1` would have shown the application still writing to the deleted 30 GB file. A reload (which reopened the log) freed the space instantly. Prevention: logrotate with a `postrotate` reload and `maxsize`, and a runbook line: "never `rm` an active log; truncate it or rotate it".

**The session directory with no inodes.** A PHP-style web application stores one file per user session in a cache directory on a small ext4 volume. Session clean-up was disabled during a migration. Months later, logins fail with "No space left on device" while `df -h` shows 20% used; `df -i` shows 100%. Deleting files older than a day with `find -mtime +1 -delete` restores logins in minutes. Prevention: re-enable session expiry, a tmpfiles age rule as a backstop, and inode alerts next to space alerts.

**The service that was always up.** A reporting service has `MemoryMax=1G` and restarts on failure. After a library upgrade it leaks memory and is OOM-killed every 40 minutes; each kill loses in-flight reports, but uptime dashboards stay green because systemd restarts it in seconds. A weekly review of `journalctl -k | grep -c 'Killed process'` finds 250 kills. Rolling back the library ends them; an alert on OOM kills per unit is added so the next leak is noticed on day one, not week three.

## 7. Technical demonstration

This demonstration runs the lab's scenario on **ubu1 (Ubuntu Server 24.04)** and walks through the diagnosis. Rocky Linux differences are noted.

> **About the outputs:** the stub's and tracer's messages come from the course scripts; the `df`, `du`, `lsof`, systemd and kernel outputs follow the formats of Ubuntu 24.04 (coreutils 9.4, lsof 4.95, systemd 255, Linux 6.8) but have not been captured from a VM by the authors. Sizes depend on your disk.

### 7.1 Break it and reproduce the symptoms

```bash
# Ubuntu 24.04 (ubu1)
cd ~/c02-labs/LAB17_The_Server_That_Ran_Out_Of_Everything
bash setup.sh
for i in 1 2 3 4 5; do curl -s -o /dev/null -w '%{http_code} ' --max-time 2 http://127.0.0.1:3000/healthz; sleep 3; done; echo
curl -s -H 'Content-Type: application/json' -d '{"item":"flat white"}' http://127.0.0.1:3000/orders
```

```text
200 200 000 200 200
{"error": "order cache write failed: No space left on device"}
```

`000` is curl's code for "no answer" (the service was restarting at that moment): the intermittent failure. The POST fails with ENOSPC every time.

### 7.2 Triage

```bash
uptime; df -h /; df -i /var/cache/brewbase; free -h
systemctl status brewbase-orders --no-pager | head -n 5
```

```text
 10:42:18 up  3:02,  2 users,  load average: 1.12, 0.71, 0.40
Filesystem                         Size  Used Avail Use% Mounted on
/dev/mapper/ubuntu--vg-ubuntu--lv   23G   22G     0 100% /
Filesystem     Inodes IUsed IFree IUse% Mounted on
/dev/loop7       1024  1024     0  100% /var/cache/brewbase
               total        used        free      shared  buff/cache   available
Mem:           1.9Gi       610Mi       180Mi       1.1Mi       1.1Gi       1.3Gi
Swap:          3.0Gi       2.0Mi       3.0Gi
● brewbase-orders.service - Brewbase orders API (C02 course stub)
     Loaded: loaded (/etc/systemd/system/brewbase-orders.service; enabled; preset: enabled)
    Drop-In: /etc/systemd/system/brewbase-orders.service.d
             └─10-port.conf
     Active: active (running) since Thu 2026-11-12 10:42:01 UTC; 17s ago
```

Three findings: the root filesystem has 0 bytes available for ordinary users (`Used` is less than `Size` because of the reserved 5%); the cache volume has no inodes; and the service started only 17 seconds ago. Memory overall is fine (`available` 1.3Gi): whatever kills the service is a limit, not the whole server.

### 7.3 Disk: find the space, including what du cannot see

```bash
# Ubuntu 24.04 and Rocky 9
sudo du -xh --max-depth=1 / 2>/dev/null | sort -h | tail -n 4
sudo du -xh --max-depth=1 /var/log | sort -h | tail -n 3
ls -lh /var/log/brewbase
```

```text
1.9G    /usr
11G     /var
13G     /
11G     /var/log
11G     /var/log/brewbase
total 11G
-rw-r--r-- 1 brewbase brewbase 2.4K Nov 12 10:42 orders.log
-rw-r--r-- 1 brewbase brewbase  11G Nov 12 10:42 trace.log
```

- `du -x` stays on the root filesystem (it skips `/proc`, other mounts and the cache volume); `--max-depth=1` shows one level; `sort -h` understands `K`/`M`/`G`.
- `du` finds 13G, but `df` says 22G used: about **9G is missing**. Before deleting `trace.log`, look for deleted-but-open files:

```bash
sudo lsof +L1
```

```text
COMMAND  PID     USER   FD   TYPE DEVICE    SIZE/OFF NLINK   NODE NAME
python3 3305 brewbase    3w   REG  252,0  9395240960     0 262201 /var/log/brewbase/trace.log.1 (deleted)
```

There are the missing 9 GB: `trace.log.1` was deleted (somebody's earlier "clean-up") but process 3305 still has it open (`3w`: descriptor 3, open for writing). Who is it?

```bash
systemctl status 3305 --no-pager | head -n 4
```

```text
● brewbase-tracer.service - Brewbase request tracer (temporary, ticket BB-2214)
     Loaded: loaded (/etc/systemd/system/brewbase-tracer.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-11-12 10:41:12 UTC; 1min 6s ago
```

A "temporary" tracer from an old ticket, enabled at boot, holding two huge files. The ticket is closed and the tracer is not part of the service, so the right fix is to stop and disable it (option 2 in section 4.4), then empty its large log in place:

```bash
sudo systemctl disable --now brewbase-tracer
sudo truncate -s 0 /var/log/brewbase/trace.log
df -h /
```

```text
Removed "/etc/systemd/system/multi-user.target.wants/brewbase-tracer.service".
Filesystem                         Size  Used Avail Use% Mounted on
/dev/mapper/ubuntu--vg-ubuntu--lv   23G  4.7G   17G  22% /
```

Had the holder been a process you could not stop, `sudo truncate -s 0 /proc/3305/fd/3` would have freed the deleted file's 9 GB while it kept running. On **Rocky Linux** install `lsof` first (`sudo dnf install -y lsof`), or use `sudo ls -l /proc/*/fd 2>/dev/null | grep deleted`.

### 7.4 Inodes: find the many small files

```bash
# Ubuntu 24.04 and Rocky 9
sudo du --inodes -x /var/cache/brewbase | sort -n | tail -n 3
sudo ls /var/cache/brewbase/menu-render | head -n 3
sudo find /var/cache/brewbase/menu-render -type f -name 'render-*.tmp' | wc -l
```

```text
1        /var/cache/brewbase/lost+found
1010     /var/cache/brewbase/menu-render
1013     /var/cache/brewbase
render-000000.tmp
render-000001.tmp
render-000002.tmp
1010
```

A thousand stale temporary render files. They are temporary by name, regenerated on demand, and nothing holds them open (`sudo lsof +D /var/cache/brewbase/menu-render` prints nothing). Remove them by pattern:

```bash
sudo find /var/cache/brewbase/menu-render -xdev -type f -name 'render-*.tmp' -delete
df -i /var/cache/brewbase
```

```text
Filesystem     Inodes IUsed IFree IUse% Mounted on
/dev/loop7       1024    14  1010    2% /var/cache/brewbase
```

(The cache volume in the lab is tiny on purpose; on a real server the counts are in the hundreds of thousands, and the same commands apply.)

### 7.5 Memory: the service that keeps being killed

```bash
# Ubuntu 24.04 and Rocky 9
systemctl show brewbase-orders -p NRestarts -p MemoryMax -p MemoryCurrent
journalctl -u brewbase-orders --no-pager | grep -E 'OOM|oom-kill' | tail -n 4
sudo journalctl -k --no-pager | grep 'Killed process' | tail -n 2
sudo grep -n CACHE /etc/brewbase/orders.env
```

```text
NRestarts=4
MemoryMax=268435456
MemoryCurrent=203857920
systemd[1]: brewbase-orders.service: A process of this unit has been killed by the OOM killer.
systemd[1]: brewbase-orders.service: Failed with result 'oom-kill'.
kernel: Memory cgroup out of memory: Killed process 3561 (python3) total-vm:532188kB, anon-rss:259712kB, file-rss:7168kB, shmem-rss:0kB, UID:998 pgtables:640kB oom_score_adj:0
kernel: Memory cgroup out of memory: Killed process 3602 (python3) total-vm:532188kB, anon-rss:259584kB, file-rss:7040kB, shmem-rss:0kB, UID:998 pgtables:636kB oom_score_adj:0
5:ORDERS_CACHE_DIR=/var/cache/brewbase
6:ORDERS_CACHE_MODE=unbounded
```

- Four automatic restarts, each after an OOM kill **inside the cgroup** (`Memory cgroup out of memory`) at about 254 MiB of anonymous memory (259,712 KiB), just under the 256 MiB limit (268,435,456 bytes).
- `MemoryCurrent` (194 MiB) is climbing again: about 8 MiB per second, so it is killed roughly every 30 seconds. The limit is doing its job: the rest of ubu1 is unaffected.
- The settings file has `ORDERS_CACHE_MODE=unbounded`: the stub's "menu render" cache never evicts anything. That is a **fix** case (section 4.7), not a "raise the limit" case: with an unbounded cache no limit would ever be enough.

```bash
sudo sed -i 's/^ORDERS_CACHE_MODE=.*/ORDERS_CACHE_MODE=bounded/' /etc/brewbase/orders.env
sudo systemctl edit brewbase-orders          # add: [Service] MemoryHigh=192M  (keep MemoryMax=256M)
sudo systemctl reset-failed brewbase-orders
sudo systemctl restart brewbase-orders
sleep 60; systemctl show brewbase-orders -p MemoryCurrent -p MemoryHigh
```

```text
MemoryCurrent=48496640
MemoryHigh=201326592
```

Memory now stays around 46 MiB (eight cached renders of 4 MiB plus the interpreter). `MemoryHigh=192M` adds an early brake below the hard limit.

### 7.6 Prevention: rotation and cache ageing

```bash
# Ubuntu 24.04 and Rocky 9
sudo tee /etc/logrotate.d/brewbase >/dev/null <<'EOF'
/var/log/brewbase/*.log {
    daily
    rotate 7
    maxsize 50M
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
EOF
sudo logrotate -d /etc/logrotate.d/brewbase 2>&1 | tail -n 4
echo 'd /var/cache/brewbase/menu-render 0750 brewbase brewbase 1d' | sudo tee /etc/tmpfiles.d/brewbase-cache.conf
sudo systemd-tmpfiles --create /etc/tmpfiles.d/brewbase-cache.conf
```

- The logrotate policy (C02-L12) rotates daily **or** when a log exceeds 50 MB (`maxsize`), keeps 7 compressed generations, and uses `copytruncate` because the stub opens its log per write and has no reopen signal. `logrotate -d` is a dry run that shows what would happen and reports syntax errors.
- The tmpfiles line says: the directory `menu-render` exists with these owners and mode, and files in it older than **1 day** are removed by the daily `systemd-tmpfiles-clean.timer`. That is the backstop that would have prevented the inode exhaustion.
- Monitoring thresholds (space and inodes at 80%/90%, OOM kills per unit) belong in the incident note as actions for the monitoring owner (C25).

Optionally put the reserve back where you found it if you changed it during the incident (`sudo tune2fs -m 5 DEVICE`); here we did not touch it.

### 7.7 Verify as the client, wait, and write the note

```bash
for i in $(seq 10); do curl -s -o /dev/null -w '%{http_code} ' --max-time 2 http://127.0.0.1:3000/healthz; sleep 3; done; echo
curl -s -H 'Content-Type: application/json' -d '{"item":"flat white"}' http://127.0.0.1:3000/orders
```

```text
200 200 200 200 200 200 200 200 200 200
{"id": 1, "item": "flat white", "qty": 1}
```

After ten minutes without a restart, `bash check.sh` in the lab folder confirms everything. The incident note:

```text
Incident BB-2231 orders failing, ubu1 slow                         2026-11-12  author: <you>
Symptom:    10:40 order screens: intermittent "cannot reach orders" and "order not saved".
Impact:     ~20 min of failed or rejected orders; no data lost.
Evidence:   df -h /: 100% (Avail 0); du -x /: 13G vs df 22G used; lsof +L1: brewbase-tracer (PID 3305)
            holding deleted trace.log.1 (8.75 GiB); trace.log 11G.
            df -i /var/cache/brewbase: 100%; du --inodes: 1,010 render-*.tmp files.
            systemctl: NRestarts=4, Result oom-kill; journalctl -k: Memory cgroup out of memory at
            ~254 MiB anon-rss every ~30 s; orders.env ORDERS_CACHE_MODE=unbounded.
Causes:     1 a temporary tracer (BB-2214) left enabled wrote an unrotated log and held a deleted one;
            2 stale render files never aged out of the cache volume;
            3 a settings change made the render cache unbounded -> leak -> repeated cgroup OOM kills.
Fix:        10:51 disabled tracer, truncated trace.log (free 17G); 10:55 deleted stale render files
            (inodes 2%); 10:58 cache mode bounded, MemoryHigh=192M added, restart; 11:09 10 min stable.
Prevention: logrotate policy (daily, maxsize 50M, rotate 7); tmpfiles age rule 1d for menu-render;
            alerts: space and inodes >80%, OOM kills per unit >0; change review for settings files;
            debugging services get an end date and are removed when their ticket closes.
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB17_The_Server_That_Ran_Out_Of_Everything/README.md`](../labs/LAB17_The_Server_That_Ran_Out_Of_Everything/README.md). Summary:

- **Objective:** from the ticket "orders fail intermittently and the server is slow", restore space and inodes without rebooting, stabilise `brewbase-orders`, and add rotation and limits.
- **Environment and cost:** ubu1, free, about 90 minutes. Real mode fills ubu1's root filesystem; `LAB17_SAFE=yes` gives `/var/log/brewbase` its own 1 GiB filesystem instead (CI uses safe mode).
- **Validation:** `check.sh` confirms at least 20% free space, no deleted-but-open logs, the tracer stopped, cache inodes below 50%, a bounded cache, `MemoryMax=` of at most 256M plus `MemoryHigh=`, ten minutes of uptime without a restart, `/healthz` 200 and a saved order, and a working logrotate policy.

**Browser practice:** this lesson's browser version lets you work through an injected full-disk scenario in an in-browser Linux VM: find what filled the disk, including a deleted-but-open file, and free space safely.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Better |
|---|---|---|
| Deleting the biggest file without knowing what it is | Lost data, broken application | Identify (`lsof`, `fuser`, package ownership with `dpkg -S` / `rpm -qf`) before deleting |
| `rm` on an active log | No space freed; evidence gone | Truncate in place, or rotate and reload |
| Ignoring the `df`/`du` gap | Hours spent deleting the wrong things | `lsof +L1` as soon as the numbers disagree |
| Checking only `df -h` | Inode exhaustion missed | Always `df -i` too |
| `rm -rf /var/log/*` | Services fail because directories vanished | Delete specific old files; recreate directories with correct ownership |
| Rebooting to fix a full disk | Evidence lost; disk still full (unless the space was in deleted-open files, which hides the cause) | Find and fix without rebooting |
| Raising `MemoryMax=` for a leak | The service is killed later instead of sooner; the server eventually suffers | Fix the cause; raise limits only for measured, bounded needs |
| Removing `MemoryMax=` | One leak can take down the whole server | Keep limits; add `MemoryHigh=` |
| Freeing space and closing the ticket | It fills again next week | Prevention actions in the note, with owners |

**Debugging tips:** `ncdu -x /` for interactive exploration of a full filesystem; `find / -xdev -size +500M -printf '%s %p\n' 2>/dev/null | sort -n | tail` for large files; `journalctl --disk-usage` for the journal; `coredumpctl list` for core dumps; `ls -l /proc/*/fd 2>/dev/null | grep deleted` when `lsof` is not installed.

**Performance note:** walking a huge tree with `du` or `find` is itself heavy I/O on a struggling server; start at the top level with `--max-depth=1` and descend into the biggest directory only.

## 10. Best practices

- Run the **60-second resource triage** first; incidents often exhaust more than one resource.
- **Separate filesystems** for logs, caches and data, so one runaway writer cannot stop the OS (C02-L14, C02-L15).
- Every log has a **rotation policy** with a size bound; every cache has an **age or size bound**; the journal has `SystemMaxUse=` when persistent.
- **Alert on trends and both budgets:** space and inodes, growth rate, `MemAvailable`, OOM kills and restarts per unit (C25).
- **Debug tools have an expiry:** temporary services, tracers and debug log levels are removed when the ticket closes.
- **Contain, then cure:** keep memory limits and reserved blocks as guard rails; fix the cause behind every OOM kill.
- **Blameless notes with owners:** each prevention action has an owner and a date (C22).

## 11. Knowledge check

1. **(Multiple choice)** An application logs `No space left on device`. `df -h` on its filesystem shows 35% used. What do you check next?
   a) `free -h` b) `df -i` c) `du -sh /` d) `lsof +L1`
2. **(Multiple choice)** You delete a 6 GB log and `df` shows no change. Which command most directly shows why?
   a) `du -sh /var/log` b) `sudo lsof +L1` c) `sudo tune2fs -l` d) `journalctl --disk-usage`
3. **(Command output)** Interpret: `nginx 1201 www-data 5w REG 252,0 4294967296 0 131090 /var/log/nginx/access.log.1 (deleted)`. What happened, and give two ways to recover the space without a reboot.
4. **(Conceptual)** Why can root still write to an ext4 filesystem that ordinary users see as 100% full, and why is that useful during an incident? What is different on XFS?
5. **(Practical)** Write commands to (a) find the five directories with the most files under `/srv/sessions` on one filesystem, and (b) delete files there older than two days matching `sess_*`, safely.
6. **(Scenario)** `brewbase-orders` shows `NRestarts=37` and `Result: oom-kill`; the kernel log shows `Memory cgroup out of memory` kills at about 254 MiB each time, and memory grows steadily between kills under constant load. A colleague wants to set `MemoryMax=1G`. What do you recommend, and why?
7. **(Scenario)** The whole server (no memory limits) became unresponsive for five minutes, then the kernel logged `Out of memory: Killed process 812 (postgres)`. The real culprit was a reporting job. What two changes prevent a repeat?
8. **(Practical)** List three prevention actions you would put in the incident note for a full `/var` caused by an unrotated application log, with the command or file for each.

Answers with explanations: [`../exercises/L17_answers.md`](../exercises/L17_answers.md)

## 12. Practical assignment

**A disk-and-memory runbook with a tested helper script.**

1. Complete C02-LAB17 and its incident note.
2. Write a runbook "ubu1: No space left on device / service OOM-killed" with numbered steps: triage commands, how to tell space from inodes, how to find large files and directories, how to detect and release deleted-but-open files, the safe/dangerous clean-up table adapted to ubu1, the limit/fix/resources decision for OOM kills, and where each piece of evidence goes in the note.
3. Write a **read-only** helper script `space-report.sh PATH` that prints, for the filesystem holding PATH: `df -h` and `df -i` lines, the 5 largest directories one level below PATH (staying on that filesystem), the 5 directories with most inodes, and any deleted-but-open files on that filesystem. It must make no changes, work as root on Ubuntu 24.04 and Rocky 9, and exit non-zero if space or inodes are above 90%.
4. Test the script during a fresh LAB17 round (before fixing) and after fixing, and include both outputs.

**Acceptance criteria:** the runbook is followable by a colleague without this lesson; the script passes `bash -n` and (if you have it) ShellCheck without warnings; it is read-only; its output during the broken round shows the full filesystem, the large trace log and the deleted-but-open file, and its exit code is non-zero then and zero after the fix.

Hints (open only after a real attempt): [`../exercises/L17_hints.md`](../exercises/L17_hints.md) · Reference solution (open last): [`../exercises/L17_solution.md`](../exercises/L17_solution.md)

## 13. Lesson summary

- Start with a **60-second triage** of CPU load, space, inodes, memory, failed units and recent errors: several resources can be exhausted at once.
- `No space left on device` means no free **blocks or inodes**; check `df -h` **and** `df -i`.
- Find space with `du -xh --max-depth=1 | sort -h` and inodes with `du --inodes -x`; remove many small files with `find ... -delete`.
- When `df` shows more used than `du`, look for **deleted-but-open files** with `lsof +L1`; free them by reloading, restarting or stopping the holder, or by truncating `/proc/PID/fd/N`. Truncate active logs; do not delete them.
- ext4 reserves 5% for root (`tune2fs -m`), which keeps a full server workable; XFS has no such reserve.
- For repeated OOM kills, read `Result: oom-kill`, `NRestarts` and `journalctl -k`, then choose **fix** (leak), **raise the limit** (measured need) or **more resources** (whole-server shortage); never just remove the limit.
- Close every incident with **prevention**: rotation, tmpfiles ageing, separate filesystems, thresholds on space, inodes, memory and OOM kills, and limits.

## 14. Further learning

Optional. This lesson is complete without these.

- [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) (SadServers): several free scenarios are full-disk and deleted-but-open-file problems on real, broken servers in the browser.
- [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) (Brendan Gregg): the memory and file-system tool maps place this lesson's commands in a wider method (C02-L22, C22-L14).
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): its system-debugging section collects compact one-liners for disk and memory investigations.
