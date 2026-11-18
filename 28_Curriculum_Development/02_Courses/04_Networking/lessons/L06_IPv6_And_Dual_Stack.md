---
id: C04-L06
course: C04
module: C04-M2
title: IPv6 and dual stack
level: beginner
type: mixed
estimated_minutes: 120
prerequisites: [C04-L05]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 VM ubu1 with netlab (C04-L02)", "iproute2 (ip, ss)", "radvd", "tcpdump", "curl", "Python 3"]
diagrams: [C04-D07]
labs: [C04-LAB06]
browser: {runtime: drill, mode: practice, engine: DRILL-SUBNET}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# IPv6 and dual stack

## 1. Lesson introduction

Brewbase is opening its fortieth shop. The network team asks its internet provider for another block of public IPv4 addresses and is told there are none to give: the provider can offer one shared address behind its own NAT, or a whole IPv6 prefix with more addresses than every shop could use in a thousand years. At the same time, the finance team notices a new line on the cloud bill: every public IPv4 address attached to a server now costs money each hour.

Neither of these is a crisis yet, but both point the same way. IPv4 has run out of new addresses, and the internet has been moving to **IPv6** for more than twenty years. Today most phones on mobile networks, many home broadband lines and every major cloud provider speak IPv6. A server that only answers on IPv4 still works for almost everyone, but an engineer who cannot read an IPv6 address, explain where it came from, or tell why a connection used IPv6 instead of IPv4 will eventually be stuck in front of a problem they cannot reason about:

- "The app works on the office Wi-Fi but times out on some phones." (Often an IPv6 path that is broken while IPv4 works.)
- "I added a firewall rule that blocks all ICMP and now some large downloads hang." (IPv6 depends on ICMPv6; section 4.7.)
- "The server has four IPv6 addresses. Which one is it using, and where did they come from?" (Sections 4.4 and 4.6.)

**The problem this lesson solves:** IPv6 looks alien at first: long hexadecimal strings, addresses that appear on their own, no ARP and no broadcast. By the end you will be able to read and shorten any IPv6 address, name its type at a glance, explain how a host configures itself without a DHCP server, and run a small network where every host speaks both IPv4 and IPv6 (**dual stack**).

## 2. Prerequisites

- **C04-L05 Designing an address plan with VLSM.** You can work with prefixes such as /24 and /26, and you know that a prefix length says how many leading bits name the network.
- **C04-L03** (switching and ARP) and **C04-L02** (namespaces and the `ip` command). This lesson compares Neighbor Discovery with ARP and builds on netlab.
- Comfort converting between binary and hexadecimal (C01-L01). One hex digit is exactly four bits.

**Self-check:**
1. How many bits does one hexadecimal digit represent?
2. In IPv4, what is the broadcast address of 10.6.1.0/24, and what is a broadcast used for in ARP?
3. What does a DHCP server give an IPv4 host?

If any answer is shaky, revisit C01-L01 section 4.4, C04-L03 or C04-L04 before continuing.

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** IPv6 addresses in full and compressed form and **identify** global unicast, link-local, unique local and multicast addresses.
2. **Explain** SLAAC, Neighbor Discovery and router advertisements, and **compare** them with DHCP and ARP.
3. **Configure** a dual-stack namespace network and **verify** IPv6 reachability with `ping` and `ss`.
4. **Explain** why ICMPv6 must not be blocked wholesale and how Happy Eyeballs chooses between IPv4 and IPv6.

## 4. Conceptual explanation

### 4.1 Why a second version of IP exists

An IPv4 address is 32 bits, so there are 2³² = 4,294,967,296 possible addresses, and large blocks of those are reserved (private ranges, multicast, documentation). In the early 1990s it was already clear that one address per device would not be enough for the whole world. Two answers appeared:

- **NAT** (C04-L09) lets many devices share one public IPv4 address. It works, but it breaks the idea that any host can reach any other host directly, and it adds state to every gateway.
- **IPv6** gives every device its own globally unique address by making addresses four times longer: **128 bits**, which is 2¹²⁸, about 3.4 × 10³⁸ addresses.

The regional internet registries handed out their last ordinary blocks of IPv4 between 2011 and 2019. Since then, new IPv4 addresses come only from waiting lists, transfers between organisations, or markets where addresses are bought and sold. That scarcity now shows up on bills: AWS, for example, began charging for every public IPv4 address in February 2024, and other cloud providers also charge for public IPv4. IPv6 addresses are not billed in the same way, because there is no shortage.

Adoption has grown steadily. Measurements published by large content providers (Google publishes one on its IPv6 statistics page) put the share of their users arriving over IPv6 at somewhere around 40-50% in recent years, with large differences between countries and between mobile and fixed networks. Check the current figure yourself rather than memorising one; the trend matters more than the number.

IPv6 is **not** backwards compatible with IPv4 on the wire. An IPv6-only host cannot talk to an IPv4-only host without a translator. That is why the long transition uses **dual stack**: hosts and routers run both protocols side by side, each with its own addresses, routes and firewall rules (section 4.8).

### 4.2 Writing an IPv6 address

A 128-bit address is written as **eight groups of 16 bits**, each group as four hexadecimal digits, separated by colons. Each group is sometimes called a **hextet**. Hex digits are written in lowercase by convention.

```text
fd00:0006:0000:0001:0000:0000:0000:0001
\__/ \__/ \__/ \__/ \__/ \__/ \__/ \__/
 16   16   16   16   16   16   16   16   bits  = 128 bits
```

Writing 32 hex digits every time is tiring and error-prone, so two compression rules exist. Software accepts any correctly compressed form, but the recommended canonical form (RFC 5952) applies them in a fixed way so that everyone writes the same address the same way:

1. **Drop leading zeros in each group.** `0006` becomes `6`, `00ff` becomes `ff`, `0000` becomes `0`. Only *leading* zeros go: `0110` becomes `110`, never `11`.
2. **Replace one run of two or more all-zero groups with `::`.** If there are several runs, compress the **longest**; if two runs are the same length, compress the **first**. A single zero group stays as `0`. You may use `::` only once in an address, otherwise nobody could tell how many zeros each `::` stands for.

