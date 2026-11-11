# C01-LAB09 The application that will not start

> Lesson: [C01-L09 Applications and services - how software runs](../../lessons/L09_Applications_And_Services_How_Software_Runs.md) · Tier: `local-vm` · Cost: free · About 50 minutes · Status: draft · **Broken start**

## Objective

First, see the difference between a compiled program and an interpreted script by running one of each and looking at the processes they create, and look at real services with `systemctl`. Then fix a Brewbase shop whose morning start-up script fails: four small applications refuse to start, each for a different reason. You get only the symptoms. Read each error, find the cause, fix it, and explain each fix in one sentence.

## Environment and cost

- Your Ubuntu 24.04 Desktop VM from [C01-L05](../../lessons/L05_Install_And_Configure_Your_First_Virtual_Machine.md). Any size that runs the desktop is enough.
- Free. Nothing is installed; no `sudo` is needed. Everything happens inside `~/c01-lab09`.
- Optional: your Windows 11 host for the Windows services step.

## Prerequisites

- Lesson C01-L09 sections 4 and 7, and C01-L08 (processes, PIDs, `ps`, `kill`).
- You can open a terminal (**Ctrl+Alt+T**), move around with `cd`, and edit a text file with `nano` or Text Editor.

## Tools and versions

| Tool | Version written against |
|---|---|
| Ubuntu Desktop | 24.04 LTS |
| Python | 3.12 (`/usr/bin/python3`) |
| bash | 5.2 |
| systemd (`systemctl`, `systemd-run`, `journalctl`) | 255 (Ubuntu 24.04) |
| coreutils (`ls`, `chmod`), `file`, `ldd` | Ubuntu 24.04 packages |

## What you will build (sketch)

```text
~/c01-lab09/
  start-shop.sh        the shop's start-up script: runs each app from its working directory, reports exit codes
  apps/
    menu-board         Python script      ┐
    stock-report       Python script      │ the four apps that must start
    open-shop          bash script        │ (each is broken in a different way)
    price-list         Python script      ┘
    brew-ticker        Python script that runs for minutes (Parts A and B)
    brew-timer         a compiled program (a renamed copy of the system's sleep command) (Part A)
    lib/               where stock-report looks for its library
    data/prices.csv    price-list's data file
  downloads/           files the supplier sent
  fixes.txt            your one-sentence explanations, read by check.sh
```

**Avoid spoilers:** `setup.sh` and `solution.sh` in this lab folder show exactly what is broken. Do not open them until you have finished.

## Steps

### Setup

1. Copy this lab's folder into the VM (for example, download the course repository as a ZIP in the VM's browser and extract it), open a terminal in it and run:

```bash
# Ubuntu 24.04 VM, inside the lab folder
bash setup.sh
```

```text
setup: Brewbase apps installed in /home/sam/c01-lab09. Run: cd /home/sam/c01-lab09 && ./start-shop.sh
```

### Part A: a compiled program and an interpreted script

```bash
cd ~/c01-lab09
file apps/brew-timer apps/brew-ticker
ldd apps/brew-timer
ldd apps/brew-ticker
```

```text
apps/brew-timer:  ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked, interpreter /lib64/ld-linux-x86-64.so.2, BuildID[sha1]=..., for GNU/Linux 3.2.0, stripped
apps/brew-ticker: Python script, ASCII text executable
	linux-vdso.so.1 (0x00007ffc...)
	libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f...)
	/lib64/ld-linux-x86-64.so.2 (0x00007f...)
	not a dynamic executable
```

**Why:** `brew-timer` is machine code in the ELF format, built for one CPU type (on an Apple Silicon VM you will see `ARM aarch64` and `/lib/ld-linux-aarch64.so.1` instead). `ldd` lists the shared libraries the loader must find before it can run: here only the C library. `brew-ticker` is plain text; `ldd` has nothing to say about it because the *interpreter* named on its first line is what actually runs.

Now run one of each in the background and look at the processes:

```bash
apps/brew-timer 120 &
apps/brew-ticker --minutes 2 > ticker.log &
ps -o pid,ppid,comm,cmd -p "$(pgrep -d, -f 'apps/brew-')"
```

```text
    PID    PPID COMMAND         CMD
   4021    3990 brew-timer      apps/brew-timer 120
   4022    3990 python3         python3 apps/brew-ticker --minutes 2
```

**Why:** the compiled program's process *is* the program (`brew-timer`). The script's process is the **Python interpreter** (`python3`) with the script's path as an argument: the kernel read the `#!` line and started the interpreter for you. Stop both with `kill %1 %2` (the `%` numbers are bash job numbers).

### Part B: services

1. Look at a real system service and list the running ones:

```bash
systemctl status NetworkManager --no-pager
systemctl list-units --type=service --state=running --no-pager | head -n 8
systemctl is-enabled NetworkManager
```

In the status output, find the **Loaded** line (where the unit file is, and `enabled` = starts at boot), the **Active** line (`active (running)` and since when), the **Main PID**, and the last few log lines. `is-enabled` prints `enabled`. `--no-pager` prints everything at once instead of opening a scrollable viewer.

2. Optional: run `brew-ticker` as a service for your own user, without writing any files, using `systemd-run`:

```bash
systemd-run --user --unit=c01lab09-ticker "$HOME/c01-lab09/apps/brew-ticker" --minutes 10
systemctl --user status c01lab09-ticker --no-pager
journalctl --user -u c01lab09-ticker --no-pager | tail -n 3
systemctl --user stop c01lab09-ticker
```

