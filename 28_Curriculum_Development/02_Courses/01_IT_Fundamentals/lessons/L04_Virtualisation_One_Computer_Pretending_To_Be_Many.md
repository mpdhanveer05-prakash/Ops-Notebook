---
id: C01-L04
course: C01
module: C01-M2
title: Virtualisation - one computer pretending to be many
level: foundation
type: concept
estimated_minutes: 75
prerequisites: [C01-L03]
environment: local
cost: "Free"
tools: ["Windows 11: PowerShell 5.1 or later, systeminfo (built in)", "macOS: Terminal (sysctl, built in)", "Linux: lscpu, systemd-detect-virt (installed by default on Ubuntu 24.04)", "Python 3 (optional, section 7.4)", "Pen and paper or any drawing tool for the mapping exercise"]
diagrams: [C01-D04]
labs: []
deprecations: [DEP-28a, DEP-28b]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Virtualisation - one computer pretending to be many

## 1. Lesson introduction

Brewbase's head office has a small server room. Ten years ago it held seven physical servers: one for email, one for files, one for the stock database, one for the website, two for testing, and one that nobody dared to switch off because nobody knew what it did. Each server used perhaps 5-10% of its CPU on a normal day. Each one needed power, cooling, a support contract and a person to patch it. When the stock server's motherboard died, ordering stopped for two days while a replacement was shipped.

Today the same work runs on two physical machines. Each one runs several **virtual machines**: complete pretend computers, each with its own operating system, that share the real hardware. When one physical machine needs repair, its virtual machines are moved to the other. A new test server takes five minutes to create instead of three weeks to order.

The same idea powers the cloud. When you "launch a server" with a cloud provider (C16), nobody walks to a rack and plugs in a computer: software carves a virtual machine out of a large physical one. And it is what you will use for the rest of this programme: in C01-L05 you build an Ubuntu virtual machine on your own computer, so that you can experiment, break things and start again without risking the computer you depend on.

**The problem this lesson solves:** without a clear model of what a virtual machine is and what sits underneath it, the settings you meet in C01-L05 (vCPUs, dynamically allocated disks, NAT or bridged networking, snapshots) look like a list of arbitrary choices, and later topics (containers in C12, cloud instances in C16) look like magic. With the model, every one of those settings becomes a decision you can reason about.

## 2. Prerequisites

- You can name the CPU, RAM, storage and network parts of a computer and know what a logical processor (hardware thread) is ([C01-L02](L02_Inside_The_Machine_CPU_Memory_Storage_And_IO.md)).
- You can explain what an operating system kernel does, the difference between kernel mode and user mode, and what a device driver is ([C01-L03](L03_Operating_Systems_The_Software_In_Charge.md)).
- You have your C01-LAB02 hardware inventory to hand (the number of logical processors, RAM and free disk space).

**Self-check (no wrong answers yet):**
1. If a program running in user mode tries to talk to the network card directly, what does the CPU do?
2. Your laptop has 8 logical processors and 16 GB of RAM. If you wanted to run a second operating system at the same time, what would it need to borrow from the first?
3. Have you heard the word "container"? What do you think the difference is between a container and a virtual machine?

You will be able to answer all three precisely by the end of the lesson.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what a hypervisor does and **distinguish** type 1 from type 2 hypervisors, with two examples of each.
2. **Describe** the virtual hardware a VM sees (vCPU, virtual RAM, virtual disk file, virtual network card) and **explain** how each maps to real hardware, including thin provisioning.
3. **Choose** between NAT, bridged and host-only networking for a given requirement.
4. **Compare** virtual machines with containers by isolation, start-up time and size.
5. **Explain** why cloud providers sell virtual machines and how your course VM relates to a cloud server, and **identify** free hypervisors in the light of the VMware licensing changes.

## 4. Conceptual explanation

### 4.1 Host, guest and hypervisor

Three words describe every virtualisation setup:

- The **host** is the real, physical computer: your laptop, or a server in a rack. When people say "the host OS" they mean the operating system installed directly on that hardware (Windows 11 on your laptop, for example).
- A **guest** is an operating system running inside a virtual machine. A **virtual machine (VM)** is a complete pretend computer: it has (virtual) processors, memory, a disk, a network card and a screen, and an operating system installed on it exactly as if it were real. In C01-L05 your guest will be Ubuntu 24.04 LTS.
- The **hypervisor** (also called a *virtual machine monitor*) is the software that creates the virtual machines and shares the real hardware among them. It decides which VM gets the CPU next, which part of the real RAM each VM may use, and where each VM's disk writes go.

One host can run many guests at once, and the guests do not need to be the same OS as the host or as each other. A Windows 11 host can run an Ubuntu guest and a Windows Server guest side by side.

**Why this works at all.** In C01-L03 you saw that an operating system kernel expects to be in charge: it runs in kernel mode, programs the memory management unit, and talks directly to devices. A guest kernel expects exactly the same thing. The hypervisor's job is to let each guest kernel *believe* it is in charge, while in reality the hypervisor stays in charge and every guest is confined to its own share. Early hypervisors did this with clever software tricks. Modern ones get help from the CPU (section 4.3).

**An analogy, then the accurate version.** A hypervisor is like the manager of a shared office building. Each company (guest) rents an office that looks like a complete office: its own door, desks and phone line. The companies never see each other, and the manager decides how the building's electricity, lifts and floor space are shared. The accurate version: a hypervisor is privileged software that runs below or alongside the guest kernels; it uses CPU virtualisation features to run guest code directly on the real processor at near-full speed, intercepts the operations that would let a guest touch real hardware or another guest's memory, and emulates virtual devices (disks, network cards) for the guest to use. The guests are not "rooms" in any physical sense: they are processes and memory regions that the hypervisor schedules and isolates.

### 4.2 Type 1 and type 2 hypervisors

Hypervisors are traditionally sorted into two types by **what they run on**.

**Type 1 ("bare metal").** The hypervisor runs directly on the hardware, with no general-purpose operating system underneath. It boots first and owns the CPU, memory and devices. Examples:

