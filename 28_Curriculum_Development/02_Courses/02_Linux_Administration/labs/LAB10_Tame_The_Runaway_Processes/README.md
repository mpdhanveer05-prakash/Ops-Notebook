# C02-LAB10 Tame the runaway processes

> Lesson: [C02-L10 Processes, signals and job control](../../lessons/L10_Processes_Signals_And_Job_Control.md) · Tier: `local-vm` · Cost: free · About 40 minutes · Status: draft

## Objective

ubu1 is slow. A setup script has started three misbehaving Brewbase helpers: a "menu-stats" report stuck in a CPU loop, a "stock-sync" that ignores polite stop requests, and a "label-printer" that leaves `<defunct>` children behind. You will identify each with `ps`/`top`, lower the report's priority (it must still finish), stop the other two with the right signals in the right order, and run the nightly export so that it survives your logout.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) over SSH; works the same on rocky1. Free. No `sudo` needed. About 40 minutes. The CPU hog keeps one CPU busy until you run `cleanup.sh`.

## Prerequisites

- C02-L10 read, especially sections 4.2-4.8.
- The course `labs` folder on ubu1 (for example `~/c02-labs`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | |
| procps-ng | from Ubuntu 24.04 | `ps`, `pgrep`, `pkill`, `top`, `renice`, `kill` |
| psmisc | from Ubuntu 24.04 | `pstree` |
| htop | 3.x (preinstalled on Ubuntu Server) | Optional |
| bash | 5.2 | Job control |
| Python | 3.12 | Runs the three lab programs |

## What you will work on (sketch)

```text
~/c02-lab10/
  c02lab10_hog.py        "menu-stats"    busy loop, state R, 100% of a CPU     → renice, keep running
  c02lab10_stubborn.py   "stock-sync"    catches SIGTERM and ignores it         → TERM, wait, KILL
  c02lab10_spawner.py    "label-printer" forks children, never wait()s → Z     → stop the parent
  c02lab10_export.sh     "nightly export" (you start it)                         → background, survive logout
  answers.txt            hog_pid, zombie_parent_pid, stubborn_final_signal
```

## Steps

### Step 1: set up

```bash
cd ~/c02-labs/LAB10_Tame_The_Runaway_Processes
bash setup.sh
```

```text
setup: lab ready in /home/admin/c02-lab10.
Something on this server is eating a CPU, something will not stop when asked, and something is leaving
<defunct> processes behind. ...
```

### Step 2: survey the machine

```bash
uptime; nproc
top          # press P, then 1, then c; q to quit
```

**Why:** load average against the number of CPUs tells you how overloaded the machine is; sorting by CPU (`P`) finds the hog; `c` shows full command lines. Note the `Tasks:` line: how many zombies?

### Step 3: identify each process and fill in answers.txt

Use what you learned. Useful starting points:

```bash
ps -eo pid,ppid,ni,stat,%cpu,etime,cmd --sort=-%cpu | head -n 5
ps -eo pid,ppid,stat,cmd | awk '$3 ~ /^Z/'
pgrep -af c02lab10
pstree -p "$(pgrep -o -f c02lab10_spawner.py)"
```

Write `hog_pid=` (the busy report) and `zombie_parent_pid=` (the process whose children are `<defunct>`) in `~/c02-lab10/answers.txt`. **Why:** acting on a PID you have not identified is how the wrong process gets killed.

### Step 4: lower the hog's priority

The report is legitimate and must finish. Give it a nice value of 10 or more, then confirm with `ps -o pid,ni,stat,cmd -p PID` (look for `N` in STAT).

### Step 5: stop stock-sync properly

Send SIGTERM. Wait a few seconds and check whether it is still there (`kill -0 PID`, `ps -p PID`). Read `~/c02-lab10/stubborn.log`. Escalate only if needed, then write the signal that finally ended it in `answers.txt` (`stubborn_final_signal=`).

### Step 6: get rid of the zombies

Try `kill -9` on one zombie and look again: it is still there. Explain why in your notes. Then deal with its parent with the polite signal (the label-printer handles SIGTERM) and check that the `<defunct>` entries are gone:

```bash
ps -eo pid,ppid,stat,cmd | awk '$3 ~ /^Z/'
```

### Step 7: the nightly export

Start it **in the foreground**, as a colleague would:

```bash
~/c02-lab10/c02lab10_export.sh
```

It will run for about an hour. Without stopping it: press **Ctrl+Z**, run `bg`, then `disown -h %1` (or `disown %1`). Check with `jobs -l` and `tail -f ~/c02-lab10/export.log` (Ctrl+C stops `tail`, not the export).

Now **log out** (`exit`) and log in again over SSH. Confirm the export is still running and its parent is no longer your old shell:

```bash
pgrep -af c02lab10_export
ps -o pid,ppid,stat,cmd -p "$(pgrep -o -f c02lab10_export.sh)"
```

**Why:** at logout the shell sends SIGHUP to its jobs; a disowned job is not on its list, so it survives and is adopted.

### Step 8: check

```bash
bash check.sh
```

```text
PASS hog_pid is correct
PASS zombie_parent_pid is correct
PASS stubborn_final_signal is SIGKILL
PASS the hog still runs, with nice 15 (>= 10)
PASS the SIGTERM-ignoring process is gone
PASS its log shows you tried SIGTERM first
PASS the zombie-producing parent is gone
PASS the parent was stopped politely (SIGTERM)
PASS no zombies of the parent remain
PASS the export is running (PID 4711)
PASS the export has outlived the shell that started it (parent is now systemd)
PASS export.log is still growing
All checks passed.
```

## Validation

`check.sh` compares your answers with the PIDs that setup recorded, reads the nice value of the hog, uses the programs' own logs to confirm SIGTERM came before SIGKILL (stock-sync) and that SIGTERM was enough (label-printer), counts remaining zombies of the parent, and checks that the export runs, is growing its log and is no longer the child of a shell.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `renice: failed to set priority ... Permission denied` | You tried to lower the nice value back down | As a normal user you can only raise it; pick 10-19 from the start |
| `kill -9` on a zombie does nothing | It is already dead | Stop its parent (step 6) |
| Check: "the export's parent is still a shell" | You have not logged out since disowning it | Log out and in again, then re-run the check |
| The export died at logout | It was still in the shell's job table (not disowned) or started without `nohup` | Start it again and follow step 7 exactly |
| Check: "the hog is not running" | You killed it | Run `setup.sh` again (it restarts everything) and renice instead |
| `pkill` stopped more than you wanted | Pattern too broad | Always preview with `pgrep -af PATTERN` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

1. Start a second CPU hog with `nice -n 0 sha256sum /dev/zero &` and watch in `top` (press `1`) how the two share a CPU with different nice values when you restrict both to one CPU with `taskset -c 0`.
2. Read `/proc/PID/status` of stock-sync before you kill it: which bit of `SigCgt` (signals caught) corresponds to SIGTERM?
3. Run the export with `systemd-run --user --unit=c02-export ~/c02-lab10/c02lab10_export.sh` instead, then follow it with `journalctl --user -u c02-export -f`. What survives logout now, and why might `loginctl enable-linger` matter?
