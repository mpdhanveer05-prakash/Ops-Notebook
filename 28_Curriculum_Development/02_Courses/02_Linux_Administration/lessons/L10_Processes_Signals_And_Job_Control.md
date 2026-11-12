---
id: C02-L10
course: C02
module: C02-M4
title: Processes, signals and job control
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C02-L05, C01-L08]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "procps-ng (ps, pgrep, pkill, top, kill, renice, free)", "psmisc (pstree, killall, fuser)", "lsof", "htop 3 (preinstalled on Ubuntu Server; EPEL on Rocky)", "bash 5.2 (Ubuntu) / 5.1 (Rocky) job control", "Python 3.12 (Ubuntu) / 3.9 (Rocky) for the lab programs"]
diagrams: [C02-D07]
labs: [C02-LAB10]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Processes, signals and job control

## 1. Lesson introduction

It is 14:00 and ubu1 is slow. Logins take ten seconds, the orders API answers late, and the monitoring graph shows the load average at 6 on a two-CPU machine. Somewhere among the two hundred processes on the server are the reasons: a report script stuck in a loop, a backup that will not stop when asked, a parent process leaving dead children behind, and the export someone started in their SSH session before going to lunch, which will die the moment their laptop sleeps.

C01-L08 showed you what processes, threads and signals are, and how to end a hung program safely. This lesson gives you the administrator's tools to act on a busy server: find exactly the processes that matter with `ps`, `pgrep` and `pstree`; read `top` and `htop` like a dashboard; choose the right signal for stop, reload or kill and send it in the right order; lower a greedy process's priority instead of killing it; and run long jobs so that they survive your logout.

These skills are used every day. Service managers (C02-L11), containers (C12) and Kubernetes (C15) are built on the same process model, the same signals and the same exit codes, so time spent here pays back in every later course.

**The problem this lesson solves:** without precise process tools, a slow server leads to guesswork, `kill -9` on the wrong PID and lost work. With them, you can explain what each busy process is doing, reduce its impact or stop it cleanly, and keep the work that matters running.

## 2. Prerequisites

- You can explain program vs process, PID and parent, process states, threads, and SIGTERM vs SIGKILL, and you have used `ps`, `top`, `kill`, `&`, `jobs`, `bg` and `fg` ([C01-L08](../../01_IT_Fundamentals/lessons/L08_Processes_And_Threads_Programs_In_Motion.md)).
- You can work with files, pipes and redirection, including `>`, `2>&1` and `tail -f` ([C02-L05](L05_Working_With_Files_Text_And_Archives.md)).
- ubu1 and rocky1 from C02-L02, reachable by SSH.

**Self-check:**
1. What is the difference between SIGTERM and SIGKILL, and why try SIGTERM first?
2. What exit status does a shell report for a process killed by SIGKILL?
3. What does a process in state `Z` still occupy, and who is responsible for removing it?

## 3. Learning objectives

After this lesson you will be able to:

1. **List and filter** processes with `ps`, `pgrep`, `pstree` and `top`/`htop`, and **interpret** their state, CPU and memory columns.
2. **Send** the right signal to stop, reload or kill a process, and **explain** why SIGKILL is a last resort.
3. **Run, suspend and resume** jobs in the foreground and background, and **keep** a job alive after logout.
4. **Change** a process's scheduling priority with `nice` and `renice`.
5. **Inspect** a process through `/proc/PID` and find open files and ports with `lsof` and `fuser`.

## 4. Conceptual explanation

### 4.1 Refresher: processes and PID 1

A **process** is a running program with its own PID, memory, open files and credentials; it is created by a parent with `fork()` and usually loads a new program with `exec()` (C01-L08). Every process except the first has a parent (PPID). On both lab distributions **PID 1 is systemd**: the first user-space process the kernel starts, the parent of all services, and the process that **adopts orphans** (processes whose parent has died) and collects their exit status. Processes with PID 2 (`kthreadd`) and its children are **kernel threads**, shown in square brackets in `ps` (`[kworker/0:1]`); they are not programs you manage.

### 4.2 Listing processes: `ps` in its two dialects

`ps` takes a snapshot. It accepts two option styles that look alike and confuse everyone:

| Command | Style | Shows |
|---|---|---|
| `ps aux` | BSD (no dash) | All processes (`a` all users, `x` also those without a terminal), user-oriented columns (`u`): USER, PID, %CPU, %MEM, VSZ, RSS, TTY, STAT, START, TIME, COMMAND |
| `ps -ef` | Unix (dash) | All processes (`-e`), full format (`-f`): UID, PID, PPID, C, STIME, TTY, TIME, CMD |
| `ps -eo pid,ppid,user,ni,stat,%cpu,rss,etime,cmd --sort=-%cpu` | Unix with chosen columns | Exactly the columns you name, sorted (here by CPU, highest first) |
| `ps -o pid,stat,cmd -p 1234` | One process | Columns for one PID |
| `ps -u brewbase -o pid,cmd` / `ps -C nginx` | Filter | Processes of a user / with a command name |
| `ps -eLf` or `ps -o nlwp -p PID` | Threads | One line per thread / thread count |

