---
id: C01-L03
course: C01
module: C01-M1
title: Operating systems - the software in charge
level: foundation
type: mixed
estimated_minutes: 90
prerequisites: [C01-L02]
environment: local
cost: "Free"
tools: ["Windows 11: Settings, winver, Task Manager, Device Manager, System Information (msinfo32), PowerShell 5.1 or later", "macOS: About This Mac, System Information, Activity Monitor, Terminal", "Linux desktop: cat, uname, lsmod, lspci, ps, who (installed by default on Ubuntu 24.04)", "Python 3 (optional, section 7.4)"]
diagrams: [C01-D03]
labs: [C01-LAB03]
browser: {runtime: linux, mode: practice}
deprecations: [DEP-40c]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Operating systems - the software in charge

## 1. Lesson introduction

Open Task Manager on a laptop doing nothing in particular and count the processes. The laptop used to write this lesson showed 374 of them, sharing 12 hardware threads, one memory, one disk and one Wi-Fi card. None of those programs crashes into the others, none can read your password out of another program's memory, and every one of them can save files without knowing whether the disk is NVMe or SATA. Something is in charge. That something is the **operating system (OS)**.

As an engineer you will spend most of your working life one layer above the hardware: logged in to Linux servers, reading Windows event logs, building container images that share a kernel, patching fleets before a vulnerability is exploited. Every one of those tasks assumes you know what the operating system does and where its boundaries are:

- "The app says *permission denied*." Who denied it, and on what grounds? (Section 4.6.)
- "The new network card isn't detected." Is the hardware broken, or is a driver missing? (Section 4.4.)
- "This server still runs an OS that went out of support last year." Why is that an emergency rather than a detail? (Section 4.9.)

**The problem this lesson solves:** without a model of the OS, these are mysteries. With it, you know which layer to look at. You will finish by writing a one-page profile of your own computer's operating system, including whether it is still supported.

## 2. Prerequisites

- You know what the CPU, RAM, storage and I/O devices do, and that RAM is fast but volatile while storage is slow but persistent ([C01-L02](L02_Inside_The_Machine_CPU_Memory_Storage_And_IO.md)).
- You know that programs are instructions stored as numbers and must be loaded into memory to run (C01-L01).

**Self-check:**
1. Your laptop has 12 logical processors but 374 processes. How can they all be "running"?
2. Two programs both want to write to the same disk at the same moment. Who decides the order?
3. What happens between pressing the power button and seeing the login screen? Write down your guess now and compare it with section 4.8.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the jobs of an operating system: running programs, managing memory, storing files, talking to devices and enforcing security.
2. **Distinguish** kernel space from user space, and **describe** what a system call and a device driver do.
3. **Compare** Windows, macOS and Linux by kernel, typical use and where each runs in industry.
4. **Describe** at a high level what happens between pressing the power button and seeing the login screen.
5. **Find** your own OS's name, version, build, drivers, running processes and support end date, and **explain** why end-of-life matters.

## 4. Conceptual explanation

### 4.1 What an operating system is for

An **operating system** is the software that manages a computer's hardware and provides services to every other program. Without one, each application would need its own code to drive every model of disk, network card and screen, and nothing would stop one program from overwriting another's memory.

An OS has five main jobs:

| Job | What it means | Everyday sign of it |
|---|---|---|
| **Run programs** | Load programs into memory, share the CPUs between them, start and stop them | 374 processes on 12 hardware threads |
| **Manage memory** | Give each program its own memory, keep programs out of each other's memory, move unused data out to storage when RAM runs short | A crashing browser tab does not crash your editor |
| **Store files** | Organise the disk's blocks into files and folders with names, sizes and dates | "Save as" works the same on any disk |
| **Talk to devices** | Drive the hardware through device drivers, and offer programs one simple way to use it | Any program can print, without knowing the printer model |
| **Enforce security** | Decide which user may do what, and keep users and programs apart | "Permission denied", "Do you want to allow this app to make changes?" |

Two ideas run through all five. **Abstraction**: the OS hides messy hardware details behind simple ideas such as "a file" or "a network connection". **Arbitration**: the OS decides who gets a shared resource and when, so that programs can share one machine safely.

An OS is more than its core, though. A typical installation includes the **kernel** (the core, which we focus on), **system services** that run in the background (updates, printing, networking), **system libraries** that programs call, **utilities** (file manager, Task Manager, terminal), and a **user interface**: a graphical desktop, a command-line shell, or both. Servers often run without a graphical desktop at all.

### 4.2 Kernel space and user space

The **kernel** is the part of the OS that has complete control of the hardware. Everything else, including every application you install and much of the OS itself, runs as an ordinary program with limited power. The CPU enforces this split in hardware:

- **Kernel mode** (privileged mode): the CPU allows any instruction, including the ones that talk to devices, change memory mappings or switch between programs. Only kernel code runs in this mode. The memory the kernel uses is called **kernel space**.
- **User mode** (unprivileged mode): the CPU refuses privileged instructions. Applications, services and libraries run here, each inside its own protected memory area. Together these make up **user space**.

