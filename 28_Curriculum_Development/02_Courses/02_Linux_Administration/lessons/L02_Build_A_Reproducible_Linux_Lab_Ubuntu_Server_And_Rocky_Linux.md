---
id: C02-L02
course: C02
module: C02-M1
title: Build a reproducible Linux lab - Ubuntu Server and Rocky Linux
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L01, C01-L05]
environment: local-vm
cost: "Free"
tools: ["One hypervisor: VirtualBox 7.2 (Windows, Linux, Intel Mac), Hyper-V (Windows 11 Pro/Enterprise/Education) or UTM (Apple Silicon); Multipass as the low-spec alternative for Ubuntu", "Ubuntu Server 24.04 LTS ISO (ubuntu-24.04.5-live-server-amd64.iso or the arm64 equivalent)", "Rocky Linux 9 minimal ISO (Rocky-9.8-x86_64-minimal.iso or the aarch64 equivalent)", "OpenSSH client on the host (built into Windows 11, macOS and Linux)", "cloud-init and cloud-image-utils (cloud-localds) on ubu1", "Your C01 VM notebook and hardware inventory"]
diagrams: [C02-D02]
labs: [C02-LAB02]
deprecations: [DEP-20, DEP-40a]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Build a reproducible Linux lab - Ubuntu Server and Rocky Linux

## 1. Lesson introduction

Every lab in this course starts from a known server and, in the troubleshooting labs, deliberately breaks it. That only works if you can trust the starting point and get it back quickly. Think of the alternative: a VM you installed months ago, changed by hand a hundred times, that nobody (including you) can describe. When it misbehaves you cannot tell whether the cause is today's change or something from three weeks ago. Operations teams call machines like that **snowflakes**: each one unique, fragile and impossible to rebuild.

In this lesson you build the two servers the rest of the course uses, **ubu1** (Ubuntu Server 24.04 LTS) and **rocky1** (Rocky Linux 9), on two virtual networks: one that reaches the internet and one private network on which the servers and your computer talk to each other. You record what you built in a **lab inventory**, take snapshots, and then do something most beginners never try: you **delete ubu1 and rebuild it from a file** that describes it, using the same tool clouds use to set up new machines, **cloud-init**. By the end, "rebuild the server" is a 20-minute routine rather than a disaster.

The same skills are used daily in real teams: installing a server to a specification, connecting it to the right networks, keeping an inventory, and above all **defining machines as code** so that any of them can be recreated on demand. Courses C13 (Terraform and Packer) and C14 (Ansible) build on exactly this idea.

**The problem this lesson solves:** without a reproducible lab, every later lab depends on luck and memory. With it, you can break things freely, compare Ubuntu and Rocky side by side, and rebuild in minutes.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Choose a hypervisor for your computer, check virtualisation in the firmware, verify an ISO checksum and create a VM | [C01-L05](../../01_IT_Fundamentals/lessons/L05_Install_And_Configure_Your_First_Virtual_Machine.md) |
| Take, restore and delete snapshots; change a VM's CPU, RAM and network settings; read hypervisor errors | [C01-L06](../../01_IT_Fundamentals/lessons/L06_Snapshots_Resources_And_Fixing_A_Misbehaving_VM.md) |
| Explain NAT and host-only networking in outline, IP addresses and ports | C01-L04 section 4.5, C01-L10 |
| Explain LTS, the two distribution families and how to read `/etc/os-release` | [C02-L01](L01_Linux_Distributions_And_Support_Lifecycles.md) |

**Host requirements.** 8 GB RAM minimum (16 GB recommended), 40 GB free disk, virtualisation enabled, one of the hypervisors from C01-L05. With 8 GB, run one VM at a time except when a step needs both; at 2 GB each, two VMs leave about 4 GB for your host.

**Self-check:**
1. In NAT mode, can a device on your home network start a connection to your VM?
2. What is the difference between a snapshot and a backup?
3. What does `ID_LIKE=debian` in `/etc/os-release` tell you?

Answers: (1) No, not without a port-forwarding rule (C01-L12). (2) A snapshot is a point-in-time state stored with the VM's own files and depends on them; a backup is an independent copy stored elsewhere (C01-L06). (3) The system belongs to the Debian family and uses `apt`.

## 3. Learning objectives

After this lesson you will be able to:

1. **Install** Ubuntu Server 24.04 LTS with the default LVM storage layout and the OpenSSH server, and Rocky Linux 9 with a minimal installation, a locked root account and an administrator in the `wheel` group.
2. **Configure** a NAT network plus a host-only network, with two network adapters per VM, so that the VMs reach the internet and each other at fixed addresses.
3. **Rebuild** an Ubuntu server unattended from a cloud-init user-data file, using Ubuntu autoinstall (or Multipass), and **verify** that the rebuilt server matches the original.
4. **Record** the lab's versions, addresses, snapshots and credentials handling in a lab inventory.
5. **Explain** why WSL2 is a convenient Linux shell but not a substitute for the course's server VMs.

## 4. Conceptual explanation

### 4.1 The lab you are building

Two servers, one from each family, identical in size, on the same two networks:

