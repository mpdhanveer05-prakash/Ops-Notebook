---
id: C01-L06
course: C01
module: C01-M2
title: Snapshots, resources and fixing a misbehaving VM
level: beginner
type: hands-on
estimated_minutes: 105
prerequisites: [C01-L05]
environment: local-vm
cost: "Free"
tools: ["Your hypervisor from C01-L05: VirtualBox 7.x (with VBoxManage), Hyper-V (with its PowerShell module) or UTM", "The course VM c01-ubuntu with its clean-install snapshot", "Git Bash (Windows + VirtualBox only, to run the lab's .sh scripts)", "A text editor for incident notes"]
diagrams: []
labs: [C01-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Snapshots, resources and fixing a misbehaving VM

## 1. Lesson introduction

Your VM works. Sooner or later it will not. A setting changed by accident, an update that filled the disk, a host that ran out of memory because three browsers were open: virtual machines fail in a small number of very common ways, and the people who fix them fastest are not the ones who know the most commands. They are the ones who start from the symptom, collect evidence one layer at a time, change one thing, check that the user's problem is really gone, and write down what happened.

This lesson gives you the tools for that. First the safety net: **snapshots**, what they really store, and why a snapshot is not a backup. Then the knobs: changing a VM's CPU, memory, disk and network, and predicting what each change does to the guest *and* to the host. Then the method: reading hypervisor error messages, a simple diagnosis routine, and a short **incident note**. In the lab, three copies of your `c01-ubuntu` VM are broken on purpose and you get only what their users said.

**The problem this lesson solves:** when a VM misbehaves, beginners either restore a snapshot (losing work and learning nothing) or change settings at random. You will learn to find the actual cause, fix it deliberately, and leave a record that stops it happening again. That habit is the core of operations and SRE work (C22) and of the troubleshooting labs throughout this programme.

## 2. Prerequisites

- `c01-ubuntu` built and updated, with a snapshot called `clean-install` and a VM record in your lab notebook ([C01-L05](L05_Install_And_Configure_Your_First_Virtual_Machine.md)).
- You know what vCPUs, a dynamically allocated disk and NAT are (C01-L04, C01-L05).
- You can open a terminal in the guest and run `nproc`, `free -h`, `df -h /` and `ip -brief address` (C01-L05 section 7.4).

**Self-check:**
1. Where on your host do your VM's files live, and roughly how large is its virtual disk file today?
2. How much RAM did you give `c01-ubuntu`, and how much does that leave for your host?
3. If you restored `clean-install` right now, what would you lose?

## 3. Learning objectives

After this lesson you will be able to:

1. **Take, restore and delete** snapshots, **explain** what a snapshot stores, and **explain** why a snapshot is not a backup (and how it differs from a clone and an export).
2. **Change** a VM's CPU, RAM, disk and network settings and **predict** the effect of each change on the guest and on the host, including over-commitment and host swapping.
3. **Diagnose** a VM with no network, a VM that is extremely slow and a VM whose disk is full, starting only from the symptom and using evidence from both the hypervisor and the guest.
4. **Read** a hypervisor error message to find the useful part and the matching log.
5. **Record** a fault, its evidence, cause and fix in a short incident note.

## 4. Conceptual explanation

### 4.1 What a snapshot really is

A **snapshot** (Hyper-V calls it a **checkpoint**) records the state of a VM at one moment so that you can go back to it. It sounds like a copy of the whole VM, but it is not. Copying a 15 GB disk every time would be slow and wasteful, so hypervisors use a trick:

1. When you take a snapshot, the hypervisor **freezes** the current virtual disk file. From now on it is read-only.
2. It creates a new, empty **differencing disk** (VirtualBox: a `.vdi` in the VM's `Snapshots` folder; Hyper-V: an `.avhdx` file; UTM: inside the `.qcow2` file). Every block the guest writes from now on goes into this new file.
3. When the guest reads a block, the hypervisor looks in the differencing disk first and falls back to the frozen file underneath.

That is why taking a snapshot is almost instant and costs almost no space at first: it only *starts* recording differences. The longer you run after the snapshot, the bigger the differencing disk gets.

If you take a snapshot while the VM is **running**, the hypervisor also saves the contents of the VM's RAM and device state (VirtualBox: a `.sav` file), so that restoring brings the VM back running, mid-task. A snapshot taken **powered off** stores only disks and settings, which is smaller and simpler. C01-L05 asked you to take `clean-install` powered off for that reason.

**The three snapshot operations:**

| Operation | What happens to files | What you lose or gain |
|---|---|---|
| **Take** | Current disk frozen; new empty differencing disk started | Nothing lost; a return point gained |
| **Restore** (Hyper-V: *Apply*) | The differencing disk after that snapshot is thrown away and a fresh empty one started | **Everything since the snapshot** is lost: files, installed updates, settings changes |
| **Delete** | The snapshot's differences are **merged** into its neighbour so that the VM's current state is unchanged | The return point is lost; disk space may be recovered after the merge |

Deleting a snapshot does *not* delete your current work. Beginners often get this backwards. Restoring is the destructive operation.

Snapshots can form a **tree**: take `clean-install`, later `before-lab06`, restore `clean-install` and take another, and the hypervisor keeps both branches. Each level adds another differencing file that reads must look through, so long chains make the VM's disk slower and use more space. Keep a few meaningful snapshots and delete old ones.

### 4.2 Snapshots vs clones vs backups vs exports

A **clone** is a new, separate VM made from an existing one. It gets its own name, its own identity (a new hardware UUID and new network MAC addresses, so it does not clash with the original) and its own disk:

- A **full clone** copies the whole disk. It is independent: delete the original and the clone still works.
- A **linked clone** (VirtualBox) or a **differencing-disk** VM (Hyper-V) only stores its differences from a snapshot of the original, exactly like a snapshot does. It is fast and small, but it **depends** on the original's disk and snapshot: delete those and the clone breaks. The C01-LAB06 patients are linked clones.

A **backup** is a copy of the data kept somewhere else, so it survives when the original does not. Compare the three:

| Question | Snapshot | Linked clone | Backup |
|---|---|---|---|
| Survives the host disk dying? | No: it is files on the same disk | No | **Yes**, if stored on another device or location |
| Survives deleting the VM? | No: deleted with it | No: depends on the original | **Yes** |
| Survives a corrupted base disk? | No: it is a list of *differences* from that disk | No | **Yes** |
| Survives ransomware that encrypts the host's files? | No | No | Only if the backup is offline or protected |
| Good for... | "Undo" before a risky change | Many short-lived test copies | Recovering from losing the machine |

So a **snapshot is not a backup**: it lives in the same folder, on the same disk, and depends on the same base file as the thing it protects. Backups follow the "3-2-1" idea (three copies, two kinds of media, one off-site), which C01-L17 introduced and C24 designs properly.

An **export** turns a VM into a portable file or folder that can be copied to another computer or kept as a backup:

- **OVA** (Open Virtual Appliance) is a single archive file containing an **OVF** descriptor (an XML file in a standard format describing the virtual hardware), a manifest of checksums, and the disk images. VirtualBox exports and imports OVA files (File → Export Appliance / Import Appliance, or `VBoxManage export` / `import`). Other hypervisors such as VMware can usually import them, though not every setting survives the trip.
- **Hyper-V** exports to a folder (settings, disks, checkpoints) with `Export-VM`, and imports with `Import-VM`.
- **UTM** stores each VM as a `.utm` bundle; copying the bundle while the VM is stopped moves the whole VM.

An export of a powered-off VM, copied to an external drive, *is* a simple backup.

### 4.3 Changing a VM's resources

Most hypervisors only let you change vCPUs, RAM and the disk controller while the VM is **powered off** (not paused, not saved). The settings window greys out those fields when the VM is running. Network settings and the virtual "cable" can usually be changed while it runs.

Each change has an effect on the **guest** (what Ubuntu sees and how it behaves) and on the **host** (what is left for everything else). Predict both before you click OK.

| Change | Effect on the guest | Effect on the host |
|---|---|---|
| More RAM | More room for programs and file cache; less swapping inside Ubuntu | Less RAM for the host; the reservation is made when the VM starts |
| Less RAM | Ubuntu swaps to its swap file; everything slows; at worst programs are killed | More RAM for the host |
| More vCPUs | More work in parallel (builds, many programs) | More CPU time can be demanded; if all VMs are busy, they compete |
| Fewer vCPUs | One busy program can freeze the desktop | Lighter load on the host |
| Bigger virtual disk | Disk looks bigger, but the filesystem does not grow by itself (4.6) | The disk file *may* grow larger over time |
| Network mode change | Different addresses and reachability (4.5) | None to speak of |

### 4.4 Over-committing: when the host runs out

**Over-commitment** means promising the VMs more of a resource than the host really has.

**RAM.** Add up the RAM of every running VM plus what the host itself needs. If the total is more than the host's physical RAM, the host operating system starts **swapping** (Windows calls it paging): it moves memory that has not been used recently out to a file on disk (Windows `pagefile.sys`, macOS swap files, Linux swap) and back again when needed. Disk is thousands of times slower than RAM (C01-L02's memory hierarchy), so **everything** slows down: the host, its browser, and every VM, because the VMs' memory is itself host memory that can be swapped out.

*Worked prediction.* An 8 GB host runs `c01-ubuntu` with 3,072 MB. You raise the VM to 6,144 MB "to make it faster". Windows now has 8,192 − 6,144 = 2,048 MB, half of the 4 GB it needs with a browser open. Prediction: the host starts paging heavily, Task Manager shows memory near 100% and the disk busy, and the VM gets *slower*, not faster. The fix is to go back to 3,072 MB.

**CPU.** vCPUs are scheduled onto the host's logical processors like any other program's threads. Giving VMs more vCPUs in total than the host has logical processors is normal and safe if the VMs are mostly idle; data centres do it routinely at moderate ratios. It hurts when several VMs are busy at once and must wait for their turn. Never give a single VM more vCPUs than the host has logical processors (VirtualBox shows the slider in red past that point), and remember the host needs CPU time too.

**Guest too small.** The opposite problem: the host is fine but the VM was given too little. With 1 GB of RAM and one vCPU, Ubuntu Desktop boots, but slowly; the desktop stutters, apps take a minute to open, and Ubuntu's own swap file is busy. Inside the guest, `free -h` shows a small **total** and heavy **Swap used**; `nproc` shows 1. That is patient B in the lab.

**Where to look:**

| Where | Tool | Sign of trouble |
|---|---|---|
| Windows host | Task Manager → Performance → Memory / CPU | Memory in use near 100%, *Committed* larger than physical RAM, disk busy |
| macOS host | Activity Monitor → Memory | Memory Pressure graph yellow or red, *Swap Used* growing |
| Linux host or guest | `free -h`, System Monitor → Resources | *available* near 0, *Swap used* growing |
| Guest | `nproc`, `free -h` | Values smaller than your VM record |

### 4.5 Virtual networks and the "unplugged cable"

Each virtual network card is attached to a **network mode**, and has a virtual **cable** that can be connected or disconnected (VirtualBox calls it *Cable Connected*; Hyper-V's equivalent is the adapter being *Not connected* to any switch). C01-L04 introduced the modes; here is what each means when you are diagnosing:

| Mode (VirtualBox / Hyper-V / UTM) | Guest can reach the internet? | Host can reach the guest? | Typical diagnostic sign |
|---|---|---|---|
| NAT / Default Switch / Shared Network | Yes | Only with port forwarding (VirtualBox, UTM) or by the guest's address (Hyper-V) | Course default |
| Bridged / External switch / Bridged | Yes, as its own device on your home network | Yes | Fails on some Wi-Fi and company networks that allow one device per port |
| Host-only / Internal switch / Host Only | **No** | Yes | Guest has an address but no internet |
| Internal network / Private switch | **No** | No | Only other VMs reachable |
| Not attached / Not connected / (device removed) | **No** | No | Guest has no address |
| Any mode with **cable disconnected** | **No** | No | Guest shows the link as down, "cable unplugged" |

From inside Ubuntu, `ip -brief link` shows the state of each network card. A disconnected cable looks like this:

```text
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
enp0s3           DOWN           08:00:27:4e:66:a1 <NO-CARRIER,BROADCAST,MULTICAST,UP>
```

`NO-CARRIER` means "the card is on but there is no signal on the wire", exactly what you would see on a laptop with the Ethernet cable pulled out. Ubuntu's Settings → Network shows *Cable unplugged*. The guest is fine; the fault is in the VM's settings.

### 4.6 Virtual disks: growing them, filling them

**Two layers, two sizes.** A Linux guest's storage has layers (C01-L07 explains them properly): the **virtual disk** (the hypervisor's file, with a maximum size), the **partition** (a slice of that disk), and the **filesystem** inside the partition (ext4 on Ubuntu, where files live). Growing the virtual disk in the hypervisor only grows the outer layer:

- Hypervisor: VirtualBox `VBoxManage modifymedium disk <file> --resize <MB>` or the Virtual Media Manager; Hyper-V `Resize-VHD` or *Edit Disk*; UTM drive settings → Resize. All need the VM off, and some refuse while snapshots exist.
- Guest: `lsblk` now shows a bigger **disk**, but `df -h /` still shows the old size, because the partition and the filesystem have not changed. Growing those is a separate, guest-side job (C02-L15).
- **Shrinking** a virtual disk is far harder and risky. Size generously at the start instead.

**When the guest disk fills up.** Programs that need to write fail: Software Updater refuses to run, files cannot be saved, logs stop, the desktop may even fail to log you in. `df -h /` shows `Use%` at 100%. Two details:

- ext4 keeps about **5% reserved** for the administrator (root) by default, so system services can keep working when ordinary users see 0 bytes free. That is why `df` can show 100% used while root-owned processes still write.
- The cause is usually one thing that grew: a runaway log, a forgotten download, old snapshots of something inside the guest. Find it top-down with `du` (section 7.3) instead of deleting things at random.

**In the lab** the disk is filled with `fallocate`, which *reserves* space for a file without writing data. The guest sees a full disk, but because nothing was written, the host's dynamic disk file grows only slightly. That is why the lab does not eat your host's free space.

**When the host disk fills up** (a different problem): a dynamic virtual disk cannot grow, so the hypervisor typically pauses the VM and reports that the host disk is full. Free space on the host, then resume. This is one reason for C01-L05's "keep 10 GB free" rule, and one reason to delete old snapshots.

### 4.7 Reading hypervisor error messages

Hypervisor errors look intimidating because they print everything. They follow a pattern: a sentence for humans, then codes for programmers. The useful part is usually the **most specific code**, often near the end in brackets.

An example from VirtualBox when hardware virtualisation is switched off:

```text
Failed to open a session for the virtual machine c01-ubuntu.
VT-x is disabled in the BIOS for all CPU modes (VERR_VMX_MSR_ALL_VMX_DISABLED).
Result Code: E_FAIL (0x80004005)
Component: ConsoleWrap
Interface: IConsole {...}
```

- Line 1 says *what* failed (opening a session = starting the VM). Too general.
- Line 2 says *why*, with a specific code `VERR_VMX_MSR_ALL_VMX_DISABLED`. This is the line to read and search for.
- `E_FAIL (0x80004005)` is a generic "something failed" code that appears with hundreds of different problems; searching for it alone is useless.
- `Component` and `Interface` are for VirtualBox developers.

**Where the details are logged:**

- **VirtualBox:** each VM folder has `Logs/VBox.log` (older runs in `VBox.log.1` to `.3`). In VirtualBox Manager, right-click the VM → **Show Log**. Search it for `VERR_` or `error`.
- **Hyper-V:** Event Viewer → Applications and Services Logs → Microsoft → Windows → **Hyper-V-Worker** and **Hyper-V-VMMS** → Admin.
- **UTM:** the VM's settings have a debug-log option; enable it, reproduce, and read the log it saves.

**Messages you are likely to meet:**

| Message (shortened) | Hypervisor | Meaning | Fix |
|---|---|---|---|
| `VERR_VMX_MSR_ALL_VMX_DISABLED` / `VERR_SVM_DISABLED` | VirtualBox | VT-x / AMD-V off in firmware | Enable in UEFI (C01-L05 4.2) |
| `Could not open the medium '...vdi'` with `VERR_FILE_NOT_FOUND` | VirtualBox | The disk file was moved, renamed or deleted | Put it back, or re-attach it in Settings → Storage |
| `Cannot register the hard disk ... because a hard disk ... with UUID {...} already exists` | VirtualBox | A disk file was copied by hand, so two files have the same internal ID | Use the hypervisor's Clone, not a file copy |
| `Not enough memory in the system to start the virtual machine` | Hyper-V | Requested startup RAM not free on the host | Close programs or lower the VM's RAM |
| The boot image's hash and certificate are not allowed / `No operating system was loaded` | Hyper-V | Wrong Secure Boot template or boot order | Template *Microsoft UEFI Certificate Authority*; disk first in Firmware |
| VM paused, host disk full | Any | Dynamic disk could not grow | Free host space, resume |

### 4.8 A simple diagnosis routine

When something is wrong, resist the urge to start clicking. Work through these steps and **write down what you find at each one**:

1. **State the symptom precisely.** Not "the VM is broken" but "Firefox shows *We can't connect to the server* for every site, since this morning".
2. **Ask what changed recently.** Updates, settings, a new snapshot restore, the host moved to a different network. Most faults follow a change.
3. **Check one layer at a time, outside-in or inside-out.** For a VM the layers are: the **host** (enough RAM, disk, network?), the **hypervisor settings** (CPU, RAM, disk, network mode, cable), the **guest operating system** (does it see the hardware, does it have an address, is its disk full?), and the **application** (Firefox, Software Updater).
4. **Collect evidence before you change anything:** command output, screenshots, error messages, log lines. Evidence is what you will put in the incident note.
5. **Change one thing**, the one your evidence points to. If you change three things and it works, you do not know which one fixed it.
6. **Verify from the user's point of view.** The user did not complain about a setting; they complained that Firefox could not load pages. Load a page.
7. **Record it** in an incident note.

This is the same routine C01-L18 uses for a failing application, with more layers (process, port, data). It scales all the way to the production incidents in C22.

### 4.9 Writing an incident note

An **incident note** is a short written record of a fault: what happened, who was affected, why it happened, how it was fixed, and what will stop it happening again. Teams write them so that the next person facing the same symptom finds the answer in minutes, and so that repeated faults become visible. Good notes are **blameless**: they describe what happened and why it was possible, not who to blame.

A template that fits on half a page:

```text
Incident: <one-line title>                         Date: <date>    Author: <you>
Summary:      What the user saw, in one or two sentences.
Impact:       Who or what was affected, and for how long.
Timeline:     When it started, when it was noticed, when it was fixed.
Evidence:     The commands/screens you checked and what they showed.
Cause:        The underlying reason (not the symptom).
Fix:          Exactly what you changed.
Verification: How you proved the user's problem was gone.
Prevention:   What would stop it happening again or catch it sooner.
```

An example from Brewbase:

```text
Incident: Developer VM "dev-ana" has no internet               Date: 2026-11-10
Summary:      Ana's Ubuntu VM could not load any web page or run apt update.
Impact:       One developer blocked for 40 minutes.
Timeline:     09:05 noticed; 09:20 cause found; 09:45 fixed and verified.
Evidence:     ip -brief link showed enp0s3 DOWN, NO-CARRIER. VirtualBox
              Settings > Network > Adapter 1 > Advanced: Cable Connected unticked.
Cause:        The cable option was unticked while testing offline behaviour
              last week and not re-enabled.
Fix:          Ticked Cable Connected (no restart needed).
Verification: wget --spider https://ubuntu.com printed OK; apt update succeeded.
Prevention:   Take a named snapshot before offline tests and note the change in
              the VM record; add "check cable" to the team's VM checklist.
```

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Snapshot / checkpoint | Return point for a VM, stored as a frozen disk plus differencing disks | Backup |
| Differencing disk | File holding only the blocks changed since a snapshot | A full copy of the disk |
| Restore (apply) | Return to a snapshot, discarding everything since | Delete (which keeps the current state) |
| Full clone / linked clone | Independent copy of a VM / copy that depends on the original's snapshot | Snapshot |
| Backup | Copy kept somewhere else, that survives losing the original | Snapshot; RAID (C24) |
| OVA / OVF | Single-file VM export / its XML description of the virtual hardware | ISO (an installation disc image) |
| Over-commitment | Promising VMs more RAM or CPU than the host has | Over-provisioning one VM |
| Swapping (paging) | OS moving memory to disk when RAM runs out | Swap partition size (C02-L16) |
| NO-CARRIER | Network card up but no signal on the (virtual) wire | No IP address (could be DHCP) |
| Incident note | Short blameless record of a fault: impact, evidence, cause, fix, prevention | A bug report to a vendor |

## 5. Architecture and working principles

What your VM looks like on the host disk after a snapshot (VirtualBox shown; Hyper-V and UTM work the same way with different file names):

```text
VirtualBox VMs/c01-ubuntu/
├── c01-ubuntu.vbox              settings: CPU, RAM, network, the snapshot tree
├── c01-ubuntu.vdi               base disk, frozen at clean-install (read-only now)
├── Snapshots/
│   └── {9b1e3c...}.vdi          differencing disk: every block written since clean-install
└── Logs/
    └── VBox.log                 what happened at the last start
```

**Reading and writing after a snapshot:**

1. The guest asks to **read** block 1,000 of its disk. The hypervisor checks the newest differencing disk; if block 1,000 is there, it uses that copy, otherwise it reads the frozen base disk.
2. The guest **writes** block 1,000. The write always goes to the newest differencing disk. The base disk never changes, which is what makes the restore possible.
3. **Restore** = throw away the differencing disk and start a new empty one. The guest instantly sees the base disk exactly as it was.
4. **Delete the snapshot** = merge the differencing disk's blocks into the base (or into the next snapshot), so there is one file fewer to look through.

**A linked clone** is the same picture with a second VM: the patient's own differencing disk sits on top of `c01-ubuntu`'s frozen `clean-install` disk. That is why the lab's clones take seconds to create, and why deleting `c01-ubuntu` or its `clean-install` snapshot would break them (VirtualBox will not let you delete a snapshot while linked clones depend on it).

**Why a snapshot fails as a backup, in this picture:** every file above is in one folder on one host disk. If that disk fails, or the base `.vdi` is corrupted, the snapshot cannot help, because the snapshot *is* a list of differences from that base.

## 6. Real-world engineering examples

**The snapshot that ate the datastore.** An operations team snapshots a database VM before a risky upgrade on a shared virtualisation host. The upgrade goes well, and nobody deletes the snapshot. Six months later the differencing file has grown to hundreds of gigabytes, the shared storage fills, and every VM on that storage pauses at once. The fix is to free space and delete (merge) the snapshot, which takes hours. The lesson teams take from it: snapshots are for hours or days, with an owner and a deletion date, never a long-term safety net.

**Over-committed laptops at Brewbase.** A Brewbase developer on a 16 GB laptop runs `c01-ubuntu` with 4 GB, then two more course VMs with 2 GB each, and Docker Desktop with 4 GB, plus a browser. The laptop crawls and the fan never stops. Task Manager shows memory above 95% and the disk constantly busy: the host is paging. Adding the numbers (4 + 2 + 2 + 4 = 12 GB for VMs and containers, leaving under 4 GB for Windows and the browser) explains it in a minute. The fix is to stop the VMs she is not using; no setting inside any VM would have helped.

**"It was slow, so I gave it more CPUs."** A support engineer sees a slow test VM and raises it from 2 to 8 vCPUs on a 4-core, 8-thread laptop. It gets slower: the VM now competes with the host for every logical processor. The evidence (host CPU at 100%, VM's `nproc` showing 8) points straight to the change. Two vCPUs and closing a video call fixes it. The incident note's prevention line: "Size VMs from the build sheet; record any change in the VM record."

## 7. Technical demonstration

Commands below run on the **host** unless the comment says "guest". VirtualBox commands are shown for a Linux/macOS terminal or Git Bash on Windows; in PowerShell, run `$vbm = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"` once and then use `& $vbm` in place of `VBoxManage`. Outputs are illustrative of the format; IDs and numbers will differ on your machine.

### 7.1 Snapshots from the command line

```bash
# Host, VirtualBox. The VM is powered off.
VBoxManage snapshot c01-ubuntu take before-lab06 --description "Before C01-LAB06"
VBoxManage snapshot c01-ubuntu list
```

```text
0%...10%...20%...30%...40%...50%...60%...70%...80%...90%...100%
   Name: clean-install (UUID: 1d6f0a52-...)
      Name: before-lab06 (UUID: 77aa91c4-...) *
```

The indentation shows the tree: `before-lab06` was taken after (on top of) `clean-install`. The `*` marks the snapshot the current state is based on.

```bash
VBoxManage snapshot c01-ubuntu restore clean-install   # destructive: discards everything since clean-install
VBoxManage snapshot c01-ubuntu delete before-lab06     # merges; current state unchanged
```

**Hyper-V (administrator PowerShell):**

```powershell
Checkpoint-VM -Name c01-ubuntu -SnapshotName before-lab06
Get-VMSnapshot -VMName c01-ubuntu | Select-Object Name, CreationTime, ParentSnapshotName
Restore-VMSnapshot -VMName c01-ubuntu -Name clean-install -Confirm:$false
Remove-VMSnapshot -VMName c01-ubuntu -Name before-lab06
```

`-Confirm:$false` skips the "are you sure?" prompt; use it only when you are sure. **UTM:** the VM's **Snapshots** tab has New, Restore, Rename and Delete.

**Common errors:** `This machine does not have any snapshots` (wrong VM name, or the snapshot was never taken); `Snapshot operation failed ... machine is locked` (the VM is running or its settings window is open; close it or power off).

### 7.2 Reading and changing resources

```bash
# Host, VirtualBox: show the key settings in machine-readable form
VBoxManage showvminfo c01-ubuntu --machinereadable | grep -E '^(memory|cpus|nic1|cableconnected1|VMState)='
```

```text
VMState="poweroff"
memory=4096
cpus=2
nic1="nat"
cableconnected1="on"
```

`--machinereadable` prints one `key=value` per line, which is easy for scripts (the lab's `check.sh` reads exactly these keys). `grep -E` keeps only the lines whose key is in the list. In PowerShell, replace `grep -E '...'` with `Select-String '^(memory|cpus|nic1|cableconnected1|VMState)='`.

```bash
# Host, VirtualBox. Change RAM and vCPUs (VM must be powered off); reconnect the cable (works while running)
VBoxManage modifyvm c01-ubuntu --memory=4096 --cpus=2
VBoxManage modifyvm c01-ubuntu --cable-connected1=on           # powered off
VBoxManage controlvm c01-ubuntu setlinkstate1 on               # running
```

If you run `modifyvm` on a running VM you get an error saying the machine is **locked**: shut it down first. `modifyvm` succeeds silently: no output means it worked; check with `showvminfo` again.

**Hyper-V:**

```powershell
Get-VM -Name c01-ubuntu | Select-Object Name, State, ProcessorCount, @{n='RAM_MB'; e={$_.MemoryStartup / 1MB}}
Set-VMMemory -VMName c01-ubuntu -StartupBytes 4GB
Set-VMProcessor -VMName c01-ubuntu -Count 2
Get-VMNetworkAdapter -VMName c01-ubuntu | Select-Object VMName, SwitchName, Status
Connect-VMNetworkAdapter -VMName c01-ubuntu -SwitchName "Default Switch"
```

```text
Name       State ProcessorCount RAM_MB
----       ----- -------------- ------
c01-ubuntu Off                2   4096
```

The `@{n=...; e=...}` part is a calculated column: it divides the bytes Hyper-V stores by `1MB` so the value is readable. An empty `SwitchName` means the adapter is not connected (Hyper-V's "unplugged cable").

### 7.3 Collecting evidence inside the guest

**Network (guest terminal):**

```bash
ip -brief link
ip -brief address
```

Healthy NAT guest: `enp0s3 UP` with `10.0.2.15/24`. Disconnected cable: `DOWN` with `NO-CARRIER`, and no IPv4 address. Has an address but still no internet? Check the mode (host-only has addresses but no route out) and whether the host itself is online.

**Speed (guest terminal):**

```bash
nproc
free -h
```

A starved VM (1,024 MB, 1 vCPU) looks something like:

```text
1
               total        used        free      shared  buff/cache   available
Mem:           957Mi       812Mi        58Mi        21Mi       224Mi       145Mi
Swap:          3.8Gi       1.1Gi       2.7Gi
```

One processor, under 1 GiB total, little **available**, and over a gigabyte already in **swap**: Ubuntu is constantly moving memory to disk. Compare with your VM record.

**Disk (guest terminal):**

```bash
df -h /
sudo du -xh --max-depth=1 / 2>/dev/null | sort -h | tail -n 5
```

```text
Filesystem      Size  Used Avail Use% Mounted on
/dev/sda2        30G   28G  150M 100% /
2.0G    /home
4.3G    /snap
6.1G    /usr
15G     /var
28G     /
```

- `du` (disk usage) adds up the space used under each directory. `-x` stays on this filesystem (skips `/proc` and other special ones), `-h` prints human units, `--max-depth=1` shows only one level, `2>/dev/null` hides "permission denied" noise, and `sort -h` sorts human-readable sizes; `tail -n 5` shows the five largest.
- `/var` at 15G is suspicious (it is normally a few GB). Repeat on `/var`, then on whatever is largest inside it, until you reach a single file. `ls -lh <file>` shows its size; ask what wrote it before deleting it.

The illustrative sizes above match a 30 GB disk with one runaway file of about 13 GB in `/var`; the 5% root reserve (about 1.5 GB) explains why Used plus Avail is less than Size.

### 7.4 Exporting and importing

```bash
# Host, VirtualBox. Shut the VM down first.
VBoxManage export c01-ubuntu --output=c01-ubuntu.ova
VBoxManage import c01-ubuntu.ova --dry-run
```

```text
0%...10%...20%...30%...40%...50%...60%...70%...80%...90%...100%
Successfully exported 1 machine(s).
```

The export compresses the used part of the disk into the `.ova`, so it is usually smaller than the disk's maximum size but similar to its current size on the host. `--dry-run` shows what an import *would* create without doing it. **Hyper-V:** `Export-VM -Name c01-ubuntu -Path D:\vm-exports` (creates a folder), and `Import-VM -Path <folder>\Virtual Machines\<id>.vmcx -Copy -GenerateNewId` to import a copy with a new identity.

## 8. Hands-on lab

The full lab is in [`../labs/LAB06_Three_Sick_VMs/README.md`](../labs/LAB06_Three_Sick_VMs/README.md). Summary:

- **Objective:** diagnose and fix three broken copies of `c01-ubuntu` from their symptoms alone, write an incident note for each, then practise restoring `clean-install` on the original.
- **Environment and cost:** your hypervisor and `c01-ubuntu` (tier `local-vm`); free; about 75 minutes.
- **Starts broken:** `setup.sh` (VirtualBox) or `hyperv-lab06.ps1 -Action setup` (Hyper-V) creates `c01-patient-a`, `-b` and `-c` as linked clones and breaks them; on UTM you follow a written checklist. The symptoms: "no internet", "incredibly slow", "not enough disk space".
- **Rules:** no restoring snapshots on the patients, no re-cloning; evidence before changes; one change at a time.
- **Validation:** `check.sh` (or `-Action check`) fails after setup and passes once the host-side faults are fixed; you confirm the guest-side checks (internet, `nproc`/`free -h`, `df -h /`) and the three incident notes against the README checklist.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| "I restored the snapshot and my work is gone" | Restore discards everything after the snapshot | Take a new snapshot before restoring if you might want the current state; copy important files out first |
| "I deleted a snapshot and expected to go back" | Delete merges and keeps the current state | Use Restore (Apply) to go back |
| VM disk file keeps growing although the guest deletes files | Dynamic disks grow but do not shrink by themselves; old snapshots hold old blocks | Delete snapshots you no longer need; compacting is an advanced topic |
| Cannot change RAM or CPU (fields greyed out) | VM is running, paused or in a saved state | Shut down fully (not Save State), then change |
| VM slower after giving it more RAM or vCPUs | Host over-committed and swapping, or CPU contention | Check host Task Manager / Activity Monitor; reduce back to the plan |
| Guest has an address but no internet | Host-only/internal mode, or the host's VPN/firewall | Switch to NAT; test the host's own connection |
| Guest has no address, link shows NO-CARRIER | Cable disconnected / adapter not connected | Reconnect the cable or switch |
| Disk resized in the hypervisor but `df` shows the old size | Partition and filesystem not grown | Expected; guest-side growth is C02-L15 |
| "Cannot register the hard disk ... already exists" | A `.vdi` file was copied by hand | Use Clone or Export/Import instead of copying disk files |
| Linked clone will not start after the original was changed | Its base snapshot or disk was deleted or moved | Keep the original and its snapshot while linked clones exist |

**Habits that prevent most VM incidents:** keep your VM record current; take a named snapshot before risky changes and delete it when you are sure; never edit or move VM files in the file manager while the hypervisor is open; keep host disk space free.

## 10. Best practices

- **Snapshot before risky changes, delete after.** Give each snapshot a meaningful name and a short life; long chains cost space and speed.
- **Take snapshots powered off** when you can: smaller, simpler and consistent.
- **Back up what matters elsewhere.** Export a powered-off VM to another disk, or copy your work out of the VM. A snapshot is an undo button, not a backup.
- **Use linked clones for throwaway tests**, full clones or exports for anything you want to keep independently.
- **Change one thing at a time** and record it in the VM record; you will need the record when diagnosing.
- **Watch both sides:** host monitor (Task Manager, Activity Monitor) and guest monitor (System Monitor, `free -h`) together tell you whether the problem is too little for the guest or too much for the host.
- **Read the specific error code**, not the generic one, and check the hypervisor's log before searching the web.
- **Write the incident note while it is fresh**, blameless and with evidence.

## 11. Knowledge check

1. **(Multiple choice)** You want to undo everything you did in the VM since yesterday's snapshot. Which operation?
   a) Delete the snapshot b) Restore (apply) the snapshot c) Take a new snapshot d) Clone the VM
