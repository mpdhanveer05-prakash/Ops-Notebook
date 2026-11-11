---
id: C01-L02
course: C01
module: C01-M1
title: Inside the machine - CPU, memory, storage and I/O
level: beginner
type: hands-on
estimated_minutes: 90
prerequisites: [C01-L01]
environment: local
cost: "Free"
tools: ["Windows 11: Task Manager, System Information (msinfo32), PowerShell 5.1 or later", "macOS: About This Mac, System Information, Activity Monitor", "Linux desktop: lscpu, free, lsblk, df (installed by default on Ubuntu 24.04)", "A text editor or spreadsheet"]
diagrams: [C01-D02]
labs: [C01-LAB02]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Inside the machine - CPU, memory, storage and I/O

## 1. Lesson introduction

In C01-L01 you saw that a computer turns everything into numbers and runs instructions in a fetch-decode-execute loop. This lesson opens the case and looks at the physical parts that hold those numbers and run those instructions, and at why each one is fast or slow, large or small, temporary or permanent.

Why care? In a few lessons you will build a virtual machine (VM), a pretend computer inside your real one, and must answer "How many CPUs? How much memory? How big a disk?" Too little and the VM crawls; too much and your computer freezes. Later the questions return with money attached:

- "The database server has 32 cores but queries are slow. Do we need more CPU?" (Often not: the disk is the bottleneck. Section 4.4.)
- "This cloud server is cheaper on ARM. Can we just switch?" (Not without checking your software. Section 4.2.)
- "A server 300 km away has frozen. Do we have to drive there?" (Not if it has out-of-band management. Section 4.8.)

**The problem this lesson solves:** without a picture of the hardware, spec sheets, monitoring graphs and VM settings are jargon. With it, you can read your computer's specifications, explain why a program is slow, and decide how much of a machine you can safely give a VM. You will finish with an inventory of your computer and a justified plan for the VM you build in C01-L05.

## 2. Prerequisites

- You can convert between bytes, GB and GiB ([C01-L01](L01_What_A_Computer_Does_With_Data_And_Instructions.md), section 4.5).
- You can describe the fetch-decode-execute cycle and the roles of memory and storage (C01-L01, sections 4.7 and 5).

**Self-check:**
1. Is a "16 GB" memory module more likely to hold 16 × 10⁹ or 16 × 2³⁰ bytes?
2. Why must a program be copied from storage into memory before the CPU can run it?
3. What does "3 GHz" tell you about a CPU, and what does it *not* tell you?

Questions 1 and 3 are answered in this lesson.

## 3. Learning objectives

After this lesson you will be able to:

1. **Identify** the CPU model, core and thread count, RAM size and storage type of your own computer, using the operating system's own tools.
2. **Explain** why RAM is fast but temporary and storage is slow but persistent, using the memory hierarchy and rough latency figures.
3. **Compare** HDD, SATA SSD and NVMe SSD storage by speed, cost and typical use.
4. **Contrast** a laptop with a rack server and **name** the components servers add (redundant power supplies, ECC memory, remote management).
5. **Read** a hardware specification sheet and **decide** how much CPU, RAM and disk can safely be given to a virtual machine.

## 4. Conceptual explanation

### 4.1 The main parts

Open almost any computer, from a phone to a data-centre server, and you find the same cast:

| Part | Job |
|---|---|
| **CPU** (central processing unit, "processor") | Runs instructions |
| **RAM** (random-access memory, "memory") | Holds the instructions and data in use right now |
| **Storage** (SSD or hard disk) | Keeps files when the power is off |
| **I/O devices** | Move data in and out: keyboard, screen, network card, USB ports, camera |
| **GPU** (graphics processing unit) | Draws the screen; also does massively parallel maths |
| **Motherboard** | The main circuit board that every other part plugs into |
| **Power supply (PSU)** | Converts mains electricity or battery power into the voltages the parts need |

**I/O** means input/output: any movement of data between the CPU and memory on one side and everything else (including storage and the network) on the other. Engineers call a program **I/O-bound** when it spends most of its time waiting for a disk or network, and **CPU-bound** when it spends most of its time calculating. Telling the two apart is one of the most useful diagnostic skills you will learn.

### 4.2 The CPU: cores, threads, clock speed, cache and architecture

**Cores.** A **core** is one complete instruction-running engine with its own fetch-decode-execute machinery. A laptop CPU has roughly 4-16 cores, a server CPU from 16 to well over 100. Eight cores can genuinely run eight streams of instructions at the same moment. The chip holding the cores sits in a **socket**; laptops have one, many servers two.

**Hardware threads.** While a core waits for data, parts of it sit idle. Many CPUs let one core keep **two** instruction streams going and fill those idle moments from the other one. Each stream is a **hardware thread**; the technique is **simultaneous multithreading (SMT)**, which Intel brands Hyper-Threading. The operating system treats each hardware thread as a separate CPU: Windows calls them **logical processors**, Linux counts them as `CPU(s)`. Two threads sharing a core are not as fast as two cores; the gain is often modest.

> A hardware thread is a slot in the CPU. A **software thread** (C01-L08) is a stream of work inside a running program, which the operating system places onto hardware threads.