Columns worth knowing:

| Column | Meaning |
|---|---|
| `STAT` | State letter plus modifiers (section 4.4) |
| `%CPU` | CPU time used divided by elapsed time since the process started (an average over its life in `ps`; `top` shows the recent rate) |
| `%MEM` | RSS as a percentage of physical RAM |
| `VSZ` / `VIRT` | Virtual memory size in KiB: everything mapped, including libraries and memory reserved but never used. Large and rarely meaningful |
| `RSS` / `RES` | Resident set size in KiB: pages actually in RAM now, including shared libraries. The number to watch |
| `TIME` | Total CPU time consumed (not wall-clock time) |
| `ELAPSED`/`etime` | Wall-clock time since start |
| `NI` | Nice value (section 4.8) |
| `TTY` | Controlling terminal (`pts/0` for an SSH session, `?` for none: services) |

**Finding PIDs by name.** `pgrep` prints matching PIDs and is safer in scripts than `ps | grep` (which also matches the `grep` itself):

```bash
pgrep -a nginx            # PIDs and full command lines
pgrep -u brewbase -l      # by user, with names
pgrep -f 'orders_api.py'  # match the full command line, not just the program name
pgrep -o / -n nginx       # oldest / newest match
```

**Seeing the family tree.** `pstree -p` draws parent-child relationships with PIDs; `pstree -p PID` shows one subtree; `pstree -s -p PID` shows the ancestors of a process (who started it). `ps -ef --forest` gives a similar view.

### 4.3 `top` and `htop` as a dashboard

`top` refreshes every three seconds. Its header summarises the whole machine:

```text
top - 14:02:11 up 3 days,  2:14,  2 users,  load average: 6.12, 4.80, 2.31
Tasks: 214 total,   4 running, 209 sleeping,   0 stopped,   1 zombie
%Cpu(s): 92.1 us,  3.0 sy,  4.2 ni,  0.0 id,  0.5 wa,  0.0 hi,  0.2 si,  0.0 st
MiB Mem :   1967.2 total,    211.4 free,    828.3 used,    927.5 buff/cache
MiB Swap:   2048.0 total,   2010.3 free,     37.7 used.    981.2 avail Mem
```

- **Load average**: the average number of tasks that are runnable **or** in uninterruptible sleep (`D`), over the last 1, 5 and 15 minutes. Compare it with the number of CPUs (`nproc`): on a 2-CPU VM, a load of 2 means fully busy, 6 means tasks are queueing. Rising numbers from right to left mean it is getting worse. Because `D` tasks count, a high load with idle CPUs points at storage waits, not computation.
- **Tasks** line: counts by state, including zombies.
- **%Cpu(s)**: `us` user programs, `sy` kernel, `ni` user programs with raised nice values, `id` idle, `wa` waiting for I/O, `st` "stolen" by the hypervisor for other VMs.
- **Memory**: `avail Mem` is the realistic free figure (C02-L16 explains buffers, cache and swap).

Useful keys: `P` sort by CPU, `M` by memory, `1` per-CPU lines, `c` full command lines, `u` filter by user, `k` send a signal, `r` renice, `H` threads, `q` quit. `top -b -n 1` prints one snapshot for scripts. In `top`, `%CPU` is per CPU: a multi-threaded process can show 180% on a two-CPU machine.

`htop` shows the same with colour bars, a tree view (`F5`), searching (`F3`), filtering (`F4`) and signal sending (`F9`). It is preinstalled on Ubuntu Server; on Rocky install it from EPEL (C02-L09).

### 4.4 Process states

| Letter | State | What it means for you |
|---|---|---|
| `R` | Running or runnable | Using CPU or waiting for a CPU; many `R` processes = CPU contention |
| `S` | Interruptible sleep | Waiting for something (network, timer, input); normal for most processes |
| `D` | Uninterruptible sleep | Waiting inside the kernel, usually for disk or network storage; **cannot be killed** until the I/O returns. Many `D` processes = storage problem |
| `T` | Stopped | Paused by SIGSTOP or Ctrl+Z (`t` = stopped by a debugger) |
| `Z` | Zombie | Finished; only its entry and exit status remain, waiting for the parent to collect them |
| `I` | Idle kernel thread | Kernel threads with nothing to do; ignore |

Modifiers after the letter in `ps` STAT: `s` session leader, `+` in the foreground process group of its terminal, `l` multi-threaded, `<` high priority (negative nice), `N` low priority (positive nice). So `Ss` is a sleeping session leader (a shell or a daemon), `R+` a running foreground command, `SN` a sleeping process with lowered priority.

Diagram C02-D07 in section 5 shows how a process moves between these states and which signals move it.

### 4.5 Signals: the full working set