| | **ubu1** | **rocky1** |
|---|---|---|
| Distribution | Ubuntu Server 24.04 LTS (24.04.5 media) | Rocky Linux 9 (9.8 media), Minimal Install |
| vCPU / RAM / disk | 2 / 2 GB / 25 GB dynamic | 2 / 2 GB / 25 GB dynamic |
| Adapter 1 | NAT (internet access, address from the hypervisor's DHCP) | NAT |
| Adapter 2 | Host-only, **192.168.56.11/24** (static) | Host-only, **192.168.56.12/24** (static) |
| Administrator | `learner`, member of `sudo` | `learner`, member of `wheel` |
| Root account | No password (locked); use `sudo` | Locked by the installer; use `sudo` |
| Remote access | OpenSSH server, password login for now | OpenSSH server (installed by default), password login for now |
| Filesystem | ext4 on LVM | XFS on LVM |

Your host is **192.168.56.1** on the host-only network. The names `ubu1` and `rocky1`, the user `learner` and these addresses are used by every lab script in the course, so keep them exactly as shown unless your hypervisor forces a different subnet (UTM, section 4.2), in which case record yours and set the overrides the lab scripts accept.

Why 2 GB of RAM? Both systems run comfortably in 1-2 GB without a desktop (C02-L01 section 4.9), and two of them must fit beside your host's own needs on an 8 GB computer. Why 25 GB? It leaves room for packages, logs and the deliberately filled disks of later labs; the extra disks for storage labs come in module 5.

### 4.2 Two networks per VM: NAT and host-only

C01 used one network adapter in **NAT** mode: the VM shares your host's internet connection, and nothing outside can start a connection to it. That is perfect for downloading updates, but two NAT-only VMs cannot reliably talk to each other, and your host has to use port forwarding to reach them. A server lab needs more, so each VM gets **two** virtual network adapters (NICs):

- **Adapter 1: NAT.** Internet access for updates and packages. The hypervisor gives the VM an address by DHCP. In VirtualBox's per-VM NAT every VM gets the same private address, `10.0.2.15`, behind its own private router, which is why NAT alone cannot connect VMs to each other.
- **Adapter 2: host-only.** A private virtual network between your host and the VMs only, with no route to the internet. Everyone on it can reach everyone else, so `ssh learner@192.168.56.11` from your host, and `ping 192.168.56.12` from ubu1, both work. Because nothing outside your computer can reach this network, it is a safe place to practise.

How each hypervisor names these:

| Hypervisor | Adapter 1 (internet) | Adapter 2 (private) | Notes |
|---|---|---|---|
| VirtualBox 7 | **NAT** | **Host-only Adapter**, network "VirtualBox Host-Only Ethernet Adapter" (Windows) or `vboxnet0` (macOS/Linux) | The default host-only network is 192.168.56.0/24, host 192.168.56.1, with a DHCP server handing out .101-.254. Our .11 and .12 are outside that range, so they never collide |
| Hyper-V | **Default Switch** | An **Internal** virtual switch you create, for example `C02-HostOnly` | An internal switch has no DHCP; you give the host's side the address 192.168.56.1 yourself (section 7.2) |
| UTM (Apple Silicon) | **Shared Network** | **Host Only** | UTM chooses the host-only subnet. Check it inside the VM with `ip -br address` and pick two free addresses in it; record them and set `C02_UBU1_IP` and `C02_ROCKY1_IP` when you run lab scripts |
| Multipass | Its default network | (the same network) | Instances can already reach each other and the host; there is no separate host-only adapter (section 4.9) |

**Interface names inside the guest.** Linux names network interfaces after where the virtual card sits on the virtual hardware bus. On VirtualBox the two adapters are normally **`enp0s3`** (adapter 1) and **`enp0s8`** (adapter 2); on Hyper-V they are **`eth0`** and **`eth1`**; UTM uses other `enp0s...` names. Always check with `ip -br link` rather than assuming. Network configuration in depth (netplan and NetworkManager) is C02-L18; protocols and subnets are C04's (C04-L02). In this lesson you set the static address in each installer, which is the simplest place to do it.

### 4.3 The Ubuntu Server installer (Subiquity)

Ubuntu Server uses a text-mode installer called **Subiquity**. It runs from the ISO, asks a series of questions in full-screen menus (Tab and the arrow keys move between fields, Space ticks a box, Enter selects) and then installs. The screens, in order, with the choices for ubu1:

1. **Language**, then possibly **Installer update available** → *Update to the new installer* if offered (it fixes bugs found since the ISO was built).
2. **Keyboard configuration** → the layout printed on your keyboard. A wrong layout makes passwords fail later.
3. **Choose the type of installation** → **Ubuntu Server** (not *minimized*: the minimized variant strips manual pages and other tools you need while learning).
4. **Network configuration** → two interfaces are listed. The first (NAT) shows a DHCP address such as `10.0.2.15/24`. Select the second, choose **Edit IPv4**, set **IPv4 Method: Manual**, **Subnet** `192.168.56.0/24`, **Address** `192.168.56.11`, and leave **Gateway** and **Name servers** empty (the host-only network has no router; internet traffic must keep using the NAT adapter). If you put a gateway on the host-only adapter, the server will try to reach the internet through your host and fail.
5. **Proxy** → empty. **Ubuntu archive mirror** → accept the default once the mirror test passes.
6. **Guided storage configuration** → **Use an entire disk**, with **Set up this disk as an LVM group** ticked (the default). Leave encryption off for a lab.
7. **Storage configuration** summary → read it, then **Done** and **Continue** to confirm that the (virtual) disk will be erased.
8. **Profile configuration** → *Your name* `C02 Learner`, *Your server's name* `ubu1`, *Pick a username* `learner`, and a password.
9. **Upgrade to Ubuntu Pro** → *Skip for now*.
10. **SSH configuration** → tick **Install OpenSSH server**. Leave *Allow password authentication over SSH* ticked for now (C02-L19 switches to keys only). Do not import keys from GitHub or Launchpad for this lab.
11. **Featured server snaps** → select nothing.
12. Installation runs; when **Reboot Now** appears, choose it. If asked to remove the installation medium, press Enter (most hypervisors detach the ISO for you; UTM needs it cleared by hand, C01-L05).

**What "LVM by default" gives you, and a surprise.** **LVM** (Logical Volume Manager, C02-L15) puts a flexible layer between partitions and filesystems: disk partitions become **physical volumes**, which are pooled into a **volume group** (`ubuntu-vg`), from which **logical volumes** are carved (`ubuntu-lv`, holding `/`). The installer does *not* give the whole volume group to `/`. Its sizing rule (in the Subiquity source code) is: use all of a volume group under 10 GiB, 10 GiB of one between 10 and 20 GiB, **half** of one between 20 and 200 GiB, and 100 GiB of anything larger. A 25 GiB disk gives about 23 GiB of volume group after the 2 GiB `/boot` partition, so `/` gets about **11.5 GiB** and the rest stays free in the volume group. That is deliberate (room to grow or take LVM snapshots), and in C02-L15 you will grow `/` into the free space while the server runs. For now, just do not be surprised when `df -h /` shows about 11 G on a 25 G disk.

### 4.4 The Rocky Linux 9 installer (Anaconda)

Rocky Linux, like RHEL and Fedora, uses the **Anaconda** installer. It is graphical (it also works with a mouse inside the VM window) and is organised as a hub: an **Installation Summary** page with a grid of items (*spokes*); you open each one, set it, press **Done**, and the **Begin Installation** button becomes active when nothing is marked with a warning.

Start by booting the minimal ISO and choosing **Install Rocky Linux 9.8** (the *Test this media* entry checks the ISO first and takes longer). Then:

1. **Welcome** → your language → **Continue**.
2. **Keyboard** and **Time & Date** → your layout and your city; leave *Network Time* on.
3. **Installation Source** → *Auto-detected installation media* (the ISO). Nothing to do.
4. **Software Selection** → **Minimal Install**, no add-ons. (The DVD ISO offers *Server with GUI* by default; choose Minimal Install there too.)
5. **Installation Destination** → select the 25 GiB disk, keep **Storage Configuration: Automatic**, **Done**. Anaconda creates a 1 GiB `/boot` partition and an LVM volume group called **`rl`** with a **swap** volume and a **root** volume formatted **XFS**, the RHEL family's default filesystem.
6. **KDUMP** (if shown) → untick *Enable kdump*. Kdump reserves memory to capture crash dumps, which a 2 GB lab VM cannot spare.
7. **Network & Host Name** → at the bottom, set **Host Name** to `rocky1` and press **Apply**. Switch **both** Ethernet adapters **ON**. Select the second adapter, press **Configure**: on the *General* tab tick *Connect automatically with priority*; on the *IPv4 Settings* tab choose **Method: Manual**, **Add** the address `192.168.56.12` with netmask `24`, leave the gateway empty, **Save**. The first adapter should already show a DHCP address; open it and check *Connect automatically* is ticked too, or it will stay down after reboot.
8. **Root Password** → leave **Lock root account** ticked (the default on Rocky 9) and *Allow root SSH login with password* unticked. You will never log in as root; administrators use `sudo`.
9. **User Creation** → full name `C02 Learner`, user name `learner`, a password; tick the box that makes this user an **administrator** (it adds the user to the **`wheel`** group, which the RHEL family uses for sudo rights) and keep *Require a password to use this account* ticked.
10. **Begin Installation**, then **Reboot System**.

**What "minimal" means.** A minimal install contains the kernel, systemd, `dnf`, the OpenSSH server, NetworkManager, firewalld, SELinux and basic tools, but not the conveniences you may expect: no `nano`, no `tree`, no `vim` beyond the small `vi`, often no `tar` or `wget`. You will add a small baseline in section 4.5. Installing only what you need is a security habit, not an inconvenience.

### 4.5 First login, updates and the baseline packages

After the reboot each VM shows a text **login prompt** on its console (C02-L03 explains consoles). Log in as `learner`. The first things an administrator does on any new server:

1. **Confirm identity and network:** `hostnamectl`, `ip -br address`, `ping -c 2 192.168.56.1` (your host), `ping -c 2 ubuntu.com`.
2. **Switch to SSH from your host's terminal.** The VM console is clumsy (no copy and paste, small window). From Windows Terminal, macOS Terminal or a Linux terminal: `ssh learner@192.168.56.11` (ubu1) or `ssh learner@192.168.56.12` (rocky1). The first connection asks you to confirm the server's **host key fingerprint**; type `yes`. Section 7.3 shows the dialogue and C02-L19 explains it.
3. **Apply all updates.** The ISO is a snapshot from the day it was built; security fixes have appeared since.
   - Ubuntu: `sudo apt update` (download the current package lists) then `sudo apt upgrade` (install newer versions). If `/var/run/reboot-required` exists afterwards, reboot (`sudo reboot`): a new kernel or core library is only used after a restart.
   - Rocky: `sudo dnf upgrade` (lists are refreshed automatically). Reboot if a new kernel was installed; `sudo dnf needs-restarting -r` tells you.
4. **Install the course baseline:**
   - ubu1: `sudo apt install tree bash-completion vim jq tldr`
   - rocky1: `sudo dnf install tree bash-completion vim-enhanced jq man-pages`

`sudo` runs one command as root after asking for *your* password (C02-L06 explains it fully). Package management is taught properly in C02-L09; today you only need these commands. On Rocky, the first `dnf` command imports the Rocky signing key and asks you to confirm it; answer `y`, which is safe here because the key came with the ISO you verified.

### 4.6 Snapshots as lab checkpoints

A snapshot (C01-L06) records a VM's disk state so you can return to it. In this course snapshots are **checkpoints between labs**, not a way to undo mistakes during a troubleshooting lab: in those labs, restoring the snapshot is giving up, not fixing.

Rules for this course:

- **Shut down** (`sudo poweroff`) before a checkpoint snapshot, so the disk is consistent and the snapshot is small.
- Use **sortable, descriptive names**: `01-base-installed` (fresh install, updated, baseline packages), then `before-lab05`, `before-lab08` and so on.
- Record every snapshot (name, date, state) in the inventory.
- Do not keep long chains: each snapshot keeps old disk blocks alive, so delete the ones you no longer need (C01-L06 section 4.1).

### 4.7 A server described as code: cloud-init user-data

Installing by hand works once. The second and third time, you will forget a step, and your servers start to differ. The professional answer is to **describe** the server in a file and let a tool build it. The most widely used tool for a server's *first boot* is **cloud-init**: a program, installed on Ubuntu Server and on almost every cloud image, that runs early during the first boot of a new machine, looks for configuration from a **data source** (a cloud provider's metadata service, a small disk attached to the VM, or files from an installer) and applies it: hostname, users, SSH keys, packages, files and commands.