| Hypervisor | Who makes it | Where you meet it |
|---|---|---|
| **Hyper-V** | Microsoft | Built into Windows 11 Pro, Enterprise and Education and into Windows Server; Microsoft's cloud uses a version of it |
| **KVM** (Kernel-based Virtual Machine) | Part of the Linux kernel | Linux servers and private clouds (often with Proxmox VE or OpenStack); the basis of several large public clouds |
| **VMware ESXi** | VMware (owned by Broadcom since 2023) | Company data centres; managed with vCenter |
| **Xen** | Open-source project | Older cloud platforms and some specialised systems |

**Type 2 ("hosted").** The hypervisor is an ordinary application installed on a host operating system, plus a kernel driver it installs so that it can use the CPU's virtualisation features. The host OS stays in charge of the hardware; the hypervisor asks it for memory, files and network access like any other program. Examples: **Oracle VirtualBox** (Windows, Linux and macOS hosts), **VMware Workstation Pro** (Windows and Linux) and **VMware Fusion** (macOS), **Parallels Desktop** (macOS, commercial) and **UTM** (macOS, built on the open-source QEMU emulator or on Apple's Virtualization framework).

**Which is better?** Neither; they are for different jobs.

| | Type 1 | Type 2 |
|---|---|---|
| Typical place | Servers in data centres and clouds | Laptops and desktops |
| Performance overhead | Lowest: no host OS in the way | Slightly higher: the host OS also needs resources and schedules the hypervisor like any app |
| Ease of use | Usually managed remotely through a console or API | Install like an app, double-click a VM to see its screen |
| If the host OS crashes | There is no host OS | All VMs stop with it |
| Example in this programme | Hyper-V (if you choose it in C01-L05), KVM under cloud servers | VirtualBox and UTM in C01-L05 |

**The line is blurrier than the textbook picture.** When you switch Hyper-V on in Windows 11, the hypervisor starts *before* Windows, and your Windows desktop itself becomes a privileged virtual machine (Microsoft calls it the *root partition*) running on top of Hyper-V. That is why Hyper-V is type 1 even though you enable it from a Windows settings dialog. KVM is a module inside the Linux kernel, so a Linux server running KVM is both a general-purpose OS and a type 1 hypervisor. Don't argue about labels in an interview; explain what runs on what.

> **Why this matters on Windows (preview of C01-L05).** Several Windows 11 features run on Hyper-V's hypervisor even if you never open Hyper-V Manager: Windows Subsystem for Linux 2 (WSL2), Windows Sandbox, and the security feature Memory integrity (part of Core isolation). When that hypervisor is running, VirtualBox has to run *on top of* it through a Windows interface called the Windows Hypervisor Platform. It works, but more slowly. C01-L05 shows how to recognise and handle this.

### 4.3 Hardware-assisted virtualisation

A guest kernel wants to use privileged instructions (section 4.1). If it really ran in kernel mode on the real CPU, it could take over the machine. If it ran in user mode, its privileged instructions would fail. For years hypervisors worked around this with software techniques such as rewriting guest instructions on the fly, which was clever but slow.

Since the mid-2000s, CPUs have included **virtualisation extensions** that solve the problem in hardware:

- **Intel VT-x** and **AMD-V** (AMD also calls it SVM) on x86-64 processors add a new, even more privileged level for the hypervisor. The guest kernel runs in what *it* sees as kernel mode, at full speed, directly on the real CPU. When it does something that must be controlled (touching a device, changing certain CPU settings), the CPU automatically pauses the guest and hands control to the hypervisor, which handles the operation and resumes the guest. This switch is called a **VM exit**.
- **Second-level address translation** (Intel EPT, AMD RVI/NPT) lets the memory management unit translate addresses twice in hardware: from the guest process's virtual address to what the guest *thinks* is physical memory, then to the real physical memory the hypervisor gave that VM. Without it, the hypervisor had to maintain those translations in software.
- **ARM64** processors, including Apple Silicon and cloud ARM servers, have virtualisation built into the architecture as a separate privilege level for hypervisors. On macOS, apps do not program this directly: Apple provides the **Hypervisor framework** (low-level) and the **Virtualization framework** (a higher-level way to create Linux and macOS VMs), which UTM can use.

**Two practical consequences:**

1. **The feature must be switched on.** On many PCs, VT-x or AMD-V can be disabled in the firmware (UEFI) settings, and some manufacturers ship it disabled. A hypervisor then refuses to start 64-bit guests, with errors such as "VT-x is disabled in the BIOS" or "AMD-V is not available". C01-L05 shows how to check and enable it. Apple Silicon Macs always have it available.
2. **Guests run at near-native speed for computation.** CPU-heavy work in a VM is typically only a few per cent slower than on the host. Disk and network operations, which go through virtual devices, cost more; that is why VM disks and network cards often use special **paravirtualised** drivers that know they are talking to a hypervisor (section 4.4).

**Nested virtualisation** means running a hypervisor inside a VM (for example, Hyper-V inside a cloud VM). It is possible on many platforms but slower and not always enabled; this programme avoids needing it.

### 4.4 Virtual hardware and how it maps to the real thing

A VM's "hardware" is a set of promises the hypervisor makes and keeps using the real hardware. Here is what your Ubuntu guest will see in C01-L05, and what is really behind each part.

**Virtual CPUs (vCPUs).** You give a VM a number of vCPUs, for example 2. The guest kernel sees two processors and schedules its threads on them. On the host, each vCPU is a thread of the hypervisor that the host's scheduler (or the type 1 hypervisor's scheduler) runs on whichever real logical processor is free. Consequences:

