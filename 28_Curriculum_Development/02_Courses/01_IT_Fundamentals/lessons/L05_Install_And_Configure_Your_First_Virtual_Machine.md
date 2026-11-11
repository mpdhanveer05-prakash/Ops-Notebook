---
id: C01-L05
course: C01
module: C01-M2
title: Install and configure your first virtual machine
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C01-L04, C01-L02]
environment: local-vm
cost: "Free"
tools: ["One hypervisor: Oracle VirtualBox 7.2 (Windows 11, Linux, Intel Mac), Hyper-V (Windows 11 Pro, Enterprise or Education) or UTM (Apple Silicon Mac)", "Ubuntu 24.04 LTS Desktop ISO (amd64, or arm64 on Apple Silicon)", "A checksum tool already on your computer: Get-FileHash (Windows PowerShell), shasum (macOS) or sha256sum (Linux)", "Your hardware inventory and VM sizing plan from C01-LAB02"]
diagrams: [C01-D05]
labs: [C01-LAB05]
deprecations: [DEP-40a]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Install and configure your first virtual machine

## 1. Lesson introduction

Every later course asks you to do things that could damage a computer: install server software, change network settings, break a service on purpose. Not on the laptop you use for banking. You need a second computer you are allowed to wreck, that costs nothing, and that you can put back the way it was in a minute.

A **virtual machine** (VM) is exactly that (C01-L04: a **hypervisor** shares one physical computer among several operating systems). In this lesson you build one. By the end you will have an Ubuntu 24.04 LTS desktop running in a window on your own computer, sized sensibly for your hardware, fully updated, checked from the inside, and saved as a snapshot called `clean-install` that you can always return to.

Real teams do this every day: a developer tests on a VM instead of asking for a new laptop, and a cloud server (C16) is a VM on someone else's hypervisor. The steps here (choose a hypervisor, check the hardware, verify the download, size, install, update, record) are the ones infrastructure engineers follow at larger scale.

**The problem this lesson solves:** you need a safe, repeatable, documented Linux machine to practise on for the rest of the programme, built in a way you can explain and justify.

> **This VM is used by later lessons.** C01-L06 clones and breaks it, and C01-L07 to C01-L18 run their labs inside it. Name it **`c01-ubuntu`**, give it the computer name (hostname) **`c01-ubuntu`**, and keep a snapshot called **`clean-install`**. The examples in this course show the user account as **`learner`**; you can choose another name, but your screen will then differ slightly from ours.

## 2. Prerequisites

- You can explain what a hypervisor, a host, a guest, a virtual disk and NAT networking are ([C01-L04](L04_Virtualisation_One_Computer_Pretending_To_Be_Many.md)).
- You have the hardware inventory and VM sizing plan you wrote in C01-LAB02: CPU model, logical processor count, RAM, free disk space ([C01-L02](L02_Inside_The_Machine_CPU_Memory_Storage_And_IO.md)).
- You have administrator rights on your computer, at least 8 GB of RAM and at least 40 GB of free disk space (the course entry check).
- About two and a half hours, and an internet connection for a 6 GB download.

**Self-check:**
1. Which is the host and which is the guest when you run Ubuntu in a window on Windows?
2. Your laptop has 8 GB of RAM. If you give a VM 6 GB, how much is left for the host operating system and your browser?
3. What does a dynamically allocated virtual disk do when the guest writes more data?

If any answer is unclear, reread C01-L04 section 4 before you start.

## 3. Learning objectives

After this lesson you will be able to:

1. **Check** that hardware virtualisation is enabled on your computer, **enable** it in the firmware if needed, and **install** a hypervisor suited to your host operating system and CPU architecture.
2. **Verify** a downloaded ISO file against its published SHA-256 checksum and explain what a match and a mismatch prove.
3. **Create** a VM with CPU, RAM, disk and network settings that you **justify** from your C01-L02 hardware inventory.
4. **Install** Ubuntu 24.04 LTS Desktop, create a user account, install the guest tools and apply all updates.
5. **Verify** the VM's CPU count, memory, disk and network connectivity from inside the guest, and **record** the build in a lab notebook.

## 4. Conceptual explanation

### 4.1 Choosing a hypervisor for your computer

Three things decide which hypervisor you use: your host operating system, the edition of that operating system, and your CPU **architecture** (the instruction set the CPU understands, from C01-L02: x86-64 for Intel and AMD, ARM64 for Apple Silicon).

| Your computer | Use in this course | Why |
|---|---|---|
| Windows 11 Home | **VirtualBox** | Free; Hyper-V is not available on Home editions |
| Windows 11 Pro, Enterprise or Education | **Hyper-V** or **VirtualBox** | Hyper-V is built in; VirtualBox also works (see 4.3) |
| Linux on x86-64 | **VirtualBox** | Free and identical to the Windows experience. (KVM with virt-manager is the professional Linux choice; C02 uses it as an option) |
| Mac with an Intel CPU | **VirtualBox** | Free, x86-64 guest matches the host CPU |
| Mac with Apple Silicon (M1, M2, M3, M4 ...) | **UTM** | Free, uses Apple's own virtualisation support, runs the **ARM64** version of Ubuntu |
| Any host with too little RAM for a desktop VM | **Multipass** (fallback) | Runs Ubuntu *Server* without a desktop in about 1-2 GB; see section 4.9 |

Your C01-LAB02 inventory tells you the chip; if not, Apple menu → **About This Mac** says **Chip: Apple M...** or **Processor: ... Intel**, and Windows Settings → System → About shows the edition (Home or Pro).