Applying both rules to the address above (it is the router's address in this lesson's lab):

```text
Full:        fd00:0006:0000:0001:0000:0000:0000:0001
Rule 1:      fd00:6:0:1:0:0:0:1
Rule 2:      fd00:6:0:1::1        (the run of three zero groups becomes ::; the lone 0 in group 3 stays)
```

**Expanding** works backwards: count the groups you can see, and the `::` stands for however many zero groups are needed to make eight. `fd00:6:0:1::1` shows five groups, so `::` stands for three groups of `0000`.

Not every address can be shortened with `::`. The lab host address `fd00:0006:0000:0001:0000:00ff:fe06:0110` becomes `fd00:6:0:1:0:ff:fe06:110` after rule 1, and rule 2 does nothing, because no two zero groups sit next to each other.

A few more examples, all checked with Python's `ipaddress` module:

| Full form | Canonical compressed form | Why |
|---|---|---|
| `2001:0db8:0000:0000:0000:ff00:0042:8329` | `2001:db8::ff00:42:8329` | Three zero groups in a row become `::` |
| `2001:0db8:0000:0000:0001:0000:0000:0001` | `2001:db8::1:0:0:1` | Two runs of two zero groups: compress the first |
| `2001:0db8:00a0:0000:0000:0b00:0000:0001` | `2001:db8:a0::b00:0:1` | Longest run (two groups) compressed; the single `0` stays |
| `fe80:0000:0000:0000:0000:0000:0000:0001` | `fe80::1` | Six zero groups |
| seven zero groups, then `0001` | `::1` | The IPv6 loopback address |
| all zeros | `::` | The "unspecified" address, used before a host has an address |

**Address with a prefix length.** As in IPv4 CIDR, `/n` says how many leading bits are the network part: `fd00:6:0:1::/64` means "the first 64 bits are `fd00:0006:0000:0001`; the last 64 bits identify a host". In URLs, an IPv6 address must be put in square brackets so its colons are not confused with the port separator: `http://[fd00:6:0:2:0:ff:fe06:210]:8080/`.

**Zone index.** Because every interface has a link-local address in the same `fe80::/64` range (section 4.4), a link-local address alone does not say *which* link you mean. You add the interface name after a `%`: `ping fe80::ff:fe06:101%eth0`.

### 4.3 Prefixes, subnets and interface identifiers

IPv6 splits an address into a **routing prefix** (handed to an organisation), a **subnet ID** (chosen by the organisation) and an **interface identifier** (the host part). In almost every network the host part is exactly 64 bits, so a normal LAN is a **/64**. This is not just tradition: SLAAC (section 4.6) only works on /64 networks.

```text
| 48 bits: routing prefix | 16 bits: subnet ID | 64 bits: interface identifier |
  fd00:0006:0000            0001                 00ff:fe06:0110
```

Typical sizes you will meet:

| Prefix | Usually given to | /64 subnets inside it |
|---|---|---|
| /48 | A site or organisation (and a common ULA size) | 2¹⁶ = 65,536 |
| /56 | A home or small business broadband line | 2⁸ = 256 |
| /64 | One LAN or VLAN | 1 (with 2⁶⁴ ≈ 1.8 × 10¹⁹ addresses) |
| /128 | A single address, e.g. a loopback or a host route | none (it is one address) |

**Subnetting IPv6 is easier than IPv4** once you notice that the subnet ID usually sits in one hex group. Inside `2001:db8:abcd::/48`, the fourth group is the subnet ID: the first /64 is `2001:db8:abcd:0::/64` (written `2001:db8:abcd::/64`), then `2001:db8:abcd:1::/64`, up to `2001:db8:abcd:ffff::/64`. You never need to calculate host counts: a /64 always has more than enough addresses. In this course, lesson N uses the unique local prefix `fd00:N::/48`, so this lesson's subnets are `fd00:6:0:1::/64`, `fd00:6:0:2::/64` and so on. Watch the third group: in `fd00:6::/48` the first three groups (`fd00:0006:0000`) are the prefix, so the subnet number goes in the **fourth** group. Writing `fd00:6:0:1::/64` is a classic slip: that network is inside `fd00:6:1::/48`, a different /48.

**There is no broadcast in IPv6.** IPv4 used broadcast for ARP and DHCP, which disturbed every host on the segment. IPv6 replaces it with **multicast**: a packet is sent to a group address, and only hosts that have joined that group pay attention. There is also no "network address" and "broadcast address" to subtract from a subnet's host count.

### 4.4 Address types: reading the first few hex digits

An IPv6 interface normally has **several addresses at once**, each with a different job. You can tell them apart from their first hex digits:

| Type | Prefix | Looks like | Reaches | IPv4 cousin |
|---|---|---|---|---|
| **Global unicast (GUA)** | `2000::/3` (first hex digit 2 or 3) | `2001:db8:abcd:12::10` | The whole internet | A public address |
| **Link-local** | `fe80::/10` (in practice `fe80::/64`) | `fe80::ff:fe06:110` | Only the local link; routers never forward it | 169.254.0.0/16, but always present |
| **Unique local (ULA)** | `fc00::/7`, in use as `fd00::/8` | `fd00:6:0:1:0:ff:fe06:110` | Inside an organisation; not routed on the internet | RFC 1918 private ranges |
| **Multicast** | `ff00::/8` | `ff02::1`, `ff02::1:ff06:110` | Every member of a group | Broadcast and 224.0.0.0/4 |
| Loopback | `::1/128` | `::1` | The host itself | 127.0.0.1 |
| Unspecified | `::/128` | `::` | Nothing; means "no address yet" | 0.0.0.0 |
| Documentation | `2001:db8::/32` | `2001:db8::1` | Nothing; for examples only | 192.0.2.0/24 and friends |