**Hybrid CPUs.** Many recent CPUs mix large **performance cores** (P-cores) with small, power-saving **efficiency cores** (E-cores): Apple Silicon and many Intel Core CPUs from the 12th generation onwards, for example. Then threads are not simply "cores × 2". The Intel Core i5-1235U in a business laptop has 2 P-cores with two threads each and 8 E-cores with one thread each: **10 cores, 12 threads**, exactly what Windows reports in section 7. Apple Silicon has no SMT, so its thread count equals its core count.

**Clock speed.** The clock rate is measured in **gigahertz (GHz)**, billions of cycles per second. Spec sheets give a **base** clock the CPU can sustain under heavy load and a **boost** ("turbo", "up to") clock for short bursts while it is cool. The i5-1235U's P-cores run at a base of 1.3 GHz and, by Intel's specification, boost up to 4.4 GHz. GHz alone does not rank CPUs: a modern core does far more per cycle than one from ten years ago. Compare CPUs with benchmarks of the work you care about.

**Cache.** Fetching data from RAM takes around 100 nanoseconds (ns), which at 3 GHz is about 300 cycles of a core doing nothing. So the CPU keeps copies of recently used data in small, very fast on-chip memory called **cache**:

| Level | Typical size | Shared? | Rough access time |
|---|---|---|---|
| L1 | 32-64 KiB for data, similar for instructions | One per core | About 1 ns |
| L2 | 256 KiB to 2 MiB | Per core or small group of cores | A few ns |
| L3 | A few MiB to tens of MiB (more on some servers) | All cores | About 10-20 ns |

Finding data in cache is a **cache hit**; missing it means waiting for RAM. You never manage cache yourself, but it is why programs that read memory in order run faster than ones that jump around.

**Architecture: x86-64 and ARM64.** Instructions are numbers (C01-L01). *Which* number means "add" or "jump" is fixed by the CPU's **instruction set architecture (ISA)**. A program built for one ISA means nothing to a CPU with another. Two matter to you:

| ISA | Other names | Found in |
|---|---|---|
| **x86-64** | amd64, x64, x86_64 | Most Windows PCs, Intel Macs, most servers for decades |
| **ARM64** | aarch64, arm64 | Phones, Apple Silicon Macs, Windows on ARM laptops, and a growing share of cloud servers: AWS Graviton, Google Axion and Microsoft Azure Cobalt are ARM-based |

Consequences: Apple Silicon Macs need the **arm64** Ubuntu image in C01-L05; an amd64-only program or container image fails on ARM with `exec format error` (C12); and cheaper cloud ARM servers are usable only once all your software has ARM64 builds (C16-C19). Translators such as macOS's Rosetta 2 run some x86-64 apps on ARM at a speed cost, but a hypervisor runs a guest at full speed only when the guest matches the host's architecture (C01-L04).

### 4.3 RAM: capacity, volatility and ECC

**RAM** holds the CPU's working set: the instructions of every running program, open documents, the database's busiest rows, the operating system itself. "Random access" means any byte can be read about as fast as any other.

**Capacity.** Memory modules come in powers of two: a "16 GB" module holds 16 × 2³⁰ = 17,179,869,184 bytes, really 16 GiB. (The memory industry kept using GB for 2³⁰; disk makers did not.) Typical sizes: 8-32 GB in laptops, 128 GB to several TB in servers. When programs need more memory than exists, the operating system moves less-used pieces out to storage (**swapping** or **paging**, C01-L03). Storage is far slower, so a machine that swaps heavily feels like it is wading through mud. Too little RAM is one of the commonest reasons a VM is "extremely slow" (you will diagnose it in C01-L06).

**Volatility.** RAM stores bits as tiny electrical charges that leak away and must be refreshed many times a second. Cut the power and everything is gone within moments: RAM is **volatile**. That is why you press Save, why databases write to disk before confirming an order, and why data centres have batteries and generators (C01-L17).

**Types.** **DDR4** and **DDR5** are generations (a motherboard takes one); **LPDDR5** is low-power memory soldered to laptop boards, so never upgradable. Speed is quoted in megatransfers per second, such as 3200 MT/s.

**ECC memory.** Very rarely a bit in RAM flips by itself (electrical noise, cosmic rays, a weak cell). On a laptop that might crash a program once in a long while. On a server holding financial records, a silently wrong bit is unacceptable. **Error-correcting code (ECC)** memory stores extra check bits (typically 8 for every 64 data bits) so the memory controller can **correct** any single-bit error, **detect** a two-bit error, and **log** each event so a failing module can be replaced early. Servers almost always use ECC; most laptops do not.

> **Watch out:** DDR5 chips have internal *on-die ECC*, which fixes some errors inside each chip but does not protect data on its way to the CPU or report errors. "DDR5" on a spec sheet does not mean "ECC memory".

### 4.4 Storage: HDD, SATA SSD and NVMe SSD

**Storage** is **persistent** (non-volatile): it keeps its contents with the power off. It is much larger and cheaper per byte than RAM, and much slower.

**Hard disk drive (HDD).** Metal platters spin (commonly 5,400 or 7,200 revolutions per minute) under a moving read/write head. A random read needs a **seek** (moving the head, several milliseconds) and **rotational latency** (waiting for the right spot to come round). At 7,200 rpm the platter turns 120 times a second, so a revolution takes 8.33 ms and the average wait is half that, about 4.2 ms. With the seek, a random read costs roughly 5-15 ms, limiting an HDD to about **100-200 random reads per second**. Reading one long file in order is much faster (often 150-250 MB/s). HDDs are by far the cheapest per terabyte.

