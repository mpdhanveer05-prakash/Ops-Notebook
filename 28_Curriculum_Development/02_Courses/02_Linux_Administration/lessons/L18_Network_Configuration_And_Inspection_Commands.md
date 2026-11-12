---
id: C02-L18
course: C02
module: C02-M6
title: Network configuration and inspection commands
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L11, C01-L10]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 LTS (ubu1): iproute2 6.1, netplan 1.0, systemd-networkd and systemd-resolved 255", "Rocky Linux 9 (rocky1): NetworkManager and nmcli", "ss, ping, tracepath, getent, curl 8.5", "dig (bind9-dnsutils on Ubuntu, bind-utils on Rocky)", "hostnamectl"]
diagrams: [C02-D12]
labs: [C02-LAB18]
browser: {runtime: linux-net, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Network configuration and inspection commands

## 1. Lesson introduction

In C02-LAB02 you gave ubu1 and rocky1 a second network card on a host-only network, and the hypervisor's DHCP server handed them addresses. That works until it does not: one morning rocky1 gets a different address after a reboot, the hosts file you wrote last week points at the wrong machine, and every script that says `ssh 192.168.56.104` fails. Servers need **stable, documented addresses and names**, and an administrator needs to be able to look at any Linux machine and answer in seconds: which interfaces does it have, which addresses, which routes, which DNS servers, what is it listening on, and can it reach the thing it needs?

This lesson is the Linux side of networking. You will inspect interfaces, addresses, routes, neighbours and sockets with the modern `ip` and `ss` commands (and recognise the legacy `ifconfig` and `netstat` in old documentation), configure a persistent static address **safely** with netplan on Ubuntu and `nmcli` on Rocky Linux, set up names with `hostnamectl`, `/etc/hosts` and systemd-resolved, and test reachability with `ping`, `tracepath`, `dig`, `getent` and `curl`. What the protocols do on the wire (IP, ARP, DNS, TCP) is taught in C04; this lesson links there instead of repeating it.

Every later course assumes this skill: containers (C12) and Kubernetes (C15) add virtual interfaces and routes; cloud VMs (C17-C19) are configured by netplan or NetworkManager under the hood; and "the server cannot be reached" (C02-L20) starts with exactly these commands.

## 2. Prerequisites

- IP addresses, ports, clients and servers in outline (C01-L10); how a request travels (C01-L12).
- Services, drop-ins and `ss -ltn` in outline (C02-L11, C01-L12).
- Editing root-owned files safely and reading YAML (C02-L03; the YAML primer is in C06).
- ubu1 and rocky1 from C02-LAB02, both running, with NAT and host-only adapters; console access to each (the VM window).

**Self-check:**

1. What is the difference between `127.0.0.1` and a VM's host-only address for a listening service?
2. What does a default route do?
3. Why must two machines on the same network not share an IP address?

## 3. Learning objectives

After this lesson you will be able to:

1. **Inspect** interfaces, addresses, routes, neighbours and listening sockets with `ip` and `ss`, and translate legacy `ifconfig`/`netstat`/`route` commands to them.
2. **Configure** a persistent static address with netplan on Ubuntu (using `netplan try`) and with `nmcli` on Rocky Linux, without locking yourself out.
3. **Configure** the hostname and name resolution with `hostnamectl`, `/etc/hosts`, systemd-resolved and `resolvectl`, and explain the `/etc/resolv.conf` stub.
4. **Test** reachability and services with `ping`, `tracepath`, `dig`, `getent hosts` and `curl -v`, and interpret what each result proves.

## 4. Conceptual explanation

### 4.1 Refresher: the pieces of a host's network configuration

*Refresher (C04-L02 owns the details):* a **network interface** (link) is a device that sends and receives frames: a physical or virtual NIC (`enp0s3`), the loopback `lo`, or a virtual device (bridges, veth pairs, VPN tunnels). An interface carries zero or more **IP addresses** with a prefix length (`192.168.56.11/24`: the first 24 bits are the network). The **routing table** decides where packets for each destination go: directly out of an interface for a connected network, or via a **gateway**; the **default route** catches everything else. The **neighbour table** (ARP for IPv4) maps IP addresses on the local network to hardware addresses. **Name resolution** turns names into addresses, from `/etc/hosts` or DNS. A program that offers a service opens a **listening socket** on an address and port.

Interface names such as `enp0s3` are **predictable names** derived from the hardware position (`en` Ethernet, `p0` PCI bus 0, `s3` slot 3). Hyper-V guests often show `eth0`, cloud VMs `ens5` or `eth0`; read yours with `ip link`, never assume.

### 4.2 Inspecting: `ip` and `ss`

The `iproute2` package provides `ip` and `ss`, the standard tools on every current distribution.

| Question | Command | What to look at |
|---|---|---|
| Which interfaces exist, up or down? | `ip link` (`ip -brief link`) | `state UP`/`DOWN`, `mtu`, MAC address |
| Which addresses? | `ip addr` (`ip -brief addr`, `ip -4 addr show dev enp0s8`) | `inet` lines, prefix length, `dynamic` (came from DHCP) with `valid_lft` |
| Where do packets go? | `ip route` | `default via GATEWAY dev IFACE`; connected networks `proto kernel scope link` |
| Which route for one destination? | `ip route get 192.168.56.12` | The interface and source address actually used |
| Which neighbours? | `ip neigh` | `REACHABLE`, `STALE`, `FAILED` (no reply to ARP) |
| What is listening? | `ss -tulpn` | `-t` TCP, `-u` UDP, `-l` listening, `-p` process (needs `sudo`), `-n` numeric |
| Summary of sockets | `ss -s` | Totals by state: many `TIME-WAIT` or `ESTAB` can matter |

The `-brief` (`-br`) form gives one line per interface; `-c` adds colour; `-j` prints JSON for scripts. Every `ip` subcommand can be abbreviated (`ip a`, `ip r`, `ip n`), which you will see in documentation.

**Reading the listener address** is a habit worth forming: `0.0.0.0:3000` (or `*:3000`) accepts connections on every IPv4 address; `127.0.0.1:3000` only from the same machine; `192.168.56.11:3000` only on that address. "It works with curl on the server but not from the other VM" is very often a `127.0.0.1` listener.

> **What changed: net-tools.** Older tutorials use `ifconfig`, `route`, `arp` and `netstat` from the `net-tools` package. It has been unmaintained for years, does not show everything modern Linux supports (several addresses per interface, policy routing), and is not installed by default on Ubuntu Server 24.04 or Rocky Linux 9. Translate when you meet them:
>
> | Legacy | Current |
> |---|---|
> | `ifconfig` | `ip addr` / `ip link` |
> | `ifconfig eth0 up` | `ip link set eth0 up` |
> | `route -n` | `ip route` |
> | `arp -n` | `ip neigh` |
> | `netstat -tulpn` | `ss -tulpn` |
> | `netstat -s` | `ss -s` (and `nstat`) |

### 4.3 Runtime changes versus persistent configuration

`ip` changes the kernel's live state immediately: `sudo ip addr add 192.168.56.50/24 dev enp0s8` adds an address now. But nothing writes it to a file: it is gone after a reboot, and the network manager may even remove it when it next reconfigures the interface. `ip` is for **inspection and quick experiments**. For **persistent** configuration you edit the network manager's configuration, and it applies the state at every boot:

| Distribution | Network configuration | Tool | Files |
|---|---|---|---|
| Ubuntu Server 24.04 | **netplan** (a YAML front end) rendering to **systemd-networkd** | `netplan get`, `netplan try`, `netplan apply`, `networkctl` | `/etc/netplan/*.yaml` |
| Ubuntu Desktop 24.04 | netplan rendering to NetworkManager | as above, plus `nmcli` | `/etc/netplan/*.yaml` |
| Rocky Linux 9 / RHEL 9 | **NetworkManager** | `nmcli`, `nmtui` | `/etc/NetworkManager/system-connections/*.nmconnection` (keyfiles) |

> **What changed on RHEL-family systems:** before RHEL 9, connections were usually stored as `ifcfg-*` files in `/etc/sysconfig/network-scripts/`, and many tutorials still edit those. RHEL 9 and Rocky 9 store new connections as NetworkManager **keyfiles**; `ifcfg` files are deprecated (still read for compatibility). Use `nmcli` and let it write the file.

### 4.4 netplan on Ubuntu

netplan reads every YAML file in `/lib/netplan`, `/etc/netplan` and `/run/netplan` in lexical order of file name, merges them, and generates configuration for its **renderer** (systemd-networkd on Ubuntu Server). When several files configure the same interface, a later file overrides single values (such as `dhcp4`) and **adds** to lists (such as `addresses` or `routes`). The Ubuntu Server installer writes `/etc/netplan/50-cloud-init.yaml`; adding your own `60-...yaml` keeps your change separate.

A static host-only address with no gateway (the default route stays on the NAT interface):

```yaml
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses:
        - 192.168.56.11/24
```

A full static configuration for a server's main interface would also need a default route and DNS servers:

```yaml
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses: [192.168.1.53, 192.168.1.54]
```

Rules that save you from trouble:

- YAML indentation is **spaces only**, consistent, and meaningful.
- Files must be readable only by root (`chmod 600`); netplan 1.0 warns `Permissions for ... are too open` otherwise, because files can contain Wi-Fi or VPN secrets.
- `gateway4:` is **deprecated**; use `routes: - to: default via: ...` as above. You will still meet `gateway4` in older examples and it prints a warning.
- Only one default route per address family; adding a gateway on the host-only interface would compete with the NAT one and can cut off internet access.

The safe way to apply:

| Command | What it does |
|---|---|
| `sudo netplan get` | Prints the merged configuration: check what netplan will use |
| `sudo netplan generate` | Generates backend files without applying: catches syntax errors |
| `sudo netplan try` | Applies the configuration and **rolls it back automatically after 120 seconds** unless you press Enter to confirm. If the change cut you off, wait and you are back |
| `sudo netplan apply` | Applies without a safety net |
| `networkctl status enp0s8` | systemd-networkd's view of the interface |

On cloud images and some installs, **cloud-init** may (re)write the network configuration at boot. The Ubuntu Server installer usually disables that by placing a file in `/etc/cloud/cloud.cfg.d/` containing `network: {config: disabled}`; if your changes keep disappearing after a reboot, check for it (`grep -r 'config: disabled' /etc/cloud/cloud.cfg.d/`) and add one if needed.

### 4.5 NetworkManager and nmcli on Rocky Linux

NetworkManager manages **connections** (named profiles) that apply to **devices**. `nmcli` is its command-line client:

| Command | Purpose |
|---|---|
| `nmcli device status` | Devices and the connection active on each |
| `nmcli connection show` | All connection profiles; `nmcli connection show NAME` shows every property |
| `sudo nmcli connection modify NAME ipv4.method manual ipv4.addresses 192.168.56.12/24` | Make a profile static |
| `sudo nmcli connection modify NAME ipv4.gateway '' ipv4.never-default yes` | No gateway, and never use this connection for the default route |
| `sudo nmcli connection modify NAME ipv4.dns '192.168.1.53'` | DNS servers (main interface only) |
| `sudo nmcli connection add type ethernet con-name hostonly ifname enp0s8 ipv4.method manual ipv4.addresses 192.168.56.12/24` | Create a new profile instead |
| `sudo nmcli connection up NAME` | Apply now (modify only changes the stored profile) |

`nmcli` has no automatic rollback like `netplan try`. Change only the interface you are **not** connected through, or work from the VM console, and keep the old values written down. `nmtui` is a text-menu alternative for the console.

### 4.6 Hostname, /etc/hosts and resolution

`hostnamectl` shows and sets the hostname (`sudo hostnamectl set-hostname ubu1`), stored in `/etc/hostname`. When a program looks up a name, the C library follows `/etc/nsswitch.conf`; its `hosts:` line normally starts with `files`, so **`/etc/hosts` is consulted before DNS**. Adding `192.168.56.11 ubu1` there is the simplest way to name lab machines (larger environments use DNS, C04-L12).

DNS settings live in different places on the two distributions:

- **Ubuntu 24.04** runs **systemd-resolved**. `/etc/resolv.conf` is a symlink to `/run/systemd/resolve/stub-resolv.conf`, which lists only `nameserver 127.0.0.53`: a local **stub resolver** that forwards queries to the real DNS servers learnt from DHCP or netplan, and caches answers. `resolvectl status` shows the real servers per interface; `resolvectl query NAME` resolves through it; `resolvectl flush-caches` empties the cache. Do not edit `/etc/resolv.conf` by hand; configure DNS in netplan.
- **Rocky Linux 9**: NetworkManager writes `/etc/resolv.conf` directly with the servers it received (the file starts `# Generated by NetworkManager`). Change DNS with `nmcli` (`ipv4.dns`), not by editing the file.

### 4.7 Testing tools and what each proves

| Tool | Question it answers | Notes |
|---|---|---|
| `ping HOST` | Is the host reachable at the IP level (ICMP echo), and how long is the round trip? | A failure does not prove the host is down: firewalls often drop ICMP. `-c 3` stops after 3 |
| `tracepath HOST` / `traceroute HOST` | Which routers are on the path, and where does it stop? Also discovers the path MTU | `tracepath` needs no root; packages `iputils-tracepath` (Ubuntu), `iputils` (Rocky); `traceroute` is a separate package |
| `getent hosts NAME` | What does **this system** resolve NAME to, using nsswitch (hosts file, then DNS)? | What your programs will see |
| `dig NAME` / `dig @SERVER NAME` | What does **DNS** answer (bypassing `/etc/hosts`)? | `+short` for just the answer; packages `bind9-dnsutils` / `bind-utils` |
| `resolvectl query NAME` | What does systemd-resolved answer, and from which interface/server? | Ubuntu |
| `curl -v http://HOST:PORT/path` | Does the **service** answer? `-v` shows name resolution, connection, request and response headers | The final test: it exercises every layer |
| `ss -tn state established` | Which connections are open now? | Useful on the server side |

The difference between `getent` and `dig` explains many "DNS works but the app fails" puzzles: an `/etc/hosts` entry can override DNS for programs while `dig` never sees it.

**MTU in outline:** the MTU is the largest packet an interface sends (usually 1500 bytes on Ethernet; `ip link` shows it). Tunnels and some cloud networks have smaller MTUs; a mismatch typically lets small requests work while large transfers hang. `tracepath` reports the path MTU; C04 covers fragmentation and MTU problems.

**Protocol behaviour and packet analysis** (what ARP, DNS and TCP handshakes look like on the wire, `tcpdump`, Wireshark) are C04 topics: C04-L22 teaches packet capture and C04-L23 a full network-diagnosis method.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Interface (link) | A network device: physical, virtual or loopback | An IP address (an interface may have several) |
| Default route | Where packets for any non-local destination are sent | Any route |
| Listening socket | An address and port a program accepts connections on | An open connection |
| iproute2 | The `ip` and `ss` tools; current standard | net-tools (`ifconfig`, `netstat`), legacy |
| netplan | Ubuntu's YAML network configuration, rendered to networkd or NetworkManager | A daemon (it generates configuration and exits) |
| `netplan try` | Apply with automatic rollback unless confirmed | `netplan apply` |
| NetworkManager connection | A named profile applied to a device | The device itself |
| Keyfile | NetworkManager's `.nmconnection` profile format (RHEL 9 default) | `ifcfg` files (deprecated) |
| Stub resolver | systemd-resolved's local DNS forwarder on 127.0.0.53 | The real DNS server |
| `getent hosts` | Resolution as programs see it (nsswitch: files, then DNS) | `dig` (DNS only) |

## 5. Architecture and working principles

```mermaid
%% C02-D12 Where Linux network configuration lives (netplan, NetworkManager, resolved)
flowchart LR
    subgraph UBU["Ubuntu Server 24.04 (ubu1)"]
        NP["/etc/netplan/*.yaml<br/>edited by you; netplan try / apply"]
        ND["systemd-networkd<br/>(renderer)"]
        RS["systemd-resolved<br/>stub 127.0.0.53<br/>resolvectl status"]
        NP -- "netplan generate" --> ND
    end
    subgraph ROCKY["Rocky Linux 9 (rocky1)"]
        NMC["nmcli connection add / modify / up"]
        KF["/etc/NetworkManager/system-connections/<br/>*.nmconnection keyfiles"]
        NM["NetworkManager"]
        NMC --> KF --> NM
    end
    K["Linux kernel: links, addresses, routes, neighbours<br/>read live with: ip link / ip addr / ip route / ip neigh / ss"]
    ND --> K
    NM --> K
    RC["/etc/resolv.conf"]
    H["/etc/hosts<br/>(checked first, via nsswitch.conf)"]
    RS -. "symlink to stub-resolv.conf" .-> RC
    NM -. "writes nameservers" .-> RC
    APP["Programs: getent, curl, ping"] --> H
    APP --> RC
```

*Figure C02-D12: where network configuration is written and read on the two lab distributions.*

1. On Ubuntu you edit YAML in `/etc/netplan`; `netplan try`/`apply` generates systemd-networkd files and applies them.
2. On Rocky, `nmcli` writes keyfiles in `/etc/NetworkManager/system-connections` and NetworkManager applies them.
3. Either way the result is kernel state (links, addresses, routes), which `ip` and `ss` read live, whatever tool configured it.
4. For names, programs consult `/etc/hosts` first (nsswitch), then the DNS servers in `/etc/resolv.conf`: on Ubuntu the systemd-resolved stub at 127.0.0.53, on Rocky the servers NetworkManager wrote there.

*Alt text: On Ubuntu Server, YAML files in /etc/netplan are rendered by netplan into systemd-networkd configuration, which configures the kernel's interfaces, addresses and routes, while systemd-resolved answers name lookups through the stub address 127.0.0.53 listed in /etc/resolv.conf. On Rocky Linux, NetworkManager reads keyfiles in /etc/NetworkManager/system-connections, managed with nmcli, configures the kernel and writes /etc/resolv.conf directly. On both, ip and ss read the kernel's live state and /etc/hosts is consulted before DNS.*

**Working principles:**

- **The kernel holds the truth now; the network manager's files hold the truth after reboot.** Inspect with `ip`; change persistently through netplan or nmcli; a mismatch between the two means someone used `ip` for a "permanent" change.
- **Change safely:** a rollback (`netplan try`), a console session, or a second path to the machine.
- **One default route; DNS on the interface that has it.** A secondary network (host-only, storage, backup) usually needs only an address.
- **Test from the client's side, by name,** with the real protocol (`curl`), after testing lower layers (`ping` by address, `getent`).

## 6. Real-world engineering examples

**The VM that moved after a reboot.** A small team runs build agents on VMs with DHCP addresses and connects to them by IP in scripts. After a host maintenance, two VMs swap addresses; the deploy job logs into the wrong machine and installs a test build on a production-like server. Static addresses (or DHCP reservations) plus names in DNS or `/etc/hosts`, and scripts that use names, would have avoided it. The lab gives ubu1 and rocky1 exactly that.

**The remote static-IP change.** An engineer changes a cloud VM's netplan file over SSH, mistypes the prefix length, runs `netplan apply`, and the session freezes. The VM is unreachable until someone opens the provider's serial console. With `netplan try`, the configuration would have rolled back after two minutes on its own. The team's runbook now says "`netplan try` over SSH, always, and keep the console link at hand".

**The service only reachable locally.** A developer reports that the orders API "works on the server" but the web tier gets "connection refused". `sudo ss -ltnp` shows `127.0.0.1:3000`: the service's default bind address. Changing the bind address to the server's internal address (not `0.0.0.0`, which would also expose it on the public interface) fixes it, and a host firewall rule limits who may connect (C02-L21).

## 7. Technical demonstration

The demonstration uses ubu1 (Ubuntu Server 24.04) and rocky1 (Rocky Linux 9) on VirtualBox's host-only network `192.168.56.0/24`; ubu1 becomes `192.168.56.11`, rocky1 `192.168.56.12`. Work on each VM's **console**. Your interface names and DHCP-assigned addresses may differ; take them from `ip -brief address`.

> **About the outputs:** the layouts follow iproute2 6.1, netplan 1.0, systemd 255 and NetworkManager on Rocky 9; they have not been captured from the course VMs by the authors. The YAML and the `ip`/hosts steps were exercised in the lab's network-namespace simulation design; addresses, MACs and times will differ.

### 7.1 Inspect ubu1

```bash
# Ubuntu 24.04 (ubu1)
ip -brief link
ip -brief address
ip route
ip neigh
```

```text
lo               UNKNOWN        00:00:00:00:00:00 <LOOPBACK,UP,LOWER_UP>
enp0s3           UP             08:00:27:3a:5c:11 <BROADCAST,MULTICAST,UP,LOWER_UP>
enp0s8           UP             08:00:27:9e:01:42 <BROADCAST,MULTICAST,UP,LOWER_UP>
lo               UNKNOWN        127.0.0.1/8 ::1/128
enp0s3           UP             10.0.2.15/24 metric 100 fd00::a00:27ff:fe3a:5c11/64 fe80::a00:27ff:fe3a:5c11/64
enp0s8           UP             192.168.56.104/24 metric 100 fe80::a00:27ff:fe9e:142/64
default via 10.0.2.2 dev enp0s3 proto dhcp src 10.0.2.15 metric 100
10.0.2.0/24 dev enp0s3 proto kernel scope link src 10.0.2.15 metric 100
192.168.56.0/24 dev enp0s8 proto kernel scope link src 192.168.56.104 metric 100
10.0.2.2 dev enp0s3 lladdr 52:54:00:12:35:02 REACHABLE
```

- `enp0s3` is the NAT interface (VirtualBox NAT gives `10.0.2.15` with gateway `10.0.2.2`) and carries the **default route**.
- `enp0s8` is host-only with a DHCP address, `.104`, which can change: that is what we fix.
- The `192.168.56.0/24 ... scope link` route exists because the interface has an address in that network: such **connected routes** are created automatically.

For detail and the DHCP lease lifetime:

```bash
ip -4 addr show dev enp0s8
```

```text
3: enp0s8: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP group default qlen 1000
    inet 192.168.56.104/24 metric 100 brd 192.168.56.255 scope global dynamic enp0s8
       valid_lft 538sec preferred_lft 538sec
```

`dynamic` and a finite `valid_lft` mean the address came from DHCP. After the change, these disappear.

### 7.2 Listening sockets

```bash
sudo ss -tulpn
ss -s
```

```text
Netid State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
udp   UNCONN 0      0         127.0.0.54:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=16))
udp   UNCONN 0      0      127.0.0.53%lo:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=14))
udp   UNCONN 0      0     10.0.2.15%enp0s3:68       0.0.0.0:*     users:(("systemd-network",pid=590,fd=22))
tcp   LISTEN 0      4096   127.0.0.53%lo:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=15))
tcp   LISTEN 0      5          127.0.0.1:3000       0.0.0.0:*     users:(("python3",pid=2471,fd=3))
tcp   LISTEN 0      4096         0.0.0.0:22         0.0.0.0:*     users:(("sshd",pid=905,fd=3),("systemd",pid=1,fd=79))
tcp   LISTEN 0      4096            [::]:22            [::]:*     users:(("sshd",pid=905,fd=4),("systemd",pid=1,fd=80))
Total: 162
TCP:   4 (estab 1, closed 0, orphaned 0, timewait 0)
```

- systemd-resolved listens on `127.0.0.53` (the stub) and `127.0.0.54`; the DHCP client of systemd-networkd on UDP port 68.
- `brewbase-orders` (python3) listens on `127.0.0.1:3000`: reachable only from ubu1 itself.
- Port 22 is held by **systemd** (PID 1) as well as by sshd: on Ubuntu 24.04 SSH is **socket-activated** (`ssh.socket`), which C02-L19 explains.

### 7.3 ubu1: a static host-only address with netplan try

```bash
# Ubuntu 24.04 (ubu1), on the console
ls -l /etc/netplan/
sudo cat /etc/netplan/50-cloud-init.yaml
```

```text
-rw------- 1 root root 156 Nov  2 09:14 50-cloud-init.yaml
network:
  version: 2
  ethernets:
    enp0s3:
      dhcp4: true
    enp0s8:
      dhcp4: true
```

Write a separate file for the host-only interface (the lab folder has it as `files/60-hostonly.yaml`), check the merged result, then try it:

```bash
sudo install -m 600 ~/c02-labs/LAB18_Give_The_Lab_A_Stable_Network/files/60-hostonly.yaml /etc/netplan/60-hostonly.yaml
sudo netplan get ethernets.enp0s8
sudo netplan try
```

```text
addresses:
- "192.168.56.11/24"
dhcp4: false
Do you want to keep these settings?

Press ENTER before the timeout to accept the new configuration

Changes will revert in 119 seconds
Configuration accepted.
```

- `install -m 600` copies and sets the mode in one step.
- `netplan get` shows that the later file switched `dhcp4` off for enp0s8; the `addresses` list came only from our file.
- `netplan try` applied it and waited. Pressing Enter accepted it; doing nothing would have reverted it after 120 seconds.

```bash
ip -4 addr show dev enp0s8
networkctl status enp0s8 | head -n 8
grep -rs 'config: disabled' /etc/cloud/cloud.cfg.d/ || echo "cloud-init may manage networking: see section 4.4"
```

```text
3: enp0s8: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP group default qlen 1000
    inet 192.168.56.11/24 brd 192.168.56.255 scope global enp0s8
       valid_lft forever preferred_lft forever
```

No `dynamic`, `valid_lft forever`: static.

### 7.4 rocky1: a static host-only address with nmcli

```bash
# Rocky Linux 9 (rocky1), on the console
nmcli device status
nmcli -g ipv4.method,ipv4.addresses connection show enp0s8
sudo nmcli connection modify enp0s8 ipv4.method manual ipv4.addresses 192.168.56.12/24 \
     ipv4.gateway '' ipv4.never-default yes connection.autoconnect yes
sudo nmcli connection up enp0s8
ip -brief address show enp0s8
sudo cat /etc/NetworkManager/system-connections/enp0s8.nmconnection
```

```text
DEVICE  TYPE      STATE                   CONNECTION
enp0s3  ethernet  connected               enp0s3
enp0s8  ethernet  connected               enp0s8
lo      loopback  connected (externally)  lo
auto:
Connection successfully activated (D-Bus active path: /org/freedesktop/NetworkManager/ActiveConnection/4)
enp0s8           UP             192.168.56.12/24
[connection]
id=enp0s8
...
[ipv4]
address1=192.168.56.12/24
method=manual
never-default=true
```

- `-g` ("get") prints only the named properties, here `auto` (DHCP) before the change.
- `modify` changed the stored profile; `up` applied it. NetworkManager wrote the keyfile itself.
- If your host-only connection is called `Wired connection 1`, use that name (section 4.5).

### 7.5 Names: hostnames and /etc/hosts

```bash
# on each VM (ubu1 shown)
hostnamectl
sudo hostnamectl set-hostname ubu1
printf '192.168.56.11 ubu1\n192.168.56.12 rocky1\n' | sudo tee -a /etc/hosts
getent hosts rocky1
```

```text
 Static hostname: ubu1
...
192.168.56.12   rocky1
```

On Ubuntu, `/etc/hosts` also maps the machine's own name to `127.0.1.1`; leave that line, and add the host-only names below it.

### 7.6 Resolution and reachability tests

```bash
# Ubuntu 24.04 (ubu1)
ls -l /etc/resolv.conf; grep nameserver /etc/resolv.conf
resolvectl status | sed -n '1,12p'
getent hosts rocky1; dig +short rocky1; dig +short ubuntu.com
ping -c 3 rocky1
tracepath -n rocky1
```

```text
lrwxrwxrwx 1 root root 39 Nov  2 09:14 /etc/resolv.conf -> ../run/systemd/resolve/stub-resolv.conf
nameserver 127.0.0.53
Global
         Protocols: -LLMNR -mDNS -DNSOverTLS DNSSEC=no/unsupported
  resolv.conf mode: stub
Link 2 (enp0s3)
    Current Scopes: DNS
Current DNS Server: 10.0.2.3
       DNS Servers: 10.0.2.3
Link 3 (enp0s8)
    Current Scopes: none
192.168.56.12   rocky1
185.125.190.20
...
64 bytes from rocky1 (192.168.56.12): icmp_seq=1 ttl=64 time=0.61 ms
...
3 packets transmitted, 3 received, 0% packet loss, time 2003ms
 1:  192.168.56.12                                         0.712ms reached
     Resolve: pmtu 1500 hops 1 back 1
```

- The stub listens on 127.0.0.53; the real DNS server (VirtualBox NAT's `10.0.2.3`) is known only to resolved, on enp0s3. enp0s8 has no DNS: correct for a host-only network.
- `getent` finds `rocky1` (from `/etc/hosts`); `dig +short rocky1` prints **nothing**, because DNS does not know the lab names. Both are right; programs use `getent`'s path.
- `tracepath` reaches rocky1 in one hop with a path MTU of 1500. (`ubuntu.com`'s address is an example; DNS answers change.)

On rocky1: `cat /etc/resolv.conf` shows `# Generated by NetworkManager` and the real server; `dig` needs `sudo dnf install -y bind-utils`.

### 7.7 Expose the service on the host-only address and test from rocky1

```bash
# Ubuntu 24.04 (ubu1)
sudo sed -i 's/^ORDERS_BIND=.*/ORDERS_BIND=192.168.56.11/' /etc/brewbase/orders.env
sudo systemctl restart brewbase-orders
sudo ss -ltnp 'sport = :3000'
```

```text
State  Recv-Q Send-Q   Local Address:Port Peer Address:Port Process
LISTEN 0      5        192.168.56.11:3000      0.0.0.0:*     users:(("python3",pid=2650,fd=3))
```

```bash
# Rocky Linux 9 (rocky1)
curl -v http://ubu1:3000/healthz
```

```text
*   Trying 192.168.56.11:3000...
* Connected to ubu1 (192.168.56.11) port 3000 (#0)
> GET /healthz HTTP/1.1
> Host: ubu1:3000
> User-Agent: curl/7.76.1
...
< HTTP/1.0 200 OK
< Content-Type: application/json
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 2650, "cached_renders": 3}
```

`curl -v` shows each layer: the address the name resolved to (`Trying 192.168.56.11`), the TCP connection (`Connected`), the request (`>`) and the response (`<`). Rocky 9 ships curl 7.76; Ubuntu's curl 8.5 prints a few extra lines about name resolution first. Interpreting failures:

| curl says | Meaning | Look at |
|---|---|---|
| `Could not resolve host` | Name resolution failed | `getent hosts`, `/etc/hosts`, DNS |
| `Connection refused` | The host answered, nothing listens on that address and port (or a firewall rejects) | `ss -ltn` on the server; bind address; firewall |
| `Connection timed out` | No answer at all | Address, route, firewall dropping, the other VM down |
| HTTP 4xx/5xx | The network works; the application answered with an error | The application's logs |

### 7.8 Temporary changes with ip (and why they are temporary)

```bash
# Ubuntu 24.04 (ubu1)
sudo ip addr add 192.168.56.50/24 dev enp0s8      # a second address, now
ip -brief address show enp0s8
sudo ip addr del 192.168.56.50/24 dev enp0s8      # gone again; a reboot would also remove it
```

Use this to test an idea, then make the real change in netplan or nmcli. C04-L02 uses `ip` with network namespaces to build whole lab networks.

## 8. Hands-on lab

The full lab is in [`../labs/LAB18_Give_The_Lab_A_Stable_Network/README.md`](../labs/LAB18_Give_The_Lab_A_Stable_Network/README.md). Summary:

- **Objective:** replace DHCP on the host-only interfaces of ubu1 and rocky1 with static addresses (`netplan try`, `nmcli`), add hostnames to `/etc/hosts`, expose `brewbase-orders` on the host-only address, and prove reachability by name from each VM, after a reboot.
- **Environment and cost:** ubu1 and rocky1 together, working on their consoles; free; about 60 minutes. A rehearsal mode builds two network namespaces (`lab18-ubu1`, `lab18-rocky1`) joined by a virtual cable, so you can practise the `ip`, hosts-file and `curl` steps safely (CI runs this mode).
- **Validation:** `check.sh` on each VM confirms a host-only address that is not `dynamic`, both names resolving, the listener on ubu1's host-only address, and `curl http://ubu1:3000/healthz` returning 200.

**Browser practice:** this lesson's page offers two connected in-browser Linux VMs where you can inspect interfaces, addresses, routes and sockets.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Cause | Fix |
|---|---|---|
| Static address lost after reboot | Set with `ip addr add` only | Configure in netplan or nmcli |
| Locked out after `netplan apply` over SSH | No rollback | Use `netplan try`; keep console access |
| Internet stops after configuring the host-only NIC | A gateway/default route added on it | No gateway on secondary networks (`ipv4.never-default yes`; no `routes: to: default`) |
| `netplan` warns about `gateway4` | Deprecated key in old examples | `routes: - to: default via: X` |
| YAML error `mapping values are not allowed here` | Indentation or a missing space after `:` | Spaces only; `netplan generate` to test |
| Changes vanish after reboot on Ubuntu | cloud-init rewrites network config | Disable cloud-init networking (section 4.4) |
| Editing `/etc/resolv.conf` "does nothing" or is overwritten | It is generated (resolved stub or NetworkManager) | DNS in netplan `nameservers` or `nmcli ipv4.dns` |
| `ping` fails but `curl` works | ICMP blocked by a firewall | Not a fault in itself; test the real service |
| Works on the server, refused from the other VM | Service bound to 127.0.0.1 | `ss -ltn`; change the bind address |
| `ss -p` shows no process names | Not run as root | `sudo ss -tulpn` |
| Duplicate address, intermittent replies | Two machines use the same IP (often a static address inside the DHCP range) | `ip neigh`, `arping -D`; use addresses outside the DHCP pool (VirtualBox's default pool starts at .101) |

**Security mistakes:** binding services to `0.0.0.0` on machines with public interfaces; trusting a hosts file someone else can edit (it is root-owned for a reason); turning off a firewall to "test the network" and forgetting to turn it back on (C02-L21).

## 10. Best practices

- **Inspect first, change second, verify third:** `ip -br a`, `ip r`, `ss -tulpn` before and after every change.
- **Persistent configuration only through the network manager** (netplan, nmcli), in **separate, named files or profiles** per purpose, with mode 600 for netplan files.
- **Safe change procedure:** console or second path; `netplan try`; change the interface you are not connected through; keep the old values.
- **Static addresses outside the DHCP range**, recorded in the lab inventory or IPAM; names instead of addresses in scripts.
- **One default route; DNS where the default route is.** Secondary networks get addresses only.
- **Bind services to the address they serve,** and verify with `ss` and a client-side `curl` by name.
- For many machines, use DNS (C04-L12) and configuration management (C14) instead of hand-edited hosts files.

## 11. Knowledge check

1. **(Multiple choice)** Which command replaces `netstat -tulpn`?
   a) `ip -s link` b) `ss -tulpn` c) `ip route` d) `nmcli device status`