Some details worth knowing:

- **Link-local addresses are mandatory.** As soon as an interface comes up, the host creates an `fe80::` address for it, with or without any router or server. Neighbor Discovery and routing protocols use link-local addresses, so a router's address *as seen by hosts* is usually its link-local address, not its global one.
- **ULA prefixes are meant to be random.** The `fd` range is followed by 40 random bits, so two companies that merge are unlikely to have clashing prefixes. This course uses deliberately simple `fd00:N::/48` prefixes so you can read them; in a real network, generate a random one.
- **Multicast scope is in the second byte.** `ff02::` groups are link-scope: they never leave the local link. Three you will see constantly:
  - `ff02::1` - all nodes on the link (the closest thing to broadcast)
  - `ff02::2` - all routers on the link
  - `ff02::1:ffXX:XXXX` - the **solicited-node** group of an address: `ff02::1:ff` followed by the last 24 bits (6 hex digits) of the address. For `fd00:6:0:1:0:ff:fe06:110` that is `ff02::1:ff06:110`. Each host joins the solicited-node group of every address it owns.

On a typical Ubuntu server with IPv6 from its provider you might therefore see: `::1` on the loopback, one `fe80::` address, one stable global address, and one or more **temporary** global addresses (section 4.6). That is normal.

### 4.5 Neighbor Discovery: how IPv6 replaces ARP

In IPv4, ARP finds the MAC address that belongs to an IP address on the local link by **broadcasting** "who has 10.6.1.1?" to every host. IPv6 has no ARP. Its replacement is the **Neighbor Discovery Protocol (NDP)**, and NDP is not a separate protocol at all: it is a set of **ICMPv6** messages (ICMP for IPv6, next header value 58).

| ICMPv6 type | Message | Sent to | Purpose |
|---|---|---|---|
| 133 | Router Solicitation (RS) | `ff02::2` all routers | "Are there any routers here? Please advertise now." |
| 134 | Router Advertisement (RA) | `ff02::1` all nodes, or the asker | "I am a router; here are the prefixes, flags and MTU for this link." |
| 135 | Neighbor Solicitation (NS) | The target's solicited-node group | "Who has fd00:6:0:1::1? Tell me your MAC." Also used for duplicate checks |
| 136 | Neighbor Advertisement (NA) | The asker | "fd00:6:0:1::1 is at 02:00:00:06:01:01." |
| 137 | Redirect | A host | "Use that other router for this destination." |

**Address resolution, packet by packet.** Host h1 (`fd00:6:0:1:0:ff:fe06:110`) wants to send to its router, whose address is `fe80::ff:fe06:101`:

1. h1 looks in its **neighbour cache** (`ip -6 neigh`). No entry.
2. h1 builds an NS asking for `fe80::ff:fe06:101` and sends it to that address's solicited-node group, `ff02::1:ff06:101`. At Ethernet level the multicast group maps to MAC `33:33:ff:06:01:01`, so only interfaces listening for that group (normally just the router) take the frame up the stack. Compare ARP, where every host on the segment had to read the broadcast.
3. The router answers with an NA containing its MAC, `02:00:00:06:01:01`.
4. h1 stores the entry (state `REACHABLE`) and sends its packet. Entries age to `STALE` and are re-checked later, much like the ARP cache you saw in C04-L03.

**Duplicate Address Detection (DAD).** Before a host uses any new address, it sends an NS for that address *from the unspecified address* `::`. If anyone answers, the address is a duplicate and is not used (`ip addr` shows it as `dadfailed`). While DAD runs, about one second, the address is marked `tentative` and cannot be used. That is why a freshly configured IPv6 address sometimes fails the first ping: wait a second and try again.

### 4.6 How hosts get addresses: SLAAC, privacy addresses and DHCPv6

IPv4 hosts normally get their address, mask, gateway and DNS server from a **DHCP** server. IPv6 offers three ways, and routers tell hosts which to use through **Router Advertisements**.

**What a Router Advertisement carries.** A router sends RAs every few minutes (and immediately when a host sends an RS). An RA contains:

- the router's **link-local source address**: hosts use this as their **default gateway**;
- a **router lifetime**: how long hosts may use it as default router (0 means "I am not a default router");
- one or more **prefix information** options, for example `fd00:6:0:1::/64`, each with an **A flag** ("autonomous: build your own address from this prefix") and an **L flag** ("on-link: hosts in this prefix are directly reachable");
- the **M flag** ("managed: get addresses from DHCPv6") and **O flag** ("other: get other settings such as DNS from DHCPv6");
- optionally the link **MTU** and DNS servers (the RDNSS option).

Notice that **the default route always comes from the RA**, never from DHCPv6. A host that has a DHCPv6 address but hears no RA has an address and no way off the link.

**SLAAC (Stateless Address Autoconfiguration).** When the prefix's A flag is set, the host builds its own address: the 64-bit prefix from the RA plus a 64-bit interface identifier it chooses itself. No server keeps a record of who has which address, which is why it is called *stateless*. Hosts choose the interface identifier in one of three ways:

1. **Modified EUI-64** (the original method). Take the 48-bit MAC address, flip the seventh bit of the first byte (the "universal/local" bit), and insert `ff:fe` in the middle. For MAC `02:00:00:06:01:10`:

   ```text
   MAC:                02:00:00 | 06:01:10
   flip bit (02 -> 00) 00:00:00 | 06:01:10
   insert ff:fe        00:00:00:ff:fe:06:01:10
   as two-byte groups  0000:00ff:fe06:0110
   with the prefix     fd00:6:0:1:0:ff:fe06:110
   ```

   The result is predictable, which is useful in a lab and bad for privacy: the same interface identifier follows a laptop from café to office to home, so websites can track the device.