**Solid-state drive (SSD).** An SSD stores bits as charge trapped in **flash** memory chips, with no moving parts; a controller spreads the writes so the cells wear evenly. A random read takes tens to about a hundred microseconds (µs), around a hundred times faster than an HDD, and an SSD handles tens or hundreds of thousands of random reads per second. SATA and NVMe SSDs use similar flash; the difference is the **connection**:

- **SATA** was designed for hard disks. Its current version signals at 6 gigabits per second; after encoding overhead (10 bits on the wire per 8 bits of data) that leaves at most 600 MB/s. A good SATA SSD reaches about 550 MB/s and cannot go faster.
- **NVMe** (Non-Volatile Memory Express) is a protocol designed for flash, carried over **PCIe** (section 4.5). An NVMe SSD on four PCIe lanes can theoretically move about 3.9 GB/s (PCIe 3.0), 7.9 GB/s (4.0) or 15.8 GB/s (5.0), and handle many requests in parallel, which matters for databases and VM hosts.

| | HDD | SATA SSD | NVMe SSD |
|---|---|---|---|
| Sequential speed (typical) | 150-250 MB/s | About 500-550 MB/s | About 3,000-14,000 MB/s |
| Random reads per second | 100-200 | Tens of thousands | Hundreds of thousands or more |
| Random access time | Roughly 5-15 ms | Roughly 0.1 ms | Roughly 0.02-0.1 ms |
| Cost per TB | Lowest by a wide margin | Higher | Similar to SATA SSD, or a little more |
| Typical use | Backups, archives, bulk files, NAS boxes | Upgrading old PCs, server boot drives | Laptop system drives, databases, VM hosts |

These are typical ranges, and prices change monthly; remember the relationships, not the exact figures.

> **M.2 is a shape, not a speed.** An M.2 stick can be NVMe *or* SATA, and some M.2 slots accept only one. Look for "NVMe" or "PCIe" on the spec sheet.

### 4.5 The motherboard, buses, PCIe, USB and the network interface

**The motherboard** holds the CPU socket (or a soldered CPU), memory slots, connectors for storage and expansion cards, USB and audio controllers, and a small chip of **firmware** (UEFI) that starts the computer (C01-L03). On laptops most parts are soldered on.

**A bus** is a data path between parts of the computer. The ones you will meet:

- **The memory bus** connects the CPU to RAM.
- **PCIe (PCI Express)** connects the CPU to fast devices: NVMe SSDs, graphics cards, network cards. A link is built from **lanes** (x1, x4, x8, x16), and each generation roughly doubles the speed per lane: about 1 GB/s per lane in each direction for PCIe 3.0, 2 GB/s for 4.0, 4 GB/s for 5.0. Server CPUs have many more lanes, so they can host many more fast drives and network cards.
- **SATA** connects hard disks and SATA SSDs.
- **USB** connects external devices at 480 Mbit/s (USB 2.0) up to 40 or 80 Gbit/s (USB4). USB-C is a connector shape, not a speed.

**The network interface card (NIC)** connects the computer to a network by Ethernet cable or Wi-Fi. Each NIC has a hardware **MAC address** (C04). Speeds are in bits per second: laptops have 1 or 2.5 Gbit/s Ethernet, servers 10-100 Gbit/s. Divide by 8 for bytes: 1 Gbit/s is at most 125 MB/s, slower than one SATA SSD.

**How the CPU and a device cooperate.** Each device has a **controller**. The operating system's **driver** for it (C01-L03) gives it a job such as "read these blocks into this area of RAM". The controller copies the data straight into memory (**direct memory access**, DMA) and then signals the CPU that it has finished (an **interrupt**). Meanwhile the CPU runs something else, which is why your computer keeps working while a download arrives.

### 4.6 The GPU, and why AI needs it

A CPU has a few powerful cores for complicated, branching work. A **GPU**, designed to compute millions of pixels at once, has thousands of simple cores doing arithmetic in parallel, plus its own fast memory (**VRAM**). **Integrated** GPUs sit inside the CPU package and share RAM; **discrete** GPUs are separate, far faster and more power-hungry.

Training and running AI models is mostly multiplication of very large grids of numbers (matrices): exactly the parallel arithmetic GPUs excel at. Work that would take CPUs days can take hours on data-centre GPUs, which is why GPU servers are expensive and in demand. C28 covers running them.

### 4.7 The memory hierarchy: why fast things are small

Why not build a computer entirely from the fastest memory? Because speed, size, cost and persistence trade off: the fastest memory costs the most per byte and must sit closest to the cores, where there is little room. So computers stack several kinds in a **hierarchy** (figure C01-D02, section 5), keeping what is needed *now* in small fast levels and everything else in large slow ones. At the very top are **registers**: a handful of slots inside each core holding the values the current instruction works on.

The figures below are rough orders of magnitude; real values vary, but the *ratios* matter. The last column stretches one nanosecond to one second.