The configuration you write is called **user-data**. Its most common format is **cloud-config**, a YAML file whose first line must be exactly `#cloud-config`. YAML is a plain-text format for structured data: `key: value` pairs, lists written with `- `, and nesting shown by **indentation with spaces** (never tabs). The full YAML primer is in C06; here you only need to keep the indentation exactly as shown. This is the course's user-data for ubu1 (the file `ubu1-user-data.yaml` in the lab):

```yaml
#cloud-config
hostname: ubu1
users:
  - default                        # keep the image's default user (needed by Multipass)
  - name: learner
    gecos: C02 lab administrator   # the "full name" field
    groups: [sudo]                 # Ubuntu's administrators' group
    shell: /bin/bash
    lock_passwd: false             # allow password logins (console, sudo)
    passwd: REPLACE_WITH_PASSWORD_HASH
    ssh_authorized_keys:
      - REPLACE_WITH_PUBLIC_KEY
package_update: true               # apt update at first boot
package_upgrade: true              # apt upgrade at first boot
packages: [tree, bash-completion, vim, jq, tldr]
runcmd:                            # commands run once, at the end of the first boot
  - [sh, -c, 'echo "ubu1 built by cloud-init on $(date -u +%Y-%m-%dT%H:%M:%SZ)" > /etc/c02-lab02-cloud-init']
```

What each part does:

- **`users`** creates accounts. `passwd` takes a **password hash**, never a password: a one-way scrambled form (C01-L05 section 4.4 explained hashes) that the system can check a typed password against. You make one on any Linux machine with `openssl passwd -6`, which asks for the password and prints a SHA-512 crypt hash beginning `$6$`. `ssh_authorized_keys` installs your **public SSH key** so that you can log in with the matching private key from your host (keys are explained in C02-L19; today you only generate and copy one).
- **`package_update`, `package_upgrade`, `packages`** do what you did by hand in section 4.5.
- **`runcmd`** runs commands at the end of the first boot. Here it writes a small marker file that the lab's check script uses as proof that cloud-init built the machine.

cloud-init runs these modules **once per instance**: it remembers that it has configured this machine and does not repeat the work on later boots. Its log is `/var/log/cloud-init.log` (detail) and `/var/log/cloud-init-output.log` (command output), and `cloud-init status` reports `status: done` when it has finished. Before using a file, validate it: `cloud-init schema --config-file ubu1-user-data.yaml` checks it against cloud-init's published schema and reports mistakes such as a misspelt key or a list where a string is expected.

### 4.8 Ubuntu autoinstall: the installer driven by the same file

On a cloud, user-data is all you need, because the provider starts from a ready-made disk image. On your own hypervisor ubu1 starts from an installer ISO, and someone has to answer the installer's questions. **Autoinstall** is Subiquity's answer-file mode: you give it a YAML file with the answers, and it installs without asking. On Ubuntu 24.04 the recommended way to deliver it is inside cloud-init user-data under a top-level `autoinstall:` key. The course file `ubu1-autoinstall.yaml`, with its comments shortened:

```yaml
#cloud-config
autoinstall:
  version: 1                       # required; currently always 1
  keyboard: {layout: us}
  network:                         # netplan format: one entry per interface
    version: 2
    ethernets:
      enp0s3: {dhcp4: true}                                    # NAT
      enp0s8: {dhcp4: false, addresses: [192.168.56.11/24]}    # host-only
  storage:
    layout: {name: lvm}            # the same LVM layout as section 4.3
  ssh: {install-server: true, allow-pw: true}
  packages: [tree, bash-completion, vim, jq, tldr]
  late-commands:                   # run in the installer just before it finishes; the new system is at /target
    - 'echo "ubu1 autoinstalled on $(date -u +%Y-%m-%dT%H:%M:%SZ)" > /target/etc/c02-lab02-autoinstalled'
  user-data:                       # ordinary cloud-init user-data for the installed system's first boot
    hostname: ubu1
    users:                         # the same learner entry as section 4.7
      - name: learner
        gecos: C02 lab administrator
        groups: [sudo]
        shell: /bin/bash
        lock_passwd: false
        passwd: REPLACE_WITH_PASSWORD_HASH
        ssh_authorized_keys: [REPLACE_WITH_PUBLIC_KEY]
    runcmd:
      - [sh, -c, 'echo "ubu1 built by cloud-init on $(date -u +%Y-%m-%dT%H:%M:%SZ)" > /etc/c02-lab02-cloud-init']
  shutdown: poweroff               # power off at the end instead of rebooting into the installer again
```

