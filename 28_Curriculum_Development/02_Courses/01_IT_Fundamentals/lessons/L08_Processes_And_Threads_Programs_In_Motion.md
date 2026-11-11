---
id: C01-L08
course: C01
module: C01-M3
title: Processes and threads - programs in motion
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C01-L07, C01-L03]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 LTS Desktop VM from C01-L05", "Python 3.12 (Ubuntu 24.04's python3)", "procps-ng 4.0 (ps, top, pgrep, kill)", "GNOME System Monitor", "Windows 11 Task Manager and Resource Monitor, or macOS Activity Monitor"]
diagrams: [C01-D07]
labs: [C01-LAB08]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Processes and threads - programs in motion

## 1. Lesson introduction

It is 7:40 on a Monday at a Brewbase coffee shop. The till that prints drink tickets has frozen: the screen still shows the last order, but nothing new prints. At the same time, someone in head office reports that the back-office server "is really slow this morning". Two different symptoms, one question behind both: **what is this computer actually doing right now?**

A file on a disk does nothing. The moment you start it, the operating system turns it into something alive: a **process**, with its own number, its own memory, a parent that started it, and one or more **threads** that the CPU switches between thousands of times a second. The frozen till is one process stuck waiting for a printer. The slow server may be a report job keeping every CPU core busy, so everything else queues for its turn.

Before restarting anything, an on-call engineer lists what is running, finds the process using the CPU or memory, checks who started it, and decides whether to ask it to stop or to force it. The same ideas return later: a container is a process with walls around it (C12), and every "graceful shutdown" setting in Docker or Kubernetes is the polite stop you practise here.

**The problem this lesson solves:** without a picture of processes and threads, "the computer is slow" or "the app is frozen" can only be answered by rebooting. With it, you can find the exact program responsible, see whether it is busy or waiting, and stop it without damaging anything else.

## 2. Prerequisites

- You can open a terminal in your Ubuntu VM and use `pwd`, `ls` and `cd`, and you know what a path is ([C01-L07](L07_Files_And_Filesystems.md)).
- You know that the operating system's **kernel** manages the hardware, that programs ask it for services through **system calls**, and that the OS shares the CPU between programs ([C01-L03](L03_Operating_Systems_The_Software_In_Charge.md)).
- You have the Ubuntu 24.04 Desktop VM built in [C01-L05](L05_Install_And_Configure_Your_First_Virtual_Machine.md), with at least 2 vCPUs and 2 GB of RAM.
- You know the difference between memory and storage, and between MB and MiB ([C01-L01](L01_What_A_Computer_Does_With_Data_And_Instructions.md), C01-L02).

**Self-check:**
1. Where does a program live when it is not running?
2. What is the kernel's job, in one sentence?
3. In a terminal, what does `cd ..` do?

## 3. Learning objectives

After this lesson you will be able to:

1. **Distinguish** a program, a process and a thread, and **identify** each in a process viewer (Task Manager, Activity Monitor, System Monitor, `ps`).
2. **Explain** process IDs, parent and child processes, and the process states running, sleeping, stopped and zombie.
3. **Describe** how the scheduler shares CPU cores between many processes using time slices and context switches.
4. **Recognise** CPU-bound and memory-hungry processes from their numbers and graphs, and tell them apart from processes that are only waiting.
5. **End** a hung process safely, choosing between a polite request and a forced kill.

## 4. Conceptual explanation

### 4.1 Program on disk, process in memory

A **program** is a file containing instructions, for example `/usr/bin/python3` on Ubuntu or `C:\Windows\System32\notepad.exe` on Windows. On the disk it does nothing; you can copy or delete it and nothing "happens".

A **process** is a program **while it is running**: one instance that the operating system has loaded into memory and is giving CPU time to. The OS keeps a record for each process containing, among other things:

- a **process ID (PID)**, the number that identifies it while it runs;
- the PID of its **parent**, the process that started it;
- the **user** it runs as, which decides what it may read and change;
- its own private **memory**: the program's instructions plus the data it is working on;
- its **open resources**: files, network connections, the terminal it is attached to;
- its current **state** (running, waiting, stopped...) and the CPU time it has used.

One program can run as many processes at once. Open three terminal windows and you have three processes running the same `bash` program, each with its own PID, memory and current directory.

### 4.2 Process IDs and parent processes

Every process is started by another process. When you type `ls` in a terminal, your shell asks the kernel to create it. On Linux this takes two system calls: `fork` makes a near-copy of the parent, and `exec` replaces that copy's program with the new one. On Windows one call, `CreateProcess`, does both. The new process is the **child**; the kernel records the parent's PID as the child's **PPID** (parent process ID).

Because every process has a parent, Linux processes form a tree. Its root is **PID 1**, the first process the kernel starts at boot; on Ubuntu 24.04 that is **systemd**, which starts the services, the login screen and eventually your desktop. On macOS PID 1 is **launchd**. Windows records a parent PID too but treats it as a note rather than a strict tree: a parent can exit while its children carry on. Windows also shows two special entries, the **System Idle Process** (PID 0) and **System** (PID 4, the kernel's own work).

If a Linux parent ends before its child, the child is not killed: it is an **orphan** and is **adopted** by PID 1 (or by a "subreaper" such as your session's own systemd), so its PPID changes.

**PIDs are temporary labels.** A PID is unique only while the process is alive; later the number can be given to an unrelated process. Always check what a PID belongs to *now* before you act on it.

### 4.3 Process states

Most of the time a process is not using the CPU: it is waiting for a key press, a network reply, a disk read or a timer. The kernel tracks a **state** for each process (strictly, for each thread):

| State | Letter in Linux `ps` | What it means | Example |
|---|---|---|---|
| **Running / runnable** | `R` | Using a core now, or ready and queued for a turn | A video encoder; the lab's CPU burner |
| **Sleeping** | `S` | Waiting for an event; uses no CPU; wakes when the event or a signal arrives | An editor waiting for typing; a web server waiting for requests |
| **Uninterruptible sleep** | `D` | Waiting for hardware (usually disk or network storage); cannot be interrupted until it finishes | A copy to a slow USB stick |
| **Stopped** | `T` | Paused on request; keeps its memory, gets no CPU until continued | A program paused with Ctrl+Z |
| **Zombie** | `Z` | Finished, but its parent has not yet collected its exit status | A child of a badly written program |

A healthy machine shows a handful of `R` processes and hundreds of `S`. Sleeping means "nothing to do until something happens", not "broken".

**Zombies.** When a process ends, the kernel keeps a tiny record containing its **exit status**, a small number saying how it ended (0 usually means success). The parent is expected to collect (*reap*) it with a `wait` system call, and then the record disappears. Until then the dead process is a **zombie**. It uses no CPU or memory and cannot be killed, because it is already dead. A few are harmless; thousands mean the parent has a bug, and the fix is to fix or restart the **parent** (PID 1 then adopts and reaps the zombies).

`ps` adds characters after the letter: `s` session leader (usually a shell), `l` multi-threaded, `+` in the terminal's foreground, `<` high and `N` low priority. So `Sl` is "sleeping, multi-threaded".

### 4.4 Threads, and why a browser has so many

A **thread** is one sequence of instructions being executed inside a process. Every process starts with one (the **main thread**) and may create more. All threads of a process **share** its memory and open files, but each has its own **instruction pointer and registers** (where it is and what it is working on), its own **stack** (the function calls it is in the middle of) and its own **state**.

Threads let one program do several things at once (a music player decodes audio in one thread while another keeps the window responsive), and on a multi-core CPU they can run truly in parallel. The risk is that, because they share memory, a bug in one thread can corrupt another's data, and a crash in any thread usually ends the whole process. Processes, by contrast, are separated by the OS: one cannot read another's memory, and one crashing does not crash the other.

| | Process | Thread |
|---|---|---|
| Memory | Its own, protected from other processes | Shared with the other threads of its process |
| Cost to create | Higher (new memory space) | Lower |
| If it crashes | Usually only that process dies | Usually the whole process dies |
| Identified by | PID | Thread ID (TID; on Linux also LWP, "lightweight process") |

**The browser example.** A modern browser uses both. It runs a main process, separate processes for graphics, networking and audio, and usually one or more processes per web site, so a crashing or malicious page cannot reach the memory of your banking tab. Each process then has many threads for running scripts, drawing, decoding images and network work. Five tabs can easily mean a dozen processes and several hundred threads, which you will count in the lab. Firefox's `about:processes` page and the task manager built into Chrome and Edge (Shift+Esc on Windows and Linux) show which tab lives in which process.

### 4.5 Scheduling: sharing a few cores between hundreds of threads

Your VM has perhaps 2 vCPUs and runs a few hundred processes. A core executes one thread at a time. The part of the kernel that decides **which thread runs on which core, and for how long**, is the **scheduler**:

1. It keeps a list of threads **ready to run** (state `R`). Sleeping threads are not on it, so they cost no CPU.
2. It picks a ready thread for each free core, based on priority and on how much CPU each has had recently, so that nobody is starved.
3. That thread runs for a short **time slice** (or *quantum*), typically a few milliseconds.
4. The thread leaves the core when its slice is used up (the scheduler **preempts** it, taking the core back), when it must wait for something (it goes to sleep), or when it finishes.
5. To put another thread on the core, the kernel performs a **context switch**: it saves the outgoing thread's registers and instruction pointer to memory and loads the saved values of the incoming one.

A context switch takes on the order of microseconds, so each core can do thousands per second and it looks as if everything runs at once. (Ubuntu 24.04's kernel uses an algorithm called EEVDF; Windows and macOS use others with the same aim.)

Linux counts two kinds of context switch per process, and the difference is a clue. **Voluntary** switches happen when the thread gives up the core because it has to wait: many of these mean the program mostly waits. **Non-voluntary** switches happen when its time slice ran out: many of these mean it wanted to keep running and had to queue, a sign the CPU is busy.

**The arithmetic.** If 8 CPU-bound threads of equal priority share 4 cores, each gets about 4 ÷ 8 = half a core: each runs about twice as slowly as it would alone, and everything else queues behind them. You can ask the scheduler to favour a process less with its **nice** value (C02-L10 covers priorities).

### 4.6 CPU-bound vs I/O-bound work

**I/O** means input/output: disks, networks, keyboards, screens. Programs fall roughly into two groups:

- **CPU-bound:** spends its time calculating. Almost always `R`, CPU near the maximum one thread can use, and a faster CPU makes it faster. Examples: compressing video, building software, the report job behind the slow Brewbase server.
- **I/O-bound:** spends its time waiting for data. Mostly `S` (or `D` while waiting on a disk), low CPU; a faster disk or network helps, a faster CPU hardly does. Examples: copying files to a network share, a web server waiting for requests, the lab's ticket printer.

**Reading CPU percentages correctly.** Tools disagree on what 100% means:

| Tool | 100% for one process means | One busy thread on 8 logical processors shows as |
|---|---|---|
| Linux `top` and `ps` | One whole core | about 100% (multithreaded processes can exceed 100%) |
| Windows Task Manager | All logical processors together | about 12.5% (100 ÷ 8) |
| macOS Activity Monitor | One whole core | about 100% |
| GNOME System Monitor | Depends on its "Divide CPU usage by CPU count" preference | about 100% or about 12.5% |

So 12.5% in Task Manager on an 8-thread laptop is not "a little": it is one logical processor completely busy, exactly what a single stuck CPU-bound thread looks like.

**Memory-hungry processes.** A program can be limited by memory instead. Its **resident memory** (RSS on Linux, "Memory" or "Working set" on Windows) climbs; if all programs together need more RAM than exists, the OS moves rarely used memory to disk (**swapping** or **paging**), and everything slows down. When even that is not enough, Linux's out-of-memory killer ends a process (C02-L16 explains). Signs of **memory pressure**: free memory near zero, swap use growing, disk activity for no obvious reason, and slow responses to clicks.

### 4.7 A process's memory, in outline

Each process gets its own **virtual address space**, a private range of addresses that the kernel maps onto real RAM (C01-L03). Inside it:

| Area | What it holds |
|---|---|
| **Code** (*text*) | The program's machine instructions, loaded from the file; read-only |
| **Data** | Global variables and constants the program starts with |
| **Heap** | Memory requested while running (lists, images, a downloaded page); grows and shrinks, and is where a memory leak shows |
| **Shared libraries** | Code shared with other programs, such as the C library (C01-L09) |
| **Stack** (one per thread) | Function calls in progress and their local variables; on Ubuntu each is limited to 8 MiB by default, and exceeding it crashes the program ("stack overflow") |

Process tools show two sizes. **Virtual size** (VSZ or VIRT) is the address space reserved; it is often huge and rarely useful. **Resident size** (RSS or RES) is what is actually in RAM now: the number to watch. Linux `ps` and `top` show both in KiB.

### 4.8 Foreground and background processes

In a terminal, the **foreground** process receives what you type, and your prompt returns only when it ends. A **background** process runs while the prompt stays available. In bash, `&` at the end of a command starts it in the background; **Ctrl+C** asks the foreground process to stop (the "interrupt" signal); **Ctrl+Z** pauses it (state `T`); `jobs` lists this terminal's jobs, `bg` resumes a stopped job in the background and `fg` brings one back to the foreground.

On the desktop, "foreground" is the window you are using; operating systems give it a little extra priority so it feels responsive. Programs with no window or terminal that start at boot and run all the time are **services** or **daemons**, the subject of C01-L09.

### 4.9 Ending a process: polite request or forced kill

**A polite request** asks the program to stop *itself*. It gets the chance to finish writing a file, save your work, close database connections and delete temporary files. It may also ignore the request, which is what a hung program effectively does.

**A forced kill** tells the kernel to remove the process immediately. The program runs no more instructions: nothing is saved, and anything half-written stays half-written. The kernel frees its memory and closes its files, but it cannot finish the program's work for it.

On Linux and macOS these requests are **signals**, small numbered messages the kernel delivers to a process:

| Signal | Number (Linux) | Sent by | Can the program catch or ignore it? |
|---|---|---|---|
| `SIGTERM` | 15 | `kill PID` (the default), systemd and Docker when stopping | Yes: the polite request |
| `SIGINT` | 2 | Ctrl+C | Yes |
| `SIGKILL` | 9 | `kill -9 PID` or `kill -KILL PID` | **No**: the kernel ends it |
| `SIGSTOP` / `SIGCONT` | 19 / 18 | `kill -STOP`, `kill -CONT` | Pause cannot be caught; continue resumes it |

A process ended by a signal reports an exit status of **128 + the signal number** to its parent: 143 for SIGTERM, 137 for SIGKILL. You will see 137 in the lab, and again when containers are killed for using too much memory (C12, C15).

On Windows, the polite request for a windowed program is a "please close" message (what the X button and `taskkill /PID n` send); Task Manager's **End task** on the Details page, `taskkill /F` and PowerShell's `Stop-Process` force it. Windows labels a program **Not responding** when its main thread has not handled window messages for several seconds; it may be hung for good or merely busy, so look before you kill. On macOS, Activity Monitor offers **Quit** and **Force Quit**.

**The safe procedure**, which you will practise in the lab:

1. **Identify it precisely**: PID, program, user, parent. Make sure it is the right process.
2. **Look first**: is it really hung (state, CPU, log messages) or just slow? Note what you see.
3. **Ask politely** (SIGTERM, Quit, `taskkill` without `/F`) and **wait**, usually 5 to 30 seconds.
4. **Force it only if it is still there** (SIGKILL, Force Quit, End task, `taskkill /F`).
5. **Verify** it is gone and that whatever should replace it is running.

The same two steps are built into tools you will use later: systemd sends SIGTERM and by default waits 90 seconds before SIGKILL, `docker stop` waits 10 seconds and Kubernetes 30. Engineers tune the waiting time; they never remove the polite step.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Program | An executable file on disk | Process (the program while running) |
| Process | A running instance of a program, with its own PID, memory and resources | Application (one application may run many processes) |
| PID / PPID | The process's ID / its parent's ID | A permanent ID (PIDs are reused) |
| Thread | One line of execution inside a process; shares the process's memory | A CPU's hardware threads (C01-L02) |
| Scheduler | Kernel part that decides which ready thread runs on which core, for how long | Job schedulers that run tasks at set times (cron) |
| Context switch | Saving one thread's CPU state and loading another's | Switching windows on the desktop |
| CPU-bound / I/O-bound | Limited by calculation / by waiting for disk, network or people | Busy / broken |
| RSS | Resident memory: how much of a process is in RAM now | Virtual size (VSZ), usually much larger |
| Zombie | A finished process whose exit status has not been collected | A hung process (still alive) |
| Signal | A numbered notification the kernel delivers to a process | An error message |

## 5. Architecture and working principles

```mermaid
%% C01-D07 From program file to running process with threads
flowchart LR
    FILE["Program file on disk<br/>/usr/bin/python3<br/>instructions only, not running"]
    START["Something starts it<br/>a click, a command,<br/>a service manager"]
    KERNEL["Kernel creates a process<br/>new PID 3312<br/>parent PID 3310"]
    subgraph PROC["Process PID 3312: one running instance"]
      direction TB
      MEM["Private memory<br/>code · data · heap<br/>open files"]
      T1["Thread 1 (main)<br/>own stack + registers"]
      T2["Thread 2<br/>own stack + registers"]
      T3["Thread 3<br/>own stack + registers"]
    end
    SCHED["Scheduler<br/>chooses which ready thread<br/>runs next, for a time slice"]
    CPU["CPU cores<br/>core 0 · core 1"]
    FILE --> START
    START -->|"1. start request"| KERNEL
    KERNEL -->|"2. load code, create first thread"| PROC
    T1 -->|"3. ready to run"| SCHED
    T2 -->|"3. ready to run"| SCHED
    T3 -->|"3. ready to run"| SCHED
    SCHED -->|"4. context switch onto a core"| CPU
    CPU -.->|"5. slice used up, or thread must wait"| SCHED
```

*Figure C01-D07: from a program file to a running process with threads, sharing the CPU cores through the scheduler.*

1. **Start request.** Something asks for the program to run: a click, a command, or a service manager at boot. That something is itself a process and becomes the parent.
2. **Creation and loading.** The kernel creates a process record with a fresh PID and the parent's PID, gives it private memory, maps the program's code into it and creates its first thread. The program may then start more threads (three here) and open files or connections.
3. **Ready to run.** Each thread with work to do joins the scheduler's ready list. Waiting threads are not on it and use no CPU.
4. **Context switch onto a core.** The scheduler picks a ready thread for each core, loads its saved registers and lets it run for a time slice.
5. **Back to the scheduler.** When the slice is used up or the thread must wait, the kernel saves its state and the scheduler chooses again, thousands of times per second on every core.

*Alt text: A flow diagram. A program file on disk is started by a user or another process; the kernel creates a process with a PID and a parent, loads the code into the process's private memory and starts its threads; the scheduler gives ready threads turns on the CPU cores, and a thread returns to the scheduler when its time slice ends or it has to wait.*

**Where each part of the picture appears in the tools:**

| Part of the picture | Windows 11 | macOS | Ubuntu 24.04 |
|---|---|---|---|
| Processes and PIDs | Task Manager → Details | Activity Monitor, PID column | System Monitor → Processes; `ps`, `top` |
| Parent and children | Processes page groups an app's processes; PowerShell `ParentProcessId` | View → All Processes, Hierarchically | `ps -o ppid`, `pstree` |
| Thread counts | Details → Select columns → Threads; Resource Monitor → CPU | CPU tab, Threads column | `ps -o nlwp`, `ps -L`, `/proc/PID/status` |
| States | Details → Status (Running, Suspended, Not responding) | Not shown as letters | `ps` STAT, `top` S |
| CPU and memory over time | Task Manager → Performance; Resource Monitor | Graphs at the bottom of each tab | System Monitor → Resources; `top` |
| Why a program is stuck | Resource Monitor → right-click → Analyze Wait Chain | Activity Monitor → Sample Process | `/proc/PID/status`; deeper tools in C02-L10 |

## 6. Real-world engineering examples

**The report that ate the back-office server.** Brewbase's back-office VM has 2 vCPUs and runs the orders API the tills use. An analyst starts a script that rebuilds a year of sales reports with two worker processes. Both are CPU-bound (`R`, about 100% each in `top`), so the orders API, which needs only milliseconds of CPU per request, queues behind them for every time slice. Tills feel slow, yet nothing is broken. The on-call engineer sees in `ps` that the workers' parent is the analyst's shell session, talks to the analyst, and stops the parent politely so it can stop its workers cleanly. The lasting fix: run reports at night with a lower priority, or elsewhere.

**A slow memory leak.** The orders API's resident memory grows about 40 MiB an hour and never shrinks: the program keeps asking for heap memory and never gives it back. After a few days the VM swaps and every request takes seconds. The evidence is a steady upward slope in one process's RSS, not a sudden jump. A restart frees the memory and buys time; the fix is in the code. Brewbase even has a switch, `ORDERS_MEMORY_LEAK`, that recreates this for the SRE course (C22).

**Why "just kill -9 it" lost orders.** A deployment script stopped an order-processing worker with `kill -9` to save time. Orders the worker had taken from the queue but not yet saved simply vanished. The team changed the script to send SIGTERM, made the worker finish its current order on SIGTERM, and kept SIGKILL as a fallback after 30 seconds: "graceful shutdown", which you will configure again in C12 and C15.

## 7. Technical demonstration

Run these in your Ubuntu 24.04 VM unless the heading says otherwise (open a terminal with **Ctrl+Alt+T**). Your PIDs, times and sizes will differ; the shape of the output will be the same.

### 7.1 Your shell and its processes (Ubuntu 24.04)

```bash
echo $$                                 # $$ is the PID of the shell you are typing into
ps                                      # processes attached to this terminal
ps -o pid,ppid,stat,nlwp,cmd -p $$      # chosen columns: PID, parent, state, threads, command
ps -o pid,comm -p 1                     # who is PID 1?
```

```text
2790
    PID TTY          TIME CMD
   2790 pts/0    00:00:00 bash
   2851 pts/0    00:00:00 ps
    PID    PPID STAT NLWP CMD
   2790    2781 Ss      1 bash
    PID COMMAND
      1 systemd
```

`-o` chooses columns and `-p` selects by PID. `stat` is the state plus extra characters (`Ss` = sleeping, session leader); `nlwp` is the thread count; `cmd` is the full command line and `comm` just the program name. PPID 2781 is the terminal application that started your shell. For every process, try `ps -ef | head` (`-e` every process, `-f` full format) or `pstree -p $$` for a tree.

**Common errors:** `error: process ID list syntax error` means you gave `-p` something that is not a number; find PIDs by name with `pgrep name`. A table with only a header means no process has that PID now.

### 7.2 Background, stopped and ended (Ubuntu 24.04)

```bash
sleep 300 &                             # start a 5-minute sleep in the background
jobs                                    # this terminal's jobs
ps -o pid,ppid,stat,cmd -p $!           # $! is the PID of the last background command
kill -STOP $!                           # pause it
ps -o pid,stat,cmd -p $!
kill -CONT $!                           # let it continue
kill $!                                 # polite request: SIGTERM
jobs
```

```text
[1] 3105
[1]+  Running                 sleep 300 &
    PID    PPID STAT CMD
   3105    2790 S    sleep 300
    PID STAT CMD
   3105 T    sleep 300
[1]+  Terminated              sleep 300
```

`[1]` is the job number and 3105 the PID. After `kill -STOP` the state is `T`; bash may also print a `Stopped` line, which is expected. `sleep` does not catch SIGTERM, so it ends and bash reports `Terminated`. To translate signal numbers: `kill -l 9` prints `KILL`, `kill -l 15` prints `TERM`.

### 7.3 Make a zombie on purpose (Ubuntu 24.04)

This one-line Python program starts a child that exits at once, and the parent deliberately does not collect it for 60 seconds:

```bash
python3 -c 'import os, time; pid = os.fork(); pid == 0 and os._exit(0); print("child", pid, "has ended; parent", os.getpid(), "is not collecting it"); time.sleep(60)' &
sleep 1
ps -o pid,ppid,stat,cmd -C python3
```

```text
child 3202 has ended; parent 3201 is not collecting it
    PID    PPID STAT CMD
   3201    2790 S    python3 -c import os, time; pid = os.fork(); pid == 0 and os._exit(0); ...
   3202    3201 Z    [python3] <defunct>
```

`os.fork()` creates the child (Linux and macOS only); in the child it returns 0, so the child exits immediately. `-C python3` selects processes by program name. Try `kill -9 3202`: nothing changes, because it is already dead. When the parent ends after 60 seconds, the zombie disappears.

### 7.4 Threads and context switches (Ubuntu 24.04)

The desktop itself, `gnome-shell`, is a multi-threaded process that is always running:

```bash
pid=$(pgrep -o gnome-shell)             # -o: the oldest process with that name
ps -L -o lwp,stat,comm -p "$pid" | head -n 4
grep -E '^(State|PPid|Threads|voluntary_ctxt_switches|nonvoluntary_ctxt_switches)' /proc/"$pid"/status
```

```text
    LWP STAT COMMAND
   1987 Sl   gnome-shell
   1990 Sl   gmain
   1991 Sl   gdbus
State:	S (sleeping)
PPid:	1745
Threads:	22
voluntary_ctxt_switches:	358120
nonvoluntary_ctxt_switches:	9876
```

`ps -L` shows one row per thread; LWP is the thread ID, and the main thread's equals the PID. `/proc/PID/status` is a text file the kernel generates on demand (`/proc` is not on any disk). Far more voluntary than non-voluntary switches: the desktop mostly waits for events.

### 7.5 Watching live with `top` (Ubuntu 24.04)

```bash
top
```

```text
top - 10:31:02 up  1:12,  1 user,  load average: 1.95, 0.88, 0.40
Tasks: 231 total,   3 running, 228 sleeping,   0 stopped,   0 zombie
%Cpu(s): 98.7 us,  1.0 sy,  0.0 ni,  0.3 id,  0.0 wa,  0.0 hi,  0.0 si,  0.0 st
MiB Mem :   3916.4 total,    912.3 free,   1803.0 used,   1462.1 buff/cache
MiB Swap:   3915.0 total,   3915.0 free,      0.0 used.   2113.4 avail Mem

    PID USER      PR  NI    VIRT    RES    SHR S  %CPU  %MEM     TIME+ COMMAND
   3402 sam       20   0   24312  11008   5632 R 100.0   0.3   0:12.31 python3
   3403 sam       20   0   24312  10880   5504 R  99.7   0.3   0:12.29 python3
   1987 sam       20   0 4927340 298104 131072 S   1.3   7.4   1:42.55 gnome-shell
```

This was taken while the lab's CPU burner ran on a 2-vCPU VM:

- **load average**: average number of threads running or waiting to run over the last 1, 5 and 15 minutes. On 2 vCPUs, about 2 means both cores are fully busy; well above 2 means work is queuing.
- **Tasks**: processes in each state. **%Cpu(s)**: `us` user programs, `sy` kernel, `id` idle, `wa` waiting for I/O.
- **MiB Mem / MiB Swap**: RAM and swap in mebibytes; `avail Mem` is what new programs can use without swapping.
- Process table: `RES` resident memory in KiB, `S` state, `%CPU` (100 = one core), `TIME+` total CPU time used.

Keys: **P** sort by CPU, **M** by memory, **1** each CPU separately, **H** threads instead of processes, **q** quit. In **System Monitor** (Super key, type "system monitor"), the Processes tab has right-click **End** (SIGTERM) and **Kill** (SIGKILL), and the Resources tab draws CPU and memory history.

### 7.6 The same on Windows 11 (PowerShell)

Task Manager (Ctrl+Shift+Esc) shows processes on its **Processes** and **Details** pages; Resource Monitor (Win+R, `resmon`) has a **Threads** column on its CPU tab. In PowerShell:

```powershell
# Windows 11, Windows PowerShell 5.1
Get-Process -Name explorer | Select-Object Id, ProcessName, @{n='Threads';e={$_.Threads.Count}}
Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Select-Object ProcessId, ParentProcessId, Name, ThreadCount
(Get-Process | Measure-Object).Count
```

```text
   Id ProcessName Threads
   -- ----------- -------
24024 explorer         95

ProcessId ParentProcessId Name         ThreadCount
--------- --------------- ----         -----------
    24024           11796 explorer.exe          95

368
```

The `@{n=...;e=...}` part makes a calculated column (the thread count). `Win32_Process` includes `ParentProcessId`, which Task Manager does not show. The last line counts all processes; a few hundred is normal on a Windows desktop.

To end a process: `taskkill /PID 1234` sends the polite close request and prints `SUCCESS: Sent termination signal to the process with PID 1234.`; `taskkill /F /PID 1234` or `Stop-Process -Id 1234` forces it. **Gotcha:** on Windows 11, `Start-Process notepad -PassThru` can report a different PID from the Notepad you see, because it starts a launcher that hands over to the real app. Look the process up by name (`Get-Process -Name Notepad`) before acting on a PID.

**macOS:** `ps -o pid,ppid,stat,comm -p $$` works as on Linux, and `ps -M -p PID` lists threads (Linux uses `-L`); Activity Monitor has **Threads** and **PID** columns and a toolbar button offering **Quit** or **Force Quit**.

## 8. Hands-on lab

The full lab is in [`../labs/LAB08_Watch_Processes_And_Threads_Live/README.md`](../labs/LAB08_Watch_Processes_And_Threads_Live/README.md). Summary:

- **Objective:** count a browser's processes and threads on your host and in your VM; find a hung program's PID, parent, threads and state; watch CPU-bound and memory-hungry programs; end the hung program politely, then by force.
- **Environment and cost:** your host and your Ubuntu 24.04 VM from C01-L05; free; about 45 minutes; nothing to install.
- **You will:** run `setup.sh` (it starts a deliberately hung Brewbase "ticket printer" under a parent process), record the printer's details in `answers.txt`, run a CPU burner and a memory filler, and end the printer.
- **Validation:** `bash check.sh` prints a `PASS` or `FAIL` line per answer and action; your observation table maps each observation to a concept.
- **Cleanup:** `bash cleanup.sh`, then `bash check.sh --cleaned`.

**Browser practice:** this lesson's page has an in-browser Linux terminal where you can start, observe, signal and stop processes without installing anything.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `top` shows a process at 180% CPU and you think the reading is broken | `top` counts per core; a multithreaded process can reach 100% × the number of cores | Compare with `nproc`; press **1** in `top` to see each CPU |
| A process shows 12.5% in Task Manager and you think it is idle | Task Manager counts the whole machine; 12.5% of 8 logical processors is one fully busy thread | Performance → CPU → right-click the graph → Change graph to → Logical processors |
| `kill PID` "did nothing" | The program caught or ignored SIGTERM, or it is in `D` waiting for hardware | Check `ps -o stat -p PID`; if `S` or `R` and still there after waiting, use `kill -9`; a `D` process ends only when its I/O completes or fails |
| `kill -9` on a zombie does nothing | It is already dead | Fix or restart the parent |
| `kill: (1234) - Operation not permitted` | The process belongs to another user (often root) | Confirm it is the right process; administration rights come in C02, never "just to try" |
| Killing a process broke something else | Wrong or reused PID, or you killed a parent and its children went with it | Re-check `ps -o pid,ppid,user,cmd -p PID` immediately before `kill`; stop services through their manager (C01-L09) |
| Machine slow but no process uses much CPU | Memory pressure (swapping) or I/O waits | Check `top`'s memory, swap and `wa` values; sort by memory with **M** |
| Terminal frozen after starting a program | The program is in the foreground and waiting | Ctrl+C to interrupt, or Ctrl+Z then `bg` |
| `ps aux \| grep firefox` lists a `grep firefox` line | `grep` finds its own command line | Use `pgrep -a firefox`, which never lists itself |

**Security note.** Be suspicious of processes with odd names running from temporary folders (`/tmp`, Downloads) or using lots of CPU for no reason: cryptocurrency miners hide like that. Check the command line and path, and never kill system processes you do not understand.

## 10. Best practices

- **Identify before you act.** Use the command line, user and parent to confirm what a process is; names can be shared and PIDs reused.
- **Polite first, forced second, and wait in between.** Keep `kill -9`, End task and Force Quit as the last step, and check for half-written files afterwards.
- **Stop services through their manager** (`systemctl stop`, the Services console) rather than `kill`, otherwise the manager may restart them or record a crash (C01-L09).
- **Watch trends, not snapshots.** A steadily climbing memory graph, or a load average above the core count for minutes, is a real signal; one high reading rarely is.
- **Write down what you saw** (PID, command, state, CPU, memory, parent) before stopping anything. It is your incident evidence and disappears with the process.

## 11. Knowledge check

1. **(Multiple choice)** Which statement is correct?
   a) A program and a process are the same thing.
   b) A process is a running instance of a program; one program can run as several processes at once.
   c) A thread has its own private memory that other threads in the process cannot use.
   d) A PID stays with a program even after it is restarted.
