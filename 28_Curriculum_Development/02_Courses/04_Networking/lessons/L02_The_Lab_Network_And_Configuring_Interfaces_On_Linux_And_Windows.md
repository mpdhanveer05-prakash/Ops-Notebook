---
id: C04-L02
course: C04
module: C04-M1
title: The lab network and configuring interfaces on Linux and Windows
level: foundation
type: hands-on
estimated_minutes: 120
prerequisites: [C04-L01]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS VM (built in C02-L02, or created as described in section 4.1)", "iproute2 (ip, ss) and systemd-resolved (resolvectl), preinstalled on Ubuntu 24.04", "netplan (preinstalled on Ubuntu 24.04)", "netlab, the course's namespace toolkit (03_Practical_Labs/scenario_bank/netlab)", "Windows 11 with PowerShell 5.1 or 7 (optional, for the Windows equivalents)"]
diagrams: [C04-D03]
labs: [C04-LAB02]
deprecations: [DEP-40a]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# The lab network and configuring interfaces on Linux and Windows

## 1. Lesson introduction

In C04-L01 you read a capture of a request that someone else had made. From now on you will build the networks yourself: switches, routers, firewalls, DNS servers, VPNs and load balancers. Buying that equipment would cost thousands; running a virtual machine for every device would need far more memory than a laptop has.

This course uses a trick that every container platform (Docker, Kubernetes) is built on: **network namespaces**. One Linux kernel can hold many independent network stacks at once, each with its own interfaces, addresses, routes and firewall. To a program inside one of them, it looks like a separate machine. Join two namespaces with a virtual cable and you have a two-computer network that costs a few kilobytes of memory and is built in under a second.

Before you can do that, you need two everyday skills:

- **Reading and changing a machine's network settings** from the command line: which interfaces exist, what addresses they have, where packets will be sent, which programs are listening, which DNS server is used. Every outage investigation starts here.
- **Knowing which changes are temporary and which survive a reboot.** A classic incident: an engineer fixes a route by hand at 2 a.m., everything works, and three weeks later the server reboots for a kernel update and the outage comes back, with nobody remembering why.

**The problem this lesson solves:** you get a working lab VM, the commands to inspect and configure networking on Linux (and their Windows equivalents), a clear rule for temporary versus persistent configuration, and your first namespace network, built by hand so you know exactly what the course's `netlab` helper does for you later.

## 2. Prerequisites

- **C04-L01:** layers, MAC and IP addresses, ports, default gateway.
- **A virtual machine you can log in to.** Ideally `ubu1`, the Ubuntu Server 24.04 VM from C02-L02. If you have not taken C02, section 4.1 tells you how to create it, building on C01-L05 where you installed your first VM.
- **Basic shell use:** running a command, using `sudo`, editing a file. Section 4.3 is a short refresher; C02-L03 (the terminal and the shell) and C02-L06 (users, groups and sudo) cover them properly.

**Self-check:**
1. If you add an IP address with a command and then reboot, will the address still be there?
2. What is the difference between `ip` and `ifconfig`?
3. Can two programs on the same Linux machine have completely different routing tables?

## 3. Learning objectives

After this lesson you will be able to:

1. **Configure** a static IPv4 address, default route and DNS server on Ubuntu, temporarily with `ip` (and `resolvectl`) and persistently with netplan.
2. **Inspect** interfaces, addresses, routes and sockets with `ip`, `ss` and `resolvectl`, and with the Windows equivalents `ipconfig /all`, `Get-NetIPConfiguration`, `Get-NetRoute` and `Test-NetConnection`.
3. **Create** network namespaces connected by veth pairs and **explain** what each command does.
4. **Replace** deprecated net-tools commands (`ifconfig`, `netstat`, `route`, `arp`) with their iproute2 equivalents.

## 4. Conceptual explanation

### 4.1 The lab VM: one Ubuntu server for the whole course

Every hands-on lab in C04 runs on one virtual machine called **`ubu1`**:

| Setting | Value | Why |
|---|---|---|
| Operating system | Ubuntu Server 24.04 LTS (no desktop) | Supported until 2029; the same release used in C02 and the cloud courses |
| CPU / memory / disk | 2 vCPU, 4 GB RAM, 25 GB | Enough for dozens of namespaces plus Docker containers in later lessons |
| Network adapter 1 | NAT (VirtualBox, UTM), Default Switch (Hyper-V), or Multipass's default | Internet access for installing packages |
| Network adapter 2 (optional but recommended) | Host-only (VirtualBox), Internal switch (Hyper-V) or Host Only (UTM) | A stable network between your computer and the VM; used for the static address in the lab |
| Hostname and user | `ubu1`, your admin user with `sudo` | Matches every command in the course |
| OpenSSH server | Installed | Lets you work from your own terminal and copy-paste commands |