If a user-mode program tries a privileged instruction or touches memory that is not its own, the CPU stops it and hands control to the kernel, which usually ends the program (on Linux you will see "Segmentation fault"; on Windows, "the application has stopped working"). The rest of the system carries on. That is the whole point: a bug in one application cannot take down the machine. A bug in the kernel, on the other hand, can, which is why a kernel crash produces a whole-machine failure such as a Windows stop error ("blue screen") or a Linux kernel panic.

> **Analogy, then the accurate version.** Think of a bank. Customers (applications) cannot walk into the vault; they fill in a form at the counter and a cashier (the kernel) fetches the money, checking their identity first. The accurate version: the "counter" is a special CPU instruction that switches from user mode to kernel mode and jumps to a fixed entry point in the kernel, so a program can never choose to run arbitrary kernel code.

### 4.3 System calls: the only door into the kernel

A **system call** (syscall) is a request from a user-space program to the kernel to do something the program is not allowed to do itself: open a file, read from it, send data over the network, start another program, ask for more memory, find the time.

What happens when a Python program runs `open("notes.txt").read()` on Linux:

1. Python's code calls a function in the **C library** (a system library every Linux program uses).
2. The library places the request number for "open" and its arguments in CPU registers and executes the special system-call instruction.
3. The CPU switches to kernel mode and jumps to the kernel's system-call handler.
4. The kernel checks the request: does the file exist, and is this user allowed to read it?
5. If yes, the kernel's filesystem code finds the file's blocks and, through the storage driver, gets them from the disk (or from its in-memory cache, C01-L02).
6. The kernel copies the data into the program's memory, switches the CPU back to user mode and returns a result: the data, or an error code such as "permission denied".

Each operating system has its own set of system calls (Linux has a few hundred). Programs rarely make them directly; they call libraries, which make them on their behalf. Windows programs, for instance, call the documented **Windows API** in system DLLs, which in turn call the kernel. This layering is why a program built for Windows does not run on Linux even on the same CPU: the instructions match, but the system calls and libraries do not.

### 4.4 Device drivers

A **device driver** is a piece of software, usually running inside the kernel, that knows how to operate one kind of hardware controller: an Intel Wi-Fi card, an NVMe SSD, a USB printer. The kernel offers the rest of the system a standard interface ("send this packet", "read these blocks"), and each driver translates those standard requests into the specific commands its hardware understands.

Drivers explain several everyday experiences:

- **"Device not recognised"** usually means no driver for that hardware is installed, not that the hardware is broken.
- **Windows Device Manager** shows each device and its driver; a yellow warning icon marks a device without a working driver. On Linux, `lsmod` lists loaded kernel modules (many of them drivers) and `lspci -k` shows which driver each PCIe device uses.
- **Crashes after a driver update.** Because most drivers run in kernel mode, a faulty driver can crash the whole machine. Operating systems therefore require drivers to be signed (Windows) or come from the kernel's own source tree or trusted vendors (Linux), and many newer drivers run partly in user space.
- **Linux drivers mostly ship with the kernel.** Windows commonly gets drivers from Windows Update or the hardware maker. Apple controls both hardware and macOS, so Macs ship with their drivers built in.

### 4.5 Running many programs: processes, scheduling and multitasking

A **process** is a running instance of a program: its instructions loaded into memory, its data, its open files and the user it runs as. Open two browser windows and you may get several processes from one program. (C01-L08 explores processes and threads in detail.)

There are far more processes than hardware threads, so the kernel's **scheduler** shares the CPUs out. It gives each runnable process a short turn, called a **time slice** (typically a few milliseconds), then saves that process's registers, loads another's, and lets it run: a **context switch**. Switches happen thousands of times a second, so every program appears to run continuously. This is **preemptive multitasking**: the kernel, not the program, decides when a turn ends, so one program stuck in an endless loop cannot freeze the rest. Most processes are not even asking for the CPU most of the time; they are waiting for a key press, a network packet or a disk read, and the scheduler simply skips them until their data arrives.

### 4.6 Virtual memory and paging, in outline

If every process saw the real RAM directly, any of them could read the others' secrets, and they would have to agree who uses which addresses. Instead, the OS gives each process its own **virtual address space**: a private, pretend range of memory addresses that starts at the same place for every process.

- The kernel keeps a table for each process, the **page table**, that maps the process's virtual addresses onto real RAM in fixed-size chunks called **pages** (commonly 4 KiB).
- A part of the CPU called the **memory management unit (MMU)** translates every memory access through that table, in hardware, on every instruction.
- A process simply has no mapping for another process's memory, so it cannot reach it. This is the main security boundary between programs.

