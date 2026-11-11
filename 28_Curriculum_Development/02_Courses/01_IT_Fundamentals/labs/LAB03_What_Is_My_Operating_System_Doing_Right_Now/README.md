# C01-LAB03 What is my operating system doing right now?

> Lesson: [C01-L03 Operating systems - the software in charge](../../lessons/L03_Operating_Systems_The_Software_In_Charge.md) · Tier: `local` · Cost: free · About 30 minutes · Status: draft

## Objective

Write a one-page profile of the operating system on your own computer: its name, version, build and kernel, the drivers it uses for your network and storage hardware, how many processes and users are active right now, when it was last updated, and whether its version is still supported. You will keep this profile in your lab notebook; C01-L17 asks you to think about a whole estate of machines in the same way.

## Environment and cost

Your own Windows 11, macOS or Linux computer. Nothing to install, nothing to buy, and no administrator rights needed. Every step only reads information; nothing in this lab changes your system.

## Prerequisites

Lesson C01-L03 sections 4.1-4.10 and the commands in section 7 for your OS. You need to be able to open a terminal (PowerShell on Windows, Terminal on macOS or Linux) and paste a command into it.

## Tools and versions

| Need | Windows 11 | macOS | Linux (Ubuntu 24.04 or similar) |
|---|---|---|---|
| Name, version, build | `winver`, Settings → System → About | Apple menu → About This Mac | `cat /etc/os-release`, `uname -r` |
| Drivers | Device Manager (right-click Start) | System Information → Software → Extensions | `/sys` (commands in Step 3), `lspci -k` |
| Processes and users | Task Manager (Ctrl+Shift+Esc) | Activity Monitor | `ps`, `who` |
| Update history | Settings → Windows Update → Update history | System Information → Software → Installations | `/var/log/apt/history.log` |
| Support dates | Microsoft's Windows 11 release information page | Software Update | ubuntu.com/about/release-cycle |

Written against Windows 11 25H2, macOS 26 and Ubuntu 24.04 LTS. The Linux scripts need only `bash`, `ps`, `who`, `uname`, `awk`, `sed` and `readlink`, all present on a standard Ubuntu install.

## What you will build

A profile with eleven facts, one per line, in a file called `os-profile.txt`:

```text
os_name:          the product name             (Windows 11 Pro / macOS / Ubuntu)
os_version:       version and build            (25H2 build 26200.9711 / 26.1 / 24.04.3 LTS)
kernel_release:   the kernel's own version     (10.0.26200 / Darwin 25.1.0 / 6.8.0-87-generic)
architecture:     CPU architecture             (x86_64, AMD64 or arm64)
process_count:    processes running now
users_logged_in:  signed-in users now
network_driver:   driver of your main network adapter
storage_driver:   driver of the disk your OS lives on, or of its controller
last_update:      date of the most recent update (YYYY-MM-DD)
support_end:      when this version stops getting security updates (YYYY-MM)
supported:        yes or no, today
```

Windows and macOS learners can write it in any text editor (a copy of the template is in [`files/os-profile-template.txt`](files/os-profile-template.txt)). Linux learners create it with `setup.sh` so that `check.sh` can compare it with the running system.

## Steps

### Step 1: create the profile file

**Windows and macOS:** create a folder called `c01-lab03` in your Documents folder and a plain-text file `os-profile.txt` in it, with the eleven keys from the template, each followed by a colon.

**Linux:** from this lab's folder, run:

```bash
# Linux host
bash setup.sh
```

```text
Lab folder ready: /home/learner/c01-lab03
Fill in /home/learner/c01-lab03/os-profile.txt (see README.md), then run check.sh.
```

**Why:** writing facts as `key: value` lines makes them easy to compare later, by you or by a script. Inventory tools in real organisations store exactly this kind of record for every machine.

### Step 2: name, version, build, kernel and architecture

**Windows 11:** press Win+R, type `winver` and press Enter. Record the edition, the **Version** (for example 25H2) and the **OS Build** (for example 26200.9711). For the kernel and architecture, run in PowerShell:

```powershell
# Windows 11, PowerShell
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
```

`Version` (such as `10.0.26200`) is the kernel version; `OSArchitecture` is `64-bit`. For `architecture`, write `$env:PROCESSOR_ARCHITECTURE` (`AMD64` on Intel or AMD, `ARM64` on Arm laptops).

**macOS:** Apple menu → **About This Mac** gives the version; click the version number to see the build. In Terminal, `uname -r` gives the Darwin kernel version and `uname -m` the architecture (`arm64` on Apple Silicon, `x86_64` on Intel).

