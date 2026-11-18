# C04-L23 Knowledge check — answers

## Question 1
**True or false: "The lowest failing layer explains all higher-layer failures."**

**Answer: A — True; fix the lowest failing layer first.**

If layer 3 (route) fails, there is no IP path to the destination, so layers 4 through 7 (name, port, TLS, application) will all fail too. Investigating those layers before fixing layer 3 wastes time and produces misleading results. The correct action is to fix the lowest failing layer, re-run the entire checklist, and confirm that higher layers now pass on their own or reveal a second independent fault.

The other options are wrong: B (each layer fails independently) is incorrect because layers build on each other; C (only layers 1–4) has no basis — the principle applies across all seven; D (TLS failures can cause routing failures) reverses the dependency direction.

---

## Question 2
**What does `* * *` on a traceroute hop always mean?**

**Answer: D — The router at that hop does not send ICMP time-exceeded (or rate-limits it), so no conclusion can be drawn.**

`* * *` means no ICMP time-exceeded reply arrived within the timeout. This is normal for routers configured to not generate or rate-limit ICMP time-exceeded messages, which is a common hardening measure. It does not prove a firewall drop (A), link saturation (B), or real packet loss (C). Real loss would show as `* * *` at every hop *beyond* the problem point, not at exactly one hop. If a hop shows `* * *` but later hops respond normally, that hop is simply not generating ICMP time-exceeded and traffic is passing through it fine.

---

## Question 3
**Which tool shows per-hop loss and latency over many rounds, not just one pass?**

**Answer: C — `mtr`**

`mtr` (Matt's Traceroute) combines `ping` and `traceroute`: it sends many probe packets to each hop over time and reports running statistics — minimum, average, maximum, and standard deviation of round-trip time, plus the percentage of probes lost at each hop. This makes it possible to distinguish ICMP rate limiting (loss at one hop that does not appear at later hops) from real packet loss (loss that propagates to all subsequent hops).

`ping` (A) measures round-trip to a single destination only. `traceroute` (B) makes one pass and shows each hop once. `tcpdump` (D) captures traffic but does not synthesise per-hop statistics.

---

## Question 4
**A TCP connection attempt to port 443 returns "Connection refused" immediately (not a timeout). What does this prove about the firewall?**

**Answer: B — The firewall is passing the SYN — the port is reachable but nothing is listening (or the target is sending a TCP reset).**

"Connection refused" (immediate failure) means a TCP RST was received. A TCP RST is sent by the destination's kernel when no process is listening on that port, or by an explicit firewall reject rule. Either way, the RST travels back over the network, which means IP reachability is working and the firewall is permitting the packet to reach (and RST to return from) the destination.

A firewall that *drops* the packet (A) produces a timeout, not a refused error, because nothing is sent back. Options C and D (saturated counters, expired certificate) are unrelated to a "Connection refused" error.

---

## Question 5
**What does `arping -D -I eth0 10.23.1.10` check?**

**Answer: B — Whether any other host on the segment is using the same IP address (duplicate address detection).**

The `-D` flag puts `arping` in "duplicate address detection" mode. It sends an ARP request for the given IP address from the IP address `0.0.0.0` (the probe format used in DHCP DAD). If any other host replies — meaning another machine claims that IP — `arping` prints the reply and exits with a non-zero status. This is the standard way to test for duplicate IPs on a segment.

It has nothing to do with routing (A), cache staleness in the sense of a timer (C), or port 53 (D).

---

## Question 6
**A device shows the address 169.254.147.23/16. What most likely caused this?**

**Answer: C — The device received no DHCP response and self-assigned an APIPA address.**

169.254.0.0/16 is the **Automatic Private IP Addressing (APIPA)** range defined in RFC 3927. When a device is configured to use DHCP but receives no DHCP offer after repeated attempts, it self-assigns a random address in this range so it can communicate on the local segment. The address is not routable and no default gateway is set, so the device cannot reach anything beyond the local link.

A (deliberately assigned link-local) is possible in theory but rare in practice. B (IPv6 SLAAC) generates addresses starting with `fe80::`, not 169.254. D (a /16 misconfiguration) would be an unusual admin error and would still result in a routable address in the device's intended subnet.

---

## Question 7
**What does `ss -ltnp` show that the older `netstat -tlnp` command does not?**

**Answer: B — The modern kernel socket statistics, including process names, without requiring a separate `/proc` lookup for each socket (faster on systems with many connections).**

`ss` reads directly from the kernel's internal socket tables via netlink, which is faster than `netstat`'s approach of walking `/proc/net/tcp` and doing a `/proc/PID/fd` lookup for each socket. On a system with thousands of connections, `netstat` can take many seconds while `ss` is nearly instantaneous. Both tools require root (or `CAP_NET_ADMIN`) to show process names (option C is therefore misleading). Both work outside containers (D is wrong). The output format differs slightly but the fundamental information is the same (A is therefore also incorrect — `ss` is not "nothing different", it is faster and uses a modern kernel interface).

---

## Question 8
**You receive a ticket saying "the network is broken in Shop 5". What is your first step?**

**Answer: C — Ask the four triage questions and reproduce the symptom from Shop 5.**

Before touching a terminal, spend two minutes on triage: *what* fails exactly (which URL, which error text), *for whom* (one till, all tills, one shop, all shops), *since when* (constant or new), and *what changed* (deployments, firewall pushes, new devices). Then reproduce the failure from Shop 5 itself, writing down the exact command and its output. That command becomes your verification test.

Restarting the router (A) destroys evidence and changes something before you know what is wrong. Running `tcpdump` on the uplink (B) may be useful later but generates noise before you know which layer to focus on. Checking the firewall log (D) is a reasonable second step once triage suggests a firewall change is involved, but it is not the first step for an unknown fault.