2. **(Conceptual)** A colleague says "I don't need backups, I take a snapshot every Friday." Give three situations in which those snapshots would not save their work.
3. **(Calculation and prediction)** A 16 GB host runs `c01-ubuntu` (4 GB). The learner starts two more VMs with 4 GB each and raises `c01-ubuntu` to 6 GB. Assume the host needs 4 GB. Will the host swap? Show the arithmetic and predict what the learner will notice.
4. **(Scenario)** Inside a VM, `ip -brief link` shows `enp0s3 DOWN ... <NO-CARRIER,...>`. What layer is the fault most likely in, where exactly do you look, and how do you verify the fix?
5. **(Scenario)** A VM's Software Updater says there is not enough free disk space. `df -h /` shows `Use% 100%`. Describe, with commands, how you find the cause without deleting anything at random.
6. **(Practical)** You grew a VM's virtual disk from 30 GB to 40 GB. Inside the guest, `lsblk` shows a 40G disk but `df -h /` still shows 30G. Explain why, and say whether anything is broken.
7. **(Practical)** Which part of this message would you search for, and what does it tell you? `Failed to open a session for the virtual machine c01-ubuntu. AMD-V is disabled in the BIOS (or by the host OS) (VERR_SVM_DISABLED). Result Code: E_FAIL (0x80004005)`
8. **(Conceptual)** Why does deleting the `clean-install` snapshot of `c01-ubuntu` break the lab's patient VMs, but not `c01-ubuntu` itself?
9. **(Scenario)** You fixed a slow VM by changing three settings at once and it now works. Why is this a problem for your incident note, and what should you have done?

