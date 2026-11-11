# C01-LAB08 Watch processes and threads live

> Lesson: [C01-L08 Processes and threads - programs in motion](../../lessons/L08_Processes_And_Threads_Programs_In_Motion.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

See the ideas from the lesson happen on real machines. You will count a web browser's processes and threads on your own computer and in your Ubuntu VM, find a hung program's PID, parent, threads and state, watch a CPU-bound program and a memory-hungry program change the graphs, and end the hung program the safe way: politely first, forcefully only when that fails.

## Environment and cost

- Your host computer (Windows 11, macOS or Linux) for Part A.
- Your Ubuntu 24.04 Desktop VM from [C01-L05](../../lessons/L05_Install_And_Configure_Your_First_Virtual_Machine.md) for Parts B-E. Give it at least 2 vCPUs and 2 GB of RAM; the course plan from C01-L02 is 2 vCPUs and 4 GB.
- Free. Nothing is installed: Ubuntu 24.04 already has Python 3, `ps`, `top`, `pgrep` and System Monitor.

## Prerequisites

- Lesson C01-L08 sections 4 and 7.
- You can open a terminal in the VM (press **Ctrl+Alt+T**) and use `cd`, `ls` and `pwd` (C01-L07).
- Take a VM snapshot before you start if you like (C01-L06); this lab changes nothing outside one folder.

## Tools and versions

| Tool | Version written against | Where |
|---|---|---|
| Ubuntu Desktop | 24.04 LTS | VM |
| Python | 3.12 (Ubuntu 24.04's `python3`) | VM |
| procps-ng (`ps`, `top`, `pgrep`, `pkill`, `kill`) | 4.0.x | VM |
| GNOME System Monitor | the version in Ubuntu 24.04 | VM |
| Task Manager and Resource Monitor | Windows 11 | host |
| Activity Monitor | current macOS | host |

## What you will build (sketch)

```text
~/c01-lab08/
  c01lab08_supervisor.sh  ── parent process ──►  c01lab08_ticket_printer.py  (hung: 4 threads, ignores the polite stop)
  c01lab08_cpu_burner.py  ── parent process ──►  2 CPU-bound child processes
  c01lab08_memory_filler.py   takes 100 MiB at a time, then gives it back
  answers.txt             your findings, read by check.sh
  printer.log             what the printer and its parent wrote
```

All three programs were written for this course and do nothing outside `~/c01-lab08`.

## Steps

Keep a note open for the **observation table** at the end. Fill it in as you go.

### Part A: a browser's processes and threads on your host

1. Open your usual web browser with **five tabs**, each on a different web site.
2. Look at its processes:
   - **Windows 11:** press **Ctrl+Shift+Esc** to open Task Manager. On the **Processes** page, find your browser and click the arrow next to it: the number in brackets is how many processes it has. Then open the **Details** page, right-click any column heading, choose **Select columns**, tick **Threads** and **PID**, and click OK. Sort by **Name** and count the rows for your browser (`msedge.exe`, `chrome.exe` or `firefox.exe`), adding up the Threads column for a few of them.
   - **macOS:** open **Activity Monitor** (Applications → Utilities). Choose **View → All Processes, Hierarchically**, type the browser's name into the search box, and look at the **Threads** and **PID** columns on the **CPU** tab.
   - **Linux host:** use the Part B commands on your host.
3. Close two of the tabs and watch the process count. Then open your browser's own task manager (**Shift+Esc** in Chrome or Edge on Windows and Linux; type `about:processes` into Firefox's address bar) and match a tab to its process ID.

**Windows alternative in PowerShell** (counts processes and threads in one go; replace `msedge` with `chrome` or `firefox`):

```powershell
# Windows 11, PowerShell
Get-Process -Name msedge | Measure-Object | Select-Object Count
(Get-Process -Name msedge | ForEach-Object { $_.Threads.Count } | Measure-Object -Sum).Sum
```

```text
Count
-----
   14
612
```

Your numbers will differ: they depend on the browser, its version, the sites and your extensions.

**Why:** modern browsers deliberately split themselves into many processes (one or more per site, plus processes for the graphics card, networking, extensions and audio), and each process has many threads. A crashing or malicious page can then only damage its own process.

### Part B: the same browser in your Ubuntu VM

1. In the VM, open Firefox with five tabs on different sites.
2. Open a terminal (**Ctrl+Alt+T**) and list every process whose command line mentions Firefox:

```bash
# Ubuntu 24.04 VM
pgrep -fc firefox                                          # how many processes
ps -o pid,ppid,nlwp,comm -p "$(pgrep -d, -f firefox)"       # one line per process
ps -o nlwp= -p "$(pgrep -d, -f firefox)" | awk '{s += $1} END {print s}'   # total threads
```

```text
11
    PID    PPID NLWP COMMAND
   2481    1990   98 firefox
   2563    2481   28 Socket Process
   2588    2481   36 Privileged Cont
   2640    2481   25 Isolated Web Co
   2702    2481   25 Isolated Web Co
   ...
402
```

`pgrep -f` matches the whole command line, `-c` counts the matches and `-d,` prints the PIDs separated by commas, which is the form `ps -p` accepts. In the `ps` columns, `nlwp` ("number of lightweight processes") is the thread count and `comm` is the command name cut to 15 characters, which is why you see `Isolated Web Co` instead of "Isolated Web Content". The `awk` command adds up the thread column. For a tree view without threads, run `pstree -T -p "$(pgrep -o firefox)"` (`-o` picks the oldest match, the main process). Your names and numbers will differ with the Firefox version and the sites you opened.

**Why:** the same design runs on every operating system; only the viewing tools differ.

### Part C: set up the hung ticket printer

1. Copy this lab's folder (`LAB08_Watch_Processes_And_Threads_Live`) into the VM, for example by downloading the course repository as a ZIP inside the VM's browser and extracting it in the Files app, or through the shared clipboard or shared folder you set up in C01-L05.
2. In the terminal, go to the lab folder and run the setup script:

```bash
# Ubuntu 24.04 VM, inside the lab folder
bash setup.sh
```

```text
setup: lab ready in /home/sam/c01-lab08; the ticket printer is running and hung.
```

(`sam` will be your own user name.) Setup copied three small programs to `~/c01-lab08`, started a parent process (`c01lab08_supervisor.sh`) and, as its child, a Brewbase "ticket printer" that is stuck waiting for a printer that never answers.

### Part D: find the printer's PID, parent, threads and state

1. Find it:

```bash
# Ubuntu 24.04 VM
cd ~/c01-lab08
pgrep -af c01lab08
```

```text
3310 bash /home/sam/c01-lab08/c01lab08_supervisor.sh
3312 python3 c01lab08_ticket_printer.py
```

`-f` matches against the whole command line instead of only the program name, and `-a` prints that command line. Notice the printer's process is **`python3`**: the script is only a text file that the Python interpreter reads.

2. Look at it closely (use your own PID instead of 3312):

```bash
ps -o pid,ppid,nlwp,stat,rss,cmd -p 3312
ps -L -o pid,lwp,stat,cmd -p 3312
grep -E 'State|PPid|Threads' /proc/3312/status
```

```text
    PID    PPID NLWP STAT   RSS CMD
   3312    3310    4 Sl    9876 python3 c01lab08_ticket_printer.py

    PID     LWP STAT CMD
   3312    3312 Sl   python3 c01lab08_ticket_printer.py
   3312    3313 Sl   python3 c01lab08_ticket_printer.py
   3312    3314 Sl   python3 c01lab08_ticket_printer.py
   3312    3315 Sl   python3 c01lab08_ticket_printer.py

State:	S (sleeping)
PPid:	3310
Threads:	4
```

`-L` prints one line per thread; LWP is each thread's own ID (the first thread's ID equals the PID). In `Sl`, **S** is the state (sleeping: waiting, not using the CPU) and **l** means "multi-threaded". RSS is resident memory in KiB and will differ slightly.