| Level | Rough access time | If 1 ns were 1 second |
|---|---|---|
| Register | Under 1 ns | Under a second |
| L1 cache | About 1 ns | 1 second |
| L3 cache | About 10-20 ns | 10-20 seconds |
| RAM | About 100 ns | About 1.7 minutes |
| NVMe SSD (random read) | About 20-100 µs | 5.5-28 hours |
| SATA SSD (random read) | About 100 µs | About 28 hours |
| HDD (random read) | About 5-15 ms | About 2-6 months |
| Network round trip within a data centre | About 0.1-1 ms | About 1-12 days |
| Network round trip between continents | About 100-200 ms | About 3-6 years |

Three conclusions:

1. **RAM is fast but temporary; storage is persistent but slow.** Even the fastest SSD is hundreds of times slower than RAM, so operating systems and databases keep copies of popular data in RAM (C02 shows Linux doing it).
2. **HDDs are in a different league for random access.** A database making thousands of small random reads a second is hopeless on HDDs and comfortable on NVMe.
3. **The network is not always slowest.** A nearby server's RAM can be quicker to reach than a local HDD. Distance cannot be engineered away, though: light in fibre needs about 5 ms per 1,000 km.

### 4.8 Servers: the same parts, built to stay up

A **server** is a computer that provides a service to other computers (C01-L10). It contains the same parts as your laptop, but nearly every design choice favours *staying up* and *being managed remotely* over size, battery life or price.

| Feature | Typical laptop | Typical rack server |
|---|---|---|
| Shape | Portable, with screen and keyboard | A flat box 1 or 2 "rack units" high, bolted into a rack; **headless** (no screen or keyboard) |
| CPUs | One, 4-16 cores | One or two sockets of 16 to over 100 cores each |
| Memory | 8-64 GB, non-ECC, often soldered | 128 GB to several TB of **ECC** memory in many slots |
| Storage | One NVMe SSD | Many **hot-swappable** drive bays (replaceable while running), usually in RAID so a drive can fail without data loss (C24) |
| Power | One adapter and a battery | Two **redundant power supplies (PSUs)**, each able to run the server alone, on separate power circuits, hot-swappable |
| Network | Wi-Fi, maybe 1 Gbit/s Ethernet | Two or more 10-100 Gbit/s ports so a cable or switch can fail, plus a separate management port |
| Remote management | None | A **baseboard management controller (BMC)** |

**Out-of-band management.** The BMC is a small independent computer on the server's motherboard, with its own network port, powered whenever the server is plugged in. It keeps working when the operating system has crashed or the server is off. Through a web page or API an engineer can power the server on or off, use its screen and keyboard remotely, mount an installation image, and read temperatures and hardware error logs (including ECC events). "Out-of-band" means this path is separate from the network and operating system the server uses for its real work.

Vendors brand their BMCs: **iDRAC** (Dell), **iLO** (HPE), **XClarity Controller** (Lenovo). The open standards are **IPMI** (older) and **Redfish** (a newer HTTP API for automation). A BMC can do anything to its server, so it belongs on a private management network with its default password changed. In a cloud (C16) you never touch one: the provider's automation does, which is how a console can "stop" a machine you never see.

### 4.9 Reading a specification sheet

A fictional laptop listing, line by line:

| Spec line | What it really tells you |
|---|---|
| 10-core (2P + 8E), 12 threads, up to 4.4 GHz, 12 MB cache | Hybrid CPU; the OS shows 12 logical processors. "Up to" is the boost clock; the cache figure is usually L3 |
| x86-64, Intel VT-x | Runs amd64 software; can run VMs efficiently once virtualisation is enabled in firmware (C01-L05) |
| 16 GB LPDDR5, onboard | 16 GiB, soldered: you can never add more. For running VMs, this line limits you first |
| 512 GB PCIe 4.0 NVMe SSD | Fast drive; decimal GB, so Windows shows about 476 "GB" (really GiB), less after system partitions |
| Wi-Fi 6E, no Ethernet | "Up to 2.4 Gbps" is a radio rate in bits per second, not real transfer speed |

A **server** sheet adds sockets, memory slots, "ECC RDIMM" (a server memory type), drive bays, redundant PSUs and a management port; the practical assignment asks you to read one.

**A sizing habit to start now.** For any workload, from a laptop VM to a cloud fleet, write down four numbers (**vCPUs, RAM, disk size, disk type**) and ask which runs out first. For VMs on a laptop it is almost always RAM.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Core | One complete instruction-running engine | A hardware thread |
| Hardware thread / logical processor | An instruction stream a core runs; with SMT, two per core | A software thread (C01-L08) |
| ISA (x86-64, ARM64) | The set of instructions a CPU understands | A brand (Intel, AMD, Apple) |
| ECC memory | RAM with check bits that correct and report bit errors | DDR5 on-die ECC |
| SATA SSD / NVMe SSD | Flash over SATA (max 600 MB/s) / flash over PCIe | M.2, a shape that fits either |
| Memory hierarchy | Registers → cache → RAM → SSD → HDD → network | A single "memory" |
| BMC / out-of-band management | Independent management computer in a server | Remote desktop (needs the OS running) |

## 5. Architecture and working principles

