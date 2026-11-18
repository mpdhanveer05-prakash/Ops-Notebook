# C04-L02 Knowledge check: answers

1. **b) eth1 has no address.** `ip addr add` modifies the kernel's live network state only. It is a runtime command, not a configuration file. When the kernel restarts (reboot or crash), all such temporary settings are discarded. Persistent configuration requires a netplan file (or equivalent) in `/etc/netplan/`.

2. **c) `ip link set eth0 up`.** The `ip link` object manages interface properties: state, MTU, name, MAC address. The `up`/`down` subcommands are the iproute2 equivalents of `ifconfig eth0 up`/`ifconfig eth0 down`. `ip addr` manages addresses on an interface, not its administrative state.

3. **c) The interface is administratively up but the link layer has no carrier.** `NO-CARRIER` means the interface has been enabled (`UP` flag is set) but nothing is physically or logically connected at layer 1 or 2: the cable is unplugged, the virtual peer is in a different namespace and not yet brought up, or the peer interface is down. The `DOWN` state shown by `ip -br link` for a `NO-CARRIER` interface reflects the operational state, not the administrative state.

4. **c) Both ends are in the current (host) namespace.** `ip link add` creates both veth ends in the namespace where the command runs. They look like two ordinary interfaces (`veth-h1` and `veth-h2`) in `ip -br link`. Moving one end into h1 (`ip link set veth-h1 netns h1`) makes it disappear from the host namespace and appear inside h1. The command must be run from the host namespace (or any namespace that currently owns the interface).

5. **c) Interfaces, addresses, routing tables, firewall rules and sockets.** A network namespace provides complete isolation of the network stack: each namespace has its own set of interfaces, its own ARP and neighbour table, its own routing table, its own iptables/nftables rules and its own list of open sockets. CPU, memory and the filesystem are not affected; those are isolated by other namespace types (cgroup, mount, pid).

6. **c) The YAML file has an indentation or colon placement error.** Netplan files are parsed as YAML. "Mapping values are not allowed here" is a standard YAML parser error for a misplaced colon or wrong indentation level. The network adapter not existing produces a different error at apply time (not generate time), and `systemd-networkd` state does not affect YAML parsing.

7. **c) `ss -tulnp`.** The flags break down as: `-t` TCP, `-u` UDP, `-l` listening sockets only, `-n` show numeric addresses and ports (no name resolution), `-p` show the process name and PID. Without `-n` you see service names (e.g. `http` instead of `80`); without `-p` you do not see the owning process (and without `sudo`, process names for root-owned sockets are hidden).

8. **c) 2.** A /30 subnet has 2^(32-30) = 4 addresses. The first is the network address (10.100.1.0) and the last is the broadcast address (10.100.1.3), leaving exactly two usable host addresses (10.100.1.1 and 10.100.1.2). This makes /30 the standard choice for point-to-point links where only two devices need addresses.