2. **Stable privacy addresses** (RFC 7217). The identifier is a hash of the prefix, the interface and a secret. It stays the same on one network but differs between networks. Many current Linux distributions configure this through NetworkManager or systemd-networkd.
3. **Temporary addresses** (RFC 8981, often called "privacy extensions"). Random identifiers that change every day or so, used for *outgoing* connections, alongside a stable address used for incoming ones. `ip addr` labels them `temporary`. Ubuntu enables them on desktops and many servers through the sysctl `net.ipv6.conf.*.use_tempaddr = 2`.

**DHCPv6** exists in two forms:

- **Stateless DHCPv6** (RA has O=1, A=1): hosts build their address with SLAAC and ask a DHCPv6 server only for extra settings such as DNS servers and domain search lists.
- **Stateful DHCPv6** (RA has M=1): a DHCPv6 server hands out addresses and records them, like IPv4 DHCP. Enterprises use it when they must know exactly which address each device has. Not every operating system supports it; Android, for example, does not implement stateful DHCPv6 and relies on SLAAC.

| Need | IPv4 | IPv6 |
|---|---|---|
| Find a neighbour's MAC | ARP (broadcast) | NDP NS/NA (solicited-node multicast) |
| Find the default router | DHCP option or static | Router Advertisement |
| Get an address | DHCP or static | SLAAC, DHCPv6 (stateful) or static |
| Get DNS servers | DHCP | RA RDNSS option or stateless DHCPv6 |
| Detect duplicate addresses | Optional (ARP probe) | Built in (DAD) |

### 4.7 Why ICMPv6 must not be blocked wholesale

In IPv4 some administrators block all ICMP "for security" and mostly get away with it. In IPv6 that breaks the network, because essential functions are ICMPv6 messages:

- **Neighbor Discovery** (types 133-137). Block NS/NA and hosts cannot find each other's MAC addresses at all. Block RAs and hosts get no addresses or default route.
- **Path MTU discovery** (type 2, *Packet Too Big*). IPv6 routers **never fragment** packets in transit. If a 1,500-byte packet meets a link that only carries 1,420 bytes (a VPN tunnel, for example), the router drops it and sends Packet Too Big back to the sender, which then sends smaller packets. If a firewall drops that message, the sender never learns: small requests work, but large responses silently hang. This is the "black hole" behind many "the page starts loading then freezes" reports. Every IPv6 link must carry at least **1,280 bytes**.
- **Error reporting** (type 1 Destination Unreachable, type 3 Time Exceeded) lets clients fail fast and makes `traceroute` work (C04-L07).
- **Echo** (types 128 and 129) is `ping`. It is the one type that is optional, though blocking it makes troubleshooting harder.

The right approach is to filter ICMPv6 **by type**: always allow types 1, 2, 3 and 4 (parameter problem), allow NDP types 133-136 on the local link, and decide about echo by policy. RFC 4890 gives detailed recommendations; C04-L10 shows how to write such rules in nftables.

### 4.8 Dual stack, Happy Eyeballs, and IPv6-only with NAT64

**Dual stack** means each host and router has both an IPv4 configuration and an IPv6 configuration. They are completely separate: separate addresses, separate routing tables (`ip -4 route` and `ip -6 route`), separate neighbour caches (ARP and NDP), and usually separate firewall rules. A service is reachable over IPv6 only if *all* of these work for IPv6: the server listens on an IPv6 socket, DNS publishes an **AAAA record** (the IPv6 counterpart of an A record), the routes exist both ways, and no firewall drops it.

**Which protocol does a client use?** When a name has both an A and an AAAA record, the client has two possible destinations. Operating systems sort addresses with a default policy (RFC 6724) that generally prefers IPv6. If the client simply tried IPv6 first and waited for it to time out on a broken path, users would wait many seconds. **Happy Eyeballs** (RFC 8305) avoids that:

1. Ask DNS for AAAA and A records at the same time.
2. Start connecting over IPv6 first.
3. If the IPv6 connection has not succeeded after a short delay (the RFC recommends 250 milliseconds), start an IPv4 attempt **in parallel** without cancelling the first.
4. Use whichever connection completes first and close the other.

Browsers, `curl` and most modern libraries implement this. The result for users is that broken IPv6 costs a quarter of a second rather than a timeout. The result for engineers is that a broken IPv6 path can **hide**: everything "works", only slightly slower, until a client without Happy Eyeballs (an old script, a monitoring probe) hangs. Test both stacks explicitly: `curl -4` and `curl -6`, `ping -4` and `ping -6`.

**IPv6-only networks.** Some mobile operators and large companies now run networks with no IPv4 at all on the hosts. To reach IPv4-only servers they use:

- **NAT64**: a gateway translates IPv6 packets to IPv4. IPv4 addresses are embedded in a special IPv6 prefix, usually the well-known `64:ff9b::/96`: the IPv4 address 198.51.100.80 becomes `64:ff9b::c633:6450` (`c6.33.64.50` is 198.51.100.80 in hex).
- **DNS64**: a resolver that, when a name has only an A record, invents an AAAA record inside the NAT64 prefix so the IPv6-only client has something to connect to.
- **464XLAT** on phones adds a small local translator so apps that insist on IPv4 still work.

For a DevOps engineer, the practical consequence is that your service may be reached through NAT64, so the client IP in your logs can be the address of a translator. That is the same kind of effect as NAT in IPv4 (C04-L09).

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Hextet | One 16-bit group of an IPv6 address, four hex digits | A byte (8 bits) |
| `::` | One run of zero groups, used at most once | A separator meaning "nothing" |
| Interface identifier | The host part of an IPv6 address, normally 64 bits | MAC address (it may be derived from one) |
| GUA | Global unicast address, `2000::/3`, internet-routable | ULA |
| Link-local | `fe80::/10` address valid on one link only; always present | Loopback `::1` |
| ULA | Unique local address, `fd00::/8`, private to an organisation | Site-local (an old, deprecated IPv6 range `fec0::/10`) |
| Solicited-node multicast | `ff02::1:ff` + last 24 bits of an address; used by NS | All-nodes `ff02::1` |
| NDP | Neighbor Discovery: RS, RA, NS, NA, Redirect (ICMPv6) | ARP (IPv4 only) |
| RA | Router Advertisement: prefixes, flags, default router | DHCPv6 (which never provides a default route) |
| SLAAC | Hosts build their own address from an RA prefix | DHCPv6 stateful addressing |
| DAD | Duplicate Address Detection before an address is used | ARP gratuitous announcements |
| Dual stack | IPv4 and IPv6 configured side by side | Tunnelling one protocol inside the other |
| Happy Eyeballs | Race IPv6 and IPv4 connections, IPv6 slightly ahead | Load balancing |
| NAT64 / DNS64 | Translate IPv6-only clients to IPv4 servers | NAT44 (ordinary IPv4 NAT) |