**If you already built `ubu1` in C02-L02**, check that it has at least 4 GB of RAM (shut it down and raise it if it has 2 GB) and move on to 4.2.

**If you skipped C02**, create it now. Follow C01-L05 for choosing a hypervisor, enabling hardware virtualisation and verifying the ISO checksum, with three differences: download **Ubuntu Server 24.04 LTS** instead of Desktop, name the VM `ubu1`, and on the installer's "SSH configuration" screen tick **Install OpenSSH server**. Add the second network adapter in the hypervisor's VM settings before you start the installer. If your computer has little memory, Multipass (C01-L05 section 4.9) creates the same VM with one command:

```bash
# On your host (Windows, macOS or Linux) with Multipass installed
multipass launch 24.04 --name ubu1 --cpus 2 --memory 4G --disk 25G
multipass shell ubu1
```

Multipass gives the VM one network adapter only; that is fine for every namespace lab, and section 7 shows what to do instead of the host-only step.

**Snapshot before each lab.** A **snapshot** (Hyper-V calls it a *checkpoint*) saves the VM's disk and settings so you can roll back in seconds if a lab goes wrong. Network labs are exactly where you can lock yourself out, so make it a habit:

| Hypervisor | Take a snapshot (on the host) |
|---|---|
| VirtualBox | `VBoxManage snapshot ubu1 take before-c04-lab02` (or Machine → Take Snapshot) |
| Hyper-V (PowerShell as Administrator) | `Checkpoint-VM -Name ubu1 -SnapshotName before-c04-lab02` |
| UTM | Shut the VM down and duplicate it (right-click → Clone); keep the clone as your restore point |
| Multipass 1.13 or later | `multipass stop ubu1` then `multipass snapshot ubu1 --name before-c04-lab02` |

C01-L06 covers snapshots and restoring them in detail.

### 4.2 Installing the course tools and netlab

Log in to `ubu1` (on the console or with `ssh youruser@<address>`) and install the networking tools used throughout the course. Ubuntu Server 24.04 already has `iproute2` and `systemd-resolved`; the rest are small packages:

```bash
# ubu1 (Ubuntu Server 24.04)
sudo apt-get update
sudo apt-get install -y iproute2 iputils-ping tcpdump nftables traceroute dnsutils git
```