2. **(Multiple choice)** A text editor is open and waiting for you to type. Which state letter does `ps` most likely show?
   a) R b) S c) T d) Z
3. **(Conceptual)** Give two reasons why a modern web browser splits itself into several processes, and one reason why each process also has many threads.
4. **(Calculation)** A 4-core server runs 8 CPU-bound threads of equal priority and nothing else. Roughly what share of a core does each get, and what does `top` show in its `%CPU` column for each?
5. **(Scenario)** On a laptop with 8 logical processors, Task Manager shows a program constantly at 12-13% CPU when it should be idle. A colleague says "12% is nothing". What is really happening?
6. **(Practical)** Write one Ubuntu command that shows the PID, parent PID, state and number of threads of process 2048.
7. **(Scenario)** A colleague always ends misbehaving programs with `kill -9` "because it always works". What can go wrong, and what should they do instead?
8. **(Conceptual)** What is a zombie process, why does `kill -9` not remove it, and what does?
9. **(Scenario)** The orders API's resident memory has risen from 300 MiB to 1.4 GiB over three days and never goes down, while its CPU use is normal. What does this suggest, and what are the short-term and long-term actions?

Answers with explanations: [`../exercises/L08_answers.md`](../exercises/L08_answers.md)

## 12. Practical assignment