## 5. Architecture and working principles

The lab network for this lesson has one router namespace `r1` and two host namespaces. Each LAN has an IPv4 subnet and an IPv6 /64 from the ULA prefix `fd00:6::/48`:

```text
 h1 eth0 ────────────── eth1  r1  eth2 ────────────── eth0 h2
 10.6.1.10/24        10.6.1.1/24     10.6.2.1/24        10.6.2.10/24
 SLAAC address in    fd00:6:0:1::1   fd00:6:0:2::1      SLAAC address in
 fd00:6:0:1::/64     (/64)           (/64)              fd00:6:0:2::/64
 MAC 02:00:00:06:01:10    radvd advertises both     MAC 02:00:00:06:02:10
                          prefixes
```

The MAC addresses are fixed by the lab topology so that the addresses SLAAC builds are predictable. The diagram below shows what happens on LAN 1 when `radvd` starts on `r1` and `h1` configures itself.

```mermaid
%% C04-D07 SLAAC and Neighbor Discovery exchange
sequenceDiagram
    participant H as h1 (MAC 02:00:00:06:01:10)
    participant R as r1 eth1 (fe80::ff:fe06:101)
    participant N as Other nodes on the link
    Note over H: Link up: build link-local fe80::ff:fe06:110 (tentative)
    H->>N: NS from :: to ff02::1:ff06:110 "is anyone using fe80::ff:fe06:110?" (DAD)
    Note over H: No answer within about 1 s: link-local becomes usable
    H->>R: RS from fe80::ff:fe06:110 to ff02::2 "any routers?"
    R->>H: RA from fe80::ff:fe06:101 to ff02::1: prefix fd00:6:0:1::/64, A=1, L=1, router lifetime 30 s
    Note over H: Build fd00:6:0:1:0:ff:fe06:110 (EUI-64) and default route via fe80::ff:fe06:101
    H->>N: NS from :: to ff02::1:ff06:110 (DAD for the new global address)
    Note over H: Address becomes usable
    H->>R: NS to ff02::1:ff06:101 "what is the MAC of fe80::ff:fe06:101?"
    R->>H: NA "fe80::ff:fe06:101 is at 02:00:00:06:01:01"
    H->>R: First packet to fd00:6:0:2:0:ff:fe06:210 via the router
```

*Figure C04-D07: SLAAC and Neighbor Discovery on one link, from link-up to the first routed packet.*

1. When `h1`'s interface comes up it creates a link-local address from its MAC and marks it tentative.
2. It runs DAD: a Neighbor Solicitation sent from the unspecified address `::` to the address's solicited-node group. Nobody answers, so the address becomes usable.
3. `h1` sends a Router Solicitation to all routers (`ff02::2`) so it does not have to wait for the next periodic advertisement.
4. `r1` answers with a Router Advertisement to all nodes (`ff02::1`) carrying the prefix `fd00:6:0:1::/64` with the autonomous flag set and a non-zero router lifetime.
5. `h1` builds its global address from the prefix and its interface identifier, and installs a default route via the router's link-local address.
6. It runs DAD again for the new address.
7. Before sending the first routed packet, `h1` resolves the router's MAC with a Neighbor Solicitation/Advertisement pair, the IPv6 replacement for ARP.

*Alt text: A sequence diagram between host h1, router r1 and other nodes on the link. h1 creates a link-local address and checks it is unique, solicits a router, receives a router advertisement with the prefix fd00:6:0:1::/64, builds its global address and default route, checks the new address, resolves the router's MAC with a neighbor solicitation and advertisement, then sends its first packet through the router.*

In the lab, `radvd` sends an RA as soon as it starts, and `h1`'s solicitation may have happened earlier, when no router was listening. Either way the outcome is the same: the host acts on whichever RA arrives first.

## 6. Real-world engineering examples

**A cloud bill that shrinks.** A team runs twenty small VMs, each with a public IPv4 address only so engineers can SSH into them. Once public IPv4 addresses are billed per hour, every one of those addresses costs money every hour of the year. The team removes the public IPv4 addresses, keeps one bastion host or a cloud provider's managed access service, and gives the VMs IPv6 addresses for outbound updates. The design decision is a networking one; the saving appears in C27 FinOps.

**The upload that froze.** A Brewbase shop's tills upload end-of-day reports to the data centre over a VPN. Small requests work, but large uploads stall. The VPN tunnel has an MTU of 1,420 bytes, and a new firewall template blocks "all ICMP" on IPv6. The tunnel router sends Packet Too Big messages that the firewall drops, so the tills keep sending 1,500-byte packets that disappear. Allowing ICMPv6 type 2 fixes it immediately. This failure pattern, small things work and big things hang, is the signature of a path MTU black hole.

**Happy Eyeballs hiding a fault.** After a data-centre change, the IPv6 route back to the office is missing. Browsers keep working because they fall back to IPv4 in a quarter of a second, so nobody complains. A monitoring script written with an old HTTP library that tries only the first address from DNS (the IPv6 one) starts timing out, and the on-call engineer is told "the site is down" while every browser shows it working. Testing with `curl -6` and `curl -4` separately shows the truth in seconds.

