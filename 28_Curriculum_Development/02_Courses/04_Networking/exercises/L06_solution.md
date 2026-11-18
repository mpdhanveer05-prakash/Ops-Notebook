# C04-L06 Practical assignment: reference solution

Open only after you have a complete answer of your own. Commands are for Ubuntu Server 24.04 (`ubu1`) with netlab; this solution has not yet been executed on a VM.

## 1. Address plan

| LAN | IPv4 subnet | IPv6 /64 | Router (r1) | Host |
|---|---|---|---|---|
| Tills | `10.6.10.0/24` | `fd00:6:0:10::/64` | `eth1` `10.6.10.1`, `fd00:6:0:10::1` | `h1` `10.6.10.10`, SLAAC |
| Staff | `10.6.20.0/24` | `fd00:6:0:20::/64` | `eth2` `10.6.20.1`, `fd00:6:0:20::1` | `h2` `10.6.20.10`, SLAAC |

All four prefixes were checked with `ipaddress ... subnet_of()` against `10.6.0.0/16` and `fd00:6::/48`. Subnet IDs `10` and `20` echo the IPv4 third octet so the plan is easy to read (they are hex in IPv6, which is fine: they only need to be unique).

## 2. Topology `shop6.sh`

```bash
# summary: dual-stack Brewbase shop with tills and staff LANs (C04-L06 assignment)
nl_node r1
nl_node h1
nl_node h2
nl_link h1 eth0 r1 eth1
nl_link h2 eth0 r1 eth2
nl_addr r1 eth1 10.6.10.1/24
nl_addr r1 eth2 10.6.20.1/24
nl_addr h1 eth0 10.6.10.10/24
nl_addr h2 eth0 10.6.20.10/24
ip -n r1 addr add fd00:6:0:10::1/64 dev eth1 nodad
ip -n r1 addr add fd00:6:0:20::1/64 dev eth2 nodad
nl_forwarding r1
nl_route h1 default 10.6.10.1
nl_route h2 default 10.6.20.1
```

`nodad` skips Duplicate Address Detection for the router's static addresses, which is safe in a lab where nothing else can use them.

## 3. `radvd-shop6.conf`

```text
interface eth1 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix fd00:6:0:10::/64 {
        AdvOnLink on;
        AdvAutonomous on;
    };
};
interface eth2 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix fd00:6:0:20::/64 {
        AdvOnLink on;
        AdvAutonomous on;
    };
};
```

## 4. Commands

```bash
sudo netlab down dualstack 2>/dev/null || true
sudo NETLAB_TOPOLOGY_PATH="$PWD" netlab up shop6
sudo mkdir -p /run/shop6
sudo ip netns exec r1 radvd -C "$PWD/radvd-shop6.conf" -p /run/shop6/radvd.pid
sleep 5
sudo ip -n h1 -6 addr show dev eth0 scope global
sudo ip -n h1 -6 route show default
sudo ip netns exec h1 python3 -m http.server 8080 --bind :: >/tmp/shop6-http.log 2>&1 &
sudo ip netns exec h1 ss -ltn
sudo ip netns exec h2 ping -c 2 10.6.10.10
sudo ip netns exec h2 ping -c 2 fd00:6:0:10:0:ff:fe06:110   # use the address h1 actually built
sudo ip netns exec h2 curl -4 -s -o /dev/null -w '%{http_code}\n' http://10.6.10.10:8080/
sudo ip netns exec h2 curl -6 -s -o /dev/null -w '%{http_code}\n' 'http://[<h1 SLAAC address>]:8080/'
```

If you copied the lab's fixed MAC addresses, `h1` builds `fd00:6:0:10:0:ff:fe06:110`; with random veth MACs the interface identifier differs, so read it from `ip addr` and use that.

Expected evidence (abridged, not captured on a VM):

```text
inet6 fd00:6:0:10:0:ff:fe06:110/64 scope global dynamic mngtmpaddr
default via fe80::ff:fe06:101 dev eth0 proto ra metric 1024 expires 29sec hoplimit 64 pref medium
LISTEN 0      5                  *:8080            *:*
200
200
```

## 5. Reading the Router Advertisement

`tcpdump -vv` shows something like:

```text
IP6 (hlim 255, next-header ICMPv6 (58) payload length: 56) fe80::ff:fe06:101 > ff02::1: [icmp6 sum ok] ICMP6, router advertisement, length 56
	hop limit 64, Flags [none], pref medium, router lifetime 30s, reachable time 0ms, retrans timer 0ms
	  source link-address option (1), length 8 (1): 02:00:00:06:01:01
	  prefix info option (3), length 32 (4): fd00:6:0:10::/64, Flags [onlink, auto], valid time 86400s, pref. time 14400s
```

- **Source** is the router's link-local address: that is what hosts install as their default gateway.
- **Destination** `ff02::1`: all nodes on the link (an unsolicited RA, or a reply to an RS).
- **Hop limit 255**: NDP messages must arrive with 255, which proves they came from the local link and were not forwarded by a router.
- **Flags [none]**: M=0 and O=0, so no DHCPv6; hosts use SLAAC.
- **Router lifetime 30 s**: radvd's default of three times `MaxRtrAdvInterval`; a non-zero value means "use me as a default router".
- **Prefix option**: `onlink` (L flag) and `auto` (A flag) tell hosts the prefix is directly reachable and that they may build addresses from it. radvd's default valid and preferred lifetimes are 86,400 s and 14,400 s.

## 6. Cleanup

```bash
for n in r1 h1 h2; do sudo ip netns pids $n | xargs -r sudo kill; done
sudo netlab down shop6
```

## Marking notes

- The most common error is putting the subnet ID in the third group (`fd00:6:10::/64`); that is outside `fd00:6::/48` and fails criterion 1.
- Accept DHCPv6-free designs only; stateful DHCPv6 is not required. Accept static IPv6 host addresses only if SLAAC is also demonstrated.
- The capture explanation must name the link-local source and the A/L flags; lifetimes may differ if the learner changed radvd settings.
