# C01-LAB02 Inventory your own computer's hardware

> Lesson: [C01-L02 Inside the machine - CPU, memory, storage and I/O](../../lessons/L02_Inside_The_Machine_CPU_Memory_Storage_And_IO.md) · Tier: `local` · Cost: free · About 30-40 minutes · Status: draft

## Objective

Record the hardware facts of your own computer using its own tools, then decide, with reasons, how much CPU, memory and disk you can safely give the Ubuntu 24.04 virtual machine you will build in C01-L05. You will reuse this inventory in C01-L05 and C01-L06.

## Environment and cost

Your own Windows 11, macOS or Linux computer. Nothing to install, nothing to buy, no administrator rights needed. Nothing in this lab changes your system.

## Prerequisites

Lesson C01-L02, especially sections 4.2-4.4 (cores, threads, RAM, storage types) and section 7 (the commands for your OS).

## Tools and versions

| Need | Windows 11 | macOS (13 Ventura or later) | Linux desktop (Ubuntu 24.04) |
|---|---|---|---|
| CPU, memory, disk, GPU, network | Task Manager → Performance (Ctrl+Shift+Esc) | Apple menu → About This Mac; System Information; Activity Monitor | `lscpu`, `nproc`, `free -h`, `lsblk`, `df -h`, `lspci`, `ip -br link` |
| Detailed summary | System Information (`msinfo32`) | System Information (hold Option, Apple menu → System Information) | `/proc/cpuinfo`, `/proc/meminfo` |
| Optional commands | PowerShell commands from lesson section 7.1 | `system_profiler SPHardwareDataType`, `uname -m` | Section 7.2 commands; `solution.sh` / `check.sh` in this folder |

## What you will build

Two small text files in a folder called `c01-lab02` in your home folder:

```text
c01-lab02/
├── inventory.txt   # facts about your computer
└── vm-plan.txt     # the VM size you choose, and why
```

Start from [`files/inventory-template.txt`](files/inventory-template.txt): it lists every key you need. Keep the key names exactly as written (lowercase, with a colon), because `check.sh` reads them on Linux and the same format keeps everyone's notes comparable.

## Steps

### Step 1: create the folder and files

Create a folder `c01-lab02` in your home folder (Windows: `C:\Users\<you>\c01-lab02`; macOS: `/Users/<you>/c01-lab02`; Linux: `~/c01-lab02`). Copy the template into it. Save the first block as `inventory.txt` and the second block as `vm-plan.txt`.

**Linux only:** you can run `./setup.sh` from this lab folder, which creates the folder and checks the tools exist:

```text
Lab folder ready: /home/<you>/c01-lab02
Write inventory.txt and vm-plan.txt there (see README.md), then run check.sh.
```

### Step 2: CPU

| OS | Where to look |
|---|---|
| Windows | Task Manager → Performance → **CPU**. The model is at the top right. Below the graph: **Base speed**, **Sockets**, **Cores**, **Logical processors**, **Virtualization**, and the L1/L2/L3 cache sizes |
| macOS | About This Mac shows the **Chip** (Apple Silicon) or **Processor** (Intel). System Information → Hardware Overview shows **Total Number of Cores**, for example "8 (4 performance and 4 efficiency)" |
| Linux | `lscpu`: **Model name**, **Architecture**, **CPU(s)**, **Thread(s) per core**, **Core(s) per socket**, **Socket(s)**. `nproc` gives the logical CPU count |

Fill in `cpu_model`, `cpu_arch`, `cpu_cores` and `cpu_threads`.

- `cpu_arch`: write `x86_64` for Intel/AMD 64-bit machines (Windows shows `x64-based PC` in msinfo32 or `AMD64` in PowerShell) and `aarch64` for ARM machines (`arm64` on a Mac; you may write either on a Mac).
- `cpu_threads` is the number of **logical processors**. On Apple Silicon it equals the number of cores.

**Why:** the VM's virtual CPUs are taken from your logical processors, and its architecture must match yours (lesson section 4.2).

### Step 3: memory