- A vCPU is a share of time on a logical processor, not a dedicated piece of silicon. If the host is busy, the guest's vCPUs wait.
- Giving a VM more vCPUs than the host has logical processors is pointless and harmful; giving it all of them starves the host. The rule you used in C01-LAB02 (at most half the host's logical processors) leaves the host room to work.
- You can promise more vCPUs in total across all VMs than the host has logical processors, as long as they are not all busy at once. That is **over-commitment**, and it is normal in data centres, with care (C01-L06).

**Virtual RAM.** You give a VM an amount of memory, for example 4,096 MiB. The hypervisor reserves that much of the host's real RAM for the guest (some hypervisors allocate it gradually as the guest touches it). The guest's kernel manages it as its own physical memory, with its own page tables (C01-L03), and the CPU's second-level address translation keeps each guest inside its share. Consequences:

- RAM given to a running VM is not available to the host. With 16 GiB on the host and a 4 GiB VM, roughly 12 GiB remain for the host OS and your browser.
- If the VMs and host together need more RAM than exists, the host starts paging to disk and *everything* slows down dramatically (C01-L02). Some hypervisors can take memory back from a guest (Hyper-V's *Dynamic Memory*, and a technique called *ballooning* in which a driver inside the guest gives unused memory back), but the simple and safe rule for this course is: never promise more RAM than the host can spare.

**Virtual disks.** The guest sees a disk drive. On the host, that disk is normally **just a file** (or a few files) in a folder. Each hypervisor family has its own format:

| Format | Used by | Notes |
|---|---|---|
| **VDI** | VirtualBox | VirtualBox's native format |
| **VHDX** (and older VHD) | Hyper-V | Also used by Windows for other purposes, such as WSL2's disk |
| **QCOW2** ("QEMU copy-on-write") | KVM/QEMU, UTM, Proxmox | Supports internal snapshots and compression |
| **VMDK** | VMware products | Also readable by VirtualBox |

When the guest writes block 1,000 of its "disk", the hypervisor writes the data at the right place in that file. To the guest it is a real disk: it partitions it and formats it with a filesystem (C01-L07).

**Thin and thick provisioning.** A virtual disk has a **maximum size** that the guest sees (say 25 GiB). The hypervisor can create the file in two ways:

- **Thin provisioning** (VirtualBox calls it *dynamically allocated*, Hyper-V *dynamically expanding*): the file starts small and grows only as the guest writes data. A freshly created 25 GiB disk might be a file of a few megabytes; after installing Ubuntu it might be around 10 GiB. Thin disks save space and let you create VMs whose maximum sizes add up to more than your free space. The risk: if several thin disks all grow at once, the *host* disk can fill up, and then every VM on it fails at the same moment. Also, thin disk files usually **do not shrink** by themselves when the guest deletes files.
- **Thick provisioning** (VirtualBox *fixed size*, Hyper-V *fixed size*): the whole file is created at full size immediately. It can be slightly faster and can never surprise you by filling the host, but it uses all the space from day one.

For learning on a laptop, thin is the right choice (C01-L05). In production, teams choose deliberately and monitor host free space.

**Virtual network card (vNIC).** The guest sees a network card with its own hardware (MAC) address. The hypervisor connects that virtual card to a **virtual switch** or to the host's networking, according to the network mode (section 4.5). Every packet the guest sends is handed to the hypervisor, which delivers it to another VM, to the host or out through the host's real network card.

**Emulated vs paravirtualised devices.** A hypervisor can pretend to be a well-known real device (for example a common Intel network card) so that any guest OS already has a driver for it. That is **emulation**, and it is slower because the hypervisor must imitate the device's every register. Or it can offer a simpler device designed for virtual machines, which needs a special driver in the guest. That is **paravirtualisation**: Linux's `virtio` drivers, Hyper-V's integration drivers (`hv_netvsc`, `hv_storvsc`) and VirtualBox's Guest Additions are examples. Modern Linux kernels include the virtio and Hyper-V drivers already. VirtualBox's Guest Additions and UTM's SPICE tools also add conveniences such as a screen that resizes with the window and a shared clipboard (C01-L05).

### 4.5 Virtual networking modes: NAT, bridged and host-only

A VM's network card can be attached in several ways. The three you must know:

**NAT (network address translation).** The hypervisor acts as a small home router between the guest and the host's network. The guest gets a private address from the hypervisor (VirtualBox's default is `10.0.2.15`), and all its traffic leaves *as if it came from the host*. Like a home router:

- The guest can reach the internet and the local network: updates, downloads and web browsing work.
- Other computers, and by default the host itself, **cannot start a connection to the guest**. To let them in, you add a **port forwarding** rule, such as "connections to port 8080 on the host go to port 80 on the guest". C01-SV1 asks you to do exactly that.
- It works on any network (home Wi-Fi, office, hotel) without asking anyone, which makes it the right default for a laptop. Hyper-V's built-in **Default Switch** and UTM's **Shared Network** mode behave in this NAT-like way.

**Bridged.** The guest's virtual card is connected directly to the host's physical network, as if you had plugged a second computer into the same Wi-Fi or switch. The guest gets its own address from the real network's router (for example `192.168.1.57`), and any computer on that network can reach it, and it can reach them. Useful when other people's computers must reach a server in your VM. Drawbacks: it exposes the VM to everyone on that network; some networks (office, university, hotel, and many Wi-Fi setups) allow only one address per port or require registration, so bridging may simply not work there. In Hyper-V, this is an **external** virtual switch.

**Host-only.** A private network that exists only inside your computer: the host and the VMs attached to it can reach each other, but nothing outside can, and the guests cannot reach the internet through it. VirtualBox's default host-only network is `192.168.56.0/24`, with the host at `192.168.56.1`. Useful for labs where several VMs must talk to each other and to the host privately; it is often combined with a second card in NAT mode for internet access (C02 does this). Hyper-V's **internal** switch is similar; its **private** switch connects VMs to each other only, without the host.

| Need | Mode |
|---|---|
| Guest needs internet for updates; nothing needs to reach it | NAT |
| Host browser must reach a web server in the guest | NAT with port forwarding, or host-only |
| Several VMs and the host on a private lab network | Host-only (plus NAT for internet) |
| Other computers on the office LAN must reach the guest | Bridged (if the network allows it) |

You will meet addresses, ports and routers properly in C04. For now, remember the shape: NAT hides the guest behind the host, bridged puts it beside the host, host-only keeps it inside the host.

### 4.6 Snapshots and clones

Because a VM's state is a set of files, a hypervisor can do things that are impossible with a physical computer.

**Snapshot.** A snapshot freezes the VM's disk (and optionally its memory) at a moment in time so you can return to it later. Most hypervisors do this with **differencing disks**: after the snapshot, the original disk file is no longer written; every new write goes into a new, initially empty file that records only the changes. Restoring the snapshot means throwing away the changes file. That is why taking a snapshot is almost instant, and why each snapshot's changes file grows as you keep working. Your C01-L05 VM will have a snapshot called `clean-install`.

**Clone.** A clone is a new VM made from an existing one. A **full clone** copies the whole disk; it is independent but uses as much space again. A **linked clone** shares the original's disk read-only and stores only its own changes, which is quick and small but depends on the original staying intact.

**A snapshot is not a backup.** The snapshot's changes file depends on the original disk file in the same folder on the same physical disk. If that disk fails or the folder is deleted, the VM and all its snapshots are lost together. C01-L06 practises snapshots and explains backups properly; C24 covers backup design for organisations.

### 4.7 Containers: isolation without a second kernel

A virtual machine virtualises the *hardware*: each VM gets virtual devices and runs its own complete operating system, including its own kernel. That is strong isolation, but heavy: every VM boots a kernel, runs its own system services and needs its own gigabytes of disk and memory.

A **container** takes a different route. It virtualises the *operating system's view* rather than the hardware. A container is one or more ordinary processes on the host, which the host's kernel isolates so that they:

- see their own private view of the file tree (their own `/` containing just the application and the libraries it needs), their own process list and their own network interfaces (Linux **namespaces**), and
- are limited in how much CPU and memory they may use (Linux **control groups**, or **cgroups**).

There is **one kernel**, shared by all containers on the host. There is no guest OS to boot, so a container starts in about the time it takes to start its program, often well under a second. A container **image** holds only an application and its libraries, typically tens to hundreds of megabytes, compared with the gigabytes of a VM disk.

| | Virtual machine | Container |
|---|---|---|
| What is virtualised | Hardware | The OS's view (files, processes, network) |
| Kernel | Each VM has its own | All containers share the host's |
| Isolation | Strong: separated by the hypervisor and CPU features | Good but weaker: a kernel bug can affect every container |
| Start-up time | Tens of seconds to minutes (boots an OS) | Typically under a second to a few seconds (starts a process) |
| Typical size | Gigabytes (a whole OS) | Megabytes to hundreds of megabytes |
| Can run a different OS kernel | Yes: Linux on Windows, Windows on Linux | No: Linux containers need a Linux kernel |
| Typical use | Separate whole systems, different OSs, strong isolation between customers | Packaging and running many copies of applications |

**They are used together.** In the cloud, containers almost always run *inside* virtual machines: the VM gives strong isolation between customers, the containers give fast, dense packaging of applications inside each VM. On Windows and macOS, tools such as Docker Desktop run Linux containers by quietly starting a small Linux VM and running the containers in it, because Linux containers need a Linux kernel. Course C12 teaches containers in depth; for now, hold on to one sentence: **a VM has its own kernel; a container shares the host's.**

### 4.8 Cloud instances are rented virtual machines

When you create a "virtual machine", "instance" or "droplet" with a cloud provider, you are renting a VM on one of the provider's physical servers. The provider's control software picks a physical host with free capacity, creates a VM there with the vCPUs, memory, disk and network you chose, and attaches a disk image with an operating system already installed. You pay per second or per hour while it exists.

Everything in this lesson applies:

- The **hypervisor** is type 1 (AWS, Microsoft and Google have each described theirs publicly: AWS's Nitro hypervisor builds on KVM technology, Azure runs on a version of Hyper-V, and Google Compute Engine uses KVM).
- A **vCPU** on most x86 cloud instance types is one hardware thread of the host's processor, which is why prices are quoted per vCPU.
- The **disk** is a virtual disk, usually stored on a separate network storage system so it survives if the physical host fails.
- The **network** is a virtual network the provider builds for you (C04, C16).
- **Snapshots** and **images** work as in section 4.6, and are how teams back up disks and create many identical servers.

Your course VM is a small, local version of the same thing. The differences: you are the cloud provider (you own the host and the hypervisor), nobody bills you, and you see the VM's screen directly instead of connecting over the network. C16 teaches cloud computing properly.

### 4.9 VMware's licensing changes and free alternatives

You will find many tutorials that use VMware products, so you need to know what changed.

> **What changed (DEP-28a, DEP-28b).** Broadcom completed its purchase of VMware in late 2023 and changed how the products are sold. The **free edition of the ESXi hypervisor** was withdrawn on 12 February 2024; a free ESXi 8.0 version became available again from 10 April 2025 (8.0 Update 3e), with restrictions, and most organisations now buy VMware through subscription bundles. On the desktop side, **VMware Workstation Pro and Fusion Pro became free for all uses, including commercial, from 11 November 2024**; they are downloaded through Broadcom's support portal, which requires registering an account. Older guides that tell you to buy a Workstation licence or download free ESXi from the old VMware site are out of date.

For this programme we use hypervisors that are free, current and need no account:

| Host | Primary choice in C01-L05 | Also free |
|---|---|---|
| Windows 11 Home | VirtualBox 7.x | VMware Workstation Pro (Broadcom account), Multipass |
| Windows 11 Pro, Enterprise, Education | VirtualBox 7.x or Hyper-V (built in) | VMware Workstation Pro, Multipass |
| macOS on Apple Silicon | UTM (free from its website and GitHub; the Mac App Store version is a paid way to support the project) | VMware Fusion Pro (Broadcom account), VirtualBox 7.x (has an Apple Silicon build), Multipass |
| macOS on Intel | VirtualBox 7.x | VMware Fusion Pro, UTM |
| Linux | VirtualBox 7.x | KVM with virt-manager (part of most distributions), Multipass |

For servers, the common free alternatives to ESXi are **KVM**-based platforms, especially **Proxmox VE** (open source; a paid subscription adds an enterprise update repository and support), and **Hyper-V** on Windows Server.

**Two licence details worth knowing.** VirtualBox itself is open source (GPL version 3), but its optional **Extension Pack** uses a separate licence (the PUEL) that allows personal and educational use only; this course does not need the Extension Pack. **Multipass** (from Canonical) is not a hypervisor itself: it is a small tool that creates Ubuntu Server VMs with one command using whichever hypervisor suits your OS. It has no desktop, which is why the course uses it only as the low-memory fallback.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Host | The physical computer (and its OS) that runs the VMs | Hosting a web site |
| Guest | An OS running inside a VM | A guest user account |
| Virtual machine (VM) | A complete pretend computer, with virtual devices and its own OS | A container (no own kernel) |
| Hypervisor | Software that creates VMs and shares the hardware among them | An emulator (which can imitate a different CPU, much more slowly) |
| Type 1 hypervisor | Runs directly on the hardware (Hyper-V, KVM, ESXi) | "Better" (it is a different design, not a ranking) |
| Type 2 hypervisor | Runs as an application on a host OS (VirtualBox, Workstation, UTM) | "Not a real hypervisor" |
| VT-x / AMD-V | CPU extensions that let guests run directly on the CPU safely | Hyper-Threading (more hardware threads) |
| vCPU | A virtual processor, run as a thread on a host logical processor | A physical core reserved for the VM |
| Virtual disk (VDI, VHDX, QCOW2, VMDK) | A file on the host that the guest sees as a disk | A partition on the host's disk |
| Thin provisioning | Virtual disk file grows only as data is written | Compression |
| NAT / bridged / host-only | Hide the guest behind the host / put it beside the host on the real network / keep it on a private network inside the host | Firewall rules |
| Snapshot | Saved point-in-time state of a VM to return to | Backup (a separate, independent copy) |
| Clone | A new VM copied (full) or derived (linked) from another | Snapshot |
| Container | Isolated processes sharing the host's kernel | A lightweight VM |
| Paravirtualised driver | Guest driver that knows it talks to a hypervisor (virtio, Hyper-V integration, Guest Additions) | Emulated device |

## 5. Architecture and working principles

```mermaid
%% C01-D04 Type 1 vs type 2 hypervisors and containers
flowchart TB
    subgraph T1["Type 1 hypervisor: Hyper-V, KVM, ESXi"]
      direction TB
      A1["VM 1<br/>guest kernel + apps"] --> H1
      A2["VM 2<br/>guest kernel + apps"] --> H1
      H1["Hypervisor<br/>(owns the hardware)"] --> HW1["Physical hardware<br/>CPU, RAM, disk, NIC"]
    end
    subgraph T2["Type 2 hypervisor: VirtualBox, VMware Workstation, UTM"]
      direction TB
      B1["VM 1<br/>guest kernel + apps"] --> H2
      B2["VM 2<br/>guest kernel + apps"] --> H2
      H2["Hypervisor application<br/>+ its kernel driver"] --> OS2["Host OS kernel<br/>Windows, macOS, Linux"]
      OS2 --> HW2["Physical hardware<br/>CPU, RAM, disk, NIC"]
    end
    subgraph C3["Containers: Docker, Podman (detail in C12)"]
      direction TB
      RT["Container runtime<br/>(starts and stops containers)"] -.-> C1
      RT -.-> C2
      C1["Container 1<br/>app + libraries"] --> K3
      C2["Container 2<br/>app + libraries"] --> K3
      K3["One shared Linux kernel<br/>(namespaces, cgroups)"] --> HW3["Hardware, or a VM"]
    end
```

*Figure C01-D04: type 1 and type 2 hypervisors and containers, each stack read from the top (what you run) down to the hardware. Solid arrows mean "runs on".*

1. **Type 1:** the hypervisor is the first thing that boots and the only software that controls the hardware directly. Each VM brings its own guest kernel; the hypervisor schedules the VMs' vCPUs on the real logical processors and keeps their memory separate with CPU features.
2. **Type 2:** the host OS boots first and owns the hardware. The hypervisor is an application plus a kernel driver that uses VT-x/AMD-V. When a guest needs the disk or network, the request travels from the guest kernel to the hypervisor application and then, through ordinary system calls, to the host kernel. That extra hop is the main source of overhead.
3. **Containers:** there is no hypervisor and no guest kernel. The container runtime asks the one Linux kernel to start the application's processes inside namespaces (private views of files, processes and network) and cgroups (resource limits). Each container's application makes system calls directly to the shared kernel.
4. The bottom box of the container stack says "hardware, or a VM" because containers very often run inside a VM: that is how cloud container platforms and Docker Desktop work.

*Alt text: Three stacks side by side, each read from the bottom up. Type 1: virtual machines run on a hypervisor that runs directly on the hardware. Type 2: virtual machines run on a hypervisor application inside a host operating system. Containers: isolated application processes share the host's single kernel, with no guest operating system.*

**Following one disk write through a type 2 setup.** Your Ubuntu guest saves a file in C01-L07:

1. The text editor in the guest makes a `write` system call to the **guest kernel** (C01-L03).
2. The guest kernel's filesystem decides which blocks of its "disk" to write and tells its disk driver (a paravirtualised or emulated controller).
3. The driver's access to the virtual controller causes a **VM exit**: the CPU stops the guest and runs the hypervisor.
4. The **hypervisor** translates "block 81,920 of the virtual disk" into "this position in the file `c01-ubuntu.vdi`" and asks the **host kernel** to write it, through an ordinary system call.
5. The host kernel writes to the host's real SSD through its own NVMe driver, then the hypervisor resumes the guest, which reports "saved".

Every layer did the job you learned about in C01-L03; virtualisation simply added a second kernel and a hypervisor in the middle. When a VM's disk is slow, each of those layers is a place to look.

## 6. Real-world engineering examples

**Consolidating a server room.** A logistics company runs eight physical servers, each averaging under 10% CPU. An engineer measures each server's real peak CPU, memory and disk use, then plans two new hosts running a type 1 hypervisor with enough capacity for all eight workloads plus the loss of one host. The eight become VMs; the old hardware is retired. Power and support costs drop, and maintenance no longer means downtime, because VMs can be moved to the other host first. The skill used is the one you practised in C01-LAB02: measuring resources and adding them up with headroom.

**A test environment per pull request.** A development team's continuous integration system (C11) creates a fresh VM for each automated test run, from a saved image, runs the tests, collects the results and deletes the VM. Each run starts from an identical, clean machine, so a test that passes cannot be relying on leftovers from yesterday. Snapshots and images (section 4.6) make this cheap; containers (C12) make it even cheaper, and many teams now use them for the same purpose.

**Mixed operating systems on one laptop.** A support engineer at a software vendor must reproduce customer problems on Windows Server 2022, Windows Server 2025, Ubuntu 22.04 and Ubuntu 24.04. Instead of four computers, they keep four VMs on a laptop, each with a snapshot named after the customer's configuration. Restoring a snapshot takes seconds, so they can test a fix, roll back and test again. The limit they hit is RAM: four VMs of 4 GiB each will not run at once on a 16 GiB laptop, so they run two at a time.

## 7. Technical demonstration

These read-only commands show whether your computer supports hardware virtualisation and whether a hypervisor is already running. None changes anything. You will act on the answers in C01-L05.

### 7.1 Windows 11 (PowerShell)

```powershell
# Windows 11, PowerShell (no administrator rights needed)
Get-CimInstance Win32_Processor | Select-Object Name, VirtualizationFirmwareEnabled, SecondLevelAddressTranslationExtensions
Get-CimInstance Win32_ComputerSystem | Select-Object HypervisorPresent
```

Output captured on a Windows 11 laptop while this lesson was written:

```text
Name                                    : 12th Gen Intel(R) Core(TM) i5-1235U
VirtualizationFirmwareEnabled           : False
SecondLevelAddressTranslationExtensions : False

HypervisorPresent : True
```

This looks contradictory, and it is a trap worth understanding. `HypervisorPresent : True` means a hypervisor is **already running** underneath Windows. On this laptop it is there because Memory integrity (a security feature built on Hyper-V's hypervisor) is switched on. Windows itself is then running as the hypervisor's privileged guest, and the hypervisor hides the CPU's virtualisation features from it, so the two `False` lines describe what *Windows* can see, not what the CPU can do. The `systeminfo` command says so explicitly:

```powershell
# Windows 11, PowerShell or Command Prompt
systeminfo | Select-String "Hyper-V Requirements"
```

```text
Hyper-V Requirements:      A hypervisor has been detected. Features required for Hyper-V will not be displayed.
```

How to read the combinations:

| HypervisorPresent | VirtualizationFirmwareEnabled | Meaning |
|---|---|---|
| False | True | Virtualisation is enabled in firmware and no hypervisor is running yet. Any hypervisor will work |
| False | False | Virtualisation is probably disabled in the firmware (UEFI) settings. C01-L05 shows how to enable it |
| True | (any) | A hypervisor is already running (Hyper-V, or a feature built on it). Hardware virtualisation is necessarily available. Hyper-V will work; VirtualBox will run through the Windows Hypervisor Platform (C01-L05) |

Task Manager shows a simpler version: **Performance → CPU**, line **Virtualization: Enabled** (or, when a hypervisor is running, a note that a hypervisor has been detected).

### 7.2 Linux (Ubuntu 24.04)

These outputs show the format and could not be captured while writing this lesson; your values will differ.

```bash
# Linux: does the CPU offer hardware virtualisation?
lscpu | grep -iE '^(Virtualization|Hypervisor vendor)'
systemd-detect-virt
```

On a physical computer with an Intel CPU:

```text
Virtualization:                       VT-x
none
```

Inside a VM (for example your Ubuntu guest in C01-L05, running on VirtualBox):

```text
Hypervisor vendor:                    KVM
oracle
```

`lscpu` reports `VT-x` or `AMD-V` when the CPU offers virtualisation to this OS. Inside a guest it reports a **Hypervisor vendor** instead. Notice that it can say `KVM` even under VirtualBox: VirtualBox presents a KVM-compatible paravirtualisation interface to Linux guests by default, so the guest kernel recognises it that way. `systemd-detect-virt` looks at more evidence and names the product: `none` on physical hardware, `oracle` for VirtualBox, `microsoft` for Hyper-V, `kvm` or `qemu` for KVM/QEMU, `apple` for Apple's Virtualization framework, and names such as `docker` or `wsl` for containers and WSL. It is a quick way to answer "am I on a VM?" when you log in to an unfamiliar server.

The raw evidence is in `/proc/cpuinfo`: the `vmx` flag means Intel VT-x, `svm` means AMD-V:

```bash
grep -cE 'vmx|svm' /proc/cpuinfo
```

The number is the count of logical processors that report the flag; `0` means virtualisation is unavailable or disabled in the firmware.

### 7.3 macOS

Could not be run while writing this lesson; output illustrates the format.

```bash
# macOS Terminal
sysctl kern.hv_support
uname -m
```

```text
kern.hv_support: 1
arm64
```

`1` means macOS's Hypervisor framework can be used. Every Apple Silicon Mac reports `arm64` and supports virtualisation; such a Mac needs **arm64** guest operating systems (C01-L02), which is why C01-L05 uses the arm64 Ubuntu image on Apple Silicon.

### 7.4 Any OS: adding up what you promise (Python 3)

Before creating VMs, engineers add up what they are promising against what the host has. This short script does that for a host with 16 logical processors, 32 GiB of RAM and 400 GiB of free disk. Save it as `overcommit.py` and run it with `py overcommit.py` (Windows) or `python3 overcommit.py` (macOS/Linux):

```python
# Plan VMs on one host and report how much of each resource is promised.
host = {"threads": 16, "ram_gib": 32, "free_disk_gib": 400}
vms = [
    # name,        vCPUs, RAM GiB, max disk GiB
    ("ubu1",        2,     4,      40),
    ("ubu2",        2,     4,      40),
    ("rocky1",      2,     4,      40),
    ("winsrv1",     4,     8,      60),
]

vcpus = sum(v[1] for v in vms)
ram = sum(v[2] for v in vms)
disk = sum(v[3] for v in vms)

print(f"vCPUs promised: {vcpus} of {host['threads']} threads "
      f"(ratio {vcpus / host['threads']:.2f} : 1)")
print(f"RAM promised:   {ram} GiB of {host['ram_gib']} GiB, "
      f"{host['ram_gib'] - ram} GiB left for the host")
print(f"Disk promised:  {disk} GiB (thin) against {host['free_disk_gib']} GiB free, "
      f"{disk / host['free_disk_gib']:.0%} if every disk fills up")
```

Output (Python 3.13):

```text
vCPUs promised: 10 of 16 threads (ratio 0.62 : 1)
RAM promised:   20 GiB of 32 GiB, 12 GiB left for the host
Disk promised:  180 GiB (thin) against 400 GiB free, 45% if every disk fills up
```

**What to notice:**
- The vCPU ratio is below 1 : 1, so even if all four VMs are busy at once they cannot starve the host's processors. (10 ÷ 16 is exactly 0.625; Python's rounding to two places shows 0.62.)
- 12 GiB of RAM stays with the host, comfortably more than the 4 GiB or so the host OS and a browser need.
- The thin disks could grow to 180 GiB in total. That fits in 400 GiB, but snapshots add more on top (section 4.6), so watch the host's free space.
- Change the numbers to your own C01-LAB02 inventory and planned VM to check your plan.

**Common errors:** `IndentationError` means the lines inside `vms = [ ... ]` or the `print` calls were indented inconsistently after copying; re-type the leading spaces. `ZeroDivisionError` means you set `threads` or `free_disk_gib` to 0.

## 8. Hands-on lab

This is a concept lesson: it has no separate lab folder. Its practical work is the **mapping exercise** below (about 20 minutes), and the build itself follows in C01-L05.

- **Objective:** describe your own computer as a virtualisation host and map three requirements to the right settings.
- **Environment and cost:** your own computer, read-only commands from section 7; free.
- **Steps:**
  1. Run the commands from section 7 for your OS and record: does the CPU support hardware virtualisation; is it enabled; is a hypervisor already running?
  2. From your C01-LAB02 inventory, copy your logical processor count, RAM and free disk space.
  3. Draw your planned C01-L05 setup as a stack, like one column of Figure C01-D04: your hardware, your host OS (or not, if you will use Hyper-V), the hypervisor you expect to use and its type, the Ubuntu guest with the vCPUs and RAM from your plan, and the virtual disk file with its format (VDI, VHDX or QCOW2) and maximum size.
  4. For each requirement, write the network mode you would choose and one sentence why: (a) the VM must download updates; (b) your host's browser must open a web page served from the VM; (c) a classmate on the same Wi-Fi must open that page.
  5. Write one sentence on what would change if, instead of a VM, you ran the same web page in a container on your host.
- **Validation:** your drawing labels every layer and states a type (1 or 2); your network answers match the table in section 4.5; your container sentence mentions the shared kernel. Model answers are at the end of [`../exercises/L04_answers.md`](../exercises/L04_answers.md).
- **Troubleshooting:** if your Windows output shows `HypervisorPresent : True`, read the table in section 7.1 before concluding that virtualisation is disabled. If `grep -cE 'vmx|svm' /proc/cpuinfo` prints `0` on a Linux host, virtualisation is probably disabled in the firmware; note it for C01-L05.
- **Cleanup:** nothing to clean up; keep the drawing in your lab notebook.

## 9. Common mistakes and troubleshooting

| Symptom or claim | What is really going on | What to do |
|---|---|---|
| "VT-x is disabled in the BIOS" or "AMD-V is not available" when starting a VM | Hardware virtualisation is switched off in the firmware, or another hypervisor holds it | Check section 7's commands; enable it in UEFI settings (C01-L05); on Windows, check whether a hypervisor is already running |
| Windows shows `VirtualizationFirmwareEnabled: False` but Hyper-V works | A hypervisor is already running and hides the CPU features from Windows | Read `HypervisorPresent` and `systeminfo` (section 7.1); nothing is wrong |
| VirtualBox VMs are very slow on Windows; a green turtle icon appears in the VM's status bar | VirtualBox is running on top of Hyper-V's hypervisor through the Windows Hypervisor Platform | Acceptable for this course; C01-L05 explains how to choose between this and switching the Windows features off |
| "I gave the VM 8 vCPUs on a 4-thread laptop and it got slower" | More vCPUs than real logical processors means the guest's threads queue for the same hardware | Give at most half the host's logical processors |
| Host freezes or swaps heavily while a VM runs | Host RAM over-committed: VM RAM plus host needs exceed physical RAM | Reduce the VM's RAM; close host applications; follow your C01-LAB02 plan |
| Host disk suddenly full; all VMs pause or fail | Thin-provisioned disks and snapshots grew until the host disk filled | Delete old snapshots, move VM files to a larger disk, and monitor free space |
| Host browser cannot reach a server running in a NAT VM | NAT blocks incoming connections | Add a port-forwarding rule or use host-only networking |
| A VM in bridged mode gets no network address | The network (office, hotel, some Wi-Fi) does not accept extra devices | Use NAT (with port forwarding) instead |
| "We use containers, so we don't need to patch the host" | Containers share the host's kernel; a kernel hole affects every container | Patch hosts and container images |
| An old tutorial says to download free ESXi or buy Workstation | Written before the 2024-2025 VMware changes | Follow section 4.9; use the course's hypervisors |

**Security habits:** treat each VM as a separate computer that needs updates; prefer NAT over bridged on networks you don't control; don't keep the only copy of anything important inside a VM (a snapshot is not a backup).

## 10. Best practices

- **Size from measurements, not from hope.** Know the host's logical processors, RAM and free disk, and leave the host enough to keep working (your C01-LAB02 rules). In data centres, engineers plan for the loss of one host so the rest can absorb its VMs.
- **Start small and grow.** It is easy to add vCPUs or RAM to a VM later (C01-L06) and wasteful to over-provision from the start.
- **Use thin disks for labs, and watch the host.** Thin provisioning is convenient; monitor the host's free space and delete snapshots you no longer need.
- **Name and document every VM.** Name, purpose, OS version, resources, network mode and snapshots go in your lab notebook, the same way production teams record them in an inventory.
- **Use paravirtualised drivers and the guest tools.** virtio, Hyper-V integration drivers and VirtualBox Guest Additions make disks and networks faster and the desktop easier to use.
- **Pick the isolation you need.** Use VMs when you need a different OS, a different kernel or strong separation (for example between customers); use containers to package and run many copies of applications quickly (C12). Many systems use both.
- **Keep licences in view.** Check a hypervisor's licence and download terms before building a lab or a business on it; they change (section 4.9).

## 11. Knowledge check

1. **(Multiple choice)** Which of these is a type 2 hypervisor?
   a) VMware ESXi b) KVM c) Oracle VirtualBox d) Microsoft Hyper-V