**Why architecture matters.** A hypervisor lets the guest run directly on the real CPU, so the guest must be built for the *same* instruction set. An Apple Silicon Mac cannot run the normal `amd64` Ubuntu image at virtual-machine speed; it needs the `arm64` image. (UTM can *emulate* an x86-64 CPU in software, but that is many times slower and not used in this course.)

> **What changed.** Windows 10 reached end of support on 14 October 2025 (DEP-40c), so this course is written for Windows 11 hosts. VirtualBox still installs on Windows 10, but an unpatched host is a security risk; upgrade if you can. **VMware Workstation Pro and Fusion Pro** became free for all uses on 11 November 2024 (DEP-28b); they are good hypervisors, but downloads need a Broadcom account and this course's steps and scripts use VirtualBox, Hyper-V and UTM. Current VirtualBox also offers an Apple Silicon build, but this course uses UTM on those Macs.

### 4.2 Hardware-assisted virtualisation and the firmware

Modern CPUs contain special instructions that let a hypervisor run guest code safely and fast. Intel calls this **VT-x** (Intel Virtualization Technology), AMD calls it **AMD-V** (shown in firmware menus as **SVM Mode**), and Apple Silicon Macs expose it to apps through Apple's **Hypervisor** and **Virtualization** frameworks (always on; nothing to enable).

On many PCs the feature is present but switched **off** in the **firmware**, the program on the motherboard that starts the computer before the operating system. Older PCs used a **BIOS** (Basic Input/Output System); modern ones use **UEFI** (Unified Extensible Firmware Interface), though people still say "BIOS". With virtualisation off, hypervisors refuse to start a VM or run painfully slowly.

**How to check (do this before installing anything):**

- **Windows 11:** open Task Manager (Ctrl+Shift+Esc) → **Performance** → **CPU**. Under the graph, the line **Virtualization** says **Enabled** or **Disabled**. (Section 7 shows a command-line check and a trap in its output.)
- **Linux** and **Intel Mac:** the terminal commands in section 7.1.

**How to enable it in the firmware (Windows and Linux PCs):**