Answers with explanations: [`../exercises/L06_answers.md`](../exercises/L06_answers.md)

## 12. Practical assignment

**The Monday morning VM.** On Monday a Brewbase developer, Tom, reports: *"My Ubuntu VM is unusable since Friday. It takes five minutes to log in, and the update tool says it can't download anything."* He sends this evidence:

```text
Host: Windows 11, 8 GB RAM, 4 cores / 8 logical processors, 120 GB SSD with 9 GB free.
Task Manager (VM running): Memory 7.8/7.9 GB (98%), Disk 0: active time 100%.
VirtualBox settings for "tom-dev": 6144 MB RAM, 6 CPUs, NAT, 60 GB dynamic disk.
Tom: "On Friday I gave it more memory and CPUs because the build was slow."
Snapshots: "fresh-install" (8 months ago), "pre-upgrade" (5 months ago), "test" (3 months ago).
VM folder size on the host: 71 GB.
Inside the guest: nproc -> 6; free -h -> total 5.8Gi, available 3.9Gi;
df -h / -> Size 59G, Used 31G, Avail 25G, Use% 56%.
wget -q --spider https://ubuntu.com -> no output, exit status 4.
```

**Requirements:**
1. Apply the diagnosis routine (section 4.8): list each layer you check and what the evidence says about it.
2. Identify **every** problem (there is more than one), separating causes from symptoms.
3. Give the fix for each, in the order you would apply them, and predict the effect of each on the host and on the guest.
4. Explain to Tom, in two or three sentences without jargon, why his snapshots are not a backup and what he should do instead.
5. Write the incident note using the section 4.9 template.