A signal is a small numbered notification from the kernel to a process (C01-L08). For each signal a process may keep the **default action**, **ignore** it, or **catch** it with a handler, except SIGKILL and SIGSTOP, which can be neither caught nor ignored.

| Signal | No. | Default action | Sent by / used for |
|---|---|---|---|
| `SIGHUP` | 1 | Terminate | The terminal hung up (SSH disconnect, closing the window); by convention many daemons **reload their configuration** on SIGHUP |
| `SIGINT` | 2 | Terminate | Ctrl+C |
| `SIGQUIT` | 3 | Terminate and dump core | Ctrl+\ ; for debugging |
| `SIGKILL` | 9 | Terminate, **cannot be caught** | `kill -9`; last resort |
| `SIGUSR1` / `SIGUSR2` | 10 / 12 | Terminate | Application-defined (e.g. reopen log files, dump statistics) |
| `SIGTERM` | 15 | Terminate | `kill PID` default; the polite "please stop"; used by systemd, Docker and Kubernetes |
| `SIGCHLD` | 17 | Ignore | Sent to a parent when a child stops or ends |
| `SIGCONT` | 18 | Continue if stopped | `fg`, `bg`, `kill -CONT` |
| `SIGSTOP` | 19 | Stop, **cannot be caught** | `kill -STOP`; pause a process |
| `SIGTSTP` | 20 | Stop | Ctrl+Z (a program may catch it) |

Numbers are for Linux on x86-64 and ARM64; names are portable, so **write names** (`kill -TERM`, `kill -HUP`). `kill -l` lists them all.

**Sending signals:**

```bash
kill PID                 # SIGTERM
kill -HUP PID            # reload, if the program supports it
kill -KILL PID           # same as kill -9
kill -0 PID              # sends nothing; exit status 0 if the PID exists and you may signal it
pkill -f 'export.sh'     # by pattern (same matching rules as pgrep: test with pgrep first!)
killall nginx            # by exact program name (psmisc); on Linux it does not kill "all processes"
```

You may signal only your own processes; root may signal any. Signalling another user's process gives `Operation not permitted` (EPERM, C02-L08).

**Choosing the signal: stop, reload, kill.**

1. **Reload** if you only changed configuration and the program supports it: `systemctl reload SERVICE` for services (C02-L11), otherwise `kill -HUP` if the documentation says so.
2. **Stop politely**: SIGTERM (or SIGINT for interactive programs). Wait: a database may take tens of seconds to flush.
3. **Kill** with SIGKILL only if it is still there after a reasonable wait. Nothing the process wanted to do at exit happens: temporary files stay, half-written files stay half-written, locks may stay. Expect to clean up afterwards.

**Why SIGKILL is a last resort**, beyond lost work: a process stuck in `D` state does not die even from SIGKILL until its I/O returns, so SIGKILL does not fix storage hangs; and killing a parent with SIGKILL gives it no chance to stop its children, which become orphans.

**Exit statuses.** A process killed by signal *n* is reported by shells as **128 + n**: 130 (SIGINT), 137 (SIGKILL), 143 (SIGTERM). systemd shows `status=9/KILL` instead (C02-L13).

### 4.6 Zombies and orphans

- A **zombie** (`Z`, shown as `<defunct>`) is a process that has exited but whose parent has not yet called `wait()` to collect its exit status. It uses no CPU or memory beyond a process-table entry. A few transient zombies are normal. Thousands mean the parent is buggy, and they can eventually exhaust PIDs (`/proc/sys/kernel/pid_max`).
- **You cannot kill a zombie**: it is already dead. Fix the **parent**: ask it to reap (some programs do so on SIGCHLD), restart it, or stop it; when the parent exits, its zombies are adopted by PID 1 (or the nearest "subreaper", such as a `systemd --user` instance), which reaps them at once.
- An **orphan** is a living process whose parent has exited. It is adopted and keeps running. That is how daemons and `nohup` jobs survive the shell that started them. Find a zombie's parent with `ps -o ppid= -p ZOMBIEPID`.

### 4.7 Job control: foreground, background and surviving logout

**Job control** is a feature of interactive shells (bash), built on process groups and the terminal:

| Action | How | What happens |
|---|---|---|
| Start in the background | `COMMAND &` | Shell prints `[1] PID` and returns the prompt; the job keeps running |
| Suspend the foreground job | Ctrl+Z | SIGTSTP; state `T`; shell prints `[1]+  Stopped` |
| Resume in the background | `bg` (or `bg %1`) | SIGCONT; it runs while you type |
| Bring to the foreground | `fg %1` | SIGCONT if stopped; your keyboard goes to it |
| List jobs | `jobs -l` | Job numbers, PIDs and states for **this shell only** |
| Refer to a job | `%1`, `%+` (current), `%-` (previous), `%?export` (by text) | Works in `kill`, `fg`, `bg`, `disown` |

**What happens at logout.** When your SSH connection closes, the terminal "hangs up": the kernel sends SIGHUP to the session's controlling process (your shell), and bash then sends SIGHUP to its jobs. Their default action is to terminate. Three ways to make a job survive:

