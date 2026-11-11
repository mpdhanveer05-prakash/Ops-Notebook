# C01-L04 Knowledge check: answers

1. **c) Oracle VirtualBox.** It is an application installed on a host OS. ESXi (a), KVM (b) and Hyper-V (d) run directly on the hardware (KVM as part of the Linux kernel; Hyper-V starts before Windows, which then runs on top of it).

2. **b) About 8 GiB.** A dynamically allocated (thin) disk file grows only as the guest writes data, so it is roughly the size of what has been written, plus a little overhead. 50 GiB (a) is what the guest *sees* as the disk's size, and what a fixed-size (thick) disk would occupy.

3. **b) Containers on a host share the host's kernel.** No container boots a kernel (a); containers are isolated processes and do not need VT-x (c); a Linux container needs a Linux kernel, which is why Docker Desktop on Windows and macOS runs a small Linux VM (d).

4. **Model answer.** A hypervisor is software that creates virtual machines and shares a physical computer's CPU, memory, storage and network among them, keeping each VM isolated. A type 1 hypervisor runs directly on the hardware with no general-purpose OS underneath, for example Hyper-V, KVM or ESXi. A type 2 hypervisor is an application running on a host operating system, which stays in charge of the hardware, for example VirtualBox, VMware Workstation or UTM. Type 1 is typical for servers and clouds; type 2 for desktops and laptops.

5. **vCPUs:** each vCPU is a thread of the hypervisor that the host schedules on one of its real logical processors whenever the guest has work; it is a share of processor time, not a reserved core. **RAM:** 4 GiB of the host's real memory is reserved for the guest, which manages it as its own physical memory; while the VM runs, the host cannot use it. **Too much RAM:** if the VM plus the host's own needs exceed physical RAM, the host starts paging memory to disk, and both host and guest slow down dramatically (in extreme cases the hypervisor or host may refuse to start the VM or stop programs).

6. **(a) NAT with a port-forwarding rule** (for example host port 8080 to guest port 80), or a host-only adapter: NAT on its own blocks incoming connections, so you open one door deliberately. **(b) Bridged mode** (if the office network accepts extra devices), because the VM then gets its own address on the office network; alternatively NAT port forwarding plus allowing the port through the host's firewall, so colleagues connect to the host's address. **(c) NAT** (it already provides outgoing internet access; in bridged mode the VM gets internet from the office network instead). A common lab design is two adapters: NAT for internet plus host-only or bridged for incoming access.

7. **Reasons (any two):** no up-front hardware purchase, pay only while the VM exists; a new server in minutes instead of weeks; easy to resize or add more as demand changes; the provider handles power, cooling, hardware failures and data-centre security; snapshots and images make backups and identical copies easy. **Similar:** both are VMs with vCPUs, virtual RAM, a virtual disk and a virtual network card, created by a hypervisor, with snapshots. **Different:** you own and manage the host and hypervisor for your course VM (in the cloud, the provider does, on type 1 hypervisors in their data centres); you see its screen directly instead of connecting over the network; and nobody bills you.

8. **No.** `HypervisorPresent : True` means a hypervisor is already running beneath Windows (Hyper-V itself, or a feature built on it such as Memory integrity or WSL2). Windows is then running as the hypervisor's privileged guest, and the hypervisor hides the CPU's virtualisation features from it, so `VirtualizationFirmwareEnabled` reads False. Virtualisation must be available, or the hypervisor could not be running. `systeminfo` confirms it with "A hypervisor has been detected". Hyper-V will work; VirtualBox will run through the Windows Hypervisor Platform.

9. **What changed:** the free ESXi edition was withdrawn in February 2024 (a free ESXi 8.0 Update 3e returned in April 2025, with restrictions), and VMware Workstation Pro has been **free for all uses since 11 November 2024**, downloaded through Broadcom's support portal with a registered account; there is nothing to buy. **Suggestion for Windows 11 Home:** Hyper-V is not available on Home, so use VirtualBox 7.x (free, no account needed); Workstation Pro is a valid free alternative if the colleague is happy to register with Broadcom. For a server-style hypervisor in a home lab, Proxmox VE (KVM-based) is a common free choice.

---

## Section 8 mapping exercise: model answers

**Steps 1-3 (your own computer).** Answers depend on your machine. A complete answer looks like this:

> Windows 11 Pro laptop, 12 logical processors, 16 GiB RAM, 180 GiB free. `HypervisorPresent: True` (Memory integrity is on), so virtualisation is available. Plan: Hyper-V (type 1). Stack from the bottom: hardware → Hyper-V hypervisor → (Windows 11 as root partition) and, beside it, the Ubuntu 24.04 guest with 2 vCPUs and 4 GiB RAM → virtual disk `c01-ubuntu.vhdx`, 25 GiB maximum, dynamically expanding.

A VirtualBox plan is drawn as hardware → Windows 11 (host OS) → VirtualBox (type 2) → Ubuntu guest, with a `.vdi` disk. A UTM plan on a Mac uses a `.qcow2` disk (or a raw image with the Apple Virtualization backend) and an arm64 guest.

**Step 4 (network modes).**
- (a) Updates: **NAT** (Hyper-V Default Switch, UTM Shared Network).
- (b) Host browser to the VM: **NAT with port forwarding** or a **host-only** adapter (Hyper-V: the Default Switch already lets the host reach the guest's address, or an internal switch).
- (c) Classmate on the same Wi-Fi: **bridged** (Hyper-V external switch), if the Wi-Fi network allows it; otherwise NAT port forwarding on the host plus a host firewall rule.

**Step 5 (container instead).** A container would run the web server as an isolated process directly on the host's kernel, with no guest OS to install or boot: it would start in about a second and take megabytes rather than gigabytes. On Windows or macOS, though, a Linux container still needs a Linux kernel, so tools like Docker Desktop run it inside a small hidden Linux VM.