1. Save your work. On Windows 11, open Settings → System → Recovery → **Advanced startup** → **Restart now**, then choose **Troubleshoot** → **Advanced options** → **UEFI Firmware Settings** → **Restart**. On other PCs, press the firmware key while the computer starts: usually **F2**, **Del**, **F10**, **F1** or **Esc** (the manufacturer's logo screen often says which).
2. Look in menus called **Advanced**, **CPU Configuration**, **Security** or **Virtualization**. Enable **Intel Virtualization Technology** (or **Intel VT-x**) on Intel, or **SVM Mode** on AMD. You do not need **VT-d** or **IOMMU** for this course.
3. **Save and exit** (often F10). The computer restarts. Check Task Manager again.

Menus differ by manufacturer; if you cannot find the setting, check your model's page on the manufacturer's support site. Change nothing else in the firmware.

### 4.3 Hyper-V and VirtualBox on the same Windows computer

Hyper-V is a **type 1** hypervisor (C01-L04): when it is switched on, it starts *before* Windows, and Windows itself runs on top of it. Several Windows features quietly switch it on: **Hyper-V**, **Virtual Machine Platform** (used by WSL2), **Windows Sandbox**, and **Virtualization-based security / Memory integrity** (Windows Security → Device security → Core isolation), which many new Windows 11 PCs have on by default.

Once Hyper-V's hypervisor is running, no other hypervisor can use VT-x directly, so VirtualBox 7 runs *through* it (the Windows Hypervisor Platform interface). It works, a little slower, and shows a **green turtle** icon in the VM window's status bar. That is fine; do not turn off Memory integrity to remove it. If you choose Hyper-V, there is nothing to install: you switch the feature on (section 7.2).

### 4.4 The ISO file and why you verify it

An **ISO file** (named after the ISO 9660 standard for CD-ROM filesystems) is a single file containing a complete copy of an installation disc. The hypervisor presents it to the VM as if it were a DVD in a virtual drive, and the VM boots the Ubuntu installer from it.

A 6 GB download can arrive **corrupted** (bytes damaged or missing) or, rarely, as a **tampered** copy from a malicious mirror. A **checksum** detects both.

A **hash function** reads every byte of a file and produces a short fixed-length fingerprint. **SHA-256** produces 256 bits, written as 64 hexadecimal characters (C01-L01: each hex digit is 4 bits, 64 × 4 = 256). Change a single bit of the input and the output changes completely and unpredictably. Canonical, the company behind Ubuntu, publishes the SHA-256 of every ISO in a file called `SHA256SUMS`. You compute the hash of the file you downloaded and compare it with the published one.

- **Match:** your file is byte-for-byte identical to the one Canonical published. Not corrupted.
- **Mismatch:** your file is different. Delete it and download again. Never "try it anyway".

A checksum only proves your file matches *the list you compared it with*, so take the list from Canonical's own server over HTTPS. Canonical also signs the list (`SHA256SUMS.gpg`); checking that signature is stronger and is taught in C21.

**Which file to download.** Ubuntu releases a new long-term support (**LTS**) version every two years and refreshes each LTS with **point releases** (24.04.1, 24.04.2 ...) that include all updates so far. Always take the newest 24.04 point release. At the time of writing (November 2026) these are:

| Host CPU | File | Where |
|---|---|---|
| x86-64 (Intel/AMD PCs, Intel Macs) | `ubuntu-24.04.5.1-desktop-amd64.iso` | `https://releases.ubuntu.com/24.04/` |
| ARM64 (Apple Silicon) | `ubuntu-24.04.5-desktop-arm64.iso` | `https://cdimage.ubuntu.com/releases/24.04/release/` |

Each folder has its own `SHA256SUMS` file. The numbers will move on; pick the newest `24.04.x` desktop file in the folder, and use the `SHA256SUMS` from the **same folder**.

> **What changed.** Ubuntu 26.04 LTS was released in April 2026, so the main download page now offers 26.04 first. This course stays on **24.04 LTS** (standard support until 2029) so that every lesson, screenshot and script matches; go to the release folder above rather than the big download button. Ubuntu 20.04 reached the end of standard support on 31 May 2025 (DEP-40a): if a tutorial tells you to install 20.04, it is out of date. Tutorials for 22.04 and earlier also show a different installer from the one in section 4.7.

### 4.5 Sizing the VM from your hardware inventory

A VM borrows real resources from the host. Give it too little and Ubuntu crawls; give it too much and the *host* crawls, which slows the VM too. Use the inventory you made in C01-LAB02 and four rules:

1. **Leave the host at least 4 GB of RAM.** Windows 11 and macOS need about that to stay responsive with a browser open.
2. **Give the VM at most half of the host's logical processors**, and never fewer than 2 (a desktop with one vCPU feels frozen whenever something runs in the background). A **vCPU** (virtual CPU) is one virtual processor the hypervisor schedules onto a real logical processor.
3. **Use a dynamically allocated virtual disk** (VirtualBox: *dynamically allocated*; Hyper-V: *dynamically expanding*; UTM: the default). A dynamic disk is a file that starts small and grows as the guest writes data, up to the **maximum size** you set. The guest always sees the full maximum size.
4. **Keep at least 10 GB free on the host disk** after allowing for the VM's maximum disk size. A full host disk can pause or corrupt VMs (C01-L06).

**Course sizing for `c01-ubuntu`:**

| Setting | 8 GB host | 16 GB (or more) host | Why |
|---|---|---|---|
| vCPUs | 2 | 2 (4 if the host has 12 or more logical processors) | Enough for a responsive desktop; leaves the rest to the host |
| RAM | 3,072 MB (3 GB) | 4,096 MB (4 GB) | 8 GB host: 8,192 − 3,072 = 5,120 MB stays with the host. 16 GB host: 16,384 − 4,096 = 12,288 MB stays with the host |
| Disk (maximum, dynamic) | 25 GB if you have 40-60 GB free; 30 GB if you have more | 30 GB | Ubuntu Desktop needs about 25 GB; real usage after install and updates is typically 10-15 GB |
| Network | NAT | NAT | The guest reaches the internet through the host; nothing outside can reach the guest by default |
| Display memory (VirtualBox only) | 128 MB | 128 MB | The maximum the VirtualBox settings window offers; avoids a sluggish screen |

On an 8 GB host, 3 GB is below the 4 GB Canonical has recommended for 24.04 Desktop: Ubuntu runs, more slowly, so close heavy programs on the host while the VM runs. On a 16 GB host you can raise RAM to 6,144 MB later (C01-L06 shows how).

**Worked example.** Asha's laptop (from her C01-LAB02 inventory): Windows 11 Home, Intel Core i5 with 4 cores and 8 logical processors, 8 GB RAM, 256 GB SSD with 71 GB free.
- Hypervisor: Windows Home → VirtualBox.
- vCPUs: half of 8 is 4, but the course size is 2, so 2.
- RAM: 8 GB host → 3,072 MB, leaving 5,120 MB for Windows.
- Disk: 71 GB free; 71 − 30 = 41 GB stays free even if the disk grows to its maximum, plus room for the 6 GB ISO. 30 GB dynamic.
- Network: NAT.

### 4.6 Creating the VM: what each setting means

Every hypervisor's **New Virtual Machine** wizard asks for the same things:

- **Name:** `c01-ubuntu`: lowercase, digits and hyphens only, because scripts will use it.
- **ISO image:** the file you verified. **Guest type:** Linux / Ubuntu (64-bit or ARM64), which picks sensible default virtual hardware.
- **Firmware:** UEFI or legacy BIOS for the guest. Hyper-V **Generation 2** and UTM use UEFI; VirtualBox may default to BIOS. Either works.
- **CPU, RAM, disk:** from your plan (4.5). **Network:** NAT (VirtualBox **NAT**, Hyper-V **Default Switch**, UTM **Shared Network**).

The VM is stored as ordinary files on the host: a settings file (`.vbox` for VirtualBox, `.vmcx` for Hyper-V, inside a `.utm` bundle for UTM) and a virtual disk file (`.vdi`, `.vhdx` or `.qcow2`). That is the bottom of Figure C01-D05.

### 4.7 The Ubuntu installer, screen by screen

Ubuntu 24.04 uses a newer installer than earlier versions. The screens appear roughly in this order (small changes between point releases are normal):

1. **Language** and **Accessibility** → your choice; defaults are fine.
2. **Keyboard layout** → pick the layout printed on your keyboard and type in the test box to check symbols such as `@` and `"`. A wrong layout here makes passwords fail later.
3. **Internet** → wired connection (that is the NAT adapter). Accept an **installer update** if offered.
4. **Try or install** → **Install Ubuntu**; **Interactive installation**; **Default selection** of apps.
5. **Proprietary software** → leave unticked; a VM has no graphics card or Wi-Fi to drive.
6. **Disk setup** → **Erase disk and install Ubuntu**. This erases only the empty *virtual* disk inside the VM, never your real disk. Leave the advanced options (LVM, encryption, ZFS) off.
7. **Create your account:** your name; **computer's name** `c01-ubuntu`; **username** `learner`; a password you will remember (writing it in your lab notebook is acceptable for a practice VM and nothing else).
8. **Time zone** → your city. **Review** → **Install** (10-30 minutes).
9. **Restart now**. If the screen asks you to remove the installation medium, press Enter (VirtualBox and Hyper-V eject the virtual DVD automatically in most cases; UTM needs you to clear it, see section 7.2).

After the first login, a **Welcome** wizard asks about Ubuntu Pro and sharing system information; for a lab VM, skip Pro and do not share.

### 4.8 Guest tools, updates and checking from the inside

**Guest tools** are small drivers and helpers inside the guest that make it cooperate with the hypervisor: the screen resizes with the window, the mouse moves freely, the clipboard is shared, the host can shut the guest down cleanly. VirtualBox calls them **Guest Additions** (installed from a virtual CD), Hyper-V **integration services** (already in Ubuntu's kernel), UTM the **SPICE guest tools** (`spice-vdagent`, `spice-webdavd`, installed with apt). Section 7.2 has the commands.

**Updates.** An ISO is a snapshot of Ubuntu on the day it was built; security fixes have been published since. Open **Software Updater** from the app grid, let it check, click **Install Now**, enter your password, and restart when asked. Ubuntu also updates **snap** packages (such as Firefox) automatically in the background. In C02 you will do the same job from the terminal with `apt`.

**Checking from the inside.** The hypervisor *says* it gave the VM 2 vCPUs and 4 GB. Good engineers check what the guest actually *sees*, because a typo in a setting or a host that refused part of the request shows up only from the inside. You will use two graphical tools and a few commands:

- **Settings → About** (or **System → About**, then **System Details**): device name, memory, processor, disk capacity, OS name.
- **System Monitor** (from the app grid) → **Resources** tab: one graph line per vCPU, memory and swap in use, network traffic.
- Terminal commands `nproc`, `free -h`, `df -h /`, `ip -brief address`, `hostnamectl` (section 7.4).

**Why "4 GB" shows as about 3.8 GiB.** The VM's firmware and the Linux kernel reserve some memory for themselves before reporting what is left, and tools use binary units (C01-L01). A total of roughly 3.7-3.9 GiB for a 4,096 MB VM, or 2.7-2.9 GiB for 3,072 MB, is normal.

### 4.9 The low-RAM fallback: Multipass

With less than 8 GB of RAM, or an unbearably slow desktop VM, Canonical's free **Multipass** creates an Ubuntu **Server** VM (no desktop; use the terminal versions of GUI steps) with one command:

```bash
# Windows PowerShell, macOS Terminal or Linux, after installing Multipass from canonical.com/multipass
multipass launch 24.04 --name c01-ubuntu --cpus 2 --memory 2G --disk 25G
multipass shell c01-ubuntu
```

(Not run on our authoring machine; options taken from Multipass's documentation.)

### 4.10 The lab notebook habit

Six weeks from now you will not remember whether you gave the VM 3 or 4 GB, which ISO you used, or what you called the snapshot. Engineers keep **build records** for every machine they create, and you start now. Your notebook can be a text file, a document or a paper notebook. For `c01-ubuntu`, record:

```text
VM record: c01-ubuntu                 Date built: 2026-11-12
Host:        Windows 11 Home, Intel i5 4C/8T, 8 GB RAM, 71 GB free before build
Hypervisor:  VirtualBox 7.2.x
ISO:         ubuntu-24.04.5.1-desktop-amd64.iso, SHA-256 matched SHA256SUMS (first 8: 4da4a0c9)
VM settings: 2 vCPU, 3072 MB RAM, 30 GB dynamic disk (VDI), NAT, 128 MB video, BIOS firmware
Guest:       hostname c01-ubuntu, user learner, Default selection, all updates applied
Guest tools: VirtualBox Guest Additions installed, shared clipboard bidirectional
Checks:      nproc = 2; free -h total 2.8Gi; df -h / 30G; browser loaded ubuntu.com
Snapshot:    clean-install (taken powered off, after updates)
Why:         3 GB leaves 5 GB for Windows; 2 vCPU = a quarter of host threads
```

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Host / guest | The physical computer and its OS / the operating system inside the VM | "Server" and "client" (Module C01-M4) |
| VT-x / AMD-V | CPU features that let hypervisors run guests directly on the CPU | VT-d / IOMMU (device pass-through, not needed here) |
| ISO file | Single-file image of an installation disc | A virtual disk (where the installed system lives) |
| SHA-256 checksum | 64-hex-digit fingerprint of a file's exact bytes | Encryption (a hash cannot be reversed into the file) |
| vCPU | One virtual processor that the hypervisor schedules on a real logical processor | A physical core |
| Dynamically allocated disk | Virtual disk file that grows on demand up to a maximum | Fixed-size (pre-allocated) disk |
| NAT network mode | Guest shares the host's network connection; outsiders cannot start connections to the guest | Bridged mode (guest appears as a separate device on your home network) |
| Snapshot | Saved state of a VM's disk (and settings) you can return to | A backup (C01-L06 explains the difference) |

## 5. Architecture and working principles

```mermaid
%% C01-D05 The course lab - host, hypervisor and Ubuntu guest
flowchart TB
    subgraph HOSTBOX["Your computer = the host (Windows 11, macOS or Linux)"]
      HW["Physical hardware<br/>CPU with VT-x, AMD-V or Apple virtualisation<br/>RAM, SSD, network card"]
      HV["Hypervisor<br/>VirtualBox, Hyper-V or UTM"]
      FILES["Files on the host disk<br/>virtual disk (.vdi, .vhdx or .qcow2)<br/>VM settings, snapshot clean-install"]
      subgraph GUEST["VM c01-ubuntu = the guest"]
        VHW["Virtual hardware<br/>2 vCPUs, 3-4 GB RAM,<br/>25-30 GB virtual disk, virtual NIC"]
        OS["Ubuntu 24.04 LTS Desktop<br/>user learner, hostname c01-ubuntu"]
      end
    end
    NET["Home network and internet"]
    HW --> HV
    HV --> VHW
    VHW --> OS
    HV --- FILES
    VHW -- "NAT: guest traffic leaves<br/>through the host" --> HW
    HW --> NET
```

*Figure C01-D05: the course lab. Your computer runs a hypervisor, which gives the VM `c01-ubuntu` its virtual hardware and stores it as files on your disk.*

1. The CPU's virtualisation features (VT-x, AMD-V or Apple's) let the hypervisor run guest instructions directly on the real CPU at nearly full speed.
2. The hypervisor creates virtual hardware: vCPUs scheduled onto real logical processors, a block of host RAM, a disk that is really a file, a network card made of software.
3. Ubuntu runs on that virtual hardware as if it were a real PC (though `hostnamectl`, section 7.4, can tell).
4. Everything the VM is (settings, disk, snapshots) is files on the host disk; copying, exporting and snapshotting work on those files (C01-L06).
5. In NAT mode the hypervisor translates the guest's traffic and sends it out through the host's network card. Devices on your home network cannot start connections into the guest without a port-forwarding rule (C01-L12).

*Alt text: A topology diagram. The learner's computer (the host) has physical hardware and a hypervisor. The hypervisor gives the VM c01-ubuntu virtual CPUs, memory, a virtual disk and a virtual network card, and stores the VM as files on the host disk. Ubuntu 24.04 runs on the virtual hardware, and its network traffic leaves through the host's network card using NAT.*

**A note on Hyper-V.** The figure is exact for VirtualBox and UTM (type 2). Hyper-V (type 1) actually sits *underneath* Windows too (C01-L04); the steps and result in this lesson are the same.

**What happens when you press Start:** the hypervisor reserves the VM's RAM and starts its virtual firmware; on the first start the virtual disk is empty, so the firmware boots the installer from the ISO in the virtual DVD drive; the installer copies Ubuntu and a **boot loader** (GRUB) onto the virtual disk; every later start boots from the disk.

## 6. Real-world engineering examples

**A standard developer VM at Brewbase.** Brewbase's engineers keep a one-page "VM build sheet": Ubuntu version, ISO checksum, sizes for 8 GB and 16 GB laptops, and the snapshot name used before experiments. A new developer follows it and has everyone else's environment by lunchtime; when "it works on my VM but not yours", the first question is which line differs. Your VM record is the personal version.

**A corrupted download that wasted a day.** An engineer downloads an installer over hotel Wi-Fi, skips the checksum, and spends the afternoon on an installer that crashes at 80% with a vague "I/O error". Next morning a colleague asks for the hash: it does not match, and a fresh download installs in 15 minutes. One minute of checking rules out a whole class of mysterious failures.

## 7. Technical demonstration

This section shows each part of the build with exact commands where commands exist. Graphical steps are described in words because menus differ slightly between versions; if a label on your screen differs, look for the closest match.

### 7.1 Check virtualisation from the command line

**Windows 11 (PowerShell, no administrator rights needed):**

```powershell
(Get-CimInstance Win32_ComputerSystem).HypervisorPresent
Get-CimInstance Win32_Processor | Select-Object Name, VirtualizationFirmwareEnabled
```

Example output on a Windows 11 Pro laptop where Memory integrity is on:

```text
True

Name                                    VirtualizationFirmwareEnabled
----                                    -----------------------------
12th Gen Intel(R) Core(TM) i5-1235U                             False
```

**Read this carefully; it is a trap.** `HypervisorPresent : True` means a hypervisor (here, the one used by Memory integrity) is already running, which is only possible if virtualisation is enabled in the firmware. When that is the case, Windows reports `VirtualizationFirmwareEnabled` as `False` because the running hypervisor hides the feature from the processor query. So:

| HypervisorPresent | VirtualizationFirmwareEnabled | Meaning |
|---|---|---|
| True | anything | Virtualisation is on (a hypervisor is already using it) |
| False | True | Virtualisation is on and unused; fine |
| False | False | Virtualisation is off: enable it in the firmware (4.2) |

(`systeminfo` agrees: its *Hyper-V Requirements* line says "A hypervisor has been detected.")

**Linux host (any terminal):**

```bash
lscpu | grep -i virtualization
grep -E -c '(vmx|svm)' /proc/cpuinfo
```

```text
Virtualization:                       VT-x
8
```

The first line names the feature (VT-x on Intel, AMD-V on AMD). The second counts logical processors that advertise it (`vmx` is Intel's flag, `svm` AMD's); any number above 0 means the CPU supports it. If it is supported but disabled in the firmware, VirtualBox reports an error when the VM starts (section 9).

**macOS (Terminal):**

```bash
sysctl kern.hv_support
```

```text
kern.hv_support: 1
```

### 7.2 VirtualBox, Hyper-V and UTM: the commands and the traps

The click-by-click walkthrough for each hypervisor is in the lab's appendices ([`LAB05 README`](../labs/LAB05_Build_The_Course_VM/README.md#appendix-a-virtualbox-windows-linux-intel-mac)). Here are the parts that need a command or that people most often get wrong.

**VirtualBox.** Install the 7.2 package for your host from `https://www.virtualbox.org/wiki/Downloads` (the Extension Pack is not needed). In the **New** wizard, tick **Skip Unattended Installation**: otherwise VirtualBox installs Ubuntu for you with a default username and password, and you miss the installer. Keep **Pre-allocate Full Size** unticked so the disk is dynamic. The VM window captures your mouse and keyboard; the **Host key** (right Ctrl on Windows/Linux, left Cmd on Mac) releases them. Guest Additions are built inside the guest, so they need build tools first:

```bash
# Ubuntu 24.04 guest, after Devices > Insert Guest Additions CD image...
sudo apt install -y bzip2 gcc make perl
sudo sh /media/$USER/VBox_GAs_*/VBoxLinuxAdditions.run
```

```text
Verifying archive integrity...  100%   MD5 checksums are OK. All good.
Uncompressing VirtualBox 7.2.x Guest Additions for Linux  100%
...
VirtualBox Guest Additions: Running kernel modules will not be replaced until
the system is restarted or 'rcvboxadd reload' triggered
```

`sudo` runs the command as the administrator (you type your password; nothing appears while you type). The `*` lets the shell fill in the version number in the disc's folder name. Restart, then choose **Devices → Shared Clipboard → Bidirectional**.

**Hyper-V.** Switch it on in an administrator PowerShell, then restart:

```powershell
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All
```

```text
Do you want to restart the computer to complete this operation now?
[Y] Yes  [N] No  [?] Help (default is "Y"):
```

On Windows 11 Home the command fails because the feature does not exist there. Create the VM with **New → Virtual Machine** (not Quick Create), **Generation 2**, **Dynamic Memory off**, **Default Switch**. Then fix the two settings the wizard does not ask for: **Security → Template: Microsoft UEFI Certificate Authority** (the default template only trusts Windows's boot loader, so Ubuntu's is refused) and **Processor: 2** (the default is 1). Integration services are already in Ubuntu's kernel.

**UTM.** Choose **Virtualize** (never Emulate) → Linux, the **arm64** ISO, and leave Apple Virtualization unticked so UTM's snapshots are available. After the installer finishes, shut down and **clear** the CD/DVD drive, or the VM boots the installer again. Guest tools: `sudo apt install -y spice-vdagent spice-webdavd`.

### 7.3 Verify the ISO checksum

You need the ISO and the `SHA256SUMS` file from the **same** release folder. Open `SHA256SUMS` in a browser; each line is `<64 hex digits> *<file name>`. Find the line for your file.

We demonstrate the commands on a tiny file, `menu.txt`, containing the single line `Brewbase menu v1`, so that you can reproduce the exact output. For your ISO, replace the file name.

**Windows (PowerShell):**

```powershell
Get-FileHash .\menu.txt -Algorithm SHA256 | Format-List
```

```text
Algorithm : SHA256
Hash      : 0F9C83D2E832C90B7676FEF39AADC110C321C464220EF95B525D1D39CF6FC1F3
Path      : C:\Users\learner\Downloads\menu.txt
```

PowerShell prints the hash in capitals; `SHA256SUMS` uses lowercase. Hex is not case-sensitive, so `0F9C...` and `0f9c...` are the same value. Let PowerShell compare for you instead of reading 64 characters by eye:

```powershell
(Get-FileHash .\menu.txt).Hash -eq "0f9c83d2e832c90b7676fef39aadc110c321c464220ef95b525d1d39cf6fc1f3"
```

```text
True
```

(`-eq` compares text without caring about case.)

**macOS (Terminal):**

```bash
shasum -a 256 menu.txt
```

```text
0f9c83d2e832c90b7676fef39aadc110c321c464220ef95b525d1d39cf6fc1f3  menu.txt
```

**Linux (terminal):** `sha256sum` can check every file listed in `SHA256SUMS` that is present in the folder:

```bash
sha256sum menu.txt
sha256sum -c SHA256SUMS --ignore-missing
```

```text
0f9c83d2e832c90b7676fef39aadc110c321c464220ef95b525d1d39cf6fc1f3  menu.txt
menu.txt: OK
```

`-c` means "check against this list"; `--ignore-missing` skips lines for files you did not download. If even one byte differs, the output is:

```text
menu.txt: FAILED
sha256sum: WARNING: 1 computed checksum did NOT match
```

and the command's exit status is 1 (failure).

For reference, the published hash for `ubuntu-24.04.5.1-desktop-amd64.iso` at the time of writing begins `4da4a0c9035da8e6` and for `ubuntu-24.04.5-desktop-arm64.iso` begins `2be09ca883921bff`. Always compare all 64 characters against the live `SHA256SUMS`, not against this lesson.

### 7.4 Check the VM from the inside

Open **Terminal** in the Ubuntu guest and run these commands one at a time. Output shown is for a VirtualBox VM with 2 vCPUs and 4,096 MB; your numbers follow your plan.

```bash
# Ubuntu 24.04 guest
hostnamectl | grep -E 'Static hostname|Virtualization|Operating System|Architecture'
```

```text
 Static hostname: c01-ubuntu
  Virtualization: oracle
Operating System: Ubuntu 24.04.5 LTS
    Architecture: x86-64
```

`grep -E` keeps only the lines matching one of the words separated by `|`. `oracle` means VirtualBox; Hyper-V shows `microsoft`, UTM `qemu` (or `apple` with Apple's backend). `Architecture` is `arm64` on Apple Silicon.

```bash
nproc
free -h
df -h /
```

```text
2
               total        used        free      shared  buff/cache   available
Mem:           3.8Gi       1.6Gi       0.9Gi        48Mi       1.5Gi       2.2Gi
Swap:          3.8Gi          0B       3.8Gi
Filesystem      Size  Used Avail Use% Mounted on
/dev/sda2        30G   12G   17G  42% /
```

- `nproc` counts the processors the guest can use: it should equal your vCPU setting.
- `free -h` shows memory in binary units (`Gi`). **total** should be a little under your RAM setting (4.8). **available** is what new programs can still use. **Swap** is disk space Ubuntu uses as overflow memory (C02-L16).
- `df -h /` shows the root filesystem: **Size** about your virtual disk size (a little less, because of partitions and filesystem overhead). On UTM the device is `/dev/vda2`; on Hyper-V it is usually `/dev/sda2`.

```bash
ip -brief address
wget -q --spider https://ubuntu.com && echo "internet OK"
```

```text
lo               UNKNOWN        127.0.0.1/8 ::1/128
enp0s3           UP             10.0.2.15/24 fe80::a00:27ff:fe4e:66a1/64
internet OK
```

- `ip -brief address` lists network interfaces: `lo` is the internal loopback (C01-L10); the other is the virtual network card, normally `10.0.2.15` under VirtualBox NAT (Hyper-V: usually `eth0` with a `172.x.x.x` address; UTM: `192.168.64.x`).
- `wget --spider` asks the web server whether the page exists without downloading it; `-q` means quiet. `&& echo` prints the message only if wget succeeded. (`curl` is not installed on Ubuntu Desktop by default; C01-L11 installs it.)

**Common errors:** `wget: unable to resolve host address 'ubuntu.com'` means the guest has no working DNS or no network at all (check that the VM's network adapter is attached to NAT / Default Switch / Shared Network, and that the host itself is online). `nproc` printing `1` means the vCPU setting did not apply (Hyper-V's default is 1); shut down and change it.

**Take the snapshot.** Shut Ubuntu down (top-right menu → Power Off), then take a snapshot named `clean-install`: VirtualBox Manager's **Snapshots** view → **Take** (or `VBoxManage snapshot c01-ubuntu take clean-install` on the host); Hyper-V `Checkpoint-VM -Name c01-ubuntu -SnapshotName clean-install` in an administrator PowerShell; UTM's **Snapshots** tab → **New**. C01-L06 explains what a snapshot really stores.

## 8. Hands-on lab

The full lab is in [`../labs/LAB05_Build_The_Course_VM/README.md`](../labs/LAB05_Build_The_Course_VM/README.md). Summary:

- **Objective:** build `c01-ubuntu` from your C01-LAB02 sizing plan and prove it works.
- **Environment and cost:** your own computer and a free hypervisor (tier `local-vm`); free; about 2-2.5 hours including the download and updates.
- **You will:** check and enable virtualisation, install your hypervisor, download and verify the Ubuntu 24.04 ISO, create and size the VM, install Ubuntu, add guest tools, apply all updates, verify from the inside, take the `clean-install` snapshot and write your VM record.
- **Validation:** the VM boots to the desktop, Firefox in the guest loads a web page, Settings → About and `nproc`/`free -h` show the CPU and RAM you configured, and the `clean-install` snapshot exists.

This lab has no browser version: it is about your own computer.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| VirtualBox: "VT-x is disabled in the BIOS for all CPU modes (VERR_VMX_MSR_ALL_VMX_DISABLED)" or "AMD-V is disabled in the BIOS (VERR_SVM_DISABLED)" | Virtualisation is off in the firmware | Enable Intel Virtualization Technology / SVM Mode (4.2), save, restart |
| VM runs but is very slow and shows a green turtle icon (Windows) | VirtualBox is running through Hyper-V (4.3) | Expected; give it 2 vCPUs and enough RAM. Do not turn off security features to remove it |
| Hyper-V VM shows a boot screen saying the image's hash and certificate are not allowed, then tries network boot | Secure Boot template is *Microsoft Windows* | Settings → Security → Template **Microsoft UEFI Certificate Authority** |
| UTM: VM will not boot the ISO, or is extremely slow | `amd64` ISO on Apple Silicon, or you picked **Emulate** | Use the `arm64` ISO and **Virtualize** |
| After installing, the VM boots the installer again | ISO still attached (mostly UTM) | Shut down, eject/clear the virtual CD, start again |
| Checksum does not match | Corrupted or incomplete download, or wrong line in `SHA256SUMS` | Check you compared the right file name; if so, delete and download again |
| Password rejected at login although you are sure it is right | Caps Lock, or the installer's keyboard layout differs from your keyboard (symbols land on other keys) | Check Caps Lock; if the password contains symbols, reinstall choosing the layout that matches your keyboard (and prefer letters and digits for a lab password) |
| No internet in the guest | Adapter not attached (VirtualBox *Not attached*, Hyper-V *Not connected*) or the host is offline/on a VPN that blocks it | Attach to NAT / Default Switch / Shared Network; test the host's own connection; try disconnecting the VPN |
| Host becomes slow, fan loud, everything lags | VM given too much RAM or CPU for the host | Shut the VM down and reduce to the course sizing (4.5) |

**Debugging procedure for "the VM won't start":** read the *whole* error message (hypervisors put the useful part at the end, often in brackets), search for the code in brackets (for example `VERR_SVM_DISABLED`), change one setting, try again. C01-L06 practises this on purpose.

**Security notes.** Download hypervisors and ISOs only from the vendor's site, never reuse a real password for the lab VM, and stay on NAT unless a lesson asks otherwise.

## 10. Best practices

- **Verify every downloaded installer** with its published checksum before you invest an hour in it.
- **Size from evidence:** start with the course sizing, watch the host's Task Manager or Activity Monitor while the VM runs, and adjust (C01-L06).
- **Name machines for scripts and humans:** `c01-ubuntu`, not `My New VM (2)`.
- **Update before you snapshot**, and snapshot with the VM powered off: smaller and simpler to restore.
- **Keep a build record** for every machine, including why you chose each value.
- **Keep the host healthy:** 10 GB free disk, updates applied, Memory integrity and Secure Boot left on.
- **Prefer NAT** for lab VMs; open single ports with forwarding rules when a lesson needs them (C01-L12).

## 11. Knowledge check

1. **(Multiple choice)** A learner has a Windows 11 Home laptop with an Intel CPU. Which hypervisor should they use in this course?
   a) Hyper-V b) VirtualBox c) UTM d) None; Home cannot run VMs