**netlab** is a small set of Bash scripts written for this course. It lives in this repository under `28_Curriculum_Development/03_Practical_Labs/scenario_bank/netlab`. Get a copy of the repository onto `ubu1` (with `git clone` of the course repository's URL, or by copying the folder over with `scp`), then install netlab exactly as its README says:

```bash
# ubu1, from the top folder of your copy of the repository
sudo cp -r 28_Curriculum_Development/03_Practical_Labs/scenario_bank/netlab /opt/netlab
sudo ln -sf /opt/netlab/netlab /usr/local/bin/netlab
netlab list
```

```text
lan          three hosts on one switch (C04-L03)
pair         two hosts joined by one virtual cable (C04-L02)
routed       two LANs joined by a router (C04-L07)
```

If `netlab list` prints `command not found`, the symbolic link is missing: repeat the `ln -sf` line. You will use netlab at the end of this lesson, after building the same thing by hand.

### 4.3 A minimal Linux refresher for this course

You only need a handful of habits for C04. C02-L03 and C02-L06 teach them properly.

- **The prompt** `youruser@ubu1:~$` tells you who you are, which machine you are on and the current directory. A `#` instead of `$` means you are root: be careful.
- **`sudo command`** runs one command as root. Anything that *changes* networking needs it; most commands that only *show* networking do not.
- **Editing a file:** `sudo nano /etc/netplan/60-lab.yaml` opens the file in the nano editor. Save with Ctrl+O then Enter, exit with Ctrl+X.
- **Reading output:** most commands print a table or one block per object. Read the column headings first. Pipe long output into `less` (`ip addr | less`, quit with `q`), or filter it with `grep` (`ip route | grep default`).
- **Help:** `man ip-route`, `ip route help`, `ss --help`. iproute2 has one manual page per object: `ip-link`, `ip-address`, `ip-route`, `ip-neighbour`, `ip-netns`.
- **Exit codes:** a command that prints nothing usually succeeded. `echo $?` shows the last exit code: 0 means success.

### 4.4 Interfaces: `ip link`

An **interface** is the operating system's handle for a network connection. It may be a physical card, a Wi-Fi radio, or something purely virtual: the **loopback** interface `lo` (traffic to yourself), a bridge, a VPN tunnel or a veth pair. The `ip` command from the **iproute2** package manages all of them. Its pattern is always `ip [options] OBJECT COMMAND`, where the object is `link`, `addr`, `route`, `neigh` or `netns`.

```bash
# ubu1: list interfaces, brief form
ip -br link
```

```text
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
enp0s3           UP             08:00:27:4e:1b:2c <BROADCAST,MULTICAST,UP,LOWER_UP>
enp0s8           UP             08:00:27:9d:3a:10 <BROADCAST,MULTICAST,UP,LOWER_UP>
```

The columns are the **name**, the **operational state**, the **MAC address** and the **flags**. Your names and MAC addresses will differ. Ubuntu uses **predictable interface names** that describe where the device sits in the VM: `enp0s3` means Ethernet (`en`), PCI bus 0 (`p0`), slot 3 (`s3`). Hyper-V VMs usually show `eth0` and `eth1`, and Multipass VMs often `ens3` or `enp0s1`. Always read the name from `ip -br link` instead of copying it from a guide.

**States and flags you will meet:**

| You see | Meaning |
|---|---|
| `UP` flag | An administrator (or the system) has enabled the interface: `ip link set enp0s8 up` |
| `LOWER_UP` flag | The link layer has a carrier: a cable, or a working virtual peer |
| `NO-CARRIER`, state `DOWN` or `LOWERLAYERDOWN` | Enabled, but nothing on the other end: cable unplugged, peer interface down |
| State `UNKNOWN` | The driver does not report a state; normal for `lo` and some tunnels |
| `mtu 1500` | **Maximum transmission unit**: the largest packet, in bytes, the interface will send in one frame. 1500 is standard Ethernet; `lo` uses 65536 |

The full form, `ip link show enp0s3`, prints the MTU, queue settings and MAC on two lines. `ip -s link` adds counters of packets, bytes, errors and drops: a quick way to see whether traffic is moving at all. MTU problems (packets that are too big for a tunnel) come back in C04-L17.

## 5. Architecture and working principles

The lab network for this lesson is a **veth pair**: two virtual interfaces joined end-to-end, each moved into its own network namespace. No physical cables, no switches, no VPC — just two kernel data structures connected by a software pipe.

```mermaid
%% C04-D03 The lab network topology
graph LR
  subgraph host["ubu1 — host namespace"]
    CMD["ip netns exec h1 ...\nip netns exec h2 ..."]
  end
  subgraph h1["namespace h1"]
    V1["veth-h1\n10.100.1.1/30"]
  end
  subgraph h2["namespace h2"]
    V2["veth-h2\n10.100.1.2/30"]
  end
  CMD -. "manages" .-> V1
  CMD -. "manages" .-> V2
  V1 <-->|"veth pair (virtual cable)"| V2
```

**How the pieces fit together:**

**The host namespace (ubu1):** every command you run without `ip netns exec` runs here. This is where your real network adapters live and where you create the namespaces and the veth pair before moving the ends.

**The veth pair:** a virtual Ethernet cable with exactly two endpoints. When a frame enters one end, it comes out the other. After `ip link add veth-h1 type veth peer name veth-h2`, both ends start in the host namespace. `ip link set veth-h1 netns h1` moves one end into h1 — from that moment, h1 and the host have different network stacks.

**The namespace addresses:** h1 is `10.100.1.1/30` and h2 is `10.100.1.2/30`. A /30 subnet has four addresses (network, h1, h2, broadcast) — the smallest subnet with two usable addresses, standard for point-to-point links.

**Key commands:**

| Command | What it does |
|---|---|
| `ip netns add h1` | Creates namespace h1 (empty; loopback only) |
| `ip link add veth-h1 type veth peer name veth-h2` | Creates a linked veth pair in the host namespace |
| `ip link set veth-h1 netns h1` | Moves one end into h1 |
| `ip netns exec h1 ip addr add 10.100.1.1/30 dev veth-h1` | Assigns an address inside h1 |
| `ip netns exec h1 ip link set veth-h1 up` | Brings the interface up inside h1 |
| `ip netns exec h1 ping -c1 10.100.1.2` | Tests connectivity from h1 to h2 |

**How iproute2 and netplan divide work:** `ip` changes the kernel's network state immediately but nothing survives a reboot. Netplan owns persistent configuration files (`/etc/netplan/*.yaml`) and writes the equivalent kernel calls at boot via `systemd-networkd`.

## 6. Real-world engineering examples

**Docker containers.** Each Docker container runs in its own network namespace. Docker creates a veth pair, keeps one end (shown as `vethXXXXXX` in `ip -br link` on the host) attached to the `docker0` bridge, and puts the other end (called `eth0` inside the container) into the container's namespace. The namespace pair you build manually is exactly what `docker network create` and `docker run` do automatically.

**Kubernetes pods.** A pod is a group of containers sharing one network namespace, so they can reach each other on `localhost`. The pod's namespace has one virtual interface (`eth0`) connected to the node's CNI plugin bridge. Run `ip -br link` on a Kubernetes node and you will see dozens of `veth` interfaces — one per running pod.

**Cloud VMs (AWS EC2, Azure VMs).** A VM boots with one or more Ethernet interfaces backed by virtual NICs in the hypervisor. The cloud provider's VPC routes packets between subnets; the VM operator uses netplan (or cloud-init, which writes netplan files) to set static addresses and routes. Static IP assignments in the cloud almost always use DHCP with a fixed lease rather than a manual netplan entry, but knowing the tool helps you debug when DHCP fails.

**On-call incident (real pattern).** A service stops responding after a kernel update and reboot. The on-call engineer runs `ip addr` and finds the backend NIC (`eth1`) has no address. The sysadmin had added the address with `ip addr add` months ago and never wrote a netplan file. The fix takes 30 seconds: add the address again, then write the netplan stanza and run `sudo netplan apply`. The post-mortem recommendation: add a smoke test — ping the backend IP from a monitoring host — that runs after every reboot.

## 7. Technical demonstration

All commands run on `ubu1`. Commands that change network state require `sudo`.

### 7.1 Inspect the current state

```bash
# ubu1: list interfaces, addresses, routes, sockets, DNS
ip -br link
ip -br addr
ip route show
ss -tulnp
resolvectl status
```

### 7.2 Set a temporary static address

Replace `enp0s8` with the name of your second NIC from `ip -br link`. Use a free address on the host-only subnet your hypervisor uses (for example `192.168.56.10/24` for VirtualBox's default):

```bash
# Temporary — lost on reboot
sudo ip addr add 192.168.56.10/24 dev enp0s8
sudo ip link set enp0s8 up
ip -br addr show dev enp0s8
```

To add a default route via the host-only gateway:

```bash
sudo ip route add default via 192.168.56.1
ip route show
```

To remove them:

```bash
sudo ip route del default via 192.168.56.1
sudo ip addr del 192.168.56.10/24 dev enp0s8
```

### 7.3 Make the address persistent with netplan

```bash
sudo nano /etc/netplan/60-lab.yaml
```

Paste (adjust the interface name and addresses for your VM):

```yaml
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses: [192.168.56.10/24]
      routes:
        - to: default
          via: 192.168.56.1
      nameservers:
        addresses: [1.1.1.1, 8.8.8.8]
```

Validate, apply and test:

```bash
sudo netplan generate        # validate; exits non-zero on YAML errors
sudo netplan apply           # apply immediately
ip -br addr show dev enp0s8  # verify
sudo reboot                  # optional: confirm persistence after reboot
```

If `netplan apply` returns an error, run `sudo netplan generate --debug` to see the offending line.

### 7.4 Build the namespace pair

This sequence is what `netlab pair` runs internally.

```bash
# Create namespaces
sudo ip netns add h1
sudo ip netns add h2

# Create the veth pair in the host namespace
sudo ip link add veth-h1 type veth peer name veth-h2

# Move each end into its namespace
sudo ip link set veth-h1 netns h1
sudo ip link set veth-h2 netns h2

# Configure h1
sudo ip netns exec h1 ip addr add 10.100.1.1/30 dev veth-h1
sudo ip netns exec h1 ip link set veth-h1 up
sudo ip netns exec h1 ip link set lo up

# Configure h2
sudo ip netns exec h2 ip addr add 10.100.1.2/30 dev veth-h2
sudo ip netns exec h2 ip link set veth-h2 up
sudo ip netns exec h2 ip link set lo up

# Test
sudo ip netns exec h1 ping -c3 10.100.1.2
```

Expected: three replies, 0% packet loss, sub-millisecond RTT.

Clean up:

```bash
sudo ip netns del h1
sudo ip netns del h2
# Deleting a namespace removes any interfaces inside it,
# including the veth ends, so the pair disappears automatically.
```

## 8. Hands-on lab

**C04-LAB02 â€” Configure interfaces and build a namespace network**

The lab is at `labs/LAB02_Configure_Interfaces_And_Build_A_Namespace_Network/`. Take a VM snapshot before starting.

```bash
# ubu1: from the lab folder
./setup.sh    # prepares work environment
# ... complete the lab steps ...
./check.sh    # grades your work
```

The lab has three phases:

1. **Temporary static address.** Add an address to your second NIC with `ip addr add`, verify with `ping`, then remove it cleanly.
2. **Persistent address.** Write a netplan stanza, apply it, reboot, and confirm the address survives.
3. **Namespace pair.** Build h1 to h2 by hand (following section 7.4), then run `netlab pair` and compare the two sets of commands and their output with `ip netns list` and `ip -br addr`.

## 9. Common mistakes and troubleshooting

**Interface left down.** You added an address but forgot `ip link set dev up`. The ping fails immediately. Check: `ip -br link` â€” look for `DOWN` or `NO-CARRIER` on the interface. Fix: `sudo ip link set veth-h1 up` (run with `ip netns exec h1` if the interface is inside a namespace).

**Wrong prefix length.** Adding a /32 host mask instead of /30 means the kernel adds no connected route and the peer address is unreachable. `ip route show` inside the namespace shows only a host route. Fix: delete the address with `ip addr del` then re-add with the correct mask.

**Applied to the wrong namespace.** Running `ip addr add` without `ip netns exec h1` modifies the host namespace, not h1. Always confirm the right namespace: `ip netns list` and `ip netns exec h1 ip -br addr`.

**netplan YAML indentation.** A two-space error breaks the file silently until apply time. `sudo netplan generate` will print the error and exit non-zero. Always run `generate` before `apply`.

**Two copies of the same address.** If you first add an address with `ip addr add` and then `netplan apply` tries to add the same address, you get a duplicate in `ip addr`. Remove the manually-added one with `ip addr del`.

**Address gone after reboot.** You configured with `ip addr add` but forgot the netplan file. Write the stanza, `sudo netplan apply`, and document it.

## 10. Best practices

1. **Never leave production network config as temporary-only.** A change made with `ip addr` or `ip route` without a matching permanent configuration file will vanish on the next reboot or crash. Write the netplan file at the same time you run the command.

2. **Validate before applying.** `sudo netplan generate` catches YAML syntax errors before any change reaches the kernel. On non-critical systems `sudo netplan try` applies with a 60-second automatic rollback.

3. **Keep netplan files small and named by purpose.** One file per concern: `60-lab.yaml` for the lab NIC, cloud-init's `50-cloud-init.yaml` left untouched. The numeric prefix controls load order; `60-` overrides `50-` for the same interface.

4. **Name veth ends consistently.** In scripts and netlab scenarios, name both ends so the namespace is clear: `veth-h1` for the end in h1, `veth-h1-host` if one end stays in the host namespace. `veth0`/`veth1` without labels become unreadable when you have six pairs.

5. **Snapshot before every lab.** A namespace lab can inadvertently remove a real route or interface. A 30-second snapshot before starting is always worth it.

6. **Use iproute2, not net-tools.** `ifconfig`, `netstat` and `route` are absent from minimal server images, do not understand namespaces and are no longer maintained. Use `ip addr`, `ss` and `ip route`.

## 11. Knowledge check

1. You run `sudo ip addr add 10.0.0.5/24 dev eth1` on a production server. The server reboots the next day. What is the state of `eth1`?
   - a) eth1 has address 10.0.0.5/24; the kernel persists it to disk
   - *b) eth1 has no address; `ip addr add` is temporary
   - c) eth1 has address 10.0.0.5/24 only if `systemd-networkd` is enabled
   - d) The command errors; only netplan can assign static addresses