The answers map one-to-one onto the screens of section 4.3. Because the nested `user-data` creates the account, the installer's own `identity` section (user name, hostname, password) is not needed.

**How the installer finds the file.** The simplest method for a VM is a **NoCloud seed**: a tiny ISO image whose volume label is **`cidata`** and which contains two files, `user-data` (your YAML) and `meta-data` (an instance ID and hostname). cloud-init in the installer looks for a disk with that label. On Ubuntu, the `cloud-localds` command (package `cloud-image-utils`) builds one: `cloud-localds seed.iso ubu1-autoinstall.yaml meta-data`. You attach `seed.iso` as a second virtual DVD next to the Ubuntu ISO and boot.

**A safety prompt.** When the installer finds an autoinstall configuration on a disk it did not boot from, it stops and asks `Continue with autoinstall? (yes|no)` before erasing anything, so that a forgotten USB stick cannot wipe a computer. Type `yes`. In fully automated environments the prompt is removed by adding the word `autoinstall` to the installer's kernel command line, which you do not need here.

**The Red Hat family equivalent** is **Kickstart**: an answer file for Anaconda (Anaconda even writes one describing your manual install to `/root/anaconda-ks.cfg`). Rocky's cloud images also use cloud-init. This course rebuilds only ubu1 from code; C14 automates configuration across both families.

### 4.9 The Multipass route

**Multipass** (C01-L05 section 4.9) launches Ubuntu cloud images in one command and accepts the plain user-data file of section 4.7 directly:

```bash
multipass launch 24.04 --name ubu1 --cpus 2 --memory 2G --disk 25G --cloud-init ubu1-user-data.yaml
```

This is the quickest way to practise "build from code", and the right choice on a low-spec computer. Its limits for this course: it only runs Ubuntu (no rocky1; the Prerequisites page suggests a second Multipass Ubuntu instance in its place), its instances sit on Multipass's own network rather than your hypervisor's host-only network (record the addresses `multipass list` shows and set `C02_UBU1_IP`/`C02_ROCKY1_IP` for lab scripts), and the image is a cloud image, not the Server ISO install, so the disk layout has no LVM. Keep the `- default` entry in `users`: without it the image's default user is not created, and `multipass shell ubu1` can no longer log in.

### 4.10 WSL2: a convenient shell, not a server

On Windows, **WSL2** (Windows Subsystem for Linux) runs Ubuntu in a lightweight utility VM managed by Windows, and is excellent for practising shell commands (the next three lessons work there too). It is not a substitute for ubu1 and rocky1, because:

- **No boot process of its own.** Windows starts a Microsoft-built kernel directly; there is no GRUB, no initramfs and no rescue mode, so C02-L23 cannot be practised.
- **No real disks.** You cannot add a virtual disk, partition it or build LVM on it (C02-L14, C02-L15).
- **Different networking.** WSL2 sits behind Windows' own NAT (or mirrors the host's addresses), not on a host-only network with a second server, so C02-L18 to C02-L20 do not apply.
- **No SELinux** and no Rocky family, so C02-L08 and the Rocky halves of most labs are missing.
- **Shared with your desktop.** It starts and stops with your Windows session and shares files with Windows, which is convenient and the opposite of a server's isolation.

Use WSL2 as a shell for reading, quick experiments and your host-side SSH client if you like; run every lab on ubu1 and rocky1.

### 4.11 The lab inventory and credentials handling

An **inventory** is the record of what exists: for each machine, its name, purpose, version, size, addresses, accounts, snapshots and when it was built. Real teams keep inventories in configuration-management files, cloud tags or a CMDB; yours is a Markdown file on your host (the lab provides a template, `lab-inventory.md`). Everything later in the course assumes you can look up an address or a snapshot name in it.

The inventory must also say how **credentials** are handled, without containing them:

- **Passwords** live in a password manager (or, at minimum, a separate file only you can read), never in the inventory, a screenshot or a chat message.
- **SSH private keys** stay on your host, in `~/.ssh/` with a passphrase. Only the **public** key (`.pub`) is copied anywhere. A public key is safe to share; a private key is equivalent to your password.
- **Password hashes are still sensitive.** A `$6$` hash cannot be reversed, but an attacker who has it can try billions of guesses offline. Keep your user-data files private: never publish them in a public Git repository (C09 and C21 return to this).
- **Root stays locked** on both servers. Administrators work as themselves and use `sudo`, so every privileged action is tied to a named person in the logs (C02-L06).

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Snowflake server | A machine changed by hand until nobody can describe or rebuild it | A "pet" server (cared for individually); snowflakes are pets nobody documented |
| NAT adapter | Virtual NIC that reaches the internet through the host; nothing outside can start connections to it | Host-only adapter (private, no internet) |
| Host-only adapter | Virtual NIC on a private network shared only by the host and its VMs | Bridged adapter (the VM appears on your physical LAN) |
| Subiquity | Ubuntu Server's installer | Ubiquity, the older Ubuntu desktop installer |
| Anaconda | The installer of RHEL, Rocky, AlmaLinux and Fedora | The Python distribution with the same name |
| LVM | Logical Volume Manager: pools disks into volume groups and carves out resizable logical volumes | A partition (fixed slice of one disk) |
| `wheel` group | The RHEL-family group whose members may use sudo | Ubuntu's `sudo` group, which has the same role |
| cloud-init | Tool that configures a new machine on its first boot from user-data | Configuration management (Ansible, C14), which keeps configuring machines throughout their life |
| user-data / cloud-config | The configuration you give cloud-init; cloud-config is its YAML format starting with `#cloud-config` | meta-data (instance ID and hostname supplied by the platform) |
| Autoinstall | Ubuntu Server installer's unattended mode, driven by YAML answers | cloud-init itself (autoinstall *uses* cloud-init to receive its file) |
| NoCloud seed | A small disk labelled `cidata` holding `user-data` and `meta-data` | The installation ISO |
| Lab inventory | Your record of servers, versions, addresses, snapshots and credentials handling | A backup |

## 5. Architecture and working principles