**Linux:**

```bash
# Linux host
grep -E '^(NAME|VERSION)=' /etc/os-release
uname -r
uname -m
```

```text
NAME="Ubuntu"
VERSION="24.04.3 LTS (Noble Numbat)"
6.8.0-87-generic
x86_64
```

(Example output; yours will differ.) Copy `NAME` into `os_name`, `VERSION` into `os_version`, and the two `uname` lines into `kernel_release` and `architecture` exactly as printed.

**Why:** the product name, the version and the kernel version are three different numbers. Lesson section 4.9 explains why Windows 11 still reports kernel 10.0 and macOS 26 runs Darwin 25.

### Step 3: the drivers for your network and storage devices

**Windows 11:** open **Device Manager** (right-click Start). Expand **Network adapters**, double-click the adapter you use (Wi-Fi or Ethernet), open the **Driver** tab and click **Driver Details**: record the main `.sys` file (for example `Netwtw14.sys`). Do the same under **Storage controllers** for the controller of your system disk (for example `stornvme.sys` for an NVMe SSD). Section 7.1 of the lesson shows PowerShell commands that list the same.

**macOS:** Apple ships the drivers for its own hardware inside macOS, so most Macs show few third-party entries. Open **System Information** (hold Option, Apple menu → System Information). Under **Hardware → Network** note the interface type (for example Wi-Fi), and under **Hardware → NVMExpress** or **Storage** the disk's controller. Write `built-in (Apple)` with the device type, for example `network_driver: built-in (Apple) Wi-Fi`.

**Linux:** list each network interface that is backed by real (or virtual) hardware, and the driver the kernel is using for it:

```bash
# Linux host: network drivers
for n in /sys/class/net/*; do
  [ -e "$n/device/driver" ] && echo "$(basename "$n"): $(basename "$(readlink -f "$n/device/driver")")"
done
```

```text
enp0s31f6: e1000e
wlp0s20f3: iwlwifi
```

Then find the disk your system is on, and its driver:

```bash
# Linux host: storage driver
lsblk -d -o NAME,TRAN,MODEL
lspci -k | grep -A 3 -iE 'non-volatile|sata|raid|scsi'
```

```text
NAME    TRAN   MODEL
nvme0n1 nvme   Example NVMe SSD 512GB
02:00.0 Non-Volatile memory controller: ...
        Subsystem: ...
        Kernel driver in use: nvme
        Kernel modules: nvme
```

Record the driver of your main network interface in `network_driver` (here `iwlwifi` or `e1000e`) and the value after **Kernel driver in use** for your disk's controller in `storage_driver` (here `nvme`; a SATA disk usually shows `ahci`). If you have no physical network device (for example inside some containers), write `none`.

**Why:** a driver is the piece of the kernel that operates one kind of hardware (section 4.4). When a device "is not recognised", the first question is whether a driver is loaded for it.

### Step 4: processes and users right now

**Windows 11:** open Task Manager (Ctrl+Shift+Esc). The **Performance → CPU** page shows the number of **Processes**. The **Users** page lists signed-in users. Or in PowerShell:

```powershell
# Windows 11, PowerShell
(Get-Process).Count
```

**macOS:** in Activity Monitor choose **View → All Processes** and read the process count at the bottom of the CPU tab; or run `ps -A | wc -l` in Terminal. `who` lists signed-in users.

**Linux:**

```bash
# Linux host
ps -e --no-headers | wc -l
who
```

```text
312
learner  seat0        2026-11-12 08:55 (login screen)
learner  tty2         2026-11-12 08:55 (tty2)
```

`ps -e` lists every process; `--no-headers` drops the title line so `wc -l` counts only processes. `who` shows one line per session, so one person can appear twice; `users_logged_in` is the number of **different** names (here 1).

**Why:** a few hundred processes on an idle desktop is normal (section 4.5). The count changes from second to second, so the checker accepts a margin.

### Step 5: the most recent update

**Windows 11:** Settings → Windows Update → **Update history**. Record the date of the newest quality or security update.

**macOS:** System Information → **Software → Installations**; sort by **Install Date**.

**Linux (Ubuntu):**

```bash
# Linux host (Ubuntu/Debian)
grep '^Start-Date' /var/log/apt/history.log | tail -n 1
```

```text
Start-Date: 2026-11-10  09:12:44
```