2. Which command is the iproute2 replacement for `ifconfig eth0 up`?
   - a) `ip addr set eth0 up`
   - b) `ip address enable eth0`
   - *c) `ip link set eth0 up`
   - d) `ip link enable eth0`

3. `ip -br link` shows `enp0s8 NO-CARRIER DOWN`. What does this mean?
   - a) The interface has an IP address but no default route
   - b) The kernel has disabled the interface and no cable is attached
   - *c) The interface is administratively up but the link layer has no carrier (no cable or virtual peer)
   - d) The interface is missing its MAC address

4. After `ip link add veth-h1 type veth peer name veth-h2`, where do both ends of the veth pair live?
   - a) `veth-h1` is in h1 and `veth-h2` is in h2 immediately
   - b) Both ends are in a temporary holding namespace
   - *c) Both ends are in the current (host) namespace until moved with `ip link set â€¦ netns`
   - d) One end is in the kernel VRF and must be assigned manually

5. What is isolated inside a Linux network namespace?
   - a) CPU and memory, but not network
   - b) Files and processes, but not the routing table
   - *c) Interfaces, addresses, routing tables, firewall rules and sockets
   - d) Only the routing table; interfaces are shared

6. You run `sudo netplan apply` and get "Invalid YAML: mapping values are not allowed here". What is the most likely cause?
   - a) The network adapter name does not exist on the system
   - b) `systemd-networkd` is not running
   - *c) The YAML file has an indentation or colon placement error
   - d) The IP address is already assigned to another interface