```mermaid
%% C02-D02 The C02 lab - two servers on NAT and host-only networks
flowchart TB
    NET(["Internet<br/>Ubuntu and Rocky mirrors"])
    subgraph HOST["Your computer (host): Windows 11, macOS or Linux"]
      HNIC["Physical network card"]
      HV["Hypervisor: VirtualBox, Hyper-V or UTM"]
      HOSTIP["Host-only interface 192.168.56.1<br/>ssh learner@192.168.56.11 / .12"]
      INV["lab-inventory.md, ubu1-autoinstall.yaml,<br/>seed.iso, SSH key ~/.ssh/c02_lab"]
      subgraph NAT1["NAT for ubu1"]
        N1["10.0.2.0/24 via DHCP"]
      end
      subgraph NAT2["NAT for rocky1"]
        N2["10.0.2.0/24 via DHCP"]
      end
      subgraph HO["Host-only network 192.168.56.0/24 (no gateway, no internet)"]
        SW(("virtual switch"))
      end
      subgraph U["ubu1: Ubuntu Server 24.04 LTS"]
        U1["enp0s3 (NAT) 10.0.2.15"]
        U2["enp0s8 (host-only) 192.168.56.11"]
      end
      subgraph R["rocky1: Rocky Linux 9 minimal"]
        R1["enp0s3 (NAT) 10.0.2.15"]
        R2["enp0s8 (host-only) 192.168.56.12"]
      end
    end
    U1 --- N1
    R1 --- N2
    N1 --> HV
    N2 --> HV
    HV --> HNIC --> NET
    U2 --- SW
    R2 --- SW
    HOSTIP --- SW
    INV -.-> HOSTIP
```

*Figure C02-D02: the C02 lab. Each server has a NAT adapter for the internet and a host-only adapter on a private network it shares with the other server and your host. Interface names and NAT addresses are VirtualBox's; Hyper-V and UTM use other names and ranges.*

1. **Updates and packages** leave each server through adapter 1 (NAT). The hypervisor translates the traffic and sends it out through your physical network card. Each VirtualBox NAT is private to one VM, which is why both servers can have the same `10.0.2.15` without conflict, and why they cannot reach each other this way.
2. **Server-to-server and host-to-server traffic** uses adapter 2 on the host-only network: `ping 192.168.56.12` from ubu1, `ssh learner@192.168.56.11` from your host. The host-only network has no gateway, so nothing on it can reach the internet, and nothing on the internet can reach it.
3. **Each server's default route points at the NAT adapter only.** That is why the installer screens leave the host-only gateway empty: two default routes would send some internet traffic towards your host, where it would be dropped.
4. **Your host holds the code and the records**: the inventory, the YAML files, the seed ISO and the SSH private key. They are what let you rebuild ubu1 when it is gone.

*Alt text: A topology diagram. The host runs a hypervisor. ubu1 and rocky1 each have two network adapters: adapter 1 connects to its own NAT network, which the hypervisor routes to the internet through the host's network card; adapter 2 connects to a shared host-only switch on 192.168.56.0/24 together with the host's own interface 192.168.56.1. ubu1 is .11 and rocky1 is .12. The host also stores the lab inventory, the autoinstall file, the seed ISO and the SSH key.*

**The rebuild-from-code flow, step by step:**

1. On the running ubu1 you fill in `ubu1-autoinstall.yaml` (password hash, public key, interface names), validate it with `cloud-init schema`, and build `seed.iso` with `cloud-localds`.
2. You copy `seed.iso` and the YAML files to your host with `scp`. From now on, the host's copy is the definition of ubu1.
3. You delete ubu1 completely, then create a new empty VM with the same settings (from your inventory) and attach two virtual DVDs: the Ubuntu Server ISO and `seed.iso`.
4. The VM boots the installer. cloud-init inside the installer finds the disk labelled `cidata`, reads the `autoinstall` section and hands it to Subiquity, which asks once for confirmation, then partitions, installs, configures the network and SSH, installs the packages, runs the late command and powers off.
5. You detach both ISOs and start the VM. On this first boot of the installed system, cloud-init applies the nested `user-data`: it sets the hostname, creates `learner` with your key and password hash, and runs the `runcmd` marker command.
6. You log in over SSH with your key, clear the old host key from your host's `known_hosts`, and run `check.sh --rebuilt` to prove the new ubu1 matches the specification.

## 6. Real-world engineering examples

**A training team that rebuilds every Monday.** A company runs Linux workshops on 30 VMs. Instead of cleaning up after each class, the team keeps one autoinstall file and one seed per machine name; every Monday a script deletes and recreates all 30 VMs in parallel, and the first student exercise is the same check script you run in this lab. Configuration drift, the slow divergence of hand-managed machines, never builds up because no machine lives longer than a week.

**Cloud user-data for an application server.** A payments team launches its API servers in the cloud with a cloud-init file much like `ubu1-user-data.yaml`: it creates a deploy user with the team's public keys, installs a monitoring agent and writes the application's configuration. When a server misbehaves, the on-call engineer terminates it and lets the autoscaler launch a fresh one from the same user-data, then investigates the logs that were already shipped elsewhere (C25). The server is cattle, not a pet.

**A missing inventory at 2 a.m.** A small company's VPN server fails. The engineer on call finds two VMs named `vpn` and `vpn-new`, no record of which is live, which subnet each uses or where the admin password is kept. An hour is lost before anyone touches the real fault. The fix the team adopted afterwards is exactly your lab inventory: name, purpose, addresses, version, support end date, snapshots and where the credentials live, updated with every change.

## 7. Technical demonstration

The demonstration shows the command-line way to do what the lab does, so you can see every setting in one place. The graphical steps are in the lab README. Outputs are examples from VirtualBox 7.2 on Windows 11; your UUIDs, MAC addresses and timings differ.

### 7.1 Create ubu1 with VBoxManage (Windows PowerShell, VirtualBox 7)

```powershell
# Windows 11 PowerShell. VBoxManage is VirtualBox's command-line tool.
Set-Alias vbm "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
vbm list hostonlyifs | Select-String "^Name:|^IPAddress:|^NetworkMask:"
```

```text
Name:            VirtualBox Host-Only Ethernet Adapter
IPAddress:       192.168.56.1
NetworkMask:     255.255.255.0
```

If nothing is listed, create the network in **File → Tools → Network Manager → Host-only Networks → Create** and check that it shows 192.168.56.1/24. Then create the VM:

```powershell
$iso = "$HOME\Downloads\ubuntu-24.04.5-live-server-amd64.iso"
$disk = "$HOME\VirtualBox VMs\ubu1\ubu1.vdi"
vbm createvm --name ubu1 --ostype Ubuntu_64 --register
vbm modifyvm ubu1 --cpus 2 --memory 2048 --nic1 nat --nic2 hostonly --hostonlyadapter2 "VirtualBox Host-Only Ethernet Adapter"
vbm createmedium disk --filename $disk --size 25600 --variant Standard
vbm storagectl ubu1 --name SATA --add sata --controller IntelAhci
vbm storageattach ubu1 --storagectl SATA --port 0 --device 0 --type hdd --medium $disk
vbm storageattach ubu1 --storagectl SATA --port 1 --device 0 --type dvddrive --medium $iso
vbm startvm ubu1
```

- `--ostype Ubuntu_64` picks sensible virtual hardware defaults; `vbm list ostypes` lists the names (Rocky uses `RedHat_64`).
- `--nic1 nat --nic2 hostonly` creates the two adapters of section 4.2; `--hostonlyadapter2` names the host-only network exactly as `list hostonlyifs` printed it. On macOS and Linux hosts the name is usually `vboxnet0`.
- `--size 25600` is in MiB (25 GiB); `--variant Standard` makes a dynamically allocated disk (C01-L05 section 4.5).
- The ISO goes on SATA port 1 as a DVD drive. For the rebuild you attach `seed.iso` on port 2 in the same way.