2. **(Multiple choice)** You create a VM with a 50 GiB dynamically allocated virtual disk and install a small OS that uses 8 GiB. Roughly how much space does the virtual disk file take on the host?
   a) 50 GiB b) About 8 GiB c) 0 GiB d) 58 GiB
3. **(Multiple choice)** Which statement about containers is correct?
   a) Each container boots its own kernel b) Containers on a host share the host's kernel c) Containers need VT-x to start d) A Linux container can run natively on the Windows NT kernel
4. **(Conceptual)** Explain what a hypervisor does, and the difference between type 1 and type 2, in three or four sentences, with one example of each.
5. **(Conceptual)** A VM has 2 vCPUs and 4 GiB of RAM. Describe what each of those really is on the host, and what happens to the host if you give the VM more RAM than the host can spare.
6. **(Scenario)** You are running a web server in an Ubuntu VM on your laptop. (a) Your host's browser must reach it; (b) later, a colleague on the office network must reach it too; (c) the VM must always be able to download updates. For each, name a network mode or setting and explain why.
7. **(Scenario)** A manager asks: "Why do we pay a cloud provider for virtual machines instead of buying servers?" Give two reasons from this lesson, and explain how your course VM is similar to and different from a cloud server.
8. **(Practical)** On Windows, `Get-CimInstance Win32_ComputerSystem` shows `HypervisorPresent : True` and `Win32_Processor` shows `VirtualizationFirmwareEnabled : False`. Is hardware virtualisation disabled? Explain what is happening.
9. **(Scenario)** A colleague finds a 2022 tutorial that says "download the free ESXi hypervisor from VMware's website and buy VMware Workstation Pro for your desktop". What has changed, and what would you suggest for a free lab on a Windows 11 Home laptop?