2. **(Command output)** What does this line tell you? `inet 192.168.56.104/24 metric 100 brd 192.168.56.255 scope global dynamic enp0s8` with `valid_lft 538sec`.
3. **(Multiple choice)** You are connected to ubu1 over SSH through `enp0s8` and must change that interface's address. What is the safest approach?
   a) Edit netplan and `netplan apply` b) Edit netplan and `netplan try`, ideally from the console c) `ip addr flush dev enp0s8` then `ip addr add` d) Reboot after editing
4. **(Practical)** Write the nmcli commands to give rocky1's connection `hostonly` the static address 192.168.56.12/24 with no default route, and apply it.
5. **(Conceptual)** On Ubuntu 24.04, `/etc/resolv.conf` says `nameserver 127.0.0.53`. Where do DNS queries actually go, and how do you see the real servers?
6. **(Scenario)** `getent hosts db1` prints `10.1.2.3`, but `dig +short db1` prints `10.1.9.9`. Which address will `curl http://db1/` use, and why might the two differ?
7. **(Scenario)** From rocky1, `curl http://ubu1:3000/healthz` returns `Connection refused`, while on ubu1 `curl http://127.0.0.1:3000/healthz` returns 200. Name the most likely cause, the command that confirms it, and the fix.
8. **(Practical)** Write a netplan YAML file that gives `enp0s8` the address `10.20.0.5/24` without DHCP, and the commands to validate and apply it safely.