Checkpoints and deletion from the same tool:

```powershell
vbm snapshot ubu1 take 01-base-installed --description "24.04.5, updated, baseline packages"
vbm snapshot ubu1 list
vbm unregistervm ubu1 --delete      # removes the VM and ALL its files, including snapshots
```

**Common errors.** `VBoxManage.exe: error: Could not find a registered machine named 'ubu1'` means a typo or a VM created under another Windows user. `Nonexistent host networking interface, name '...'` means the `--hostonlyadapter2` name does not match `list hostonlyifs` exactly (copy and paste it). `VERR_VMX_NO_VMX` or `AMD-V is disabled` when starting is the firmware setting from C01-L05 section 4.2.

### 7.2 The same lab on Hyper-V (PowerShell as Administrator)

```powershell
# Windows 11 Pro/Enterprise/Education, PowerShell "Run as administrator"
New-VMSwitch -Name C02-HostOnly -SwitchType Internal
New-NetIPAddress -InterfaceAlias "vEthernet (C02-HostOnly)" -IPAddress 192.168.56.1 -PrefixLength 24
New-VM -Name ubu1 -Generation 2 -MemoryStartupBytes 2GB -NewVHDPath "C:\Hyper-V\ubu1.vhdx" -NewVHDSizeBytes 25GB -SwitchName "Default Switch"
Set-VMProcessor -VMName ubu1 -Count 2
Set-VMMemory -VMName ubu1 -DynamicMemoryEnabled $false
Add-VMNetworkAdapter -VMName ubu1 -SwitchName C02-HostOnly
Set-VMFirmware -VMName ubu1 -SecureBootTemplate MicrosoftUEFICertificateAuthority
Add-VMDvdDrive -VMName ubu1 -Path "$HOME\Downloads\ubuntu-24.04.5-live-server-amd64.iso"
Set-VMFirmware -VMName ubu1 -FirstBootDevice (Get-VMDvdDrive -VMName ubu1)
Start-VM ubu1
```

- An **Internal** switch connects VMs and the host only: Hyper-V's host-only network. Because it has no DHCP server, the host's side needs the static address 192.168.56.1 (the second command).
- **Generation 2** VMs use UEFI with Secure Boot. Linux boots with the *Microsoft UEFI Certificate Authority* template; the default Windows template refuses to start the Ubuntu or Rocky boot loader, showing *"The image's hash and certificate are not allowed"*.
- Turning off dynamic memory keeps the VM at a steady 2 GB, which makes the memory labs of module 5 predictable.
- Inside the guest the adapters are `eth0` (Default Switch) and `eth1` (C02-HostOnly). Snapshots are called checkpoints: `Checkpoint-VM -Name ubu1 -SnapshotName 01-base-installed`.

### 7.3 Prove the network from inside the servers (ubu1 and rocky1)

After installation, on ubu1 (over the console or SSH):

```bash
# Ubuntu 24.04 (ubu1)
ip -br address
ip route show default
ping -c 2 192.168.56.12
```

```text
lo               UNKNOWN        127.0.0.1/8 ::1/128
enp0s3           UP             10.0.2.15/24 metric 100 fd17:625c:f037:2:a00:27ff:fe4e:66a1/64 fe80::a00:27ff:fe4e:66a1/64
enp0s8           UP             192.168.56.11/24 fe80::a00:27ff:fe9c:3b1d/64
default via 10.0.2.2 dev enp0s3 proto dhcp src 10.0.2.15 metric 100
PING 192.168.56.12 (192.168.56.12) 56(84) bytes of data.
64 bytes from 192.168.56.12: icmp_seq=1 ttl=64 time=0.612 ms
64 bytes from 192.168.56.12: icmp_seq=2 ttl=64 time=0.583 ms

--- 192.168.56.12 ping statistics ---
2 packets transmitted, 2 received, 0% packet loss, time 1002ms
rtt min/avg/max/mdev = 0.583/0.597/0.612/0.014 ms
```

Read it as a checklist: both adapters are `UP`; the NAT adapter has a DHCP address and carries the **only** default route; the host-only adapter has exactly 192.168.56.11/24; rocky1 answers. `-br` means brief (one line per interface), `-c 2` sends two pings and stops. On rocky1 the same commands show `192.168.56.12/24` and `proto dhcp ... metric 100` on its NAT adapter.

Storage, to see section 4.3's LVM layout (VirtualBox, BIOS firmware; UEFI VMs also show a 1 G EFI partition):

```bash
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
```

```text
NAME                      SIZE TYPE FSTYPE      MOUNTPOINTS
sda                        25G disk
├─sda1                      1M part
├─sda2                      2G part ext4        /boot
└─sda3                     23G part LVM2_member
  └─ubuntu--vg-ubuntu--lv 11.5G lvm  ext4        /
```

`sda1` is a 1 MiB BIOS boot partition for GRUB; `sda3` is the LVM physical volume; the root logical volume is half the volume group, as section 4.3 predicted. (`lsblk` doubles the hyphens inside volume group and volume names, so `ubuntu-vg/ubuntu-lv` appears as `ubuntu--vg-ubuntu--lv`.) On rocky1 you see `sda1` 1G `xfs` `/boot` and, under `sda2`, `rl-swap` and `rl-root` (XFS).

From your **host**, the first SSH connection:

```powershell
# Windows 11 PowerShell (the same command in macOS or Linux terminals)
ssh learner@192.168.56.11
```

```text
The authenticity of host '192.168.56.11 (192.168.56.11)' can't be established.
ED25519 key fingerprint is SHA256:q1Xh0V0jJ0G8m7h2Vh8Hk9mS3cXQb3k1o0b7b2Zr0aE.
This key is not known by any other names.
Are you sure you want to continue connecting (yes/no/[fingerprint])? yes
Warning: Permanently added '192.168.56.11' (ED25519) to the list of known hosts.
learner@192.168.56.11's password:
Welcome to Ubuntu 24.04.5 LTS (GNU/Linux 6.8.0-87-generic x86_64)
```

The fingerprint identifies the *server*; your host stores it in `~/.ssh/known_hosts` and warns loudly if it ever changes. You will see that warning on purpose after the rebuild.

### 7.4 Turn ubu1 into code: fill, validate and package the autoinstall file (ubu1)

This assumes the lab's `setup.sh` has copied the templates to `~/c02-lab02` and you have copied your public key to ubu1 as `~/c02_lab.pub` (lab step A5).

```bash
# Ubuntu 24.04 (ubu1), as learner
cd ~/c02-lab02
hash=$(openssl passwd -6)                 # asks for the password twice; prints nothing
sed -i "s|REPLACE_WITH_PASSWORD_HASH|$hash|" ubu1-autoinstall.yaml ubu1-user-data.yaml
sed -i "s|REPLACE_WITH_PUBLIC_KEY|$(cat ~/c02_lab.pub)|" ubu1-autoinstall.yaml ubu1-user-data.yaml
ip -br link                               # note the NAT and host-only interface names
sed -i "s|REPLACE_NAT_NIC|enp0s3|; s|REPLACE_HOSTONLY_NIC|enp0s8|" ubu1-autoinstall.yaml
grep -n REPLACE_ *.yaml || echo "no placeholders left"
cloud-init schema --config-file ubu1-user-data.yaml
cloud-init schema --config-file ubu1-autoinstall.yaml
```