**Paging.** When RAM runs short, the kernel can copy pages that have not been used recently out to a special area of storage (a **swap file** or **page file**) and mark them as "not in RAM". If the process later touches one, the CPU raises a **page fault**, the kernel reads the page back from storage (perhaps evicting another), and the program continues, slower but unaware. You saw in C01-L02 why heavy paging makes a machine crawl: every such access drops from RAM speed to storage speed. Linux memory management is covered in C02-L16.

### 4.7 Users, permissions and security boundaries, in outline

The kernel is also the computer's security guard. Three ideas:

- **User accounts.** Every process runs **as** a user. When you log in, your programs run with your identity; background services often run as dedicated system accounts with fewer rights.
- **Permissions.** Files, devices and other resources record who may read, change or run them. On every system call that touches a resource (section 4.3, step 4), the kernel compares the process's user and groups with the resource's permissions, and refuses with "permission denied" or "access is denied" if they do not match.
- **The administrator.** Each OS has an all-powerful identity: **root** on Linux and macOS, **Administrator** (and members of the Administrators group) on Windows. Everyday accounts should not use it routinely. Windows asks for confirmation through **User Account Control (UAC)**; Linux and macOS use `sudo` to run a single command with administrator rights.

The boundaries the kernel enforces, from process to process and user to user, are what make it safe for many people and services to share one server. C02 teaches Linux permissions in detail; C03 does the same for Windows.

### 4.8 Boot: from power button to login screen

Pressing the power button starts a relay race in which each runner loads the next:

1. **Firmware.** The motherboard's built-in firmware runs first, from a chip on the board. On current PCs and servers this is **UEFI** (older machines used BIOS). It checks the hardware is present and working (the **power-on self-test**), then reads its settings to decide which disk to start from.
2. **Boot loader.** The firmware loads a small program from a dedicated partition on that disk (the EFI system partition). This **boot loader** knows how to find and start the OS: **GRUB** on most Linux systems, **Windows Boot Manager** on Windows. With **Secure Boot** switched on, the firmware only runs boot loaders signed with a trusted key, which blocks a whole class of malware.
3. **Kernel.** The boot loader loads the kernel into memory (Linux also loads a small temporary filesystem, the **initramfs**, holding the drivers needed to reach the real disk) and jumps to it. The kernel sets up memory management and the scheduler, starts its drivers, finds the hardware and mounts the main filesystem.
4. **First process.** The kernel starts the first user-space process, which starts everything else. On Ubuntu this is **systemd** (process number 1); on macOS it is **launchd**; on Windows the kernel starts the Session Manager, which goes on to start the services and logon processes.
5. **Services and login.** System services start (networking, logging, updates), then a login program: the GNOME Display Manager on Ubuntu Desktop, the Windows sign-in screen, or macOS's login window. When you sign in, your desktop and applications start as processes running as your user.

On Apple Silicon Macs the early steps are Apple's own design rather than UEFI, but the relay is the same. Most boot failures can be placed at one step: no firmware screen at all suggests hardware or power; "no bootable device" suggests the boot loader or disk; a kernel error suggests drivers or the kernel; a system that boots but cannot log in suggests services or accounts. C02-L23 takes Linux boot apart in detail.

### 4.9 Operating system families

| | Windows | macOS | Linux | Android |
|---|---|---|---|---|
| **Kernel** | Windows NT kernel (a hybrid design: core kernel plus many drivers and subsystems in kernel mode) | **XNU**, combining the Mach microkernel with parts of BSD Unix; the open-source core is called **Darwin** | The **Linux kernel**: monolithic, with drivers loadable as **modules** | The Linux kernel with Google's own user space and app framework |
| **Who makes it** | Microsoft | Apple | Thousands of contributors; packaged by **distributions** | Google and phone makers |
| **Licence and cost** | Commercial licence | Comes with Apple hardware | Open source (GPL); free | Open-source core; most phones ship Google's apps |
| **Typical use** | Office desktops and laptops; Windows Server for Active Directory and Windows-based business applications | Developer and creative laptops | The large majority of servers, cloud machines, containers and embedded devices; developer desktops | Phones, tablets, some TVs and cars |
| **In this programme** | C03 (Windows Server), C07 (PowerShell) | Used as a host for labs | C02 and almost every later course | Out of scope |