```mermaid
%% C01-D02 Memory and storage hierarchy
flowchart TB
    subgraph VOL["Volatile: contents lost when power goes off"]
      REG["1 Registers<br/>inside each CPU core<br/>bytes to a few KB · under 1 ns"]
      CACHE["2 CPU cache: L1, L2, L3<br/>KB to tens of MB · about 1-20 ns"]
      RAM["3 RAM (main memory)<br/>GB · about 100 ns"]
    end
    subgraph PER["Persistent: contents kept when power goes off"]
      NVME["4 NVMe SSD<br/>hundreds of GB to several TB · roughly 20-100 µs"]
      SATA["5 SATA SSD<br/>hundreds of GB to several TB · roughly 100 µs"]
      HDD["6 Hard disk drive (HDD)<br/>several TB · roughly 5-15 ms"]
      NET["7 Network storage and other computers<br/>almost unlimited · 0.1-1 ms in a data centre,<br/>up to 100+ ms across the world"]
    end
    REG -->|"each step down: bigger, cheaper per byte, slower"| CACHE
    CACHE --> RAM
    RAM -->|"power boundary"| NVME
    NVME --> SATA
    SATA --> HDD
    HDD --> NET
```

*Figure C01-D02: the memory and storage hierarchy. Each level down holds more and costs less per byte but takes longer to reach; the line between RAM and SSD is where data starts surviving a power cut.*

1. **Registers** hold the values the current instruction works on.
2. For other data the core checks **L1**, then **L2**, then **L3** cache; each miss costs more time.
3. If no cache has it, the request goes to **RAM**, about 100 ns away, and a copy is kept in cache.
4. If the data is not in RAM (a file not yet opened, or memory that was swapped out), the operating system asks the **storage** controller for it, and the program waits tens of microseconds (NVMe), around a hundred (SATA SSD) or milliseconds (HDD).
5. If the data lives on another machine, the request crosses the **network**: a fraction of a millisecond nearby, hundreds of milliseconds across the world.
6. Everything above the power boundary vanishes in a power cut; anything that must survive has to be written to a persistent level first.

*Alt text: A vertical stack of seven levels, from CPU registers at the top through cache, RAM, NVMe SSD, SATA SSD and hard disk to network storage at the bottom. The top three levels lose their contents when power is off; the lower four keep it. Each step down is larger and cheaper per byte but slower, with typical access times growing from under a nanosecond to tens or hundreds of milliseconds.*

**Working principles for the rest of the programme:**

- **Locality wins.** Programs reuse recent data and data stored near it, and every layer of caching, from L1 to content delivery networks (C26), exploits that.
- **The slowest step you hit sets the pace.** A program needing one HDD read per request cannot serve more than about 100-200 requests a second, however many cores the server has. Find the bottleneck before buying hardware.

## 6. Real-world engineering examples

These are illustrative scenarios, not descriptions of particular companies.

**The database that needed a disk, not a CPU.** An online shop's database is slow at lunchtime with CPU at 15%, and someone proposes a bigger server. An engineer checks the disks: two 7,200 rpm HDDs are being asked for about 3,000 random reads per second, roughly ten times the 200-400 they can deliver together. The CPU is idle because it is *waiting*. Moving the database to NVMe SSDs, with no code change, removes the slowdown. Decide whether a system is CPU-bound or I/O-bound before changing anything.

**The VM host that ran out of memory first.** Brewbase's IT team gets a quote for a virtualisation host with 32 cores (64 threads) but only 64 GB of RAM. Their VMs each need 2 vCPUs and 8 GB. By CPU about 30 VMs would fit; by memory, after leaving 8 GB for the hypervisor, only 7. They reorder with 256 GB of ECC memory and fewer cores: cheaper, and right for the workload.

**The 3 a.m. reboot without a drive.** A server in a colocation data centre two hours away stops responding after an update. The on-call engineer opens its BMC page over the management VPN, sees the boot error on the virtual console, picks the previous kernel, and the service is back in fifteen minutes, with no drive.

## 7. Technical demonstration

These commands read your computer's hardware facts. They change nothing and need no administrator rights. Use the part for your operating system.

### 7.1 Windows 11 (PowerShell)

Open **Terminal** or **Windows PowerShell**. `Get-CimInstance` asks Windows' management database about a class of hardware; `Select-Object` picks the fields to show. The outputs below were captured on a business laptop running Windows 11 while this lesson was written.

```powershell
Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed
```

```text
Name                                NumberOfCores NumberOfLogicalProcessors MaxClockSpeed
----                                ------------- ------------------------- -------------
12th Gen Intel(R) Core(TM) i5-1235U            10                        12          1300
```

10 cores and 12 logical processors: the hybrid CPU from section 4.2. `MaxClockSpeed` is in MHz and, despite its name, shows the **base** clock (1.3 GHz), not the boost.

```powershell
[math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)
Get-CimInstance Win32_PhysicalMemory | Select-Object Capacity, Speed, DataWidth, TotalWidth
```

```text
31.7

   Capacity Speed DataWidth TotalWidth
   -------- ----- --------- ----------
17179869184  3200        64         64
17179869184  3200        64         64
```

PowerShell's `1GB` means 2³⁰ bytes, so 31.7 is GiB. The laptop has two 16 GiB modules (17,179,869,184 bytes each) at 3200 MT/s, 32 GiB in total; about 315 MiB is reserved by the hardware, mainly for integrated graphics. `TotalWidth` equal to `DataWidth` means no extra check bits: **not ECC**. ECC systems usually report a larger `TotalWidth` (such as 72), but reporting varies, so treat this as a hint and confirm with the specification.