```text
Password:
Verifying - Password:
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
enp0s3           UP             08:00:27:4e:66:a1 <BROADCAST,MULTICAST,UP,LOWER_UP>
enp0s8           UP             08:00:27:9c:3b:1d <BROADCAST,MULTICAST,UP,LOWER_UP>
no placeholders left
Valid schema ubu1-user-data.yaml
Valid schema ubu1-autoinstall.yaml
```

- `hash=$(...)` stores the command's output in a shell variable instead of printing it; `$hash` then inserts it. The hash appears in the file, never on screen or in your shell history.
- `sed -i "s|old|new|"` replaces text in a file in place (sed is taught in C06; here it is a find-and-replace). The `|` separators are used because hashes and keys contain `/`.
- `grep -n REPLACE_ *.yaml || echo ...`: `grep` prints any line still containing a placeholder; if there are none it fails, and `||` runs the `echo` instead.
- `cloud-init schema` is the step people skip and regret: a YAML indentation error found now costs a minute; found during the install, it costs a rebuild.

Then build the seed and check it:

```bash
sudo apt install -y cloud-image-utils
cloud-localds seed.iso ubu1-autoinstall.yaml meta-data
file seed.iso
```

```text
seed.iso: ISO 9660 CD-ROM filesystem data 'cidata'
```

Copy everything to your host (run on the **host**; the trailing `.` means "into the current folder"):

```powershell
mkdir $HOME\c02-lab; cd $HOME\c02-lab
scp learner@192.168.56.11:c02-lab02/seed.iso .
scp learner@192.168.56.11:c02-lab02/ubu1-autoinstall.yaml .
scp learner@192.168.56.11:c02-lab02/ubu1-user-data.yaml .
```

**Common errors.** `Error: Cloud config schema errors: users.0: ...` names the key and the problem; fix the indentation or value it points to. `cloud-init schema` complaining that the file *needs to begin with "#cloud-config"* means the first line is missing or has a space before the `#`. `sed: -e expression #1, char NN: unknown option to 's'` means the replacement text contained a `|`; use another separator. `cloud-localds: command not found` means `cloud-image-utils` is not installed.

### 7.5 After the rebuild: check that the new ubu1 matches

When the autoinstalled VM has powered off, detach both ISOs and start it. From the host:

```powershell
ssh -i $HOME\.ssh\c02_lab learner@192.168.56.11
```

```text
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
@    WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!     @
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
IT IS POSSIBLE THAT SOMEONE IS DOING SOMETHING NASTY!
...
Host key verification failed.
```

This is expected and correct: the rebuilt server generated new host keys, so it really is a different machine at the same address. SSH refuses to continue because, without context, the same warning could mean an attacker is intercepting the connection. You *know* why it changed, so remove the old entry and connect again:

```powershell
ssh-keygen -R 192.168.56.11
ssh -i $HOME\.ssh\c02_lab learner@192.168.56.11
```

You are asked for the key's **passphrase** (not the server password), because you logged in with the key that cloud-init installed. Then, on the new ubu1:

```bash
# Ubuntu 24.04 (rebuilt ubu1)
cloud-init status
cat /etc/c02-lab02-cloud-init /etc/c02-lab02-autoinstalled
id learner
```

```text
status: done
ubu1 built by cloud-init on 2026-11-12T10:41:07Z
ubu1 autoinstalled on 2026-11-12T10:33:52Z
uid=1000(learner) gid=1000(learner) groups=1000(learner),27(sudo)
```

The two markers prove which tool did what: the installer's late command wrote one during installation, and cloud-init's `runcmd` wrote the other at first boot. The lab's `check.sh --rebuilt` checks all of this plus the network, SSH and packages.

### 7.6 The Multipass alternative

```bash
# Windows PowerShell, macOS or Linux terminal, after installing Multipass
multipass launch 24.04 --name ubu1 --cpus 2 --memory 2G --disk 25G --cloud-init ubu1-user-data.yaml
multipass list
```

```text
Launched: ubu1
Name                    State             IPv4             Image
ubu1                    Running           172.24.45.120    Ubuntu 24.04 LTS
```

(Example; the address range depends on your platform. Not run on the authoring machine.) `multipass shell ubu1` logs in as the image's default user `ubuntu`; `ssh -i ~/.ssh/c02_lab learner@<address>` logs in as `learner`. Rebuilding is `multipass delete --purge ubu1` followed by the same `launch`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB02_Build_Ubu1_And_Rocky1_Then_Rebuild_Ubu1_From_Code/README.md`](../labs/LAB02_Build_Ubu1_And_Rocky1_Then_Rebuild_Ubu1_From_Code/README.md). Summary:

- **Objective:** install ubu1 and rocky1 by hand on NAT plus host-only networks, prove they reach the internet and each other, snapshot both, then delete ubu1 and recreate it unattended from a cloud-init file with the same user and packages.
- **Environment and cost:** your computer and hypervisor (`local-vm`); free; about 2.5 hours, most of it waiting for installs and downloads (about 3 GB for the Ubuntu Server ISO and 2 GB for the Rocky minimal ISO).
- **You will:** prepare the host (ISOs and checksums, host-only network, an SSH key); install both servers; update them and add the baseline packages; run `check.sh` on each; snapshot `01-base-installed`; fill and validate the autoinstall file; build `seed.iso`; destroy and rebuild ubu1; run `check.sh --rebuilt`; complete the lab inventory.
- **Validation:** `bash check.sh` ends with `RESULT: all checks passed` on rocky1 and `bash check.sh --rebuilt` does on the rebuilt ubu1; your inventory has every field filled.

The in-guest part of the lab is scripted (`setup.sh`, `solution.sh`, `check.sh`, `cleanup.sh`); the hypervisor steps are manual.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| ubu1 has no internet, but ping to 192.168.56.12 works | A gateway was set on the host-only adapter, so the default route points at your host | `ip route show default` should show only the NAT adapter. Fix the address (installer, or C02-L18) without a gateway |
| The host-only adapter shows `DOWN` or no address on rocky1 after reboot | *Connect automatically* was not ticked in Anaconda | `sudo nmcli connection modify enp0s8 connection.autoconnect yes` then `sudo nmcli connection up enp0s8` (nmcli in depth: C02-L18) |
| Both VMs show `10.0.2.15` and cannot ping each other on it | Expected: each VirtualBox NAT is private | Use the host-only addresses |
| `ssh: connect to host 192.168.56.11 port 22: Connection timed out` from the host | VM off; wrong address; the host's host-only interface missing (Hyper-V: no 192.168.56.1 on the internal switch) | `ping 192.168.56.11` from the host; check `ip -br address` in the VM; on Hyper-V run the `New-NetIPAddress` command of section 7.2 |
| `Connection refused` on port 22 | OpenSSH server not installed (Ubuntu screen 10 skipped) | `sudo apt install openssh-server` |
| `df -h /` shows about 11 G on a 25 G disk | The installer's LVM sizing (section 4.3) | Expected; you grow it in C02-L15 |
| Anaconda will not begin the installation | A spoke still has a warning (usually Installation Destination or User Creation) | Open the spoke with the warning symbol and press Done |
| Hyper-V: "The image's hash and certificate are not allowed" | Secure Boot template is *Microsoft Windows* | `Set-VMFirmware -SecureBootTemplate MicrosoftUEFICertificateAuthority` with the VM off |
| The autoinstall run never asks "Continue with autoinstall?" and starts the normal installer | Seed not attached, wrong volume label, or the YAML did not parse | `file seed.iso` must say `'cidata'`; run `cloud-init schema` again; check both DVD drives are attached |
| After the rebuild, `learner` cannot log in with the password | The hash was made from a different password, or `lock_passwd` was left `true` | Log in with the SSH key; fix the file for next time |
| `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` | The rebuilt server has new host keys | `ssh-keygen -R 192.168.56.11`, only because you know why it changed |
| `multipass shell ubu1` fails after a cloud-init launch | `- default` was removed from `users` | Keep `- default`; relaunch |

