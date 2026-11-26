# netlab

> Shared lab tool for **C04 Computer Networking** (and later C12, C15, C16 labs). Status: **draft, written 2026-11-12, not yet executed**. It must pass a run on Ubuntu 24.04 (CI or a VM) before any lab that uses it is marked `validated`.

netlab builds small practice networks out of **Linux network namespaces** on a single Ubuntu VM. Each namespace behaves like a separate machine with its own interfaces, addresses, routes and firewall, so a learner can build switches, routers, NAT gateways and VPNs without buying hardware or running many VMs.

## Install on the lab VM (Ubuntu Server 24.04)

```bash
# from a copy of this repository on the VM
sudo cp -r 28_Curriculum_Development/03_Practical_Labs/scenario_bank/netlab /opt/netlab
sudo ln -sf /opt/netlab/netlab /usr/local/bin/netlab
sudo apt-get update && sudo apt-get install -y iproute2 tcpdump nftables iputils-ping traceroute dnsutils
netlab list
```

## Commands

| Command | What it does |
|---|---|
| `netlab list` | Show the built-in topologies |
| `sudo netlab up <topology>` | Build a topology. If anything fails half-way, it removes what it created |
| `sudo netlab down <topology>` | Delete every namespace (and so every interface) the topology created |
| `sudo netlab reset` | Remove all netlab topologies |
| `netlab status` | Running topologies and their nodes |
| `sudo netlab exec <node> <command>` | Run a command inside a node (same as `sudo ip netns exec <node> <command>`) |

Lessons should also show the raw commands (`ip netns`, `ip -n`, `ip netns exec`) so learners understand what netlab does; netlab only saves typing and guarantees clean teardown.

## Built-in topologies

| Name | Lesson | Nodes and addresses |
|---|---|---|
| `pair` | C04-L02 | `h1 eth0 10.0.12.1/24` ↔ `h2 eth0 10.0.12.2/24` |
| `lan` | C04-L03 | `h1-h3` at `10.0.10.11-13/24`, each `eth0` plugged into bridge `br0` in switch node `sw1` (ports `p-h1..p-h3`) |
| `routed` | C04-L07 | LAN A `10.0.1.0/24` (`h1` .10, `r1 eth1` .1), LAN B `10.0.2.0/24` (`h2` .10, `r1 eth2` .1); `r1` forwards; hosts use `r1` as default gateway |

## Writing a topology for a lab

A topology is a Bash file of helper calls (see `lib.sh`): `nl_node`, `nl_link`, `nl_bridge`, `nl_attach`, `nl_addr`, `nl_route`, `nl_forwarding`. Start it with a `# summary:` line and an ASCII sketch in comments.

- Lab-specific topologies live in the lab's own `files/` folder and are used with
  `sudo NETLAB_TOPOLOGY_PATH="$PWD/files" netlab up <name>`.
- Node names: `h1..` hosts, `r1..` routers, `sw1..` switches, `fw1` firewalls, `gw1` gateways, `dns1`, `dhcp1`, `inet` (the simulated internet). Max 15 characters.
- Inside a node, interfaces are `eth0`, `eth1` ...; switch ports are `p-<peer>`.

### Address plan (avoid overlaps between lessons)

| Range | Use |
|---|---|
| `10.0.0.0/16` | Built-in topologies above |
| `10.N.0.0/16` | Topologies written for lesson C04-L**N** (e.g. L09 → `10.9.0.0/16`, L23 → `10.23.0.0/16`) |
| `fd00:N::/48` | IPv6 for lesson N (unique local addresses) |
| `198.51.100.0/24`, `203.0.113.0/24` | "Public internet" addresses in simulations (documentation ranges, RFC 5737) |
| `192.0.2.0/24` | Example addresses in text only |

## Fault injection

Broken-start labs ship a `setup.sh` that runs `netlab up` and then injects a fault (a wrong mask, a missing route, a firewall drop rule, a wrong DNS server ...). Their `check.sh` must fail after setup and pass after the learner's fix, as the lab automation standard requires.