1. **`nohup COMMAND > job.log 2>&1 &`**: starts the command with SIGHUP **ignored** and its output redirected (if you do not redirect, `nohup` writes to `nohup.out`). Best when you know in advance.
2. **`disown %1`** (or `disown -h %1`) after `bg`: removes the job from the shell's job table (or keeps it but marks it not to receive the shell's SIGHUP). Best when you already started it in the foreground: Ctrl+Z, `bg`, `disown`. Its output still goes to the terminal, which will be gone, so redirect output when you can.
3. A **terminal multiplexer** (`tmux`, `screen`) keeps the whole session alive on the server; you reattach later.

For anything that must run regularly or survive reboots, none of these is right: make it a **systemd service** or a scheduled job (C02-L11; scheduling in C06). `systemd-run --user` or `systemd-run --unit=NAME COMMAND` runs a one-off command as a transient unit with logging (C02-L11).

**Note on logind:** systemd's `KillUserProcesses=` setting in `/etc/systemd/logind.conf` can kill all processes of a session at logout, even `nohup`ed ones. It is `no` by default on Ubuntu and Rocky, so the methods above work, but hardened servers may change it.

### 4.8 Priorities: nice and renice

The Linux scheduler shares CPUs among runnable threads (C01-L08). The **nice value**, from −20 (highest priority, least "nice" to others) to 19 (lowest), adjusts each process's share: the difference between adjacent nice levels is about 10% of CPU when processes compete. Nice changes nothing when the CPU is idle; a niced process still uses spare CPU fully.

```bash
nice -n 10 tar -czf /tmp/backup.tgz /srv/data      # start with nice 10 (default for nice without -n is 10)
renice -n 15 -p 2345                                # change a running process
sudo renice -n -5 -p 2345                           # raising priority (negative) needs root
renice -n 5 -u brewbase                             # every process of a user (root, or your own)
```

Ordinary users may only **increase** the nice value of their own processes (make them nicer), never lower it, even back to where it was. `ps -o pid,ni,cmd` and the `NI` column of `top` show the value. For disk-heavy jobs, `ionice -c3 COMMAND` ("idle" I/O class) is the I/O equivalent; for services, systemd's `CPUWeight=`, `CPUQuota=` and `Nice=` are the durable way (C02-L11).

**Lower priority instead of killing** when the job is legitimate but disruptive: a report, a backup, a build. It finishes later and everyone else gets their CPU back.

### 4.9 Looking inside a process: `/proc/PID`

Every process has a directory `/proc/PID` (C02-L04) whose files the kernel generates on demand:

| Path | Content |
|---|---|
| `/proc/PID/status` | Name, State, PPid, Uid/Gid, Groups, VmRSS, Threads, signal masks (SigIgn shows ignored signals as a bit mask) |
| `/proc/PID/cmdline` | The exact command line, arguments separated by NUL bytes (`tr '\0' ' ' < /proc/PID/cmdline`) |
| `/proc/PID/environ` | The environment it started with, NUL-separated (readable only by its owner and root; may contain secrets) |
| `/proc/PID/cwd`, `exe` | Symlinks to its working directory and its program file |
| `/proc/PID/fd/` | One symlink per open file descriptor: files, sockets (`socket:[inode]`), pipes |
| `/proc/PID/limits` | Resource limits (open files, processes) |

A classic use: `ls -l /proc/PID/fd | grep deleted` finds files a process still holds open after they were deleted, which is why `df` still shows a full disk after you removed a huge log (C02-L17).

### 4.10 Who has this file or port open? `lsof` and `fuser`

```bash
sudo lsof -p PID                 # every open file of one process
sudo lsof /var/log/syslog        # who has this file open
sudo lsof -i :3000               # who uses TCP/UDP port 3000
sudo lsof +D /srv/brewbase       # everything open under a directory (slow on big trees)
sudo fuser -v /srv/brewbase      # processes using a file or mount point
sudo fuser -v -n tcp 3000        # processes using TCP port 3000
```

`lsof` stands for "list open files"; because sockets are files too, it answers port questions as well (`ss -ltnp`, C02-L18, is the networking-focused tool). `fuser -k` kills the processes it finds; use it only after looking at the list. Without `sudo`, both show only your own processes. On Rocky minimal installs, `lsof` and `psmisc` (for `fuser`, `pstree`, `killall`) may need `sudo dnf install -y lsof psmisc`.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| PID 1 | systemd, first user process, adopter of orphans | The kernel |
| Kernel thread | Kernel work shown as `[name]` in `ps` | A user program |
| RSS / VSZ | Memory in RAM now / all mapped address space | Each other |
| Load average | Average runnable + `D` tasks over 1, 5, 15 minutes | CPU percentage |
| State `D` | Uninterruptible sleep in the kernel, usually I/O | A hung program that SIGKILL can end |
| Signal handler | Code a program runs when a signal arrives | The default action |
| Zombie | Exited process not yet reaped by its parent | A hung (living) process |
| Orphan | Living process whose parent died; adopted by PID 1 | A zombie |
| Job | A pipeline started by an interactive shell, with a job number | A process (a job may contain several) |
| `nohup` / `disown` | Start with SIGHUP ignored / remove a job from the shell's job table | `&` (background only) |
| Nice value | −20 to 19; higher means lower CPU priority | Real-time priority |