**Debugging procedure.** Work from the outside in: is the VM running (hypervisor) → does it have the right adapters (hypervisor settings) → are the interfaces up with the right addresses (`ip -br address`) → is the route right (`ip route`) → does the peer answer (`ping`) → is the service listening (`ss -tln` shows port 22, C02-L18). This is C01-L18's layered checklist applied to a lab.

**Security mistakes.** Bridged networking "to make it easier" (it puts practice servers on your home or office network); enabling root SSH login; storing the lab password in the inventory or in a public repository; reusing a real personal password for the lab.

## 10. Best practices

- **Name and number everything consistently**: hostnames, addresses, snapshot names and file names follow one scheme and appear in the inventory.
- **Define servers in code from day one**, even when you also install by hand. The file is documentation that cannot go out of date, because it is what builds the machine.
- **Validate configuration before you use it** (`cloud-init schema`, later `visudo -c`, `nginx -t`, `sshd -t`): a check that takes seconds prevents a failure that takes an hour.
- **Keep the internet path and the management path separate**: one adapter with the default route, one private adapter for administration. Production servers often have exactly this split.
- **Snapshot at known-good checkpoints only**, with the VM off, and delete old snapshots.
- **Keep secrets out of inventories, screenshots and repositories**; record where they are kept instead.
- **Rebuild rather than repair** when a lab server has drifted and the lab allows it: it is faster, and it tests your code.

## 11. Knowledge check

1. **(Multiple choice)** Which adapter carries ubu1's default route in this lab?
   a) The host-only adapter b) The NAT adapter c) Both, for redundancy d) Neither; the host routes everything
2. **(Multiple choice)** You install Ubuntu Server 24.04 with the default storage layout on a 60 GiB virtual disk. About how large is `/`?
   a) 60 GiB b) 10 GiB c) about 29 GiB d) 100 GiB
3. **(Conceptual)** Why does each lab VM need two network adapters? Explain what would not work with NAT only, and what would not work with host-only only.
4. **(Practical)** On rocky1, `ip -br address` shows `enp0s8 DOWN`. Which installer setting was probably missed, and which command would bring the interface up now?
5. **(Conceptual)** What is the difference between cloud-init `user-data` and Ubuntu `autoinstall`, and how does the course's `ubu1-autoinstall.yaml` combine them?
6. **(Scenario)** A classmate commits `ubu1-autoinstall.yaml` with a real `$6$` hash to a public GitHub repository, arguing that "a hash can't be reversed". What is the risk, and what should they do now?
7. **(Practical)** After rebuilding ubu1, `ssh learner@192.168.56.11` prints `REMOTE HOST IDENTIFICATION HAS CHANGED` and stops. Explain why, and give the command that resolves it. When would this warning be a real alarm?
8. **(Scenario)** A learner with a 16 GB Windows laptop asks whether to use WSL2 instead of ubu1 for the whole course. Give three specific reasons from this course why not.
9. **(Multiple choice)** In Rocky Linux 9, which group gives a user sudo rights by default?
   a) `sudo` b) `admin` c) `wheel` d) `root`

Answers with explanations: [`../exercises/L02_answers.md`](../exercises/L02_answers.md)

## 12. Practical assignment

**A second Ubuntu server, from code only.** Brewbase will soon need a separate application server. Create **ubu2** without ever opening the interactive installer.

**Requirements:**
1. Write `ubu2-autoinstall.yaml` (or, on Multipass, `ubu2-user-data.yaml`) for: hostname `ubu2`; host-only address `192.168.56.13/24`; LVM layout; OpenSSH server; a user `deploy` (full name "Brewbase deploy") in the `sudo` group, with your public key and a password hash; packages `tree`, `jq` and `nginx`; and a marker file `/etc/ubu2-built` written at first boot containing the build time.
2. Validate the file with `cloud-init schema` and build the seed (or launch with Multipass).
3. Build ubu2, then prove from ubu1 that it is reachable (`ping`) and that nginx answers: `curl -s http://192.168.56.13/ | head -n 4`.
4. Destroy and rebuild ubu2 a second time from the same files, and show that the result is identical (same user, packages, address; new marker time).
5. Add ubu2 to your lab inventory, including its credentials handling.

**Acceptance criteria:**
- `cloud-init schema` reports the file valid; the file contains no plain-text password.
- On ubu2: `hostname` prints `ubu2`; `id deploy` shows the `sudo` group; `ip -br address` shows `192.168.56.13/24`; `systemctl is-active nginx` prints `active`; `/etc/ubu2-built` exists.
- From ubu1, `curl` returns the start of the nginx welcome page.
- The inventory row is complete, and the second rebuild needed no manual changes inside the VM.

Hints (open only after a real attempt): [`../exercises/L02_hints.md`](../exercises/L02_hints.md) · Reference solution (open last): [`../exercises/L02_solution.md`](../exercises/L02_solution.md)

## 13. Lesson summary

- The course lab is **ubu1** (Ubuntu Server 24.04 LTS, 192.168.56.11) and **rocky1** (Rocky Linux 9 minimal, 192.168.56.12), each with 2 vCPU, 2 GB RAM and 25 GB disk, administered by `learner` with root locked.
- Two adapters per VM: **NAT** for the internet (and the only default route), **host-only** for private server-to-server and host-to-server traffic.
- **Subiquity** (Ubuntu) uses LVM by default and gives `/` only half of a mid-sized volume group; **Anaconda** (Rocky) creates XFS on LVM, locks root and puts administrators in **`wheel`**.
- After installing: confirm the network, switch to SSH from the host, apply all updates, add the baseline packages, snapshot `01-base-installed` with the VM off.
- **cloud-init** configures a machine at first boot from **user-data** (`#cloud-config` YAML: users, keys, packages, runcmd); **autoinstall** drives the Ubuntu installer from the same kind of file, delivered on a **`cidata`** seed ISO.
- Validate before use (`cloud-init schema`), keep the code and the **inventory** on the host, and keep secrets out of both.
- **WSL2** is a fine shell but not a server: no boot process, disks, host-only network or SELinux.

## 14. Further learning

Optional. This lesson is complete without these.

- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): installation, the autoinstall reference and cloud-init pages for the release you installed.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): *Interactively installing RHEL* and *Automatically installing RHEL* (Kickstart) describe Anaconda exactly as Rocky Linux 9 uses it.
- [Linux Upskill Challenge](https://linuxupskillchallenge.org/) (community): a free month of daily server tasks that starts, like this lesson, with building a server you administer remotely.