**Linux distributions.** The Linux kernel alone is not a usable system. A **distribution** ("distro") packages the kernel with the GNU tools, a package manager, system services and installers, and supports them for a set period. Families you will meet: **Debian/Ubuntu** (`apt` packages; Ubuntu 24.04 LTS is this programme's main server and VM OS), **Red Hat Enterprise Linux** and its compatible rebuilds **Rocky Linux** and **AlmaLinux** (`dnf` packages; C02 builds a Rocky Linux 9 VM), and **SUSE**. Underneath they share the same kernel, so most skills transfer.

**Why servers mostly run Linux.** No licence fee per server, which matters at thousands of machines; open source, so anyone can inspect, fix and adapt it; designed to run without a screen and to be controlled entirely through the command line and scripts, which is exactly what automation needs; small installs that use few resources; and the features containers are built on (C12) are Linux kernel features. Every major cloud offers Linux first, and every one of the world's 500 fastest supercomputers has run Linux since November 2017.

**Where Windows Server fits.** Organisations run Windows Server where they depend on Microsoft technologies: Active Directory domain controllers (C01-L17), file and print servers for Windows desktops, applications built on the older .NET Framework or IIS, Remote Desktop Services, and many commercial business applications. C03 teaches it.

**Version numbers can mislead.** Windows 11 still reports its kernel version as 10.0 (you will see `10.0.26200` in section 7); macOS 26 runs Darwin 25. Always read the product name *and* the build number.

### 4.10 Support lifecycles and why end-of-life matters

Every OS version has a **support lifecycle**: a period during which its maker ships **security updates** and fixes. After **end of support** (also called end of life, EOL), newly discovered vulnerabilities are never fixed. Attackers know this, and unsupported systems are a common way into organisations. Auditors, insurers and payment-card rules usually require supported software, and vendors stop testing new applications and drivers on old versions.

| OS | How support works | Examples (checked 2026-11-12) |
|---|---|---|
| **Windows 11** | Each yearly feature update ("version") is supported for 24 months on Home and Pro (36 on Enterprise and Education). Staying on an old version ends your updates even though "Windows 11" itself is supported | Home/Pro version 24H2: support ended 13 October 2026. Version 25H2: until 12 October 2027. Version 26H2: until 9 October 2028 |
| **Windows 10** | Ended | Support ended **14 October 2025**. Microsoft offers paid Extended Security Updates for a limited time, mainly to organisations |
| **Ubuntu LTS** | Long Term Support releases every two years; 5 years of standard security maintenance, extendable with Ubuntu Pro | 24.04 LTS: standard support until May 2029 (Ubuntu Pro to May 2034). 22.04 LTS: until May 2027 |
| **macOS** | Apple does not publish end dates. In practice the current version gets all fixes and older versions receive security updates for a limited time | Check that your Mac still receives updates in Software Update |

> **What changed (DEP-40c): Windows 10 reached end of support on 14 October 2025.** Many tutorials, screenshots and school or office PCs still use it. If your own computer runs Windows 10, it no longer receives regular security updates: upgrade to Windows 11 if the hardware supports it, and do not use it as the host for this course's VM without understanding that risk. Instructions in this programme assume Windows 11.

In engineering teams, the lifecycle drives real work: inventories record each server's OS version and support end date, and upgrades are planned months ahead, because moving a production server to a new OS release is a change with risk (C01-L17).

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Operating system | Software that manages the hardware and provides services to programs | The desktop (just its user interface) |
| Kernel | The privileged core of the OS with full hardware control | The whole OS |
| Kernel mode / user mode | CPU states allowing all instructions / only safe ones | Administrator / normal user (a permission idea, not a CPU mode) |
| System call | A program's request for the kernel to do something on its behalf | An ordinary function call within a program |
| Device driver | Code, usually in the kernel, that operates one kind of hardware | The device itself |
| Process | A running instance of a program | The program file on disk |
| Scheduler / context switch | Kernel part that shares CPUs / swapping one process's state for another's | Task Scheduler on Windows (runs jobs at set times) |
| Virtual memory / page | Each process's private address space / its fixed-size chunks (often 4 KiB) | "Virtual memory" as a Windows label for the page file |
| Paging (swapping) | Moving pages between RAM and storage | Pagination of a document |
| Root / Administrator | The all-powerful account | The kernel (accounts are still checked by it) |
| Boot loader | Small program that loads the OS kernel | Firmware (UEFI/BIOS), which runs first |
| Distribution | A packaged Linux system: kernel plus tools, package manager and support | The Linux kernel alone |
| End of support (EOL) | No more security updates from the maker | The software stopping working (it keeps running, unprotected) |

## 5. Architecture and working principles

```mermaid
%% C01-D03 Hardware, kernel, user space and applications
flowchart TB
    subgraph US["User space: unprivileged, one protected area per process"]
      APPS["Applications<br/>browser, editor, brewbase-mini"]
      SVC["System services<br/>login manager, updater, SSH server"]
      LIB["System libraries<br/>C library, Windows API DLLs"]
      APPS --> LIB
      SVC --> LIB
    end
    SYSCALL{{"System call interface<br/>the only door into the kernel"}}
    subgraph KS["Kernel space: privileged, full access to the hardware"]
      SCHED["Process scheduler"]
      MEMM["Memory manager<br/>virtual memory, paging"]
      FS["Filesystems"]
      NETS["Network stack"]
      SEC["Security checks<br/>users, permissions"]
      DRV["Device drivers"]
    end
    subgraph HW["Hardware"]
      CPU["CPU"]
      RAM["RAM"]
      DISK["Storage"]
      NIC["Network card"]
    end
    LIB --> SYSCALL
    SYSCALL --> SEC
    SEC --> SCHED
    SEC --> MEMM
    SEC --> FS
    SEC --> NETS
    FS --> DRV
    NETS --> DRV
    SCHED --> CPU
    MEMM --> RAM
    DRV --> DISK
    DRV --> NIC
```

*Figure C01-D03: hardware, kernel, user space and applications. User-space programs reach the hardware only by asking the kernel through system calls.*

1. **Applications and services** run in user space, each in its own protected memory. They never touch hardware directly.
2. To do anything outside their own memory (open a file, send a packet, start a program), they call **system libraries**, which make **system calls**.
3. The system call switches the CPU into kernel mode. The kernel's **security checks** decide whether this user may do this.
4. The relevant kernel part does the work: the **scheduler** decides which process runs on which CPU; the **memory manager** maps and pages memory; **filesystems** turn files into disk blocks; the **network stack** turns data into packets.
5. **Device drivers** translate those requests into commands for the specific **hardware**.
6. The result travels back up, and the CPU returns to user mode.

*Alt text: A layered diagram. Applications and system services in user space sit on top; they reach the kernel only through the system call interface. The kernel contains the process scheduler, memory manager, filesystems, network stack, security checks and device drivers, and it is the only layer that talks directly to the hardware: CPU, RAM, storage and network cards.*

**Working principles you will use again:**

- **Find the layer.** "Permission denied" is a user-space request refused by the kernel's checks; "device not found" is a missing driver; a segmentation fault is one process's bug; a kernel panic or blue screen is a kernel or driver problem. Diagnosis starts by placing the symptom on this diagram (C01-L18).
- **Containers share the kernel.** A container (C01-L04, C12) is a group of user-space processes isolated from others but using the same host kernel. A virtual machine has its own kernel. Keep this diagram in mind when you meet both.
- **Same CPU, different OS, different program.** Software depends on the OS's system calls and libraries as well as the CPU's instruction set.

## 6. Real-world engineering examples

These are illustrative scenarios, not descriptions of particular companies.

**The driver update that took a fleet down.** An IT team approves a new storage driver for its laptops and pushes it to all 800 machines at once. A fault in the driver makes every laptop with one particular disk controller crash during boot. Because the driver runs in kernel mode, the crash takes the whole machine with it, and fixing each laptop needs someone at the keyboard. The team's change afterwards: roll out drivers and OS updates in rings (a pilot group of 20 machines first, then a wider group, then everyone), and stop the rollout automatically if pilot machines fail to check in.

**The forgotten server.** A security scan at a retailer finds a file server still running an operating system whose support ended three years earlier. It was "working fine", so nobody upgraded it. A known, publicly documented vulnerability in its file-sharing service has never been patched. The team isolates it on the network the same day and migrates its files to a supported server within a month. The lasting fix is an inventory that records every server's OS version and support end date, with a report of everything due to lose support in the next 12 months.

**"Permission denied" in production.** After a deployment, a web application on Linux fails to write its log file. The developer's first instinct is to run the application as root, which would make the error go away and create a serious risk: any flaw in the application would then give an attacker full control. The operations engineer instead checks which user the application's process runs as and who owns the log folder, finds the deployment created the folder as root, and changes the folder's owner. Understanding that the kernel checks *user against permissions* on every request leads straight to the right, narrow fix.

## 7. Technical demonstration

These read-only commands show what your OS knows about itself. None changes anything or needs administrator rights.

### 7.1 Windows 11 (PowerShell)

Outputs below were captured on a Windows 11 laptop while this lesson was written.

```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
```

```text
Caption                       Version    BuildNumber OSArchitecture
-------                       -------    ----------- --------------
Microsoft Windows 11 Business 10.0.26200 26200       64-bit
```

`Caption` is the product and edition (yours may say Home, Pro or Enterprise). `Version` shows the kernel's internal number, still 10.0 on Windows 11. The **feature-update version** (such as 25H2), which decides your support end date, is in the registry:

```powershell
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object ProductName, DisplayVersion, CurrentBuild, UBR
```

```text
ProductName    DisplayVersion CurrentBuild  UBR
-----------    -------------- ------------  ---
Windows 10 Pro 25H2           26200        9711
```

`DisplayVersion` 25H2 and build 26200.9711 (`UBR` is the monthly update number). Notice the trap: on Windows 11, this registry `ProductName` value still says "Windows 10". Trust `Caption` above, or run `winver`, for the product name. Settings → System → About shows the same facts graphically.

```powershell
(Get-Process).Count
```

```text
374
```

The number of processes running now; yours will differ and changes from second to second.

**Drivers for the network and storage devices:**

```powershell
Get-NetAdapter -Physical | Select-Object Name, DriverFileName, DriverVersionString, DriverProvider
Get-CimInstance Win32_PnPSignedDriver -Filter "DeviceClass='SCSIADAPTER' OR DeviceClass='HDC'" | Select-Object DeviceName, DriverProviderName, InfName
```

```text
Name     DriverFileName  DriverVersionString DriverProvider
----     --------------  ------------------- --------------
Ethernet rt68cx21x64.sys 1168.29.202.2026    Realtek
WiFi     Netwtw14.sys    23.160.0.4          Intel

DeviceName                          DriverProviderName InfName
----------                          ------------------ -------
Standard NVM Express Controller     Microsoft          stornvme.inf
Microsoft Storage Spaces Controller Microsoft          spaceport.inf
```

The Wi-Fi card uses Intel's driver `Netwtw14.sys`; the NVMe SSD uses Microsoft's built-in NVMe driver (`stornvme`). `SCSIADAPTER` and `HDC` are Windows' device classes for storage controllers. Device Manager shows the same: expand **Network adapters** or **Storage controllers**, open a device, and look at the **Driver** tab.

**Signed-in users and recent updates:**

```powershell
quser
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 3 HotFixID, Description, InstalledOn
```

```text
 USERNAME              SESSIONNAME        ID  STATE   IDLE TIME  LOGON TIME
>learner               console             2  Active    1+03:03  11-11-2026 09:12

HotFixID  Description     InstalledOn
--------  -----------     -----------
KB5132688 Security Update 11-11-2026 00:00:00
KB5132061 Security Update 11-11-2026 00:00:00
KB5127647 Security Update 10-11-2026 00:00:00
```

(The user name is replaced with `learner` here; dates follow your regional format.) `quser` lists signed-in users and is not available on Windows Home editions; use Task Manager → **Users** instead. `Get-HotFix` lists installed updates; Settings → Windows Update → **Update history** is the fuller view.

### 7.2 Linux (Ubuntu 24.04)

These outputs show the format and could not be captured while writing this lesson; your values will differ.

```bash
cat /etc/os-release
uname -r
```

```text
PRETTY_NAME="Ubuntu 24.04.3 LTS"
NAME="Ubuntu"
VERSION_ID="24.04"
VERSION="24.04.3 LTS (Noble Numbat)"
VERSION_CODENAME=noble
ID=ubuntu
ID_LIKE=debian
...
6.8.0-87-generic
```

`/etc/os-release` names the distribution and version; `ID_LIKE=debian` tells you it belongs to the Debian family. `uname -r` prints the kernel release: version 6.8.0, Ubuntu's build number 87, and the `generic` flavour. Ubuntu 24.04 desktops installed from newer media may show a newer kernel series, which is normal.

```bash
lspci -k | grep -A 3 -iE 'non-volatile|sata|ethernet|network'
```

```text
02:00.0 Non-Volatile memory controller: ... NVMe SSD Controller ...
        Subsystem: ...
        Kernel driver in use: nvme
        Kernel modules: nvme
03:00.0 Network controller: Intel Corporation Wi-Fi 6 AX201 ...
        Subsystem: ...
        Kernel driver in use: iwlwifi
        Kernel modules: iwlwifi
```

`-k` adds the kernel driver for each PCIe device; `grep -A 3` keeps three lines after each match. `lsmod` lists every loaded kernel module, one per line with its size and users.

```bash
ps -e --no-headers | wc -l
who
grep '^Start-Date' /var/log/apt/history.log | tail -n 3
```

`ps -e` lists every process and `wc -l` counts the lines (typically a few hundred on a desktop). `who` lists signed-in users. The `apt` history log records each package installation or update with its start date. On a server reached over the network, `who` shows remote sessions too.

**In this lesson's browser terminal** you can run `uname -r`, `cat /etc/os-release`, `ps -e` and `who` without installing anything; the answers describe the browser's small Linux VM, not your computer.

### 7.3 macOS

Could not be run while writing this lesson; output illustrates the format.

```bash
sw_vers
uname -r
ps -A | wc -l
```

```text
ProductName:		macOS
ProductVersion:		26.1
BuildVersion:		...
25.1.0
     612
```

`sw_vers` prints the macOS version; `uname -r` prints the Darwin (XNU) kernel version, which is numbered differently. For drivers, open System Information → **Software → Extensions**. Update history is under System Information → **Software → Installations**.

### 7.4 Any OS: ask the OS from a program (Python 3)

Programs ask the OS about itself through system calls wrapped by libraries. Save as `os_facts.py` and run with `py os_facts.py` (Windows) or `python3 os_facts.py` (macOS/Linux):

```python
import os
import platform

print("OS family:   ", platform.system())
print("OS release:  ", platform.release())
print("OS version:  ", platform.version())
print("Machine:     ", platform.machine())
print("Logical CPUs:", os.cpu_count())
print("This process:", os.getpid())
```

Output on the Windows 11 laptop above, with Python 3.13:

```text
OS family:    Windows
OS release:   11
OS version:   10.0.26200
Machine:      AMD64
Logical CPUs: 12
This process: 28928
```

`os.getpid()` returns the **process ID** the kernel gave this run of Python; run it again and you get a different number, because each run is a new process. On Linux, `platform.system()` prints `Linux` and `platform.release()` the kernel release, the same as `uname -r`.

**Common errors:** `ModuleNotFoundError` cannot happen here (both modules are built in); if you see `SyntaxError`, check the quotes were not turned into curly quotes by a word processor. `'quser' is not recognized` on Windows Home is expected (see above).

## 8. Hands-on lab

The full lab is in [`../labs/LAB03_What_Is_My_Operating_System_Doing_Right_Now/README.md`](../labs/LAB03_What_Is_My_Operating_System_Doing_Right_Now/README.md). Summary:

- **Objective:** a one-page profile of your computer's operating system: name, version, build, kernel, the drivers for your network and storage devices, how many processes and users are active, recent updates, and whether the OS is still supported.
- **Environment and cost:** your own Windows 11, macOS or Linux computer; free; about 30 minutes.
- **You will:** use Settings/winver, Device Manager, Task Manager and System Information (Windows), About This Mac, System Information and Activity Monitor (macOS) or the section 7.2 commands (Linux); look up your version's support end date on the maker's lifecycle page; and write the profile.
- **Validation:** the profile checked against the lab's checklist; on a Linux host, the provided `check.sh` compares your profile with the running system.

**Browser practice:** the Linux terminal on this lesson's page lets you explore what a kernel manages, including processes (`ps`), files (`ls /`), devices (`ls /dev`) and users (`who`, `id`), with no installation.

## 9. Common mistakes and troubleshooting

| Symptom or claim | What is really going on | What to do |
|---|---|---|
| "My PC is on Windows 11, so it's supported" | Support is per feature-update version; an old version (such as 24H2 Home/Pro after 13 October 2026) gets no updates | Check `DisplayVersion` or `winver` against Microsoft's lifecycle page; install the latest feature update |
| Registry or a script says "Windows 10" on a Windows 11 PC | Windows 11 kept some Windows 10 identifiers, including the registry `ProductName` and kernel version 10.0 | Read `Caption`, `winver` or the build number (22000 and above is Windows 11) |
| "Device not recognised" or a yellow icon in Device Manager | No working driver | Install the driver from Windows Update or the maker; on Linux check `lspci -k` for a missing "Kernel driver in use" line |
| Machine crashes (blue screen or kernel panic) after an update | A kernel-mode driver or kernel update is faulty | Roll back the driver or boot the previous kernel; report it; roll out updates in rings next time |
| "Permission denied" / "Access is denied" | The kernel refused this user access to the resource | Check which user the process runs as and the resource's permissions; do not reach for root/Administrator first |
| Program stopped with "Segmentation fault" | That process touched memory it does not own; the kernel stopped it | A bug in that program, not the OS; other programs are unaffected |
| Computer slow and the disk constantly busy | Heavy paging because RAM is full | Close programs or add RAM; see C01-L02 |
| "No bootable device" at start-up | Firmware cannot find a boot loader on the selected disk | Check boot order in firmware settings and that the disk is detected |
| A Windows program will not run on Linux, on the same CPU | Different system calls and libraries | Use a Linux build, or a compatibility layer or VM |

**Security habits from day one:** keep your OS on a supported version with updates applied; use a standard account for daily work and elevate (UAC, `sudo`) only when needed; install drivers only from Windows Update, your distribution or the hardware maker.

## 10. Best practices

- **Know your versions.** Record the OS, version, build and support end date of every machine you look after, starting with your own computer and VM.
- **Patch promptly, in stages.** Apply security updates quickly, but roll them out to a pilot group before everyone, especially drivers and kernels.
- **Plan upgrades before end of support,** not after; moving a production server to a new OS release is a change with risk and takes time.
- **Least privilege.** Run applications and services as dedicated non-administrator accounts; use root or Administrator for single tasks, never routinely.
- **Prefer LTS releases for servers.** Long-term-support versions (Ubuntu LTS, RHEL-family, Windows Server LTSC) change less and are supported for years.
- **Diagnose by layer.** Decide whether a fault is in an application, the kernel's checks, a driver or the hardware before changing anything.

## 11. Knowledge check

1. **(Multiple choice)** Which job is *not* normally done by the operating system kernel?
   a) Deciding which process runs next on a CPU b) Checking whether a user may open a file c) Calculating the totals in a spreadsheet d) Sending commands to the network card through its driver
