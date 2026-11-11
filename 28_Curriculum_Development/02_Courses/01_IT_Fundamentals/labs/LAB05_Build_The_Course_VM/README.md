# C01-LAB05 Build the course VM

> Lesson: [C01-L05 Install and configure your first virtual machine](../../lessons/L05_Install_And_Configure_Your_First_Virtual_Machine.md) · Tier: `local-vm` · Cost: free · About 2-2.5 hours (mostly waiting for downloads and installs) · Status: draft

## Objective

Build the virtual machine you will use for the rest of course C01: an Ubuntu 24.04 LTS Desktop VM named **`c01-ubuntu`**, sized from your C01-LAB02 plan, fully updated, checked from the inside, saved as a snapshot called **`clean-install`**, and documented in your lab notebook.

> **Later labs depend on these names.** C01-LAB06 clones `c01-ubuntu` from its `clean-install` snapshot; C01-LAB07 onwards run inside it. Use exactly `c01-ubuntu` and `clean-install`. Use the username `learner` if you want your screen to match the lessons.

## Environment and cost

Your own computer (Windows 11, macOS or Linux) with administrator rights, at least 8 GB RAM, at least 40 GB free disk and an internet connection. All software is free. The only "cost" is about 6 GB of download and 10-15 GB of disk space.

## Prerequisites

- Lesson C01-L05 read up to section 7.
- Your C01-LAB02 hardware inventory and VM sizing plan.
- A lab notebook (text file, document or paper).

## Tools and versions

| Your host | Hypervisor | Ubuntu image (newest 24.04.x; names current in November 2026) |
|---|---|---|
| Windows 11 Home | VirtualBox 7.2 | `ubuntu-24.04.5.1-desktop-amd64.iso` from `releases.ubuntu.com/24.04/` |
| Windows 11 Pro/Enterprise/Education | Hyper-V (built in) or VirtualBox 7.2 | same amd64 ISO |
| Linux (x86-64) | VirtualBox 7.2 | same amd64 ISO |
| Mac with Intel CPU | VirtualBox 7.2 (macOS / Intel hosts package) | same amd64 ISO |
| Mac with Apple Silicon | UTM (current release) | `ubuntu-24.04.5-desktop-arm64.iso` from `cdimage.ubuntu.com/releases/24.04/release/` |

Checksum tools are built in: `Get-FileHash` (Windows PowerShell), `shasum` (macOS), `sha256sum` (Linux).

## What you will build

```text
Your computer (host) ── hypervisor ── VM "c01-ubuntu"
                                       ├─ 2 vCPUs, 3 GB (8 GB host) or 4 GB (16 GB host) RAM
                                       ├─ 25-30 GB dynamically allocated disk
                                       ├─ NAT network (VirtualBox NAT / Hyper-V Default Switch / UTM Shared Network)
                                       ├─ Ubuntu 24.04 LTS Desktop, hostname c01-ubuntu, user learner
                                       └─ snapshot: clean-install
```

## Steps

Start a new page in your lab notebook titled **VM record: c01-ubuntu** and fill it in as you go (the template is in lesson section 4.10).

### Step 1: confirm your sizing plan

1. Open your C01-LAB02 inventory. Write down host OS and edition, CPU model, logical processors, RAM, free disk.
2. Pick the hypervisor from the table above and the sizes from lesson section 4.5.
3. Do the two checks and write them down:
   - Host RAM (MB) − VM RAM (MB) ≥ 4,096
   - Free disk (GB) − VM maximum disk (GB) − 6 (ISO) ≥ 10

**Expected:** both inequalities hold. If not, reduce the VM disk to 25 GB, free some space, or use the Multipass fallback (lesson 4.9).

### Step 2: check (and if needed enable) hardware virtualisation

- **Windows:** Task Manager → Performance → CPU → **Virtualization**. Or in PowerShell: `(Get-CimInstance Win32_ComputerSystem).HypervisorPresent` (True means already on).
- **Linux:** `lscpu | grep -i virtualization` prints `VT-x` or `AMD-V`.
- **Mac:** `sysctl kern.hv_support` prints `kern.hv_support: 1`.

**Expected:** Enabled / `VT-x` or `AMD-V` / `1`. If Windows shows Disabled, follow lesson section 4.2 to enable Intel Virtualization Technology or SVM Mode in the UEFI firmware, then check again.

**Why:** without it the hypervisor cannot run the VM at usable speed, and the error appears only later, at the first start.

### Step 3: install the hypervisor