## 5. Architecture and working principles

```mermaid
%% C02-D07 Process lifecycle and signals
stateDiagram-v2
    [*] --> Runnable: fork() + exec() by the parent
    Runnable --> Running: scheduler picks it (R)
    Running --> Runnable: time slice used up (R)
    Running --> Sleeping: waits for input, timer, lock (S)
    Sleeping --> Runnable: event arrives, or a signal is delivered
    Running --> DiskWait: waits for disk or NFS I/O (D)
    DiskWait --> Runnable: I/O completes (signals wait until then)
    Running --> Stopped: SIGSTOP or SIGTSTP (Ctrl+Z) (T)
    Sleeping --> Stopped: SIGSTOP or SIGTSTP (T)
    Stopped --> Runnable: SIGCONT (fg, bg, kill -CONT)
    Running --> Zombie: exit(), or a fatal signal - SIGTERM, SIGINT, SIGHUP unless handled, SIGKILL always (Z)
    Sleeping --> Zombie: SIGKILL, or an unhandled fatal signal
    Stopped --> Zombie: SIGKILL
    Zombie --> [*]: parent calls wait() and collects the exit status (or PID 1 does, if the parent died)
```

*Figure C02-D07: the life of a process, with the `ps` state letter for each state and the signals that move it between states.*

1. **Creation.** A parent calls `fork()`, giving a copy of itself a new PID, and the copy usually calls `exec()` to load a new program. It starts **runnable**.
2. **Running and runnable (`R`).** The scheduler moves it on and off a CPU many times a second. Both count as `R` in `ps` and towards the load average.
3. **Sleeping (`S`).** Waiting for an event: network data, a timer, a lock, keyboard input. A signal wakes it so that its handler (or the default action) can run.
4. **Disk wait (`D`).** Waiting inside the kernel for I/O that must not be interrupted. Signals, even SIGKILL, are held until the I/O completes, which is why a hung NFS mount produces unkillable processes.
5. **Stopped (`T`).** SIGSTOP (uncatchable) or SIGTSTP (Ctrl+Z) pauses it; SIGCONT resumes it. A stopped process receives SIGTERM only when it continues, which is why bash's `kill` also sends SIGCONT to stopped jobs; SIGKILL works at once.
6. **Exit.** The program calls `exit()` or a signal whose action is "terminate" arrives: SIGTERM, SIGINT and SIGHUP if not handled or ignored, SIGKILL always. The kernel frees its memory and closes its files, keeps the exit status, and sends SIGCHLD to the parent.
7. **Zombie (`Z`) and reaping.** The entry stays until the parent calls `wait()`. If the parent has already exited, PID 1 adopts the zombie and reaps it immediately.

*Alt text: A state diagram. A process is created by fork and exec, moves between running, runnable, sleeping and uninterruptible-sleep states as the scheduler and I/O dictate, can be stopped by SIGSTOP or Ctrl+Z and resumed by SIGCONT, and ends by exiting or by a fatal signal such as SIGTERM or SIGKILL, becoming a zombie until its parent collects its exit status.*

**How a polite stop works inside a well-behaved program.** On SIGTERM the program's handler stops accepting new work, finishes or abandons current requests within a deadline, flushes buffers and closes files and connections, deletes its PID file and temporary files, then exits with status 0 (or 143 if it lets the default action happen). A service manager waits for this (systemd's `TimeoutStopSec=`, 90 s by default) before sending SIGKILL. A program that ignores SIGTERM, or blocks it while doing slow work, forces the kill and loses that clean-up.

## 6. Real-world engineering examples

**The nightly report that ate the CPU.** A finance report script was started by hand on a shared application server during business hours and pinned one of two CPUs for an hour; customer response times doubled. The on-call engineer found it with `top` (`P`), checked with `pstree -s -p` that it was a person's job, not a service, and ran `renice -n 19` on it and its children. Response times recovered within a minute and the report still finished. The follow-up was to run such reports with `nice -n 19 ionice -c3` from a scheduled job at night.

**The process that would not die.** A backup agent ignored SIGTERM and SIGKILL alike. `ps` showed state `D`, and `cat /proc/PID/wchan` named an NFS function: the backup target was unreachable. No signal could help; the fix was on the storage side (restoring the NFS server), after which the agent exited on its own. The team added a `soft,timeo=` mount option review and a health check on the NFS server to their runbook.

