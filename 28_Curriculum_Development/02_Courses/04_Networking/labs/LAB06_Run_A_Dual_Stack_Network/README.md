# C04-LAB06 Run a dual-stack network

> Lesson: [C04-L06 IPv6 and dual stack](../../lessons/L06_IPv6_And_Dual_Stack.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft (scripts written, not yet executed on a VM or in CI)

## Objective

Add IPv6 to a working IPv4 namespace network without configuring a single host address by hand: run `radvd` on the router so hosts configure themselves with SLAAC, watch Neighbor Discovery in a capture, and prove one service answers on both stacks.

## Environment and cost

The course VM `ubu1` (Ubuntu Server 24.04) with netlab installed (C04-L02). Free. `setup.sh` installs `radvd`, `tcpdump`, `curl` and `python3` if they are missing.

## Prerequisites

Lesson C04-L06 sections 4.4-4.6 and 7. You can run netlab and `ip -n` commands (C04-L02).

## Tools and versions

| Tool | Package (Ubuntu 24.04) | Used for |
|---|---|---|
| `ip`, `ss` | iproute2 | Addresses, routes, neighbours, sockets |
| `radvd` | radvd | Sending Router Advertisements from `r1` |
| `tcpdump` | tcpdump | Capturing ICMPv6 |
| `curl`, `python3` | curl, python3 | Test client and web server |

## What you will build

```text
 h1 eth0 ---------------- eth1  r1  eth2 ---------------- eth0 h2
 10.6.1.10/24         10.6.1.1/24     10.6.2.1/24         10.6.2.10/24
 SLAAC in             fd00:6:0:1::1   fd00:6:0:2::1       SLAAC in
 fd00:6:0:1::/64      radvd advertises both prefixes      fd00:6:0:2::/64; web server :8080
```

The topology file `files/dualstack.sh` fixes the hosts' MAC addresses (`02:00:00:06:01:10` and `02:00:00:06:02:10`) so you can predict their SLAAC addresses.

## Steps

Work in a copy of this lab folder on `ubu1`. Every command runs on `ubu1`; most need `sudo`.

### Step 1: build the starting network

```bash
sudo bash setup.sh
```

```text
netlab: topology 'dualstack' is up. Nodes: r1 h1 h2
setup: IPv4 is configured; hosts have only link-local IPv6 until radvd runs in r1.
```

`setup.sh` runs `sudo NETLAB_TOPOLOGY_PATH="$PWD/files" netlab up dualstack` for you. If it fails with "a namespace called 'h1' already exists", another topology is still up: run `sudo netlab reset` and try again.

### Step 2: predict, then look

Before looking, work out on paper `h1`'s link-local address and the SLAAC address it will build in `fd00:6:0:1::/64` (lesson section 4.6). Then:

```bash
sudo ip -n h1 -6 addr show dev eth0
sudo ip -n h1 -6 route show
sudo ip netns exec h1 ping -c 2 10.6.2.10
```

```text
2: eth0@if3: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP group default qlen 1000
    inet6 fe80::ff:fe06:110/64 scope link
       valid_lft forever preferred_lft forever
fe80::/64 dev eth0 proto kernel metric 256 pref medium
...
2 packets transmitted, 2 received, 0% packet loss
```

**Why:** IPv4 already works. IPv6 has only the automatic link-local address and a link-local route: there is no global address and no IPv6 default route, because no router has advertised itself. (The `@if3` index may differ.)

### Step 3: start a capture on h1

In a **second terminal**:

```bash
sudo ip netns exec h1 tcpdump -U -ni eth0 -w /tmp/lab06-nd.pcap icmp6
```

Leave it running. The file must be in `/tmp` and end in `.pcap`, because Ubuntu's tcpdump drops root privileges and is confined by AppArmor. `-U` writes each packet immediately.

### Step 4: write the radvd configuration

Back in the first terminal, run `mkdir -p ~/lab06` and create `~/lab06/radvd.conf` with one `interface` block per router interface. Use `files/radvd.conf` only if you get stuck; try first:

```text
interface eth1 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix fd00:6:0:1::/64 {
        AdvOnLink on;
        AdvAutonomous on;
    };
};
```

Add a matching `eth2` block for `fd00:6:0:2::/64`. **Why:** `AdvSendAdvert` turns RAs on; `AdvAutonomous` sets the A flag that allows SLAAC; `AdvOnLink` sets the L flag; the short intervals make RAs arrive every few seconds instead of every few minutes.

### Step 5: start radvd inside r1

```bash
chmod 644 ~/lab06/radvd.conf
sudo mkdir -p /run/lab06
sudo ip netns exec r1 radvd -C ~/lab06/radvd.conf -p /run/lab06/radvd.pid
sudo ip netns exec r1 sysctl net.ipv6.conf.all.forwarding
```

```text
net.ipv6.conf.all.forwarding = 1
```

`-C` is the config file and `-p` the PID file. radvd puts itself in the background and logs to syslog (`journalctl -t radvd`). It refuses a world-writable config file, and it warns if IPv6 forwarding is off: a box that does not forward should not advertise itself as a router, because hosts would send it traffic it then drops.

### Step 6: watch SLAAC happen

Wait about five seconds, then:

```bash
sudo ip -n h1 -6 addr show dev eth0
sudo ip -n h1 -6 route show default
```

```text
2: eth0@if3: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP group default qlen 1000
    inet6 fd00:6:0:1:0:ff:fe06:110/64 scope global dynamic mngtmpaddr
       valid_lft 86394sec preferred_lft 14394sec
    inet6 fe80::ff:fe06:110/64 scope link
       valid_lft forever preferred_lft forever
default via fe80::ff:fe06:101 dev eth0 proto ra metric 1024 expires 28sec hoplimit 64 pref medium
```

**Why:** the RA gave `h1` the prefix; `h1` appended its EUI-64 interface identifier. `dynamic` means the address has lifetimes from the RA; `proto ra` means the route was learned from an advertisement, and its next hop is `r1`'s **link-local** address. Compare these with your prediction from step 2. Check `h2` the same way: it should have `fd00:6:0:2:0:ff:fe06:210`.

### Step 7: read the capture

Stop tcpdump in the second terminal (Ctrl+C), then read the file with details:

```bash
sudo tcpdump -vv -nr /tmp/lab06-nd.pcap | less
```

Find, and note the frame times of: (a) a **router advertisement** from `fe80::ff:fe06:101` to `ff02::1` with `prefix info option ... fd00:6:0:1::/64, Flags [onlink, auto]`; (b) a **neighbor solicitation** sent from `::` (DAD for `h1`'s new address). If you want an NS/NA pair for address resolution, restart the capture, run `sudo ip -n h1 -6 neigh flush dev eth0`, ping `fd00:6:0:1::1` once from `h1`, and look again.

`check.sh` looks for a router advertisement in `/tmp/lab06-nd.pcap`, so keep that file (if you restarted the capture, make sure the new file still contains an RA; with 3-10 second intervals it will).

### Step 8: test both stacks and start a service

```bash
sudo ip netns exec h1 ping -c 2 fd00:6:0:2:0:ff:fe06:210
sudo mkdir -p /run/lab06/www && echo "Brewbase shop server h2" | sudo tee /run/lab06/www/index.html
sudo ip netns exec h2 python3 -m http.server 8080 --bind :: --directory /run/lab06/www >/tmp/lab06-http.log 2>&1 &
sudo ip netns exec h2 ss -ltn
sudo ip netns exec h1 curl -4 http://10.6.2.10:8080/
sudo ip netns exec h1 curl -6 'http://[fd00:6:0:2:0:ff:fe06:210]:8080/'
```

```text
2 packets transmitted, 2 received, 0% packet loss ...
State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
LISTEN 0      5                  *:8080            *:*
Brewbase shop server h2
Brewbase shop server h2
```

**Why:** `*:8080` is one dual-stack socket. The IPv6 ping crosses `r1`, which forwards IPv6 because netlab set `net.ipv6.conf.all.forwarding=1`. Look at `/tmp/lab06-http.log`: the IPv4 request appears as `::ffff:10.6.1.10`.

## Validation

```bash
sudo bash check.sh
```

`check.sh` checks that: radvd runs inside `r1`; `h1` and `h2` have their predicted SLAAC addresses (not tentative) and an RA-learned default route; IPv4 and IPv6 pings work in both directions; `/tmp/lab06-nd.pcap` contains a router advertisement; something listens on TCP 8080 in `h2`; and the web server returns HTTP 200 over IPv4 and IPv6. Every line should start with `PASS`, ending with `RESULT: all checks passed`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| radvd exits at once; `journalctl -t radvd` mentions permissions | Config file is world-writable | `chmod 644 ~/lab06/radvd.conf` |
| radvd: "pid file ... already exists" / another radvd is running | An earlier radvd is still running | `sudo ip netns pids r1 \| xargs -r sudo kill`, then start again |
| Hosts never get a global address | radvd not running, wrong interface name in the config, or capture shows no RA | Check `sudo ip netns pids r1`; interface names are `eth1`/`eth2` inside `r1` |
| Address present but no default route | RA router lifetime is 0 (`AdvDefaultLifetime 0` in the config) | Remove that setting and restart radvd; check `router lifetime` in `tcpdump -vv` |
| SLAAC address differs from your prediction | You forgot to flip the U/L bit, or the MAC is not the fixed one | Recalculate; check `ip -n h1 link show eth0` |
| `tcpdump: ... Permission denied` writing the file | File outside `/tmp` or without `.pcap` | Use `/tmp/lab06-nd.pcap` |
| `curl -6` fails, `curl -4` works | Server bound to `0.0.0.0` | Restart it with `--bind ::` |

## Cleanup

```bash
sudo bash cleanup.sh
rm -rf ~/lab06
```

`cleanup.sh` stops every process inside `r1`, `h1` and `h2` (deleting a namespace does not stop its processes), runs `netlab down dualstack`, and removes `/run/lab06` and the capture.

## Stretch goals

- Turn on temporary addresses in `h1` (`sudo ip netns exec h1 sysctl -w net.ipv6.conf.eth0.use_tempaddr=2`, then restart radvd) and find the new `temporary` address. Which address does `curl` now use as its source? (`ip -6 route get` tells you.)
- Add `RDNSS fd00:6:0:1::53 { };` inside the `eth1` block and find the RDNSS option in a new capture.
- Set `AdvManagedFlag on;` and observe the M flag in the RA. Hosts keep SLAAC addresses because the A flag is still set, but now they would also ask DHCPv6.