Follow Appendix A (VirtualBox), B (Hyper-V: `Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All` in an administrator PowerShell, then restart) or C (UTM) at the end of this README. Record the version (VirtualBox: Help → About; UTM: UTM → About UTM).

**Expected:** VirtualBox Manager, Hyper-V Manager or UTM opens with an empty list of machines.

### Step 4: download and verify the ISO

1. Download the ISO for your CPU architecture and the `SHA256SUMS` file from the **same** folder.
2. Compute the hash:
   - Windows: `Get-FileHash .\<iso-file> -Algorithm SHA256`
   - macOS: `shasum -a 256 <iso-file>`
   - Linux: `sha256sum -c SHA256SUMS --ignore-missing`
3. Compare all 64 characters with the line for your exact file name (Windows: use the `-eq` comparison from lesson section 7.3).
4. Record the first eight characters in your notebook.

**Expected:** `True` (PowerShell `-eq`), identical hashes (macOS), or `<iso-file>: OK` (Linux). If it does not match, delete the file and download it again. Do not continue with a mismatched file.

### Step 5: create and configure the VM

Create **`c01-ubuntu`** with your planned vCPUs, RAM, disk and NAT network, attaching the verified ISO:

- **VirtualBox:** New → tick **Skip Unattended Installation**; dynamic VDI; then Settings → Display → Video Memory 128 MB (Appendix A).
- **Hyper-V:** Generation 2, **Dynamic Memory off**, Default Switch; then Settings → Security → Template **Microsoft UEFI Certificate Authority** and Processor → 2 (Appendix B).
- **UTM:** Virtualize → Linux, QEMU backend, Shared Network (Appendix C).

**Expected:** the VM appears in the list, powered off, with the settings you planned. Open its settings once more and compare each value against your notebook.

### Step 6: install Ubuntu

Start the VM and follow lesson section 4.7: Interactive installation, Default selection, Erase disk (the virtual disk only), computer's name **`c01-ubuntu`**, username **`learner`**. Restart when asked; on UTM, shut down and **clear** the ISO first.

**Expected:** after the restart, the Ubuntu login screen shows your account. Log in and finish (or skip) the Welcome wizard.

### Step 7: guest tools

- **VirtualBox:** `sudo apt install -y bzip2 gcc make perl`, Devices → Insert Guest Additions CD image, `sudo sh /media/$USER/VBox_GAs_*/VBoxLinuxAdditions.run`, restart, then Devices → Shared Clipboard → Bidirectional.
- **Hyper-V:** nothing to install (integration services are in the kernel). Optionally choose a larger resolution in Settings → Displays.
- **UTM:** `sudo apt install -y spice-vdagent spice-webdavd`, then restart.

**Expected:** VirtualBox and UTM: resizing the VM window resizes the Ubuntu desktop; text copied on the host can be pasted in the guest's Text Editor (on Hyper-V, use the console's Clipboard → Type clipboard text).

### Step 8: apply all updates

Open **Software Updater**, install everything offered, restart, and run it again until it reports that the software is up to date.

**Expected:** "The software on this computer is up to date." (Optional terminal check: `sudo apt update` ends with `All packages are up to date.`)

### Step 9: verify from the inside

1. **Settings → About** (System Details): note Memory, Processor, Disk Capacity and OS Name.
2. **System Monitor → Resources**: count the CPU lines (one per vCPU) and note total memory.
3. **Terminal:**

   ```bash
   # Ubuntu 24.04 guest
   hostnamectl | grep -E 'Static hostname|Virtualization|Operating System|Architecture'
   nproc
   free -h
   df -h /
   ip -brief address
   wget -q --spider https://ubuntu.com && echo "internet OK"
   ```

4. Open **Firefox** in the guest and load `https://ubuntu.com` (or any site).

**Expected (example: VirtualBox, 2 vCPUs, 4,096 MB):**

```text
 Static hostname: c01-ubuntu
  Virtualization: oracle
Operating System: Ubuntu 24.04.5 LTS
    Architecture: x86-64
2
               total        used        free      shared  buff/cache   available
Mem:           3.8Gi       1.6Gi       0.9Gi        48Mi       1.5Gi       2.2Gi
Swap:          3.8Gi          0B       3.8Gi
Filesystem      Size  Used Avail Use% Mounted on
/dev/sda2        30G   12G   17G  42% /
lo               UNKNOWN        127.0.0.1/8 ::1/128
enp0s3           UP             10.0.2.15/24 fe80::a00:27ff:fe4e:66a1/64
internet OK
```