7. Which `ss` flags show listening TCP and UDP sockets with the process name?
   - a) `ss -a`
   - b) `ss -s`
   - *c) `ss -tulnp`
   - d) `ss -e`

8. The veth pair in this lesson uses a /30 subnet (10.100.1.0/30). How many usable host addresses does a /30 subnet provide?
   - a) 30
   - b) 4
   - *c) 2
   - d) 6

## 12. Practical assignment

After completing C04-LAB02, extend the namespace pair with a small service:

1. Install `netcat` on `ubu1` (`sudo apt-get install -y netcat-openbsd`) and start a TCP listener inside namespace h1 on port 8080: `sudo ip netns exec h1 nc -lk 8080`.
2. From h2, connect and send a message: `sudo ip netns exec h2 bash -c 'echo "hello from h2" | nc 10.100.1.1 8080'`.
3. Confirm the message appears in h1's terminal.
4. Use `ss -tulnp` inside h1 (`sudo ip netns exec h1 ss -tulnp`) to show the listening socket.
5. Use `sudo ip netns exec h1 tcpdump -n -c5 -i veth-h1` while repeating step 2 to capture the TCP exchange.
6. Write a netplan file that sets `10.100.2.1/24` on `enp0s8` persistently. Run `sudo netplan generate` to validate it, then `sudo netplan apply`. Confirm with `ip -br addr show dev enp0s8`.