**Diagnose a slow back-office server from a process snapshot.** Brewbase's back-office VM has **2 vCPUs** and **4 GiB** of RAM. Shop staff say the till app has been slow for an hour. You may not change anything yet; the on-call lead asks you to read this snapshot and recommend an action. It was taken with `ps -eo pid,ppid,stat,nlwp,%cpu,rss,etime,cmd --sort=-%cpu` (`%CPU` here is the average since the process started, `RSS` is in KiB, `ELAPSED` is how long it has run).

```text
    PID    PPID STAT NLWP %CPU    RSS     ELAPSED CMD
   4410    4402 R       1 99.2  18320    01:02:40 python3 /opt/brewbase/tools/rebuild_report.py --year 2026
   4411    4402 R       1 98.7  18296    01:02:40 python3 /opt/brewbase/tools/rebuild_report.py --year 2026
   6001    5990 D       1  2.1   4100       20:13 rsync -a /srv/images/ /mnt/backup/images/
   2210       1 Ssl    23  1.1 412800  2-03:14:10 node /opt/brewbase/orders-api/server.js
   1874       1 Ssl     9  0.4  61240  2-03:14:09 /usr/bin/python3 /opt/brewbase/worker.py
   4402    4390 S       1  0.0  21052    01:02:41 python3 /opt/brewbase/tools/rebuild_report.py --year 2026
   4390    4388 Ss      1  0.0   5420    01:03:02 -bash
   5120    2210 Z       1  0.0      0       41:05 [node] <defunct>
      1       0 Ss      1  0.0  13312  2-03:15:01 /sbin/init
```