2. **(Multiple choice)** A program needs to read a file. How does it get the data?
   a) It reads the disk controller's registers directly b) It makes a system call, and the kernel reads the file for it after checking permissions c) It asks the firmware d) It copies the file from another process's memory
3. **(Multiple choice)** In what order do these run when a Linux computer boots? (1) systemd (2) GRUB (3) UEFI firmware (4) the Linux kernel (5) the login screen
   a) 3, 2, 4, 1, 5 b) 2, 3, 4, 1, 5 c) 3, 4, 2, 1, 5 d) 4, 3, 2, 5, 1
4. **(Conceptual)** Explain the difference between kernel mode and user mode, and why a bug in a web browser cannot normally crash the whole computer while a bug in a driver can.
5. **(Conceptual)** What is virtual memory, and how does it stop one program from reading another program's data?
6. **(Scenario)** Brewbase is choosing an OS for (a) 40 head-office laptops used for email, spreadsheets and Microsoft 365, (b) the servers running the ordering application's API and database in the cloud, (c) two domain controllers for Active Directory. Recommend Windows 11, Linux or Windows Server for each and give one reason.
7. **(Practical)** Find your computer's OS name, version (or feature-update version), build number and support end date. Name the tool you used for each, and state whether the OS is still supported today.
8. **(Scenario)** A colleague's Windows 10 laptop "works perfectly", so they see no reason to upgrade. Give two concrete risks of continuing to use it, and what has changed since 14 October 2025.
9. **(Scenario)** After you plug in a new USB network adapter, it appears in Device Manager with a yellow warning icon and does not work. Which layer is most likely at fault, and what are your first two checks?