**Lost at logout.** A database migration was started in an SSH session from a laptop. The laptop went to sleep; the SSH connection dropped; the shell received SIGHUP and passed it to the migration, which stopped half-way. Recovering took longer than the migration itself. Since then, the team's change checklist requires long operations to run inside `tmux` or as a transient systemd unit (`systemd-run --unit=migration-...`), whose output goes to the journal.

## 7. Technical demonstration

Run these on **ubu1** (Ubuntu 24.04) as your admin account; the commands work unchanged on **rocky1** once `psmisc` and `lsof` are installed. PIDs, times and memory sizes differ on your machine.

### 7.1 Finding processes (Ubuntu 24.04)

```bash
ps -eo pid,ppid,user,ni,stat,%cpu,rss,cmd --sort=-%cpu | head -n 4
pgrep -a -u root systemd | head -n 3
pstree -s -p $$
```

```text
    PID    PPID USER      NI STAT %CPU   RSS CMD
    ...       1 root       0 Ssl   ...   ... (your three busiest processes)
1 /sbin/init
...
systemd(1)───sshd(1023)───sshd(2201)───sshd(2290)───bash(2291)───pstree(2340)
```

- `--sort=-%cpu` sorts descending; `rss` is in KiB. On an idle server the top lines change every time you run it.
- `pgrep -a` prints the full command line; `/sbin/init` is a symlink to systemd. On Rocky, PID 1's command line is `/usr/lib/systemd/systemd --switched-root --system ...`.
- `pstree -s -p $$` shows your shell's ancestors: PID 1, the listening SSH daemon, the per-connection SSH processes, your shell and `pstree` itself. Your SSH process names may include extra text such as `sshd: admin@pts/0` in `ps`, and the exact chain varies.

### 7.2 Jobs, suspend and resume (Ubuntu 24.04)

```bash
sleep 300
```

Press **Ctrl+Z**, then:

```bash
jobs -l
bg %1
jobs
kill %1
jobs
```

```text
^Z
[1]+  Stopped                 sleep 300
[1]+  3412 Stopped                 sleep 300
[1]+ sleep 300 &
[1]+  Running                 sleep 300 &
[1]+  Terminated              sleep 300
```

`jobs` reports a job's end the next time you ask (or before the next prompt). `%1` refers to job 1 of **this** shell; another terminal has its own job numbers.

### 7.3 A program that ignores SIGTERM (Ubuntu 24.04)

```bash
python3 -c 'import signal, time
signal.signal(signal.SIGTERM, lambda s, f: print("got SIGTERM, ignoring it", flush=True))
time.sleep(600)' &
pid=$!
sleep 1; kill -TERM "$pid"; sleep 1
kill -0 "$pid" && echo "still alive"
kill -KILL "$pid"; wait "$pid"; echo "exit status: $?"
```

```text
[1] 3518
got SIGTERM, ignoring it
still alive
[1]+  Killed                  python3 -c '...'
exit status: 137
```

The handler caught SIGTERM and carried on (Python resumes `time.sleep` after a handler). `kill -0` confirms the process still exists without disturbing it. SIGKILL cannot be caught; 137 = 128 + 9.

### 7.4 Lower a CPU hog's priority (Ubuntu 24.04)

```bash
sha256sum /dev/zero &          # reads zeros forever: a harmless CPU hog
hog=$!
ps -o pid,ni,stat,%cpu,cmd -p "$hog"
renice -n 15 -p "$hog"
renice -n 5 -p "$hog"
ps -o pid,ni,stat,cmd -p "$hog"
kill "$hog"
```

```text
    PID  NI STAT %CPU CMD
   3530   0 R    99.0 sha256sum /dev/zero
3530 (process ID) old priority 0, new priority 15
renice: failed to set priority for 3530 (process ID): Permission denied
    PID  NI STAT CMD
   3530  15 RN   sha256sum /dev/zero
```

The hog still uses an idle CPU fully (nice only matters under contention), but any other runnable work now wins. As an ordinary user you could raise the nice value but not lower it again; `sudo renice` can. `N` in STAT marks low priority.

### 7.5 Inside a process: /proc, lsof and fuser (Ubuntu 24.04)

```bash
python3 -m http.server 8010 --bind 127.0.0.1 >/dev/null 2>&1 &
web=$!; sleep 1
grep -E '^(Name|State|PPid|Threads|VmRSS)' /proc/$web/status
tr '\0' ' ' < /proc/$web/cmdline; echo
lsof -i :8010
fuser -v -n tcp 8010
kill "$web"
```

```text
Name:	python3
State:	S (sleeping)
PPid:	2291
Threads:	1
VmRSS:	   ... kB
python3 -m http.server 8010 --bind 127.0.0.1
COMMAND  PID  USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
python3 3540 admin    3u  IPv4  ...      0t0  TCP localhost:8010 (LISTEN)
                     USER        PID ACCESS COMMAND
8010/tcp:            admin      3540 F.... python3
```