```powershell
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, BusType, Size
```

```text
FriendlyName       MediaType BusType         Size
------------       --------- -------         ----
P0327 Phison 512GB SSD       NVMe    512110190592
```

`MediaType` SSD with `BusType` NVMe is an NVMe SSD; a SATA SSD shows `SATA`, a hard disk `HDD`. 512,110,190,592 bytes is 512 GB, or 476.9 GiB.

```powershell
Get-Volume -DriveLetter C | Select-Object DriveLetter, FileSystemType, Size, SizeRemaining
```

```text
DriveLetter FileSystemType         Size SizeRemaining
----------- --------------         ---- -------------
          C NTFS           510885097472  344173195264
```

344,173,195,264 bytes free is 320.5 GiB.

```powershell
Get-CimInstance Win32_VideoController | Select-Object Name
Get-NetAdapter -Physical | Select-Object Name, InterfaceDescription, LinkSpeed
$env:PROCESSOR_ARCHITECTURE
```

```text
Name
----
Intel(R) Iris(R) Xe Graphics

Name     InterfaceDescription               LinkSpeed
----     --------------------               ---------
Ethernet Realtek PCIe GbE Family Controller 0 bps
WiFi     Intel(R) Wi-Fi 6E AX211 160MHz     433.3 Mbps

AMD64
```

`-Physical` hides software adapters such as VPN clients. Ethernet shows `0 bps` because no cable is connected; 433.3 Mbps is the Wi-Fi radio rate. `AMD64` means x86-64 (Windows on ARM shows `ARM64`). Run the commands one at a time if PowerShell merges the tables.

**Common errors:** `The term 'Get-CimInstance' is not recognized` means you are in Command Prompt, not PowerShell. `MediaType` `Unspecified` happens with some drives and inside VMs; Task Manager → Performance → Disk shows the type (for example `SSD (NVMe)`) instead.

### 7.2 Linux (Ubuntu 24.04 desktop)

Open a terminal (Ctrl+Alt+T). These tools are installed by default on Ubuntu. The outputs show the format from a different, older 4-core laptop and could not be captured while writing this lesson; your numbers will differ.

```bash
lscpu
```

```text
Architecture:             x86_64
  CPU op-mode(s):         32-bit, 64-bit
...
CPU(s):                   8
...
  Model name:             Intel(R) Core(TM) i7-8565U CPU @ 1.80GHz
...
    Thread(s) per core:   2
    Core(s) per socket:   4
    Socket(s):            1
...
Caches (sum of all):
...
  L3:                     8 MiB (1 instance)
```

(`...` marks removed lines.) 8 logical CPUs = 1 socket × 4 cores × 2 threads. ARM machines show `aarch64`. Inside a VM, `lscpu` shows the virtual CPUs the VM was given, not the host's.

```bash
nproc
free -h
```

```text
8
               total        used        free      shared  buff/cache   available
Mem:            15Gi       4.2Gi       6.6Gi       512Mi       4.7Gi        11Gi
Swap:          4.0Gi          0B       4.0Gi
```

`nproc` prints the number of logical CPUs. In `free`, `-h` means human-readable binary units. Linux deliberately fills spare RAM with copies of recently read files (`buff/cache`) and gives it back when programs need it, so the column that answers "how much more can I run?" is `available`, not `free` (C02-L16 explains every column).

```bash
lsblk -d -o NAME,SIZE,ROTA,TRAN,MODEL
df -h /
```

```text
NAME      SIZE ROTA TRAN   MODEL
sda       1.8T    1 sata   EXAMPLE HDD 2TB
nvme0n1 476.9G    0 nvme   EXAMPLE NVME SSD 512GB
Filesystem      Size  Used Avail Use% Mounted on
/dev/nvme0n1p2  468G  121G  324G  28% /
```

`-d` lists whole disks, not partitions; `-o` chooses columns. `ROTA` 1 means rotational (HDD), 0 means SSD; `TRAN` is the connection (`sata`, `nvme`, `usb`). Sizes are binary: 2 TB is 1.82 TiB. `df -h /` shows space on the main filesystem; `Used` plus `Avail` is less than `Size` because the filesystem reserves some space. Inside a VM the disk is virtual: `ROTA` is often 1 even on an SSD host, because the hypervisor reports what it was configured to report.

For GPU and network adapters, `lspci | grep -iE 'vga|3d|ethernet|network'` lists matching PCIe devices and `ip -br link` lists network interfaces. These tools read files the kernel publishes under `/proc` and `/sys`; try `grep MemTotal /proc/meminfo` (in KiB, though it says `kB`).

**Common errors:** `lspci: command not found` means the `pciutils` package is missing (minimal installs). `lsblk: unknown column` means a typing mistake; there must be no spaces in the column list.

### 7.3 macOS

Open **Terminal**. These commands could not be run while writing this lesson; the output illustrates the format.

```bash
system_profiler SPHardwareDataType
uname -m
```