Answers with explanations: [`../exercises/L18_answers.md`](../exercises/L18_answers.md)

## 12. Practical assignment

**A network inventory and change record for the lab.**

1. For both VMs, produce a one-page **network inventory**: interfaces (name, MAC, purpose), addresses (static or DHCP), default route, DNS servers and how they are configured, listening services with addresses and ports (from `ss -tulpn`), and the hostname. Use only command output as evidence.
2. Add a **third address** for a "service IP" on ubu1's host-only interface, `192.168.56.20/24`, persistently with netplan (in your existing file), confirm with `netplan try`, and make `brewbase-orders` listen only there. Add `orders.lab` to rocky1's `/etc/hosts` for that address.
3. From rocky1, prove with `curl -v http://orders.lab:3000/healthz` that it works, and that `curl http://ubu1:3000/healthz` (192.168.56.11) is now refused. Explain why.
4. Write a **rollback** section: the exact commands that would undo steps 2-3.

**Acceptance criteria:** the inventory matches the machines (spot-checkable by commands); after a reboot of ubu1, `ip -br a` shows both static addresses and `ss -ltn` shows the listener only on `192.168.56.20:3000`; the refusal is explained correctly; the rollback is complete and uses netplan, not `ip`.

Hints (open only after a real attempt): [`../exercises/L18_hints.md`](../exercises/L18_hints.md) · Reference solution (open last): [`../exercises/L18_solution.md`](../exercises/L18_solution.md)