Answers with explanations: [`../exercises/L03_answers.md`](../exercises/L03_answers.md)

## 12. Practical assignment

**An OS estate review for Brewbase.** Brewbase's IT lead has exported this list of machines. Today's date for this assignment is **12 November 2026**.

| Machine | Purpose | Operating system |
|---|---|---|
| HQ-LAP-07 | Finance laptop | Windows 11 Pro, version 24H2 |
| HQ-LAP-12 | Marketing laptop | Windows 11 Pro, version 25H2 |
| HQ-PC-03 | Old reception PC | Windows 10 Pro 22H2 |
| SHOP-TILL-04 | Till tablet in Shop 4 | Android, receives monthly updates from the till vendor |
| CLOUD-API-1 | Runs `orders-api` | Ubuntu 22.04 LTS |
| CLOUD-API-2 | Runs `orders-api` | Ubuntu 24.04 LTS |
| COLO-DC-1 | Active Directory domain controller | Windows Server (version supported until 2034) |

**Requirements:**

1. For every machine, state whether its OS version is supported on 12 November 2026 and when support ends (or ended). Use the dates in section 4.10.
2. Sort the machines into **urgent** (unsupported now), **plan this year** (support ends within 12 months) and **fine for now**, and justify each placement in one line.
3. For the most urgent machine, write a short change plan: what you will do, the risk while it remains unfixed, how you will reduce that risk in the meantime, and how you will know the change worked.
4. Explain to a non-technical manager, in three or four sentences, what a kernel is and why an unsupported OS is risky even if it "works fine". Use one example from this lesson.
5. On your own computer, write down the OS, version, build and support end date, and place it in one of the three groups.

