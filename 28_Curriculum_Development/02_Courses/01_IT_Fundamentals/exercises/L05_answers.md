# C01-L05 Knowledge check: answers

1. **b) VirtualBox.** Windows 11 Home does not include Hyper-V, and UTM is for Macs. VMs run perfectly well on Home with VirtualBox (option d is wrong).

2. **c) Enable Intel VT-x or AMD SVM Mode in the UEFI firmware settings.** "Disabled" in Task Manager means the CPU feature is switched off before Windows even starts, so no software change fixes it. Reinstalling VirtualBox (a) changes nothing; turning off Memory integrity (b) is a different issue and lowers security; fewer vCPUs (d) does not help.

3. **No, the classmate is wrong.** `HypervisorPresent : True` means a hypervisor is already running on the machine (for example the one behind Memory integrity / virtualisation-based security, WSL2 or Hyper-V). A hypervisor can only run if hardware virtualisation is enabled in the firmware. Once a hypervisor is running, Windows reports `VirtualizationFirmwareEnabled` as `False` because the processor query no longer sees the feature directly. Task Manager's "Virtualization: Enabled" line confirms it.

4. **In order:**
   1. Check you compared the right line: the file name in `SHA256SUMS` must exactly match your file (for example `24.04.5.1` vs `24.04.4`, `amd64` vs `arm64`, `desktop` vs `live-server`).
   2. Check the `SHA256SUMS` came from the same release folder as the ISO.
   3. Check the download finished (the file size should be in the gigabytes, and the browser should not show it as partial).
   4. If all of that is right, the file is corrupted or not the official one: delete it, download it again (preferably on a stable connection), and verify again.
   5. Never install from a file whose checksum does not match.

5. **2 vCPUs, 4,096 MB RAM, 30 GB maximum dynamic disk.**
   - vCPUs: half of 8 logical processors is 4, but the course uses 4 only on hosts with 12 or more, so 2.
   - RAM: 16 GB host → 4,096 MB. Host keeps 16,384 − 4,096 = **12,288 MB**.
   - Disk: 52 GB free − 30 GB maximum = **22 GB** free in the worst case (16 GB if you also keep the 6 GB ISO). Both are above the 10 GB minimum. (A 25 GB disk is also acceptable if justified.)

6. **Inside the guest** the disk always looks like a full 30 GB disk: `df -h /` shows a size of about 30G (minus partition and filesystem overhead). **On the host** the `.vdi`/`.vhdx`/`.qcow2` file is only as large as the data actually written so far, typically 10-15 GB after installation and updates, and it grows as the guest writes more, up to about 30 GB. It matters because the host's free space shrinks over time without any warning from the guest: you must plan host disk space for the *maximum* size, not the size the file is today.

7. **They downloaded the x86-64 (`amd64`) image for an ARM64 CPU.** With **Virtualize**, UTM runs guest code directly on the Apple M2, which only understands ARM64 instructions, so an amd64 system cannot boot. They should download the newest `ubuntu-24.04.x-desktop-arm64.iso` (at the time of writing `ubuntu-24.04.5-desktop-arm64.iso`) from `https://cdimage.ubuntu.com/releases/24.04/release/`, verify it with that folder's `SHA256SUMS`, and keep **Virtualize**.

8. **Any three of these (with expected output):**
   - `nproc` prints the vCPU count you configured, for example `2`.
   - `free -h` shows a **total** memory slightly under the RAM setting, for example about 3.8Gi for 4,096 MB or 2.8Gi for 3,072 MB.
   - `df -h /` shows a **Size** close to the virtual disk's maximum size.
   - `wget -q --spider https://ubuntu.com && echo "internet OK"` prints `internet OK` (or Firefox loads a web page).
   - `ip -brief address` shows the network interface `UP` with an address such as `10.0.2.15/24` (VirtualBox NAT).
   - `hostnamectl` shows `Static hostname: c01-ubuntu` and the virtualisation type.

9. **Settings → Security → Template: change "Microsoft Windows" to "Microsoft UEFI Certificate Authority"** (or, less secure, untick Secure Boot). Secure Boot only starts boot loaders signed by keys in the selected template. The "Microsoft Windows" template trusts only Windows's own boot loader; Ubuntu's boot loader (shim) is signed with the Microsoft UEFI CA key, so it needs the second template. Keeping Secure Boot on with the right template is better than turning it off.