**Requirements:**

1. Identify the CPU-bound process(es) and give two pieces of evidence for each.
2. Draw (in text) the family tree from PID 4388 down to every process of the report job, and say which PID you would signal first to stop the whole report cleanly, and why.
3. Explain, using time slices and the core count, why the orders API is slow even though its own CPU use is low.
4. Identify the I/O-bound process and say how you can tell.
5. Explain what PID 5120 is, whether it causes the slowness, and what would remove it.
6. Convert the orders API's resident memory to MiB and say whether it is a concern on this machine now.
7. Write a five-step, safe procedure for stopping the report job, including how you will verify the result and who you will tell.

**Acceptance criteria:**

- Every claim cites a column from the snapshot (STAT, %CPU, PPID, RSS, NLWP or ELAPSED).
- The family tree has the correct parent for each process of the report job.
- The slowness explanation uses the numbers 2 (cores) and 2 (CPU-bound workers).
- The memory conversion is correct to one decimal place.
- The stop procedure sends a polite signal before any forced kill, waits between them, and verifies the outcome.

Hints (open only after a real attempt): [`../exercises/L08_hints.md`](../exercises/L08_hints.md) · Reference solution (open last): [`../exercises/L08_solution.md`](../exercises/L08_solution.md)

## 13. Lesson summary