Your numbers follow your plan: `nproc` equals your vCPUs; **total** memory is slightly below your RAM setting (about 2.8Gi for 3,072 MB); **Size** is close to your disk maximum. Hyper-V shows `microsoft`, `eth0` and a `172.x.x.x` address; UTM shows `qemu`, `arm64`, `/dev/vda2` and a `192.168.64.x` address.

Record every value in your notebook.

### Step 10: take the `clean-install` snapshot

Shut Ubuntu down (top-right menu → Power Off). Then:

- **VirtualBox:** select the VM → Snapshots → **Take**, name `clean-install`, description "Fresh Ubuntu 24.04, updated, guest tools installed". Or on the host: `VBoxManage snapshot c01-ubuntu take clean-install`.
- **Hyper-V:** administrator PowerShell `Checkpoint-VM -Name c01-ubuntu -SnapshotName clean-install`.
- **UTM:** select the VM → **Snapshots** tab → **New**, name `clean-install`. (If your UTM version shows no Snapshots tab, right-click the VM → **Clone**, name the copy `c01-ubuntu-clean-install`, and never start that copy; it is your restore point.)

**Expected:** the snapshot list shows `clean-install` (Hyper-V: `Get-VMSnapshot -VMName c01-ubuntu` lists it).

### Step 11: complete the VM record

Fill in every line of the section 4.10 template, including **Why** for RAM and vCPUs.

## Validation

Your lab is complete when:

- [ ] Virtualisation is confirmed enabled (Step 2) and the hypervisor version is recorded.
- [ ] The ISO's SHA-256 matched `SHA256SUMS`; the first eight characters are in your notebook.
- [ ] The VM is named `c01-ubuntu`, its hostname is `c01-ubuntu`, and Ubuntu reports **24.04** LTS.
- [ ] `nproc` and Settings → About show the vCPU count and (approximately) the RAM you configured.
- [ ] Firefox in the guest loads a web page and `wget --spider` prints `internet OK`.
- [ ] Software Updater reports the system is up to date.
- [ ] The snapshot `clean-install` exists, taken with the VM powered off.
- [ ] Your VM record is complete, with a justification for each resource choice.

This lab installs software on your own computer through graphical tools, so it is checked by you against this list rather than by a script. C01-SV1 later checks a similar build with a script.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `VERR_VMX_MSR_ALL_VMX_DISABLED` or `VERR_SVM_DISABLED` when starting | Virtualisation off in firmware | Step 2 and lesson 4.2 |
| Green turtle in the VirtualBox status bar | VirtualBox running through Hyper-V / Memory integrity | Expected; continue |
| Hyper-V: boot image "hash and certificate are not allowed", then network boot | Wrong Secure Boot template | Template **Microsoft UEFI Certificate Authority** |
| Hyper-V: VM boots straight to network (PXE) | ISO not attached or not first boot device | Settings → SCSI Controller → DVD Drive → Image file; Firmware → move DVD to the top |
| UTM: installer starts again after installation | ISO still attached | Shut down, clear CD/DVD, start |
| Installer says the disk is too small | Disk under 25 GB | Shut down, delete the VM's disk, create one of 25-30 GB (or resize: C01-L06) |
| Guest Additions build fails | Missing build tools, or Ubuntu was updated without restarting | `sudo apt install -y bzip2 gcc make perl`, restart, rerun the installer |
| `wget: unable to resolve host address` | No network or DNS in the guest | Check the adapter is attached to NAT / Default Switch / Shared Network and the host is online |
| Host freezes while the VM runs | Too much RAM given to the VM | Shut down, lower RAM to the course size |
| Software Updater "Not all updates can be installed" | Updates are being phased in gradually | Install what is offered; the rest arrives in later runs. Not an error |

## Cleanup

Nothing to remove: keep `c01-ubuntu` and its `clean-install` snapshot for the rest of the course. You may delete the downloaded ISO to recover about 6 GB (you can download it again), but keep `SHA256SUMS`'s first-eight-characters note in your record.

## Stretch goals

- Take a second snapshot called `before-lab06` just before you start C01-LAB06, and explain in your notebook why two snapshots may be better than one.
- Install a second hypervisor-independent tool in the guest, for example `sudo apt install -y htop`, and compare its view of CPUs and memory with System Monitor.
- On Windows with VirtualBox, run `VBoxManage showvminfo c01-ubuntu --machinereadable` in PowerShell (`& "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" showvminfo c01-ubuntu --machinereadable`) and find the lines `memory=`, `cpus=` and `nic1=`. These are the settings C01-LAB06's scripts read.