2. **(Multiple choice)** Task Manager shows **Virtualization: Disabled**. What is the correct next step?
   a) Install a newer VirtualBox b) Turn off Memory integrity c) Enable Intel VT-x or AMD SVM Mode in the UEFI firmware settings d) Give the VM only one vCPU
3. **(Scenario)** On a Windows 11 Pro laptop, `(Get-CimInstance Win32_ComputerSystem).HypervisorPresent` prints `True`, but `VirtualizationFirmwareEnabled` prints `False`. A classmate says virtualisation is off. Are they right? Explain.
4. **(Practical)** Your `Get-FileHash` result for the ISO does not match the line in `SHA256SUMS`. List, in order, what you check and do next.
5. **(Calculation)** A host has 16 GB RAM and 8 logical processors and 52 GB of free disk. Using the course rules, propose vCPUs, RAM and maximum disk size for `c01-ubuntu`, and state how much RAM and disk stay free for the host in the worst case.
6. **(Conceptual)** Explain what a dynamically allocated 30 GB virtual disk looks like from inside the guest and on the host immediately after installation, and why the difference matters.
7. **(Scenario)** A friend with a MacBook Air (M2) downloaded `ubuntu-24.04.5.1-desktop-amd64.iso` and chose **Virtualize** in UTM. The VM does not boot. What went wrong, and what should they download instead?
8. **(Practical)** Name three commands you would run inside the guest to prove that it has the CPU, memory and internet access you configured, and say what output proves each.
9. **(Scenario)** A Hyper-V VM shows a firmware screen saying the boot image's hash and certificate are not allowed, then tries to boot from the network. Which setting do you change, and why does it matter for Ubuntu?