| OS | Where to look |
|---|---|
| Windows | Task Manager → Performance → **Memory**: total at the top right; also **Speed**, **Slots used**, **Form factor** and **Hardware reserved** |
| macOS | About This Mac → **Memory**; Activity Monitor → Memory tab → **Physical Memory**, **Memory Used**, **Swap Used** |
| Linux | `free -h` (the `total` column), or `grep MemTotal /proc/meminfo` |

Write `ram_total_mib` in **MiB**. Convert: GiB × 1024 = MiB. For example, Windows "31.7 GB" is really 31.7 GiB, which is 31.7 × 1024 ≈ 32,461 MiB. On Linux, MemTotal in kB ÷ 1024 = MiB.

**Expected:** a little less than the advertised amount (for example 15.7 of 16), because some memory is reserved for graphics and firmware.

### Step 4: storage

| OS | Where to look |
|---|---|
| Windows | Task Manager → Performance → **Disk 0**: **Type** (for example `SSD (NVMe)`, `SSD` or `HDD`) and **Capacity**. Free space: File Explorer → This PC → right-click C: → Properties |
| macOS | System Information → **Storage** (Medium Type, Protocol, Available) and **NVMExpress**; or Apple menu → System Settings → General → Storage |
| Linux | `lsblk -d -o NAME,SIZE,ROTA,TRAN,MODEL` (ROTA 0 = SSD, TRAN nvme = NVMe) and `df -h ~` for free space |

Fill in `disk_type` (`NVMe SSD`, `SATA SSD` or `HDD`) and `disk_free_gib` (free space on the drive where your home folder is, in GiB; Windows "GB" figures are already GiB).

**Why:** the VM's disk is a file on this drive. On an HDD the VM will feel slow; if free space runs out, both host and VM suffer (C01-L06).

### Step 5: GPU, network adapters and virtualisation

- **GPU:** Windows Task Manager → **GPU 0**; macOS System Information → **Graphics/Displays**; Linux `lspci | grep -iE 'vga|3d|display'`. Write the name in `gpu`.
- **Network:** Windows Task Manager → **Wi-Fi** / **Ethernet** (or `Get-NetAdapter -Physical`); macOS System Information → **Network**; Linux `ip -br link`. List the physical adapters in `network`, comma-separated.
- **Virtualisation:** Windows Task Manager → CPU → **Virtualization: Enabled** or **Disabled**. On Linux with an Intel/AMD CPU, `grep -cE 'vmx|svm' /proc/cpuinfo` prints a number above 0 when the CPU offers it (it can still be disabled in firmware). Apple Silicon Macs always support it. Write `yes`, `no` or `unknown` in `virtualisation`.

**Expected on Windows:** if **Virtualization** shows **Disabled**, do not change anything yet; C01-L05 shows how to enable it in firmware. If System Information (msinfo32) says *"A hypervisor has been detected"*, Windows' own hypervisor is already running; that is normal on many Windows 11 machines and C01-L05 explains what it means for VirtualBox.

### Step 6: plan the VM using the sizing rules

Apply these rules to your inventory. They are deliberately cautious, so that your own computer stays usable while the VM runs.

| Setting | Rule | Why |
|---|---|---|
| `vm_vcpus` | At least 2 and at most **half** your logical processors; 4 is plenty for this course | Ubuntu Desktop needs 2 to be comfortable; the host needs the rest |
| `vm_ram_mib` | At least 4096 (4 GiB). At most **half** your RAM; on an 8 GB computer, exactly 4096 is allowed if it still leaves the host at least 3,584 MiB (3.5 GiB) | 4 GiB is Ubuntu Desktop's commonly stated minimum; a host left with too little RAM starts swapping |
| `vm_disk_gib` | At least 25 and at most 40, **and** leave at least 10 GiB free on the host after it | Ubuntu Desktop's stated minimum is 25 GB; the disk file grows as the VM uses it, and snapshots need space too |
| `iso_arch` | `amd64` for an x86_64 computer, `arm64` for an ARM computer (Apple Silicon, Windows on ARM) | The guest must match your CPU's architecture (lesson section 4.2) |
| `fallback` | `no` if all the rules above can be met; `yes` if any cannot | See below |
| `justification` | One or two sentences linking each number to your inventory | Someone else should be able to check your reasoning |