**Address planning for a new site.** Brewbase's provider assigns a /48 to the company. The network team gives each site a /56 (256 subnets per site, 256 sites in the /48) and each VLAN a /64, using the subnet ID to encode site and VLAN: site 12, VLAN 30 becomes `xxxx:xxxx:xxxx:0c1e::/64` (`0c` = 12, `1e` = 30). Readable plans like this are one of the pleasant surprises of IPv6.

## 7. Technical demonstration

The first part runs anywhere Python 3 is installed (it was run on Windows while this lesson was written). The rest runs on the course VM `ubu1` (Ubuntu Server 24.04) with netlab from C04-L02; those outputs are **expected** outputs written from the tools' documented formats and have not yet been captured on a VM. Your link-local addresses, MAC addresses and timings will differ.

### 7.1 Check your compression with Python (any OS)

```python
>>> import ipaddress
>>> a = ipaddress.ip_address('fd00:0006:0000:0001:0000:00ff:fe06:0110')
>>> a.compressed
'fd00:6:0:1:0:ff:fe06:110'
>>> a.exploded
'fd00:0006:0000:0001:0000:00ff:fe06:0110'
>>> ipaddress.ip_address('fe80::ff:fe06:110').is_link_local
True
>>> ipaddress.ip_address('ff02::1').is_multicast
True
>>> [str(s) for s in list(ipaddress.ip_network('fd00:6::/48').subnets(new_prefix=64))[:3]]
['fd00:6::/64', 'fd00:6:0:1::/64', 'fd00:6:0:2::/64']
```

Use this to check every address you write by hand until the rules are automatic. `subnets(new_prefix=64)` lists the /64s inside a /48 in order; notice how the subnet number appears in the fourth group.

### 7.2 What IPv6 already exists on your VM (Ubuntu 24.04, ubu1)

```bash
ip -6 addr show
ip -6 route show
```

```text
1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 state UNKNOWN qlen 1000
    inet6 ::1/128 scope host noprefixroute
       valid_lft forever preferred_lft forever
2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 state UP qlen 1000
    inet6 fe80::215:5dff:fe01:2a0b/64 scope link
       valid_lft forever preferred_lft forever
fe80::/64 dev eth0 proto kernel metric 256 pref medium
```

Even with no IPv6 from your hypervisor's network, you see `::1` and one `fe80::` address per interface: link-local addresses are created automatically. If your hypervisor network provides IPv6, you will also see `scope global` addresses (some marked `temporary`) and a `default via fe80::... proto ra` route learned from a router advertisement. The interface name may be `enp0s3` or `ens33` instead of `eth0`.

### 7.3 Add IPv6 to a two-node namespace network by hand

Build the `pair` topology from C04-L02 (two namespaces joined by one veth cable, IPv4 only) and add a ULA /64 to it. Every command needs root.

```bash
sudo netlab up pair
sudo ip -n h1 -6 addr show dev eth0
```

```text
2: eth0@if2: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP group default qlen 1000
    inet6 fe80::8c3e:51ff:fe2a:7d10/64 scope link
       valid_lft forever preferred_lft forever
```

The namespace already has a link-local address, built from the veth's random MAC. Now add static ULA addresses (`-n h1` runs `ip` inside namespace `h1`; it is short for `ip netns exec h1 ip ...`):

```bash
sudo ip -n h1 addr add fd00:6:0:12::1/64 dev eth0
sudo ip -n h2 addr add fd00:6:0:12::2/64 dev eth0
sudo ip -n h1 -6 addr show dev eth0 scope global
```

```text
2: eth0@if2: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP group default qlen 1000
    inet6 fd00:6:0:12::1/64 scope global tentative
       valid_lft forever preferred_lft forever
```

`tentative` means Duplicate Address Detection is still running. Run the command again after a second and the word disappears. Now test reachability and look at the neighbour cache:

```bash
sudo ip netns exec h1 ping -c 3 fd00:6:0:12::2
sudo ip -n h1 -6 neigh show
```

```text
PING fd00:6:0:12::2 (fd00:6:0:12::2) 56 data bytes
64 bytes from fd00:6:0:12::2: icmp_seq=1 ttl=64 time=0.081 ms
64 bytes from fd00:6:0:12::2: icmp_seq=2 ttl=64 time=0.052 ms
64 bytes from fd00:6:0:12::2: icmp_seq=3 ttl=64 time=0.049 ms

--- fd00:6:0:12::2 ping statistics ---
3 packets transmitted, 3 received, 0% packet loss, time 2046ms
rtt min/avg/max/mdev = 0.049/0.060/0.081/0.014 ms
fd00:6:0:12::2 dev eth0 lladdr 6a:d1:0c:44:93:5e REACHABLE
```

The ping on Ubuntu 24.04 (iputils) chooses IPv6 automatically when given an IPv6 address; `ping -6` forces it when you give a hostname. The neighbour entry was created by an NS/NA exchange, not by ARP.

### 7.4 Watch Neighbor Discovery in a capture

Flush the cache so `h1` has to ask again, capture on `h2`, and ping once from a second terminal:

```bash
# terminal 1
sudo ip -n h1 -6 neigh flush dev eth0
sudo ip netns exec h2 tcpdump -ni eth0 -c 4 icmp6
# terminal 2
sudo ip netns exec h1 ping -c 1 fd00:6:0:12::2
```

```text
listening on eth0, link-type EN10MB (Ethernet), snapshot length 262144 bytes
10:15:02.114201 IP6 fd00:6:0:12::1 > ff02::1:ff00:2: ICMP6, neighbor solicitation, who has fd00:6:0:12::2, length 32
10:15:02.114233 IP6 fd00:6:0:12::2 > fd00:6:0:12::1: ICMP6, neighbor advertisement, tgt is fd00:6:0:12::2, length 32
10:15:02.114240 IP6 fd00:6:0:12::1 > fd00:6:0:12::2: ICMP6, echo request, id 4113, seq 1, length 64
10:15:02.114251 IP6 fd00:6:0:12::2 > fd00:6:0:12::1: ICMP6, echo reply, id 4113, seq 1, length 64
4 packets captured
```