- A listening server sleeps (`S`) until a connection arrives. `PPid` is your shell.
- `cmdline` uses NUL separators, hence the `tr`.
- `lsof` shows the socket as file descriptor 3 (`3u`: read and write); `fuser` shows the same process with access `F` (open file). Without `sudo` both show only your processes.

### 7.6 A job that survives logout (Ubuntu 24.04)

```bash
nohup bash -c 'while sleep 5; do date; done' > ~/l10-clock.log 2>&1 &
echo "started $!"
```

Log out (`exit`), log in again over SSH, then:

```bash
pgrep -af 'while sleep 5' ; ps -o pid,ppid,stat,cmd -p "$(pgrep -f 'while sleep 5')"
tail -n 2 ~/l10-clock.log
pkill -f 'while sleep 5' && rm ~/l10-clock.log
```

```text
4102 bash -c while sleep 5; do date; done
    PID    PPID STAT CMD
   4102       1 S    bash -c while sleep 5; do date; done
Thu Nov 12 14:31:05 UTC 2026
Thu Nov 12 14:31:10 UTC 2026
```

The job outlived the shell that started it and was adopted (PPID 1 here; a subreaper such as `systemd --user` may adopt it instead). Without `nohup` (or `disown`), the SIGHUP at logout would have ended it.

## 8. Hands-on lab

The full lab is in [`../labs/LAB10_Tame_The_Runaway_Processes/README.md`](../labs/LAB10_Tame_The_Runaway_Processes/README.md). Summary:

- **Objective:** a setup script starts a CPU hog, a process that ignores SIGTERM and a parent that leaves zombie children; you start a long export job in the foreground yourself. Identify each with `ps`/`top`, lower the hog's priority, stop the others with the right signals in the right order, and move the export to the background so it survives your logout.
- **Environment and cost:** ubu1 (rocky1 works too); free; about 40 minutes; no `sudo` needed.
- **Validation:** `bash check.sh` verifies your answers (PIDs), the hog's nice value, that SIGTERM was tried before SIGKILL, that the zombies are gone because their parent was dealt with, and that the export is still running after the shell that started it ended.
- **Cleanup:** `bash cleanup.sh`, then `bash check.sh --cleaned`.

**Browser practice:** this lesson's page has an in-browser Linux terminal where you can run the same process exercises (jobs, signals, nice, `/proc`).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `ps aux \| grep x` shows a `grep x` line | grep matches itself | Use `pgrep -a x` |
| `pkill python3` killed the wrong things | Pattern too broad | Test with `pgrep -a` first; match more of the command with `-f` |
| `kill: (1234) - Operation not permitted` | Another user's process | `sudo kill`, after checking it is the right one |
| Process survives `kill -9` | State `D` (waiting for I/O), or it is a zombie | `ps -o stat`; fix the storage / the parent |
| Zombies keep appearing | Parent never calls `wait()` | Restart or fix the parent; zombies of a dead parent are reaped by PID 1 |
| `renice: ... Permission denied` | Lowering a nice value as a normal user | `sudo renice`, if it should really get more priority |
| Background job stops with `Stopped (tty input)` | It tried to read from the terminal | Bring it to the foreground or give it input from a file |
| Job died at logout | SIGHUP from the hang-up | `nohup`, `disown`, `tmux`, or a systemd unit |
| `nohup: ignoring input and appending output to 'nohup.out'` | Output not redirected | Redirect: `nohup cmd > file.log 2>&1 &` |
| Load average high but CPUs idle | Tasks in `D` state (I/O wait) | `ps -eo stat,pid,cmd \| grep '^D'`; check `wa` in `top` and storage (C02-L22) |
| A service restarts right after you kill it | systemd's `Restart=` (C02-L11) | Use `systemctl stop`, not `kill`, for services |

**Production mistakes to avoid:** using `kill -9` as the first move on databases and message brokers (risking corruption and long recovery); killing a service's process instead of stopping the unit; `killall` on an unfamiliar system (on some Unix systems other than Linux it really kills all processes); leaving long manual jobs in a plain SSH session; renicing system services instead of fixing the job that competes with them.

## 10. Best practices

- **Identify before you act:** PID, full command (`ps -o pid,user,stat,etime,cmd -p PID`), parent (`pstree -s -p PID`) and whether it belongs to a service (`systemctl status PID` shows the unit a PID belongs to).
- **Escalate signals in order:** reload (HUP) if that is what you need; TERM and wait; KILL only if necessary; then verify and clean up.
- **Manage services through systemd**, not with `kill`; use `kill` for ad-hoc processes.
- **Lower priority rather than kill** legitimate but disruptive work: `nice`, `renice`, `ionice`; for services, set `Nice=`/`CPUWeight=` in the unit (C02-L11).
- **Plan for disconnection:** long jobs go into `tmux`, a transient unit (`systemd-run`) or a service, with output to a file or the journal.
- **Watch trends, not snapshots:** load average against `nproc`, `top` sorted by CPU and memory, and how both change over minutes.
- **Write programs that handle SIGTERM** (C05, C06): finish or abandon work within a deadline, clean up, exit.