Answers with explanations (and model answers to the section 8 mapping exercise): [`../exercises/L04_answers.md`](../exercises/L04_answers.md)

## 12. Practical assignment

**Plan a training workstation for Brewbase.** Brewbase's trainer has a desktop PC to run a Linux and Windows course for new IT staff. The PC runs Windows 11 Pro and has 8 cores with 16 logical processors, 32 GiB of RAM and a "1 TB" NVMe SSD with **600 GB** (decimal) free. The trainer wants:

- four Ubuntu Server 24.04 VMs, each with 2 vCPUs, 4 GiB of RAM and a 40 GiB virtual disk;
- one Windows Server 2025 evaluation VM with 4 vCPUs, 8 GiB of RAM and a 60 GiB virtual disk;
- all five VMs to talk to each other and to the PC on a private network;
- every VM to download updates;
- trainees' laptops on the office network to open a web page served by one of the Ubuntu VMs;
- and, for one demonstration, ten identical copies of a small web application started in a few seconds.

**Requirements:**

1. Choose a hypervisor for this PC, state whether it is type 1 or type 2, and give two reasons. Mention one consequence for any other hypervisor the trainer might install.
2. Calculate the total vCPUs, RAM and maximum virtual disk space promised, compare each with the host, and state whether any resource is over-committed. Give the disk total in both GiB and GB.
3. Say whether you would use thin or thick provisioning, and name the one risk of your choice and how you would watch for it.
4. Design the networking: for each of the three network requirements, name the mode (or setting) and explain why. Draw a simple sketch showing the PC, the VMs and the office network.
5. Recommend VMs or containers for the ten copies of the web application, with two reasons from the comparison table in section 4.7.
6. The trainer's colleague suggests VMware Workstation Pro instead. Write two sentences on whether that is allowed and free in 2026, and what the trainer would need to do to get it.