Answers with explanations: [`../exercises/L05_answers.md`](../exercises/L05_answers.md)

## 12. Practical assignment

**A VM build sheet for two new Brewbase colleagues.** Brewbase is onboarding two people who will also follow this course:

- **Ravi:** Windows 11 Home laptop, AMD Ryzen 5 with 6 cores and 12 logical processors, 8 GB RAM, 512 GB SSD with 48 GB free, Task Manager shows Virtualization: Disabled.
- **Mei:** MacBook Pro with Apple M3, 8 cores, 16 GB RAM, 1 TB SSD with 300 GB free.

Write a one-page build sheet that each of them could follow without asking you questions.

**Requirements:**
1. For each person: the hypervisor and why, the exact ISO file name and download folder, and any firmware step needed first.
2. For each person: vCPUs, RAM (in MB), maximum disk size, network mode, and a one-line justification of each value using the course rules, showing the arithmetic for RAM and disk.
3. The checksum command each person runs on their own OS, and what "a match" looks like.
4. Three checks each person runs inside the guest after installation, with the expected result for *their* sizing.
5. Your own `c01-ubuntu` VM record (section 4.10 format) as an appendix, filled in with your real values.

**Acceptance criteria:**
- Each hypervisor and ISO matches the host's edition and CPU architecture.
- RAM leaves at least 4 GB to each host; vCPUs are at least 2 and at most half the logical processors; at least 10 GB of host disk stays free in the worst case, with the arithmetic shown.
- Ravi's sheet includes enabling SVM Mode before installing VirtualBox.
- Every check in requirement 4 states a command or screen and its expected value.
- Your own VM record has every field filled with real values, including the first eight characters of your verified hash.