**Fallback.** If your computer has fewer than 4 logical processors, cannot give 4 GiB of RAM under the rule, or has less than 35 GiB free, write `fallback: yes` and say which limit you hit. The course's low-RAM fallback is Multipass running Ubuntu Server without a desktop (C01-L05 covers it), or freeing disk space first if that is the only problem. Running into a limit is not a failure of the lab: discovering it now is the point.

**Worked example (the laptop from lesson section 7.1):** 12 logical processors, 32,461 MiB RAM, NVMe SSD with 320 GiB free, x86_64.

```text
vm_vcpus: 4
vm_ram_mib: 4096
vm_disk_gib: 40
iso_arch: amd64
fallback: no
justification: 4 of 12 threads and 4 GiB of about 31.7 GiB RAM leave the host most of its resources; a 40 GiB dynamically allocated disk on an NVMe SSD with 320 GiB free leaves plenty of room for snapshots.
```

**Linux only:** `./solution.sh` writes both files automatically using the commands from the lesson and the rules above. Type the commands yourself first; use the script to compare.

### Step 7: check your work

**All learners:** compare your files with the validation list below.

**Linux learners** can also run the checker, which compares `inventory.txt` with what the machine reports and tests the plan against the rules:

```bash
./check.sh
```

Expected end of the output when everything is correct (your numbers will differ):

```text
PASS cpu_threads matches nproc (8)
...
PASS vm_vcpus 2 is 2 or more and at most half of 8 threads
PASS vm_ram_mib 4096 is from 4096 to 7950
PASS vm_disk_gib 40 is 25 or more and leaves 10 GiB free
All checks passed.
```

Each `FAIL` line says what is wrong, for example `FAIL ram_total_mib '16' is not within 5% of 15900 MiB (did you use MiB, not GB or KiB?)`. The script exits with status 1 if anything fails, 0 if all pass.

## Validation

Your lab is complete when:

- [ ] `inventory.txt` has a value for all ten keys, with RAM in MiB and free space in GiB.
- [ ] `cpu_threads` is greater than or equal to `cpu_cores`, and you can explain why they differ (or why they are equal on Apple Silicon).
- [ ] `disk_type` says NVMe SSD, SATA SSD or HDD, and you named the tool that told you.
- [ ] `vm-plan.txt` obeys every rule in Step 6, or says `fallback: yes` and names the limit you hit.
- [ ] The justification refers to your actual numbers.
- [ ] (Linux) `./check.sh` ends with `All checks passed.`

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Task Manager shows only a small window with a list of apps | Compact view | Click **More details** at the bottom |
| Task Manager disk **Type** is missing | Older Windows build or some RAID/USB drives | Use `Get-PhysicalDisk` from lesson section 7.1 |
| msinfo32 says "A hypervisor has been detected" and hides the virtualisation lines | Windows' own hypervisor (Hyper-V, or features built on it) is running | Normal; the CPU supports virtualisation. Note it for C01-L05 |
| `check.sh` fails `ram_total_mib` | You wrote GB or GiB instead of MiB, or KiB from `/proc/meminfo` | Multiply GiB by 1024, or divide kB by 1024 |
| `check.sh` fails `disk_free_gib` | Free space changed since you wrote it, or you read a different drive | Re-measure with `df -h ~` and update the file |
| `check.sh: Permission denied` | Script not marked executable | Run `bash check.sh`, or `chmod +x *.sh` once |
| Rules leave no valid plan | The computer is below the course minimums | Write `fallback: yes` and the reason; C01-L05 covers the fallback path |

## Cleanup

Copy `inventory.txt` and `vm-plan.txt` into your lab notebook: you need them in C01-L05. Then delete the `c01-lab02` folder (Linux: `./cleanup.sh`, which removes only the two lab files and the folder, then `./check.sh --cleaned` prints `PASS lab folder removed`).

## Stretch goals

- Run the inventory again inside the browser terminal on the lesson page and compare it with your computer. Which numbers belong to the browser's VM, and how can you tell?
- On Windows, run `Get-CimInstance Win32_PhysicalMemory | Select-Object Capacity, Speed, DataWidth, TotalWidth` and decide whether your memory is ECC.
- Find your computer's specification sheet on the manufacturer's website and list every difference between it and what your tools reported (for example base vs boost clock, GB vs GiB).