**Acceptance criteria:**

- Every machine has a supported/unsupported verdict and a support end date that matches section 4.10 (or "per vendor" for the till, with a reason).
- The three groups are consistent with the dates and today's date.
- The change plan has an action, an interim risk reduction, and a verifiable success check.
- The manager explanation uses no unexplained jargon and links "no security updates" to a concrete consequence.
- Part 5 names the tool used and gives a date or explains why none is published (macOS).

Hints (open only after a real attempt): [`../exercises/L03_hints.md`](../exercises/L03_hints.md) · Reference solution (open last): [`../exercises/L03_solution.md`](../exercises/L03_solution.md)

## 13. Lesson summary

- An **operating system** runs programs, manages memory, stores files, talks to devices and enforces security, by **abstracting** hardware and **arbitrating** between programs.
- The **kernel** runs in privileged **kernel mode**; applications run in **user mode**, each in its own memory. A user-space crash ends one program; a kernel or driver crash can stop the machine.
- Programs reach the kernel only through **system calls**, usually via system libraries. **Device drivers** translate the kernel's standard requests into commands for specific hardware.
- The **scheduler** shares CPUs between many processes with time slices and context switches (preemptive multitasking). **Virtual memory** gives each process a private address space; **paging** moves pages between RAM and storage.
- Every process runs **as a user**, and the kernel checks **permissions** on every access; **root/Administrator** can do anything and should be used sparingly.
- **Boot:** firmware (UEFI) → boot loader (GRUB, Windows Boot Manager) → kernel → first process (systemd, launchd, Session Manager) → services → login.
- **Windows** (NT kernel) dominates office desktops; **macOS** (XNU/Darwin) developer laptops; **Linux** (with its **distributions**) most servers, clouds and containers; **Windows Server** runs Microsoft-based services such as Active Directory.
- After **end of support**, no security fixes arrive. Windows 10 ended on 14 October 2025; each Windows 11 version and each Ubuntu LTS has its own end date.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Operating Systems: Three Easy Pieces (OSTEP)](https://pages.cs.wisc.edu/~remzi/OSTEP/) (Remzi and Andrea Arpaci-Dusseau, University of Wisconsin-Madison): a free, readable university textbook; the chapters on processes, limited direct execution and address spaces go deeper into sections 4.2-4.6.
- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): the episode on operating systems gives a short visual history of why they exist.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): start here when you begin using the shell seriously in C02.