## Appendix: hypervisor walkthroughs

Menus and labels change slightly between hypervisor versions; these steps were written for VirtualBox 7.2, Hyper-V on Windows 11 and current UTM, and have not yet been validated click by click. If a label differs on your screen, look for the closest match.

### Appendix A: VirtualBox (Windows, Linux, Intel Mac)

**Install.** Download the VirtualBox 7.2 package for your host from `https://www.virtualbox.org/wiki/Downloads` (Windows hosts, macOS / Intel hosts, or Linux distributions). On Windows, run the installer as an administrator and accept the defaults. Expect two messages: a warning that network interfaces will be reset briefly (your internet drops for a few seconds) and, on some versions, a note about missing Python bindings or a Visual C++ runtime; the installer offers to add the runtime, and the Python bindings are not needed for this course. On Ubuntu or Debian hosts, use the `.deb` from the Linux downloads page. You do **not** need the separate Extension Pack.

**Create the VM** (VirtualBox Manager → **New**):

1. **Name** `c01-ubuntu`; **ISO Image**: your verified `.iso`; type Linux, version Ubuntu (64-bit) should fill in automatically.
2. Tick **Skip Unattended Installation**. VirtualBox can install Ubuntu for you with default answers, but you would miss the installer, and it sets a default username and password you did not choose.
3. **Hardware:** Base Memory from your plan (3072 or 4096 MB); Processors 2. Leave **Enable EFI** as it is.
4. **Hard disk:** Create a virtual hard disk now, 25 or 30 GB, **Pre-allocate Full Size** unticked (that keeps it dynamic). Format VDI.
5. **Finish**, then select the VM → **Settings** → **Display** → Video Memory 128 MB; **Network** → Adapter 1 attached to **NAT**. Click **OK**.