Read the first line carefully: the solicitation goes to `ff02::1:ff00:2`, the solicited-node group made from the last 24 bits of `fd00:6:0:12::2`. Depending on timing, `h2` may also send its own NS back to `h1` to confirm the path, which is normal.

### 7.5 One service, two stacks

Start a small web server in `h2` listening on the IPv6 "any" address `::`, then look at its socket with `ss`:

```bash
sudo ip netns exec h2 python3 -m http.server 8080 --bind :: >/tmp/h2-http.log 2>&1 &
sudo ip netns exec h2 ss -ltn
```

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
LISTEN 0      5                  *:8080            *:*
```

`ss -l` lists listening sockets, `-t` TCP only, `-n` numbers instead of names. The local address `*:8080` means one **dual-stack** socket that accepts both IPv4 and IPv6. (A socket that accepts IPv6 only shows as `[::]:8080`; one that accepts IPv4 only shows as `0.0.0.0:8080`.) Now connect over each stack from `h1`:

```bash
sudo ip netns exec h1 curl -6 -s -o /dev/null -w '%{http_code} via %{remote_ip}\n' 'http://[fd00:6:0:12::2]:8080/'
sudo ip netns exec h1 curl -4 -s -o /dev/null -w '%{http_code} via %{remote_ip}\n' 'http://10.0.12.2:8080/'
cat /tmp/h2-http.log
```

```text
200 via fd00:6:0:12::2
200 via 10.0.12.2
Serving HTTP on :: port 8080 (http://[::]:8080/) ...
fd00:6:0:12::1 - - [12/Nov/2026 10:16:40] "GET / HTTP/1.1" 200 -
::ffff:10.0.12.1 - - [12/Nov/2026 10:16:41] "GET / HTTP/1.1" 200 -
```

The second log line is worth understanding: the IPv4 client appears as `::ffff:10.0.12.1`, an **IPv4-mapped IPv6 address**. A dual-stack socket represents IPv4 peers that way. Log parsers and allow-lists that expect plain `10.0.12.1` can be surprised by it.

Clean up. Deleting a namespace does not stop programs running inside it, so stop the server first:

```bash
sudo ip netns pids h2 | xargs -r sudo kill
sudo netlab down pair
```

**Common errors:** `connect: Cannot assign requested address` or `bind: Cannot assign requested address` right after adding an address means DAD has not finished; wait a second. `ping: connect: Network is unreachable` means there is no IPv6 route for that destination (`ip -6 route`). A `curl` error about a bad URL or port number usually means you forgot the square brackets around the IPv6 address in the URL. `Invalid argument` when pinging an `fe80::` address means you left out the zone index (`%eth0`).

## 8. Hands-on lab

The full lab is in [`../labs/LAB06_Run_A_Dual_Stack_Network/README.md`](../labs/LAB06_Run_A_Dual_Stack_Network/README.md). Summary:

- **Objective:** turn an IPv4-only routed namespace network into a dual-stack one, using router advertisements instead of static host addresses.
- **Environment and cost:** the `ubu1` VM with netlab; free; about 45 minutes.
- **You will:** build the lab topology (`h1`, `r1`, `h2`, IPv4 already working); start a capture; configure and start `radvd` in `r1`; watch the RS/RA/NS/NA exchange; confirm each host built a predictable SLAAC address and a default route via the router's link-local address; start a web server on `h2` and reach it from `h1` over both IPv4 and IPv6.
- **Validation:** `check.sh` confirms `radvd` runs in `r1`, both hosts have their SLAAC addresses and RA-learned default routes, IPv4 and IPv6 pings succeed in both directions, the capture contains a router advertisement, and the web server answers over both stacks.

**Browser practice:** the DRILL-SUBNET exercises on this lesson's page drill IPv6 compression, expansion, address types and /48-/56-/64 subnetting with instant feedback.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| A host has only an `fe80::` address | No router advertisement arrived: no router, `radvd` not running, or RA blocked by a firewall | Check `radvd` is running on the router and capture `icmp6` on the host's link; allow ICMPv6 types 133-136 |
| Router runs `radvd` but hosts get no default route | The RA's router lifetime is 0 (`AdvDefaultLifetime 0`), so hosts must not use it as a gateway | Check `router lifetime` in `tcpdump -vv`; fix the radvd setting; also make sure IPv6 forwarding is on in the router |
| A host that forwards packets ignores RAs | Linux ignores RAs when forwarding is on, unless `accept_ra=2` | Set `net.ipv6.conf.<if>.accept_ra=2` on hosts that must both route and autoconfigure |
| Address shows `tentative` and pings fail | DAD has not finished | Wait about one second |
| Address shows `dadfailed` | Another host already uses the address | Find the duplicate (`ip -6 neigh`, capture NS/NA); change one of them |
| `ping fe80::...` fails with "Invalid argument" | Link-local needs a zone | Add `%eth0` |
| Works with IPv4, hangs with IPv6 on large transfers | Packet Too Big messages blocked (PMTUD black hole) | Allow ICMPv6 type 2 end to end; check tunnel MTUs |
| Service reachable over IPv4 only | Listener bound to `0.0.0.0`, no AAAA record, or no IPv6 firewall rule | `ss -ltn` (look for `*:` or `[::]:`), `dig AAAA`, check IPv6 rules |
| Log shows `::ffff:10.x.x.x` client addresses | Dual-stack socket reporting IPv4 peers as mapped addresses | Expected; normalise in the log parser if needed |
| Interface identifier changes every day | Temporary (privacy) addresses | Expected for outgoing traffic; use the stable address for servers or configure a static one |

**Production habits:** test both stacks explicitly (`curl -4`, `curl -6`); give servers static or DHCPv6-reserved addresses rather than relying on EUI-64; and when a firewall template touches ICMP, read it for ICMPv6 types before it ships.

## 10. Best practices

- **Plan IPv6 like IPv4 but simpler:** a /48 per site (or per organisation in a lab), a /64 per VLAN, and never a LAN smaller than /64. Put meaning in the subnet ID (site, VLAN) so addresses are readable.
- **Use canonical lowercase compressed form** (RFC 5952) in documentation, configuration and monitoring, so searches and comparisons work.
- **Generate a random ULA prefix** for private IPv6 networks instead of `fd00::/48`; the simple prefixes in this course are only for readability.
- **Filter ICMPv6 by type, never wholesale.** Keep NDP, Packet Too Big, Time Exceeded and Destination Unreachable.
- **Treat IPv6 as a first-class path:** every firewall change, monitoring check and runbook covers both stacks. An untested IPv6 path is a future outage hidden by Happy Eyeballs.
- **Prefer dual stack now, IPv6-only where you control both ends**, and expect NAT64 when clients are on IPv6-only mobile networks.

## 11. Knowledge check

1. **(Multiple choice)** Which is the canonical compressed form of `2001:0db8:0000:0000:0001:0000:0000:0000`?
   a) `2001:db8::1::` b) `2001:db8::1:0:0:0` c) `2001:db8:0:0:1::` d) `2001:db8::1:0:0:0:0`
2. **(Calculation)** Expand `fd00:6:0:2::1` to its full eight-group form.
3. **(Classification)** Name the type of each address: `fe80::1c2b:3aff:fe11:2`, `2a02:c7f:1234::5`, `fd5e:91a2:7c00:4::20`, `ff02::2`.
4. **(Calculation)** Brewbase receives `2001:db8:4b00::/48`. How many /64 subnets does it contain, and what is the 31st /64 (counting the first as subnet 0, so the one with subnet ID 30)?
5. **(Calculation)** A host has MAC address `02:00:00:06:02:10` and receives an RA for `fd00:6:0:2::/64`. What SLAAC address does it build with modified EUI-64, and what solicited-node group does it join for that address?
6. **(Conceptual)** Compare how an IPv4 host and an IPv6 host find (a) the MAC address of a neighbour and (b) their default router.
7. **(Conceptual)** An RA has the M flag set. What does that tell hosts, and where will they still get their default route from?
8. **(Scenario)** A colleague proposes "drop all ICMP and ICMPv6 at the data-centre edge". Give two concrete things that would break for IPv6 and suggest a better rule.
9. **(Scenario)** A website has A and AAAA records. The IPv6 route to it is broken, yet users report no problem in browsers. Explain why, and how you would detect the fault.
10. **(Practical)** On a namespace host you run `ss -ltn` and see `0.0.0.0:8080`. A client using `curl -6` fails. What is wrong and how would you fix it?

Answers with explanations: [`../exercises/L06_answers.md`](../exercises/L06_answers.md)

## 12. Practical assignment

**Make the Brewbase "shop" network dual stack and prove it.** Using netlab, build a topology of your own design (or extend the lab topology) with a router namespace and **two shop LANs**: tills and staff. Use IPv4 subnets from `10.6.0.0/16` and IPv6 /64s from `fd00:6::/48`.

**Requirements:**
1. Write an address plan table: for each LAN, the IPv4 subnet, the IPv6 /64 and the router's addresses on both stacks. Make the IPv6 subnet ID meaningful (for example `0:10` for tills, `0:20` for staff) and check every prefix with Python's `ipaddress`.
2. Configure `radvd` so hosts on both LANs use SLAAC; the router gets static addresses.
3. Run a web server on the tills LAN host that listens on both stacks.
4. Prove from the staff host: IPv4 ping, IPv6 ping, `curl -4` and `curl -6` to the tills server; show the server's `ss -ltn` line.
5. Capture one Router Advertisement and one Neighbor Solicitation/Advertisement pair and explain, in your own words, each field you see in the RA (prefix, flags, router lifetime).

**Acceptance criteria:**
- The address plan has no overlaps, every IPv6 LAN is a /64 inside `fd00:6::/48`, and all addresses are written in canonical form.
- Hosts have SLAAC addresses and an RA-learned default route (`proto ra` in `ip -6 route`).
- All four reachability tests succeed and the evidence (commands and outputs) is included.
- The capture explanation correctly identifies the RA's source (link-local), destination and prefix information.

Hints (open only after a real attempt): [`../exercises/L06_hints.md`](../exercises/L06_hints.md) · Reference solution (open last): [`../exercises/L06_solution.md`](../exercises/L06_solution.md)

## 13. Lesson summary

- IPv6 addresses are 128 bits written as eight hex groups; drop leading zeros and replace the longest run of zero groups with `::` (once).
- LANs are /64; sites often get /48 and homes /56. There is no broadcast: multicast (`ff02::1`, `ff02::2`, solicited-node groups) replaces it.
- Address types by prefix: global `2000::/3`, link-local `fe80::/10` (always present), ULA `fd00::/8`, multicast `ff00::/8`, loopback `::1`.
- Neighbor Discovery (ICMPv6 RS, RA, NS, NA) replaces ARP and router discovery; DAD checks every address before use.
- Routers advertise prefixes and themselves; hosts build addresses with SLAAC (EUI-64, stable privacy or temporary IDs) or use DHCPv6 (stateless for options, stateful for addresses). The default route always comes from RAs.
- ICMPv6 is essential: NDP and Packet Too Big must pass any firewall.
- Dual stack runs both protocols side by side; Happy Eyeballs races IPv6 and IPv4 so a broken IPv6 path costs about 250 ms and can go unnoticed. IPv6-only networks reach IPv4 through NAT64/DNS64.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) (Larry Peterson & Bruce Davie): the internetworking chapters cover IPv6 addressing and autoconfiguration in more depth.
- [Cisco Networking Academy: Networking Basics](https://www.netacad.com/courses/networking-basics) (Cisco Networking Academy): IPv6 addressing modules with simulated practice; free registration required.
- [SubnettingPractice.com](https://subnettingpractice.com/) (SubnettingPractice.com): extra generated drills, including IPv6.