```text
Running as unit: c01lab09-ticker.service
● c01lab09-ticker.service - /home/sam/c01-lab09/apps/brew-ticker --minutes 10
     Loaded: loaded (/run/user/1000/systemd/transient/c01lab09-ticker.service; transient)
     Active: active (running) since ...; 4s ago
   Main PID: 4107 (python3)
...
... brew-ticker pid=4107: tick 2, 2 orders waiting
```

**Why:** the service manager started the program with no terminal and no window, captured its output into the journal, and stopped it with SIGTERM when asked. The first line may also show an invocation ID, and the exact layout depends on the systemd version. If `systemd-run` reports that it failed to connect to the bus, you are not in a desktop session (for example, you logged in over SSH); skip this optional step.

3. Optional, on a Windows host: open **Services** (press Win+R, type `services.msc`) and find **Print Spooler**: its Status (Running) and Startup Type (Automatic) are the Windows versions of "active" and "enabled". In PowerShell, `Get-Service -Name Spooler` shows the same.

### Part C: the broken start

1. Run the shop's start-up script:

```bash
cd ~/c01-lab09
./start-shop.sh
```

You will see four apps start and fail, each with an error message, followed by `--- <app> exited with code N` and finally `=== 0 of 4 apps started`.

2. For **each** app, in order, use the lesson's diagnosis routine (section 9):
   - Read the error from the **bottom** up, and note the exit code.
   - Decide what kind of failure it is: interpreter not found, missing dependency, permission, or file not found.
   - Investigate with one command at a time. Useful ones: `head -n 1 apps/<app>`, `ls -l apps/`, `command -v python3`, `find ~/c01-lab09 -name '<name>*'`, `cat start-shop.sh`, `ls apps/data`.
   - Make the **smallest** fix that addresses the cause (edit with `nano`; save with **Ctrl+O**, **Enter**, exit with **Ctrl+X**).
   - Run `./start-shop.sh` again and confirm that app now prints its `OK` line.
3. In `fixes.txt`, write one sentence after each app name: what caused the failure and what you changed.

Rules: do not delete or rewrite an app, do not run apps with `sudo`, and do not change `data/prices.csv` or the library's contents. Each fix is one small change.

<details><summary>Stuck for more than 15 minutes on one app? Open for a nudge (not the answer).</summary>

- **menu-board**: the error names a file that does not exist. Which file is it, and which line of `menu-board` mentions it? Where is Python really (`command -v python3`)?
- **stock-report**: the last line names a module. Find a file with that name in the lab folder, then read the comment at the top of `stock-report` to see where it should be.
- **open-shop**: compare its permissions in `ls -l apps/` with the apps that do start.
- **price-list**: the error names a *relative* path. The start-up line `--- starting price-list (working directory: ...)` tells you where that path is looked up from. Where is `data/prices.csv` really?
</details>

## Validation

```bash
bash check.sh        # from the lab folder (it reads ~/c01-lab09)
```

```text
PASS menu-board starts and prints its success message
PASS stock-report starts and prints its success message
PASS open-shop starts and prints its success message
PASS price-list starts and prints its success message
PASS apps/open-shop has execute permission
PASS menu-board's shebang names an interpreter that exists (/usr/bin/python3)
PASS fixes.txt explains the menu-board fix
PASS fixes.txt explains the stock-report fix
PASS fixes.txt explains the open-shop fix
PASS fixes.txt explains the price-list fix
----
All checks passed.
```

`check.sh` runs `start-shop.sh` itself and looks for each app's success message, checks that two of the fixes are the proper kind (an execute permission rather than a workaround, and a shebang that names a real interpreter), and checks that `fixes.txt` has a sentence for each app. If you run it straight after setup, every app line says `FAIL`: that is the broken start. Your sentences are judged by you against the lesson: each must name the cause, not only the change.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `bash: ./start-shop.sh: Permission denied` | You are not in `~/c01-lab09`, or you changed its permissions | `cd ~/c01-lab09`; if needed `chmod u+x start-shop.sh` (or run `bash start-shop.sh`) |
| An app still fails after your fix | You fixed a copy in another folder, or did not save the file | Check with `head -n 1 apps/<app>` or `ls -l apps/`; save in nano with Ctrl+O |
| `check.sh` says a fix is missing although the app now starts | You used a workaround (for example running the app with `python3 apps/...` in `start-shop.sh`) | Undo the workaround and fix the cause in the app's own file or setting |
| `sed: -e expression ... unterminated` | A typo in a `sed` command | Use `nano` instead; editing by hand is fine |
| You want to start again | Something got too messy | `bash setup.sh` resets everything to the broken start (your changes are lost) |
| `systemd-run: Failed to connect to bus` | Not a desktop session | Skip the optional Part B service step |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
cleanup: lab programs stopped and /home/sam/c01-lab09 removed
PASS /home/sam/c01-lab09 has been removed
PASS no lab programs are running
----
All checks passed.
```

`cleanup.sh` also stops the optional `c01lab09-ticker` user service if it is still running. Transient services leave no files behind.

## Stretch goals

- Make `price-list` work from **any** working directory by changing how it finds its data file (hint: the way `stock-report` builds the path to `lib/`). Why is that a better fix for a service?
- Run `env -i PATH=/nowhere python3 --version` and read the error. `env -i` starts the program with an empty environment plus only the variables you list. What does this tell you about why a program can work in your terminal but fail as a service?
- Write a four-line incident note for the shop manager (what happened, impact, cause, fix) in plain language.