```text
Hardware:

    Hardware Overview:

      Model Name: MacBook Air
      Chip: Apple M2
      Total Number of Cores: 8 (4 performance and 4 efficiency)
      Memory: 16 GB
      ...
arm64
```

`arm64` means Apple Silicon; Intel Macs print `x86_64`. On Apple Silicon, threads equal cores. For storage, open **System Information** (hold Option, Apple menu → System Information) → **Storage** and **NVMExpress**.

## 8. Hands-on lab

The full lab is in [`../labs/LAB02_Inventory_Your_Own_Computers_Hardware/README.md`](../labs/LAB02_Inventory_Your_Own_Computers_Hardware/README.md). Summary:

- **Objective:** an inventory of your own computer's hardware and a justified sizing plan for the Ubuntu 24.04 VM in C01-L05.
- **Environment and cost:** your own Windows 11, macOS or Linux computer; free; about 30-40 minutes.
- **You will:** record CPU, architecture, cores, threads, RAM, disk type, free space, GPU and network adapters with your OS's tools; check that hardware virtualisation is enabled; then apply the lab's sizing rules to choose vCPUs, RAM and disk for the VM, or choose the low-RAM fallback.
- **Validation:** the inventory and plan checked against the lab's checklist. On a Linux host, the provided `check.sh` also verifies the fields and that the plan obeys the sizing rules.

**Browser practice:** the Linux terminal on this lesson's page lets you read CPU, memory and storage facts from `/proc` and with `nproc`, `free -h` and `lsblk`, with no installation. The numbers describe the browser's small virtual machine, not your computer: a reminder that a VM reports what it is given.

## 9. Common mistakes and troubleshooting

| Symptom or claim | What is really going on | What to do |
|---|---|---|
| "My laptop has 12 cores" (12 logical processors) | Logical processors are hardware threads | Read the separate Cores figure; size VMs in threads, but two threads are not two cores |
| "I bought 16 GB but Windows shows 15.7" | Binary sizes plus memory reserved for graphics and firmware | Expected; see "Hardware reserved" in Task Manager → Memory |
| "Linux shows 300 MB free, it's out of memory!" | Spare RAM is used as file cache and released on demand | Read the `available` column of `free -h` |
| Host very slow while a VM runs; disk light constantly on | Host is out of RAM and swapping | Give the VM less RAM, close host apps, or use the low-RAM fallback |
| New M.2 SSD no faster than the old SATA one | The drive or the slot is SATA, capped near 600 MB/s | Check for "NVMe"/"PCIe" on the drive and slot |
| Database slow, CPU at 15% | I/O-bound: waiting for disk | Check disk activity and type before adding CPU |
| `exec format error` | Program built for another architecture | Check `uname -m` or `$env:PROCESSOR_ARCHITECTURE`; get the matching build |
| Task Manager shows "Virtualization: Disabled" | VT-x/AMD-V off in firmware | Note it; C01-L05 enables it |

**Routine for "this computer is slow":** look at all four resources (CPU, memory, disk, network); memory full plus a busy disk suggests swapping; a busy disk with low CPU suggests I/O-bound work; change one thing at a time and measure again (C01-L18 builds the full method).

**Security notes:** a BMC with a default password on a reachable network hands an attacker the whole server, below the operating system. Hardware inventories contain serial numbers and MAC addresses; treat them as internal information.

## 10. Best practices

- **Inventory before you size,** and never give VMs all the host's threads or most of its RAM.
- **Size for the resource that runs out first:** usually RAM for laptop VMs, disk I/O for databases, GPU memory for AI work.
- **Busy data on fast storage, bulk data on cheap storage:** NVMe for databases and VM disks; HDD or object storage (C01-L17) for backups and archives.
- **Record the architecture** (x86-64 or ARM64) for every machine and check it before downloading software, ISOs or images.
- **For anything that must stay up,** use ECC memory, redundant power and out-of-band management, with management interfaces on a private network.
- **Measure, don't assume.** "Up to" figures are best cases; heat, workload and configuration decide real speed.

## 11. Knowledge check

1. **(Multiple choice)** Task Manager shows "Cores: 6, Logical processors: 12". The most likely explanation is:
   a) 6 of 12 cores are disabled b) Each core runs two hardware threads (SMT) c) There are two 6-core CPUs d) Half the processors are GPUs
2. **(Multiple choice)** Which statement is correct?
   a) RAM is persistent and slower than an SSD b) RAM is volatile and hundreds of times faster to access than an SSD c) RAM and SSDs use the same technology, so they are equally fast d) An SSD loses its contents when power is cut
3. **(Multiple choice)** A SATA SSD is advertised at "up to 3,500 MB/s". Why doubt it?
   a) SSDs cannot beat HDDs b) The SATA interface tops out at about 600 MB/s c) MB/s is not a storage unit d) Only USB reaches that speed