**Acceptance criteria:**

- The hypervisor choice is available on Windows 11 Pro, its type is correct, and the reasons refer to this host.
- The vCPU, RAM and disk totals are correct, with units, and the over-commitment conclusion follows from them.
- Each network requirement is met by a mode that actually provides it (check against section 4.5).
- The container recommendation mentions the shared kernel or start-up time and size.
- The VMware answer reflects the licensing change of November 2024.

Hints (open only after a real attempt): [`../exercises/L04_hints.md`](../exercises/L04_hints.md) · Reference solution (open last): [`../exercises/L04_solution.md`](../exercises/L04_solution.md)

## 13. Lesson summary

- A **hypervisor** creates virtual machines and shares the real hardware among them; the **host** is the physical computer, each **guest** is an OS inside a VM.
- **Type 1** hypervisors (Hyper-V, KVM, ESXi) run directly on the hardware; **type 2** (VirtualBox, VMware Workstation, UTM) run as applications on a host OS. On Windows, enabling Hyper-V turns Windows itself into a privileged guest.
- **VT-x/AMD-V** (and ARM's built-in support) let guests run directly on the CPU at near-native speed; they must be enabled in firmware on many PCs.
- A **vCPU** is time on a host logical processor; **virtual RAM** is reserved host memory; a **virtual disk** is a file (VDI, VHDX, QCOW2, VMDK), usually **thin-provisioned**; a **virtual NIC** connects to the hypervisor's network.
- **NAT** hides the guest behind the host (outgoing only, unless you forward ports); **bridged** puts it on the real network; **host-only** keeps it on a private network inside the host.
- **Snapshots** record changes in differencing files and are quick to restore, but they are **not backups**; **clones** copy a VM.
- **Containers** are isolated processes sharing the host's kernel: faster to start and smaller, with weaker isolation than VMs.
- **Cloud instances** are rented VMs on type 1 hypervisors. VMware's licensing changed in 2024-2025; this course uses free hypervisors that need no account.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short, plain-language explainers on virtualisation, hypervisors and containers. Vendor-written, so product examples are Red Hat's.
- [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/) (Remzi and Andrea Arpaci-Dusseau, University of Wisconsin-Madison): free textbook; its appendix on virtual machine monitors goes deeper into how hypervisors trap and emulate.
- [Tech Fundamentals](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill; free with registration): includes clear lessons on virtualisation and containers before cloud study.