**Acceptance criteria:**
- The RAM over-commitment is identified with arithmetic (host left with about 2 GB) and linked to the host's 98% memory and 100% disk activity.
- The vCPU setting is identified as excessive against the 8 logical processors, with a corrected value.
- The low host disk space and the three old snapshots are linked (71 GB folder for a VM using 31 GB) and the fix deletes snapshots rather than restoring them.
- The `wget` failure is handled as a separate evidence line with a plausible check (for example re-testing after the host recovers, checking the adapter and the host's own connection), not ignored.
- The note follows the template, is blameless, and the prevention section contains at least two concrete actions.

Hints (open only after a real attempt): [`../exercises/L06_hints.md`](../exercises/L06_hints.md) · Reference solution (open last): [`../exercises/L06_solution.md`](../exercises/L06_solution.md)

## 13. Lesson summary

- A **snapshot** freezes the VM's disk and records later changes in differencing disks. **Restore** throws away everything since the snapshot; **delete** merges and keeps the current state.
- A snapshot is **not a backup**: same disk, same folder, depends on the same base file. Backups live elsewhere; exports (OVA, Hyper-V export, a copied `.utm` bundle) of a powered-off VM can serve as simple backups.
- **Clones** are separate VMs; **linked clones** are cheap but depend on the original's snapshot.
- Change CPU and RAM with the VM **powered off**, and predict the effect on both guest and host. **Over-committed RAM** makes the host swap and slows everything; **too little** RAM or CPU makes the guest crawl.
- A disconnected virtual cable shows as `NO-CARRIER` in `ip -brief link`; the wrong network mode can give an address but no internet.
- Growing a virtual disk does not grow the guest filesystem; find what fills a disk with `df` then `du`, top-down.
- Read the **specific** error code (`VERR_...`), not the generic one, and check `VBox.log` or Event Viewer.
- Diagnose by **symptom → recent change → one layer at a time → evidence → one change → verify as the user → incident note**.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) (Professor Messer): the troubleshooting-methodology video describes a structured routine much like section 4.8, from an IT-support angle.
- [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/) (Remzi and Andrea Arpaci-Dusseau): the chapters "Beyond Physical Memory" explain what swapping really does and why it is so slow.
- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short explainers on virtualisation and on backup and storage concepts. Vendor-authored, so examples favour Red Hat products.