## 11. Knowledge check

1. **(Multiple choice)** Which `ps` STAT value describes a process you cannot kill even with SIGKILL until the kernel finishes its I/O?
   a) `S` b) `D` c) `T` d) `Z`
2. **(Output interpretation)** `top` shows `load average: 3.90, 3.10, 1.20` on a machine where `nproc` prints 4, and `%Cpu(s): ... 0.5 id, 70.0 wa`. What is happening, and is it a CPU problem?
3. **(Conceptual)** Explain the difference between RSS and VSZ, and which one you use to find a process that uses a lot of memory.
4. **(Practical)** Write the commands to find the PID of a process whose command line contains `brewbase-export`, show its parent chain, and send it a polite stop request.
5. **(Scenario)** A service you changed supports configuration reload on SIGHUP. Why is that better than a restart, and how would you send it for a systemd service and for a plain process?
6. **(Conceptual)** Why can you not remove a zombie with `kill -9`, and what do you do instead?
7. **(Practical)** You started `./rebuild-index.sh` in the foreground over SSH and it will take two hours. Without stopping it, make it continue after you log out. Give the key presses and commands.
8. **(Scenario)** A user's report is using a whole CPU during business hours. As root you want it to finish but stop hurting the API. What do you run, and what nice value would you choose?
9. **(Practical)** `df` still shows a full disk after you deleted a 5 GB log file. Which two commands find the process still holding the deleted file?
10. **(Calculation)** A script reports exit status 143, another 130. Which signals ended them?

Answers with explanations: [`../exercises/L10_answers.md`](../exercises/L10_answers.md)

## 12. Practical assignment

**Write a process triage report and a safe-stop helper.** On ubu1, start the following three "workloads" (each in its own way, as written):

```bash
nice -n 0 sha256sum /dev/zero > /dev/null &                         # A: CPU hog
python3 -c 'import signal,time; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(3600)' &   # B: ignores SIGTERM
nohup bash -c 'while sleep 2; do date; done' > ~/clock.log 2>&1 &    # C: a "monitoring" loop that must keep running
```

1. Write `triage.md`: for each workload its PID, PPID, state, nice value, %CPU, RSS and command, with the single `ps` command you used to collect them all at once; which one(s) affect other users and why; your plan for each (keep, renice, stop) with the signal(s) you will use.
2. Write `safe-stop.sh PID [SECONDS]`: it prints the process's command line, sends SIGTERM, waits up to SECONDS (default 10) checking every second with `kill -0`, sends SIGKILL only if the process is still there, and exits 0 if the process is gone (printing which signal ended it) or 1 if not.
3. Apply your plan with your script and `renice`, and record the results in `triage.md`.

**Acceptance criteria:**

- One `ps -o ...` (or `ps -eo ... | grep`-free equivalent with `-p`) command collects all fields for the three PIDs.
- `safe-stop.sh` never sends SIGKILL to a process that exits after SIGTERM within the wait, and handles a PID that does not exist (message and exit 1).
- Workload C is still running at the end, A runs with nice ≥ 10 or has been stopped with a justification, and B was ended by SIGKILL only after a SIGTERM attempt.

Hints (open only after a real attempt): [`../exercises/L10_hints.md`](../exercises/L10_hints.md) · Reference solution (open last): [`../exercises/L10_solution.md`](../exercises/L10_solution.md)

## 13. Lesson summary

- `ps aux` / `ps -ef` / `ps -eo ...` list processes; `pgrep -a`, `pstree -p` and `top`/`htop` find and watch them. Watch **RSS**, not VSZ; compare **load average** with `nproc`.
- States: `R` running, `S` sleeping, `D` uninterruptible I/O wait (unkillable for now), `T` stopped, `Z` zombie; PID 1 (systemd) adopts orphans and reaps their zombies.
- Signals by name: **HUP** (hang-up, often reload), **INT** (Ctrl+C), **TERM** (polite stop, default), **KILL** (uncatchable, last resort), **STOP/CONT**, **TSTP** (Ctrl+Z). Exit status 128 + n.
- Escalate: reload → TERM and wait → KILL → verify and clean up. Fix zombies by fixing their **parent**.
- Job control: `&`, Ctrl+Z, `jobs`, `bg`, `fg`, `%n`; survive logout with **`nohup`**, **`disown`** or `tmux`; long-lived work belongs in systemd.
- **`nice`/`renice`** (−20 to 19) lower a disruptive job's priority instead of killing it; only root can raise priority.
- **`/proc/PID`**, **`lsof`** and **`fuser`** show a process's details, open files and ports.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Linux Command Line](https://linuxcommand.org/) (William Shotts): the "Processes" chapter repeats these tools with more examples.
- [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) (Brendan Gregg): maps the observability tools, including `top`, `ps` and `/proc`, onto the parts of the system they measure; useful background for C02-L22.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and contributors): short, practical tips on job control, `pgrep`/`pkill` and process debugging.