Record the date part in `last_update` (here `2026-11-10`). If the file is missing or empty (no updates since the log was last rotated), write `none`.

### Step 6: is this version still supported?

Look up your version on its maker's lifecycle page and record the end of security updates as `YYYY-MM`:

| Your OS | Where to look | Examples (checked 2026-11-12) |
|---|---|---|
| Windows 11 | Microsoft's "Windows 11 release information" page, row for your version and edition | 25H2 Home/Pro: 2027-10. 24H2 Home/Pro: ended 2026-10 |
| Windows 10 | Lesson section 4.10 | Ended 2025-10 (unless enrolled in Extended Security Updates) |
| Ubuntu | ubuntu.com/about/release-cycle, "Standard security maintenance" | 24.04 LTS: 2029-05. 22.04 LTS: 2027-05 |
| macOS | Apple publishes no end date | Write `none published` and note whether Software Update still offers updates |

Then write `supported: yes` if the end date is this month or later, otherwise `no`.

**Why:** "works fine" and "supported" are different things (section 4.10). An inventory with support dates is how teams plan upgrades before an end date rather than after it.

### Step 7: check your work

**All learners:** compare your profile with the validation list below, and add one sentence to your lab notebook saying what you would do if `supported` were `no`.

**Linux learners** can also run the checker, which compares `os-profile.txt` with what the machine reports:

```bash
# Linux host
bash check.sh
```

Expected end of the output when everything is correct (your values will differ):

```text
PASS network_driver e1000e is a driver in use for the network device
PASS storage_driver nvme is a driver in use for the root disk device
PASS last_update matches the latest apt history entry (2026-11-10)
PASS support_end 2029-05 matches the Ubuntu release cycle for 24.04
PASS supported: yes is consistent with support_end 2029-05
All checks passed.
```

Each `FAIL` line says what is wrong, for example `FAIL kernel_release '6.8' but uname -r says '6.8.0-87-generic'`. For the storage driver, the checker accepts the driver of the disk itself (`sd`, `nvme`, `virtio_blk`) or of any controller above it (`ahci`, `nvme`). The script exits with status 1 if anything fails and 0 if all pass.

## Validation

Your lab is complete when:

- [ ] `os-profile.txt` has a value for all eleven keys.
- [ ] `os_version` and `kernel_release` are different values, and you can say which tool gave each.
- [ ] `network_driver` and `storage_driver` name real drivers (or `built-in (Apple)` with the device type on a Mac).
- [ ] `support_end` comes from the maker's lifecycle page (or says `none published` for macOS) and `supported` agrees with today's date.
- [ ] Your notebook says what you would do if the OS were unsupported.
- [ ] (Linux) `bash check.sh` ends with `All checks passed.`

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A tool or script calls Windows 11 "Windows 10" | The registry `ProductName` and kernel version kept Windows 10 values | Use `winver` or `Caption`; build 22000 or higher is Windows 11 |
| Device Manager shows no driver details | You opened the category, not the device | Double-click the device itself, then the **Driver** tab |
| `quser` is not recognised | It is missing on Windows Home | Use Task Manager → **Users** |
| `lspci: command not found` | `pciutils` not installed (some minimal systems) | Use the `/sys` loop from Step 3, or `sudo apt install pciutils` |
| `/var/log/apt/history.log` is empty | The log was rotated; older entries are in `history.log.1.gz` | Run `zgrep '^Start-Date' /var/log/apt/history.log.1.gz \| tail -n 1`, or write `none` |
| `check.sh` fails `process_count` | Many programs opened or closed since you counted | Count again and update the file |
| `check.sh` fails `support_end` | Wrong format or a different date | Use `YYYY-MM`, the end of *standard* security maintenance |
| `check.sh: Permission denied` | Script not marked executable | Run it with `bash check.sh` |

## Cleanup

Nothing on your system was changed. Copy `os-profile.txt` into your lab notebook. Linux learners can then remove the lab folder with `bash cleanup.sh` (check with `bash check.sh --cleaned`); Windows and macOS learners can delete the `c01-lab03` folder.

## Stretch goals

- Write a second profile for a machine you do not own (a family member's laptop, or your course VM once you have built it in C01-L05) and compare the two.
- On Windows, run `Get-HotFix` and on Ubuntu `zgrep -h '^Start-Date' /var/log/apt/history.log*`. How often were updates installed over the last two months?
- Find which kernel module your Wi-Fi uses (`lsmod | grep` its driver name on Linux, or the `.sys` file on Windows) and look up who maintains it.