3. See the family tree: `pstree -p 3310` shows the supervisor with the printer under it, and the printer's threads in curly braces.
4. Open `answers.txt` (`nano answers.txt`, or double-click it in the Files app to open it in Text Editor) and fill in `printer_pid`, `printer_ppid`, `printer_threads` and `printer_state`. In nano, save with **Ctrl+O**, **Enter**, then exit with **Ctrl+X**.

### Part E: CPU-bound work, memory pressure and ending a hung process

1. Open **System Monitor** (press the Super key, type "system monitor") and select its **Resources** tab. Arrange it next to the terminal.
2. Start the CPU burner:

```bash
# Ubuntu 24.04 VM, in ~/c01-lab08
python3 c01lab08_cpu_burner.py --workers 2 --seconds 30
```

```text
cpu_burner: parent PID 3401 starting 2 worker process(es) for 30 s
cpu_burner: started child PID 3402 (parent 3401)
cpu_burner: started child PID 3403 (parent 3401)
cpu_burner: all workers finished
```

While it runs: the CPU graph shows two lines (one per vCPU) near 100%. Open a **second terminal** and run `top`; press **P** to sort by CPU. The two child `python3` processes show about 100 %CPU each (in `top`, 100% means one whole core) and state **R** (running). The parent shows about 0%: it is sleeping, waiting for its children. Press **q** to leave `top`. Write `burner_children=2` in `answers.txt`.

3. Start the memory filler and watch the **Memory and Swap** graph climb in four steps of 100 MiB, then fall back:

```bash
python3 c01lab08_memory_filler.py
```

```text
memory_filler: PID 3420 will take 4 x 100 MiB = 400 MiB
memory_filler: step 1/4, now holding about 100 MiB
memory_filler: step 2/4, now holding about 200 MiB
memory_filler: step 3/4, now holding about 300 MiB
memory_filler: step 4/4, now holding about 400 MiB
memory_filler: released the memory, exiting
```