Hints are in `exercises/L02_hints.md` and the reference solution is in `exercises/L02_solution.md`.

## 13. Lesson summary

- **`ip link`, `ip addr` and `ip route`** are the main tools for inspecting and changing network state on Linux. Changes made with these commands are **temporary** and are lost on reboot.
- **Netplan** (`/etc/netplan/*.yaml`) holds **persistent** configuration. `sudo netplan generate` validates; `sudo netplan apply` applies. The numeric file-name prefix controls load order.
- **Network namespaces** give each process group its own independent network stack. They are the foundation of Docker containers, Kubernetes pods and every virtual topology in this course.
- **veth pairs** are the virtual cables that connect namespaces. Each pair has two ends; each end can be moved into a different namespace with `ip link set â€¦ netns`.
- **iproute2** (`ip`, `ss`) replaces the deprecated net-tools (`ifconfig`, `netstat`, `route`). Use iproute2 on all new and minimal systems.

## 14. Further learning

- **`man ip-netns`, `man ip-link`, `man ip-address`, `man ip-route`** â€” the iproute2 manual pages; each covers one object completely.
- **`man netplan`** and the netplan documentation at [netplan.io](https://netplan.io) â€” YAML schema reference and examples.
- **Linux Network Namespaces** â€” the kernel documentation covers the full namespace API: `ip_namespaces(7)` on your system or `Documentation/networking/namespaces.rst` in the kernel source.
- **Docker networking** â€” Docker's bridge-network documentation explains the veth-and-bridge model that this lesson's namespace pair simplifies.
- **C04-L03** â€” the next lesson uses `netlab lan` to extend the pair into a three-host switched segment, adding a bridge.
- **iproute2 power features** â€” `ip -c addr` (colour output), `ip -j -p route` (JSON), `ip monitor` (watch for changes in real time), `ip vrf` (VRF-based routing).