4. **(Conceptual)** Using the memory hierarchy, explain why a computer slows down dramatically once it starts swapping memory to disk.
5. **(Scenario)** Brewbase needs storage for (a) the ordering app's PostgreSQL database, doing thousands of small random reads per second; (b) 30 days of nightly backup files, read only after a failure; (c) a developer laptop's system drive. Choose HDD, SATA SSD or NVMe SSD for each, with a one-sentence reason.
6. **(Scenario)** A manager asks why the order database cannot run on a powerful laptop instead of a rack server. Name three server features from this lesson that the laptop lacks and the failure each protects against.
7. **(Practical)** On your own computer, record the CPU model, number of cores, number of logical processors, total RAM, and whether the system drive is HDD, SATA SSD or NVMe SSD. Name the tool or command you used for each.
8. **(Calculation)** An HDD spins at 5,400 rpm. What is its average rotational latency? If the average seek adds 10 ms, about how many random reads per second can it manage?
9. **(Scenario)** A tool works on a colleague's Windows PC but fails on their Apple Silicon Mac and on an AWS Graviton server with `exec format error`. What is the likely cause, and how would you confirm it?

Answers with explanations: [`../exercises/L02_answers.md`](../exercises/L02_answers.md)

## 12. Practical assignment

**Read two spec sheets for Brewbase.** The IT lead has two quotes: a developer laptop and a virtualisation server for the colocation rack. Both are fictional.

| Item | Laptop "BX-14" | Server "R2-200" (2U rack) |
|---|---|---|
| Processor(s) | 10 cores (2 performance + 8 efficiency), 12 threads, base 1.3 GHz, up to 4.4 GHz, 12 MB cache, x86-64 | 2 sockets × 16 cores, 32 threads per socket, base 2.8 GHz, x86-64 |
| Memory | 16 GB LPDDR5, onboard, non-ECC | 256 GB DDR5 ECC RDIMM (8 × 32 GB), 16 slots, max 2 TB |
| Storage | 512 GB PCIe 4.0 NVMe M.2 SSD | 2 × 480 GB SATA SSD (RAID 1, boot); 4 × 3.84 TB NVMe SSD, hot-swap; 2 × 8 TB 7,200 rpm SATA HDD, hot-swap |
| Network | Wi-Fi 6E, no Ethernet | 2 × 25 GbE; 1 × 1 GbE dedicated management port |
| Management | None | BMC with web console and Redfish API |
| Power | 65 W USB-C adapter | 2 × 1,100 W redundant hot-swap power supplies |

**Requirements:**

1. For each machine, state total cores, total threads, RAM (ECC or not) and the storage types it contains.
2. List at least four features of the R2-200 that suit 24/7 service and that the laptop lacks, each with the failure or problem it addresses.
3. Brewbase's VMs each need 2 vCPUs and 4 GiB of RAM. The rule: reserve 4 threads and 16 GiB for the hypervisor, and never hand out more vCPUs than the remaining threads. Treat 256 GB as 256 GiB. How many VMs fit by CPU, how many by RAM, and which is the limit?
4. Choose which storage group holds (a) the hypervisor, (b) the VM disks including a busy database VM, (c) 30 days of backups. Justify each.
5. A report needs 1,000 small random reads. Estimate the time on one HDD (8 ms per read) and on one NVMe SSD (0.1 ms per read), give the ratio, and explain it with the memory hierarchy.
6. Write a three-sentence note to the IT lead, in plain language, on why the BX-14 is a good developer machine but not a suitable host for the shop chain's back-office VMs.

**Acceptance criteria:**

- Every number has a unit, and threads are never confused with cores.
- The VM calculation shows working for both CPU and RAM, and the stated limit matches it.
- Each storage choice is justified by a property (random-read speed, cost per TB, redundancy).
- Part 5 gives both times with units and their ratio.
- The note names at least two server features and contains no unexplained jargon.

Hints (open only after a real attempt): [`../exercises/L02_hints.md`](../exercises/L02_hints.md) · Reference solution (open last): [`../exercises/L02_solution.md`](../exercises/L02_solution.md)

## 13. Lesson summary

- A computer is a **CPU**, **RAM**, **storage**, **I/O devices** and often a **GPU**, linked through the **motherboard** by buses such as **PCIe**, SATA and USB.
- A **core** runs instructions; with **SMT** it runs two **hardware threads** (logical processors). Hybrid CPUs mix P- and E-cores. **Base** clock is sustained, **boost** is short bursts; **cache** hides RAM's delay.
- The **ISA** decides what software runs: **x86-64** (amd64) or **ARM64** (aarch64: Apple Silicon, Graviton, Axion, Cobalt).
- **RAM** is fast and **volatile**; **storage** is persistent and hundreds of times slower or worse. Servers use **ECC** memory.
- **HDDs** are cheapest per TB but manage only 100-200 random reads a second; **SATA SSDs** stop near 600 MB/s; **NVMe SSDs** on PCIe are fastest. M.2 is a shape, not a speed.
- In the **memory hierarchy**, the slowest level you touch sets the pace.
- **Servers** add redundant hot-swap **PSUs**, ECC memory, hot-swap drives, redundant fast NICs and a **BMC** (iDRAC, iLO, XClarity; IPMI, Redfish) for **out-of-band management**.
- Before creating any VM, **inventory** the host and size for what runs out first, usually RAM.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): the episodes on registers and RAM, the CPU, and memory and storage give a visual version of sections 4.2-4.7.
- [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) (Professor Messer): free videos on motherboards, RAM, storage devices and expansion buses in more hardware detail.
- [Nand2Tetris: The Elements of Computing Systems](https://www.nand2tetris.org/) (Noam Nisan and Shimon Schocken): a project-based course in which you build a CPU and memory from logic gates.