In the second terminal, `top` sorted by memory (press **M**) shows its RES column growing by about 100 MiB at each step. If your VM has little free memory, the script refuses and tells you to choose smaller values, for example `--mib-per-step 50`.

4. End the hung printer. First the polite way (SIGTERM):

```bash
kill 3312
sleep 2
ps -o pid,stat,cmd -p 3312
tail -n 2 printer.log
```

```text
    PID STAT CMD
   3312 Sl   python3 c01lab08_ticket_printer.py
10:42:07 printer pid=3312: received SIGTERM (polite stop request) but the print queue is stuck; ignoring it
```

It is still there: this program ignores polite requests, as a truly hung program effectively does. Now force it (SIGKILL, which no program can catch or ignore):

```bash
kill -9 3312
sleep 1
ps -o pid,stat,cmd -p 3312
tail -n 1 printer.log
```

```text
    PID STAT CMD
10:42:31 supervisor pid=3310: ticket printer (PID 3312) ended with exit status 137
```

The empty `ps` result means the process is gone. Its parent recorded exit status 137, which is 128 + 9: "ended by signal 9". Write `stop_signal=KILL` in `answers.txt`. (In System Monitor, the same two steps are right-click → **End** and then right-click → **Kill**.)

### Observation table

Copy and complete this table (at least the six rows shown):

| What I saw | Where (tool, host or VM) | Concept it shows |
|---|---|---|
| Browser had N processes for 5 tabs | | |
| One browser process had N threads | | |
| Printer's PPID was the supervisor's PID | | |
| Burner's two children at about 100% CPU each, parent near 0% | | |
| Memory graph rose in 100 MiB steps and fell when the filler exited | | |
| Printer survived `kill` but not `kill -9` | | |

Use these concept names: thread, child process, parent process, CPU-bound, I/O wait (sleeping), memory pressure, polite stop (SIGTERM), forced kill (SIGKILL).

## Validation

Run the checker (from the lab folder in the VM):

```bash
bash check.sh
```

```text
PASS printer_pid is correct
PASS printer_ppid is correct
PASS printer_threads is correct
PASS printer_state is correct (S, sleeping)
PASS the CPU burner was run to the end
PASS burner_children is correct
PASS the memory filler was run to the end
PASS the hung ticket printer has been ended
PASS you tried the polite stop (SIGTERM) first
PASS the printer was ended by SIGKILL (exit status 137 = 128 + 9)
PASS stop_signal is correct
----
All checks passed.
```

It checks your answers against what setup recorded, that both test programs ran to the end, that the printer is gone, and that `printer.log` shows a SIGTERM before the SIGKILL. A `FAIL` line tells you what to look at. Parts A and B and the observation table are checked by you: every row must name a concept from the list above, and Part A must include a process count and a thread count for your host browser.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup: 'python3' is required but not installed` | Very unusual on Ubuntu Desktop | `sudo apt install python3` (apt is taught in C02-L09) |
| `pgrep -af c01lab08` prints nothing | Setup was not run, or the VM was restarted (processes do not survive a reboot) | Run `bash setup.sh` again; it starts a fresh printer with new PIDs |
| `kill: (3312) - No such process` | Wrong PID, or the process has already ended | Find the current PID again with `pgrep -af c01lab08` |
| `kill: (1234) - Operation not permitted` | You tried to signal a process owned by another user (for example root) | Only signal your own lab processes; never kill system processes to "test" |
| `printer_ppid` fails although you copied the PPID | You restarted setup after recording answers, so the PIDs changed | Read the values again with `ps` and update `answers.txt` |
| You killed the supervisor instead of the printer | Its PID was next to the printer's | The printer is now an orphan with a new parent; run `bash setup.sh` to start over |
| Memory filler says the amount is too large | The VM has little available memory | Use `--mib-per-step 50` or give the VM more RAM (C01-L06) |
| `top` shows CPU at about 50% per worker | Only one vCPU, so the two workers share one core | Expected; this is time slicing. Give the VM 2 vCPUs to see both at 100% |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
cleanup: lab processes stopped and /home/sam/c01-lab08 removed
PASS /home/sam/c01-lab08 has been removed
PASS no lab processes are running
```

Close the extra browser tabs on the host and in the VM. Keep your observation table.

## Stretch goals

- Run `python3 c01lab08_cpu_burner.py --workers 4 --seconds 20` on a 2-vCPU VM. Each worker now gets about 50% of a core: the scheduler is sharing two cores between four CPU-bound processes. Check the `nonvoluntary_ctxt_switches` line in `/proc/<PID>/status` for one worker before and after.
- Start `sleep 300 &`, then `kill -STOP` it and look at its STAT (T, stopped); `kill -CONT` it and look again.
- Create a zombie on purpose with the example in lesson section 7.3 and explain why `kill -9` on the zombie does nothing.