**Start** the VM and follow lesson section 4.7. When you click inside the VM window, it captures the mouse and keyboard; press the **Host key** (right Ctrl on Windows/Linux, left Cmd on Mac, shown in the window's bottom-right corner) to release them.

**Install Guest Additions** after Ubuntu is installed and you are logged in:

1. Open **Terminal** (app grid, or Ctrl+Alt+T) and install the tools the Guest Additions installer needs to build its drivers:

   ```bash
   # Ubuntu 24.04 guest
   sudo apt install -y bzip2 gcc make perl
   ```
   Type your password when asked; nothing appears as you type, which is normal.
2. In the VM window's menu, **Devices** → **Insert Guest Additions CD image...**. A disc icon appears in the Ubuntu dock.
3. Run the installer from the disc. The folder name contains the VirtualBox version, so let the shell fill it in with the `*` wildcard:

   ```bash
   # Ubuntu 24.04 guest
   sudo sh /media/$USER/VBox_GAs_*/VBoxLinuxAdditions.run
   ```

   ```text
   Verifying archive integrity...  100%   MD5 checksums are OK. All good.
   Uncompressing VirtualBox 7.2.x Guest Additions for Linux  100%
   VirtualBox Guest Additions installer
   ...
   VirtualBox Guest Additions: Running kernel modules will not be replaced until
   the system is restarted or 'rcvboxadd reload' triggered
   ```
4. Restart Ubuntu. Then **Devices** → **Shared Clipboard** → **Bidirectional**. Resize the VM window: the Ubuntu desktop should resize with it.

If copy and paste between host and guest still does not work, log out, click your name on the login screen, use the gear button in the corner to choose **Ubuntu on Xorg**, and log in again. Ubuntu's default **Wayland** display system and VirtualBox's clipboard support have not always cooperated.

### Appendix B: Hyper-V (Windows 11 Pro, Enterprise, Education)

**Switch Hyper-V on** in an **administrator** PowerShell window (right-click Start → Terminal (Admin)):

```powershell
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All
```

```text
Do you want to restart the computer to complete this operation now?
[Y] Yes  [N] No  [?] Help (default is "Y"):
```

Press **Y**. After the restart, open **Hyper-V Manager** from the Start menu. (The same feature can be switched on in *Turn Windows features on or off*.) On Windows 11 Home the command fails with a "feature name is unknown" error: Home has no Hyper-V, so use VirtualBox.

**Create the VM** (Hyper-V Manager → **Action** → **New** → **Virtual Machine**; do not use *Quick Create*, which offers older Ubuntu images):

1. **Name** `c01-ubuntu`.
2. **Generation 2** (UEFI firmware).
3. **Startup memory** 3072 or 4096 MB. **Untick "Use Dynamic Memory"**: dynamic memory lets Hyper-V take RAM back from the guest, which makes Ubuntu's memory reports and C01-L06's experiments confusing.
4. **Connection:** **Default Switch** (NAT, with automatic addresses).
5. **Create a virtual hard disk**, size 25 or 30 GB. Hyper-V creates a dynamically expanding `.vhdx`.
6. **Install an operating system from a bootable image file**: your verified ISO. **Finish**.

**Two settings the wizard does not ask for** (select the VM → **Settings**, VM must be off):

- **Security** → **Template**: change *Microsoft Windows* to **Microsoft UEFI Certificate Authority**. The default template only trusts Windows boot loaders; Ubuntu's is signed by the Microsoft UEFI CA, so with the wrong template the VM refuses to boot the ISO.
- **Processor** → **Number of virtual processors**: 2 (the wizard defaults to 1).

Optionally, in **Checkpoints**, untick **Use automatic checkpoints**, so Hyper-V does not silently create a checkpoint every time you start the VM; you will create named ones yourself.

**Start** the VM: select it → **Connect** → **Start**, then follow lesson section 4.7. Hyper-V's *integration services* (clean shutdown, time sync, the synthetic network card) are already part of Ubuntu's kernel. The basic Hyper-V console window does not resize Ubuntu's screen automatically; choose a resolution in Ubuntu's **Settings → Displays** if a bigger one is offered, or use the console's **View → Zoom**. To paste text from Windows into the VM, use the console's **Clipboard → Type clipboard text** menu.

The same build from PowerShell (administrator), for reference and for C01-L06:

```powershell
$vhd = Join-Path (Get-VMHost).VirtualHardDiskPath "c01-ubuntu.vhdx"
New-VM -Name c01-ubuntu -Generation 2 -MemoryStartupBytes 4GB -NewVHDPath $vhd -NewVHDSizeBytes 30GB -SwitchName "Default Switch"
Set-VMMemory -VMName c01-ubuntu -DynamicMemoryEnabled $false
Set-VMProcessor -VMName c01-ubuntu -Count 2
Set-VMFirmware -VMName c01-ubuntu -SecureBootTemplate MicrosoftUEFICertificateAuthority
Add-VMDvdDrive -VMName c01-ubuntu -Path "C:\ISO\ubuntu-24.04.5.1-desktop-amd64.iso"
Set-VMFirmware -VMName c01-ubuntu -FirstBootDevice (Get-VMDvdDrive -VMName c01-ubuntu)
```

The first line builds a full path inside Hyper-V's default virtual hard disk folder. Change `4GB` to `3GB` on an 8 GB host, and the ISO path to wherever you saved the file.

### Appendix C: UTM (Apple Silicon Mac)

**Install** UTM from `https://mac.getutm.app` (free download; the Mac App Store version is the same app sold to support the developers). Open the `.dmg` and drag UTM to Applications.

**Create the VM** (UTM → **+** → **Virtualize** → **Linux**):

1. **Boot ISO Image:** browse to your verified `ubuntu-24.04.5-desktop-arm64.iso`. Leave *Use Apple Virtualization* unticked: the default QEMU backend supports UTM's snapshots, which C01-L06 uses.
2. **Memory** 4096 MB (3072 on an 8 GB Mac); **CPU Cores** 2.
3. **Storage** 25 or 30 GB.
4. **Shared Directory:** skip.
5. **Summary:** name `c01-ubuntu` → **Save**. Network defaults to **Shared Network** (NAT).

**Start** (the play button) and follow lesson section 4.7. **After the installer finishes**, shut the VM down, select it, open the CD/DVD drive in the VM's settings (or the disc icon in the VM window toolbar) and choose **Clear**, then start it again. If you skip this, the VM boots the installer again instead of your new system. If a restart stops at a black screen with a blinking cursor, stop the VM, clear the ISO and start it again.

**Guest tools** inside Ubuntu (they enable clipboard sharing and automatic display resizing):

```bash
# Ubuntu 24.04 arm64 guest in UTM
sudo apt install -y spice-vdagent spice-webdavd
```

If apt reports `spice-vdagent is already the newest version`, they were installed with Ubuntu; restart anyway.

If no `desktop-arm64` file exists for the newest point release when you look, the fallback is the `live-server-arm64` ISO from the same folder: install Ubuntu Server, then run `sudo apt update`, `sudo apt install -y ubuntu-desktop` and `sudo reboot`. It takes longer but ends with the same desktop.