- A **program** is a file; a **process** is a running instance of it, with its own PID, parent, memory, resources and state.
- Every process has a **parent**; on Linux they form a tree rooted at PID 1 (systemd on Ubuntu). PIDs are reused, so check before acting on one.
- Processes are mostly **sleeping** (S), sometimes **running** (R), and can be **stopped** (T), waiting on hardware (D) or **zombies** (Z): finished but not collected.
- A **thread** runs inside a process and shares its memory, with its own stack and registers. Browsers use many processes for isolation and many threads for responsiveness.
- The **scheduler** gives ready threads short **time slices** and swaps them with **context switches**; more CPU-bound threads than cores means each gets a fraction of a core.
- **CPU-bound** work keeps a core busy; **I/O-bound** work mostly waits. Know whether your tool's 100% means one core or the whole machine, and watch **RSS** for memory problems.
- End a hung process **politely first** (SIGTERM, Quit, `taskkill`), wait, and **force** it (SIGKILL, Force Quit, `taskkill /F`) only if needed. Killed by signal *n* means exit status 128 + *n*.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Operating Systems: Three Easy Pieces (OSTEP)](https://pages.cs.wisc.edu/~remzi/OSTEP/) (Remzi and Andrea Arpaci-Dusseau, University of Wisconsin-Madison): free book; its early chapters on processes, the process API and scheduling go much deeper.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the command-line environment lecture covers job control, signals and background processes.
- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): the operating systems episode shows how multitasking and memory protection came about.