Hints (open only after a real attempt): [`../exercises/L05_hints.md`](../exercises/L05_hints.md) · Reference solution (open last): [`../exercises/L05_solution.md`](../exercises/L05_solution.md)

## 13. Lesson summary

- Choose the hypervisor from your host OS, edition and CPU architecture: VirtualBox (Windows Home, Linux, Intel Mac), Hyper-V (Windows Pro and above), UTM with the **arm64** ISO (Apple Silicon); Multipass is the low-RAM fallback.
- Hardware virtualisation (VT-x / AMD-V) must be enabled in the UEFI firmware; on Windows, a running hypervisor makes `VirtualizationFirmwareEnabled` misleadingly report `False`.
- With Hyper-V or Memory integrity on, VirtualBox still works through Windows Hypervisor Platform, a little slower (the green turtle).
- Verify the ISO's SHA-256 against `SHA256SUMS` from the same release folder: a match proves the bytes are identical; a mismatch means download again.
- Size the VM from your inventory: 2 vCPUs; 3 GB RAM on 8 GB hosts, 4 GB on 16 GB hosts; a 25-30 GB dynamic disk; NAT; keep 4 GB RAM and 10 GB disk for the host.
- Install Ubuntu 24.04 with hostname and VM name `c01-ubuntu`, add guest tools, apply all updates, then check from the inside with Settings → About, System Monitor, `nproc`, `free -h`, `df -h /`, `ip -brief address` and a web request.
- Take the `clean-install` snapshot with the VM off, and keep a written VM record. Later lessons depend on both.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short explainers on virtualisation and hypervisors; read the virtualisation pages to connect this lab with how data centres use VMs. Vendor-authored, so examples favour Red Hat products.
- [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) (Professor Messer): the virtualisation and cloud videos cover hypervisor requirements and VM resources from an IT-support angle.
- [Tech Fundamentals](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill): free (registration required) course whose virtualisation section explains the CPU support behind VMs in more depth.