## 13. Lesson summary

- **Inspect with iproute2:** `ip link`, `ip addr`, `ip route` (`ip route get`), `ip neigh`, and `ss -tulpn` / `ss -s`; `ifconfig`, `route`, `arp` and `netstat` are legacy.
- `ip` changes are **runtime only**; persistent configuration belongs to **netplan** on Ubuntu (`/etc/netplan/*.yaml`, `netplan get`, `netplan try`) and **NetworkManager** on Rocky (`nmcli connection modify/up`, keyfiles).
- Change safely: console or second path, `netplan try`'s automatic rollback, no gateway on secondary networks, netplan files mode 600, `routes: to: default` instead of `gateway4`.
- Names: `hostnamectl`, `/etc/hosts` (consulted first via nsswitch), **systemd-resolved** on Ubuntu (`127.0.0.53` stub, `resolvectl status`) and NetworkManager-written `/etc/resolv.conf` on Rocky.
- Test bottom-up and from the client: `ping` (IP), `tracepath` (path, MTU), `getent hosts` (what programs resolve) versus `dig` (DNS only), and `curl -v` (the service).
- Protocol behaviour and packet analysis are C04's: C04-L02 for interface configuration in depth, C04-L22 for packet capture.

## 14. Further learning

Optional. This lesson is complete without these.

- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the networking and netplan how-tos for Ubuntu Server 24.04.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Configuring and managing networking" for RHEL 9 covers nmcli and keyfiles as used on Rocky Linux 9.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "Network configuration" and "systemd-resolved" pages are clear, distribution-neutral references for iproute2 and resolution.
