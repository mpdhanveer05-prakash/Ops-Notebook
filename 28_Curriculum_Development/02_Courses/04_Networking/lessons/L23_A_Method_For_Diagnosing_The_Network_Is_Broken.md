---
id: C04-L23
course: C04
module: C04-M7
title: "A method for diagnosing 'the network is broken'"
level: intermediate
type: hands-on
estimated_minutes: 240
prerequisites: [C04-L22, C04-L20, C04-L13]
environment: local-vm
cost: "Free"
tools: ["The Ubuntu Server 24.04 lab VM ubu1 with netlab (C04-L02)", "iproute2 (ip, ss)", "iputils ping, traceroute, arping", "dig (dnsutils)", "curl 8.5", "openssl 3.0 (s_client)", "tcpdump", "nftables (nft)", "dnsmasq-base and HAProxy 2.8 (run inside the lab network)", "Windows 11 PowerShell (Test-NetConnection, Resolve-DnsName, tracert, pathping) for comparison"]
diagrams: [C04-D25]
labs: [C04-LAB23]
browser: {runtime: simulation, mode: practice, engine: SIM-NET}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# A method for diagnosing 'the network is broken'

## 1. Lesson introduction

It is 07:40. Shop 7 opens at 08:00. The manager sends one line: *"The network is broken. The tills can't open the ordering site."*

That sentence contains almost no information. "The network" could mean a cable, an address, a router, a DNS record, a firewall rule, a certificate or the application itself. "Broken" could mean nothing loads, something loads slowly, or one page fails while others work. You have twenty minutes.

Two engineers get the same ticket. The first restarts the shop router, then the load balancer, then asks someone to reboot the tills. Each restart destroys evidence and changes several things at once. Sometimes it works, and nobody learns why. The second engineer asks four questions, reproduces the failure from a till, then tests one layer at a time from the bottom up until one test fails. That failing test names the layer; a half-split along the path names the box; one change fixes it; and her notes already contain the timeline for the incident note.

Over the last 22 lessons you learned every layer that a request crosses: links and ARP, addresses and masks, routing, NAT, firewalls, DNS, DHCP, TCP, HTTP, TLS, VPNs, load balancers, CDNs and packet capture. This lesson turns that knowledge into a **method**: a fixed order of questions, the tool that answers each one, and the fingerprints of the faults that cause most real incidents. Then you practise it in the **gauntlet**: a Brewbase network on your lab VM with eight faults that a script injects one (or several) at a time.

**The problem this lesson solves:** knowing how networks work is not the same as being able to find what is wrong with one under time pressure. A method makes your speed depend on discipline rather than luck, and gives you the evidence that an incident note, a colleague or a change review will ask for.

## 2. Prerequisites

You need:

- **C04-L22** (packet capture): `tcpdump` filters and what a capture at each point of a path can and cannot see.
- **C04-L20** (HAProxy): health checks, the stats page, and what 502, 503 and 504 prove.
- **C04-L13** (DHCP): DORA, pools, leases and the 169.254.0.0/16 symptom.
- The rest of the course, because the gauntlet uses all of it: ARP (L03), masks (L04-L05), routing and `traceroute` (L07), firewalls (L10), TCP states (L11), DNS (L12), HTTP and `curl -v` (L14), TLS and `openssl s_client` (L15), MTU and MSS (L17).
- The lab VM **ubu1** with netlab installed (C04-L02) and about 2 GB of free disk for the extra packages.

**Self-check:**
1. What does a client see when a firewall *drops* a TCP SYN, and what does it see when the firewall *rejects* it?
2. Which command shows which next hop a Linux router would use for a given destination?
3. A page's small requests succeed but large downloads hang across a VPN. Which lesson explained that pattern?

If any answer is shaky, revisit L10 section 4, L07 section 7 and L17 section 4 before the lab.

## 3. Learning objectives

After this lesson you will be able to:

1. **Apply** a layered method (bottom-up, top-down, divide and conquer) to narrow a connectivity fault quickly.
2. **Select** the right tool for each question: `ip`, `ss`, `ping`, `mtr`, `dig`, `curl -v`, `openssl s_client`, `nc`, `tcpdump`, and their Windows equivalents.
3. **Diagnose and fix** multi-cause faults in an unfamiliar network under time pressure.
4. **Write** a concise incident note with timeline, evidence, root cause, fix and prevention.

## 4. Conceptual explanation

### 4.1 Why a method beats intuition

Intuition is pattern matching on past incidents. It is fast when the new fault looks like an old one and dangerous when it does not, because it tells you where to look *and* tempts you to stop looking once you find something odd. A **diagnostic method** is a fixed sequence of questions whose answers do not depend on your guess. It has three properties that matter during an incident:

- **Coverage.** Every layer is asked about, so a fault in a layer you did not suspect is still found.
- **Order.** Cheap, decisive tests come first, and each answer removes a large part of the search space.
- **Evidence.** Each step produces an observation you can write down ("`dig` returned 10.23.2.99"), which becomes the incident note and lets a colleague take over mid-incident.

You will still use intuition. The method decides *what to check next*; intuition helps you read the result.

### 4.2 Symptom-first triage

Before touching a terminal, spend two minutes on four questions. Together they are called **triage**: sorting out what kind of problem you have and how urgent it is.

| Question | Why it matters | Brewbase example |
|---|---|---|
| **What fails?** Exactly which action, which URL or port, which error text | The error text often names the layer: `Could not resolve host` is DNS, `Connection refused` is a port, `certificate has expired` is TLS | "Opening `https://shop.brewbase.test` on a till shows *connection timed out*" |
| **For whom?** One user, one shop, one network, everyone | Narrows the *scope*: a fault that hits only Shop 7 is not in the data centre's application | "Only Shop 7; Shop 3's tills work" |
| **Since when?** First failure time, constant or intermittent | Lines up with changes, deployments and certificate expiry dates; intermittent faults point to duplicates, flapping links or one bad backend in a pool | "Since 06:00 today, every attempt" |
| **What changed?** Deployments, firewall changes, new devices, certificate renewals, provider maintenance | Most incidents follow a change. The change log is the cheapest evidence there is | "Network team added a backup link last night" |

A **scope matrix** makes "for whom" concrete. Ask (or test) from at least two places:

| Test from | Works? | What it tells you |
|---|---|---|
| A till in Shop 7 | No | The symptom is real |
| A till in Shop 3 | Yes | The application and data centre are probably fine; suspect Shop 7's path |
| The load balancer itself (`curl https://127.0.0.1` on it) | Yes | The service works locally; the fault is between the shop and the load balancer |

Then **reproduce** the symptom yourself, from the same place as the user if possible, and record the exact command and output. That command becomes your **verification test**: you run it again after every change, and it is the last line of the incident note.

### 4.3 The layered checklist

You met a six-layer checklist for a single server in C01-L18. For a request that crosses a network, this course uses **seven layers**, ordered so that each depends on the ones before it:

| # | Layer | Question | Linux evidence (Ubuntu 24.04) | Windows evidence (PowerShell) | Healthy looks like |
|---|---|---|---|---|---|
| 1 | **Link** | Is the interface up, and can I reach my neighbour at layer 2? | `ip -br link`, `ip neigh`, `bridge fdb` | `Get-NetAdapter`, `Get-NetNeighbor` | `UP`; gateway's MAC in `REACHABLE` or `STALE` state |
| 2 | **Address** | Do I have the right address, mask and gateway, and am I the only one with this address? | `ip -br addr`, `ip route show default`, `arping -D` | `ipconfig /all`, `Get-NetIPConfiguration` | Address in the documented subnet; no 169.254.x.x; no duplicate replies |
| 3 | **Route** | Is there a path to the destination **and back**? | `ping`, `ip route get DEST`, `traceroute`, `mtr`, `tracepath` | `Test-NetConnection DEST -TraceRoute`, `tracert`, `pathping` | Replies come back; every router's `ip route get` points the same way in both directions |
| 4 | **Name** | Does the name resolve to the right address, from the resolver the client really uses? | `dig NAME`, `dig @SERVER NAME`, `resolvectl query NAME`, `getent hosts NAME` | `Resolve-DnsName NAME`, `Resolve-DnsName NAME -Server X` | The documented address; same answer from every resolver in use |
| 5 | **Port** | Can I open a TCP connection to the service port, and is something listening? | `nc -zv HOST PORT`, `curl -v telnet://HOST:PORT`, `ss -ltnp` on the server, `nft list ruleset` on firewalls | `Test-NetConnection HOST -Port 443` | `succeeded`/`Connected`; the service in `LISTEN` on the right address |
| 6 | **TLS** | Does the handshake complete with a certificate the client trusts, for this name, valid today? | `openssl s_client -connect HOST:443 -servername NAME`, `curl -v https://...` | Browser padlock details; `curl.exe -v https://...` (curl ships with Windows 11) | `Verify return code: 0 (ok)`; SAN contains the name; dates include today |
| 7 | **Application** | Does the service return the right status and the whole response? | `curl -sv URL`, `curl -w '%{http_code} %{size_download}'`, load-balancer stats and logs | `Invoke-WebRequest URL`, `curl.exe -v URL` | `200` with a complete body; all backends `UP` |

Three remarks make this table work in practice:

- **The lowest failing layer explains the layers above it.** If layer 3 fails (no path back), layers 4 to 7 will fail too. Fix layer 3 and re-test before you investigate anything higher.
- **"Healthy" needs a baseline.** You can only spot a wrong MTU or an odd route if you know what right looks like. Keep a diagram and a "known good" output for important paths (section 10).
- **These layers are a working model, not the OSI model.** They map onto it roughly (link = L1-L2, address and route = L3, port = L4, TLS and application = L5-L7), but name resolution gets its own step because in practice it fails so often.

### 4.4 Three ways to walk the layers

**Bottom-up** starts at layer 1 and climbs. It is thorough and suits a network you do not know or a symptom that gives no hint ("nothing works"). Its cost is time when the fault is high up.

**Top-down** starts at layer 7 with the user's own request and descends. It suits symptoms that already name a high layer: a `503` from the load balancer, a certificate warning. `curl -v` is a top-down tool: one command shows name resolution, the TCP connect, the TLS handshake and the HTTP status in order, so the *first line that goes wrong* tells you which layer to inspect.

**Divide and conquer** works along the *path* rather than the layers. A request from a till to the shop site crosses several boxes:

```text
h1 (till) -> sw1 -> r1 (shop router) -> WAN link -> r2 (DC router) -> sw2 -> lb1 (HAProxy) -> app1/app2
```

The **half-split technique** tests from (or captures at) a point near the middle. If the request is healthy when it reaches the midpoint, the fault is in the second half; if not, it is in the first. Each test halves the remaining path, so even a path of 16 hops needs only four tests (16 → 8 → 4 → 2 → 1). In the network above, the natural midpoint is r2: run `tcpdump` on r2 while a till retries, or send the same request from r2 itself.

In practice you combine them: `curl -v` from the user's machine (top-down) shows which layer fails; you then half-split the path to find *where* that layer fails; and when you reach a box you walk its layers bottom-up.

### 4.5 Choosing the tool

Each tool answers one question well. Using a tool for a question it cannot answer is a common source of wrong conclusions: a successful `ping` says nothing about TCP port 443, and a failed `ping` may only mean ICMP is filtered.

| Question | Linux | Windows | Watch out for |
|---|---|---|---|
| Interface and addresses | `ip -br link`, `ip -br addr` | `Get-NetIPConfiguration`, `ipconfig /all` | Two addresses on one interface (`secondary`) |
| Which route would be used? | `ip route get 10.23.2.10` | `Find-NetRoute -RemoteIPAddress 10.23.2.10` | Run it on **every** router, in **both** directions |
| Is there layer-3 reachability? | `ping -c 3 HOST` | `Test-NetConnection HOST` (ICMP) | ICMP may be filtered when TCP is not |
| Which hops does the path take? | `traceroute -n HOST`, `traceroute -T -p 443 HOST` (TCP), `tracepath HOST` (also reports path MTU) | `tracert -d HOST` | A `* * *` hop can be a router that does not send ICMP time-exceeded, not a failure |
| Where is loss or latency on the path? | `mtr -rwc 20 HOST` | `pathping -n HOST` | Loss at one hop that does not continue to later hops is ICMP rate limiting, not real loss |
| Path MTU | `ping -M do -s 1472 HOST`, `tracepath HOST` | `ping -f -l 1472 HOST` | 1472 + 8 (ICMP) + 20 (IP) = 1500 bytes |
| Name resolution | `dig NAME`, `dig @SERVER NAME +norecurse`, `resolvectl query NAME` | `Resolve-DnsName NAME [-Server X]` | `dig` bypasses `/etc/hosts` and nsswitch; `getent hosts NAME` does not |
| Is the TCP port reachable? | `nc -zv -w 3 HOST 443` | `Test-NetConnection HOST -Port 443` | "timed out" (dropped) is not "refused" (nothing listening or rejected) |
| What is listening on this server? | `ss -ltnp` | `Get-NetTCPConnection -State Listen` | Listening on `127.0.0.1` only is not listening for the network |
| TLS handshake and certificate | `openssl s_client -connect HOST:443 -servername NAME` | `curl.exe -v https://NAME` | Always pass `-servername` (SNI) or you may see a default certificate |
| Full HTTP request | `curl -sv URL`, `curl -o /dev/null -w '%{http_code}'` | `curl.exe -v URL`, `Invoke-WebRequest` | `--resolve NAME:443:IP` tests a specific backend without changing DNS |
| What is really on the wire? | `tcpdump -ni IF host X and port Y` | Wireshark, `pktmon` | Capture at two points to prove where packets disappear |
| Firewall counters | `nft list ruleset` (counters), `conntrack -L` | `Get-NetFirewallRule`, firewall log | Rules without a `counter` show nothing |

**Network namespaces:** in the lab every "machine" is a namespace. Prefix any command with `sudo ip netns exec NODE` to run it on that node, for example `sudo ip netns exec r2 ip route get 10.23.1.11`. `ip -n NODE ...` is a short form that works for `ip` commands only.

### 4.6 Classic faults and their fingerprints

A **fingerprint** is the combination of symptoms that points to one cause. These eight faults (and one bonus, port exhaustion) cause a large share of real network incidents. The gauntlet lab contains the first eight.

| Fault | What the client sees | Layer | Decisive evidence |
|---|---|---|---|
| **Wrong DNS record** | Timeout, `No route to host`, or a different site answers | 4 Name | `dig NAME` returns an address that is not the service's |
| **MTU black hole** | The TCP connect succeeds, then the TLS handshake or a large response hangs; small requests work, large ones never finish | 3 Route | `ping -M do -s 1472` fails silently while `-s 1372` works; no ICMP "fragmentation needed" arrives |
| **Asymmetric route** | Total timeout although each router "has a route"; traffic is visible going out, replies never arrive | 3 Route | `ip route get` on each router shows the return path using a different link; a capture sees replies on the unexpected interface |
| **Firewall drop** | Connect **times out** on one port while others work (a reject would give `Connection refused` at once) | 5 Port | Firewall rule counters increase while you retry; `tcpdump` sees SYNs arrive and nothing leave |
| **Duplicate IP / stale ARP** | Intermittent: some connections work, others are refused or hang; changes when ARP caches refresh | 1-2 Link/Address | `arping -D` gets a reply from another MAC; a router's `ip neigh` shows a MAC that is not the server's |
| **DHCP pool exhausted** | New devices get no address (or a 169.254.x.x address); existing devices still work | 2 Address | DHCP server log says `no address available`; lease file is full |
| **Load-balancer health check wrong** | Every request gets `503 Service Unavailable` from the load balancer although the apps run | 7 Application | LB stats show all servers `DOWN` with `L7STS/404`; the apps answer the real health path |
| **Expired certificate** | `certificate has expired` in curl, a browser warning, or a TLS alert in a capture | 6 TLS | `openssl s_client` shows `verify error:num=10:certificate has expired` and a `notAfter` date in the past |
| **Exhausted ports** (bonus) | New outbound connections fail with `Cannot assign requested address` or time out under load, then recover | 5 Port | `ss -s` shows tens of thousands of connections, many in `TIME_WAIT`; NAT or conntrack table full (`nf_conntrack: table full` in the kernel log) |

A few of these deserve a closer look, because their symptoms mislead.

**MTU black holes.** When a router must forward a packet bigger than the next link's MTU and the packet says "don't fragment", it drops it and sends an ICMP "fragmentation needed" message back to the sender, which then sends smaller packets (path MTU discovery, C04-L17). If a firewall blocks that ICMP message, the sender never learns. The TCP handshake and small requests fit, so the connection *looks* healthy; the first full-size data segment vanishes, and the transfer stalls. A TLS server's first flight (its certificate chain) is often bigger than one packet, so the stall frequently appears *during the TLS handshake* and is mistaken for a certificate problem. The fixes are to stop blocking that ICMP type (best) or to clamp the TCP maximum segment size on the router so endpoints never send packets that are too big.

**Asymmetric routing.** Routing decisions are made independently at every router and for every direction. If the outbound path uses link A and the return path uses link B, two things can break it: a **stateful firewall** that saw only one direction marks the replies as invalid, or a router with **strict reverse-path filtering** (`rp_filter=1`) drops packets that arrive on an interface it would not use to reach their source. Each router's table looks fine on its own; you only see the problem when you compare both directions.

**Duplicate addresses.** IPv4 has no built-in duplicate detection. When two hosts claim one address, neighbours cache whichever MAC they heard from most recently, so the symptom flips between working and failing. Even after you remove the duplicate, neighbours may keep the wrong MAC cached (a **stale ARP entry**) until it times out; flushing the neighbour cache on the router speeds that up.

**Drop versus reject.** A firewall that **drops** a packet sends nothing back, so the client waits until its timeout (TCP retries SYNs for about two minutes by default on Linux; tools like `curl` give up sooner). A **reject** sends a TCP reset or ICMP error, so the client fails immediately with `Connection refused` or `No route to host`. "Instant failure" and "slow failure" are therefore evidence about the cause.

### 4.7 Thinking traps: bias, changes and notes

**Confirmation bias** is the habit of noticing evidence that supports what you already believe and explaining away evidence that does not. During incidents it shows up as "it must be DNS" followed by twenty minutes of DNS commands that all look fine. Three defences:

- **State a hypothesis and the test that would disprove it.** "If the firewall drops 443, then the rule counter will rise while I retry. If it does not rise, it is not the firewall."
- **Prefer tests that can fail.** `ping` succeeding does not prove a web service is reachable; `nc -zv HOST 443` failing is far more informative.
- **Keep the whole checklist.** Finding one fault does not mean there is only one. Re-run the full checklist after each fix.

**Change one thing at a time.** If you edit the DNS record, restart the load balancer and flush ARP caches together and the site starts working, you do not know which change fixed it, and one of the others may have caused a new problem you will find tomorrow. Change one thing, re-run your verification test, write down the result.

**Keep notes as you go.** A plain text file with timestamps is enough:

```text
07:44 reproduce: till 4: curl -v https://shop.brewbase.test -> timeout after 8 s; till 1 works
07:46 L1 ok on till 4 (eth0 UP). L2: till 4 has 10.23.1.140/25; the IP plan says /24
07:47 L3: till 4 'ip route get 10.23.1.1' -> Network is unreachable (gateway outside its /25, no default route)
07:49 CHANGE till 4: address 10.23.1.140/24, default via 10.23.1.1
07:50 verify: till 4 curl -> 200, 25 kB
```

These notes are your timeline, your evidence and your handover if someone relieves you.

### 4.8 Reading status pages during an incident

When your service depends on a cloud provider, a CDN, a DNS provider or a certificate authority, their **status page** is part of your evidence. Use it carefully:

- **Check it early, in triage**, under "what changed": a provider incident in your region explains a sudden, widespread failure that you did not cause.
- **Match on region and service.** A degraded object-storage service in another region is not your problem.
- **Expect delay.** Status pages are often updated after customers notice. An all-green page does not prove the provider is healthy; your own measurements outrank it.
- **Note the time and the exact wording** in your incident notes, and subscribe to updates rather than refreshing.
- **Keep diagnosing your side.** A provider incident can coincide with a fault of your own.

### 4.9 Writing the incident note

An **incident note** is a short record written as soon as service is restored. It is not a full postmortem (C22 teaches those); it captures facts while they are fresh. Use this template:

```text
Title:       <one line: what users saw, where, how long>
Impact:      <who was affected, what they could not do, from-to times>
Timeline:    <times and facts: detected, key observations, each change, restored>
Evidence:    <the command and output that proved the cause>
Root cause:  <the condition that produced the symptom, and why it existed>
Fix:         <exactly what was changed, where>
Verification:<the user-level test you re-ran and its result>
Prevention:  <at least one action that stops it recurring or detects it sooner>
```

Good notes are **specific** ("r2's route to 10.23.1.0/24 pointed at the backup link 10.23.0.5", not "routing issue"), **evidence-based** (they quote the output that proved the cause), and **blameless** (they describe what the system allowed, not who typed what, as in C01-L18). A **root cause** in this sense is the deepest cause you can still act on: "till 4 was configured by hand from an old template that used /25, and the build checklist has no step that compares a new device with the IP plan".

### Key terms

| Term | Meaning | Often confused with |
|---|---|---|
| Triage | Quick sorting of a problem: what, who, since when, what changed | Diagnosis (finding the cause) |
| Scope | Who and what is affected | Severity (how bad it is) |
| Verification test | The user-level command you re-run after every change | A health check (automated, continuous) |
| Bottom-up / top-down | Walking the layers from link upwards / from application downwards | Divide and conquer (walking the *path*) |
| Half-split | Testing at the midpoint of a path to halve the search space each time | Random sampling of boxes |
| Fingerprint | The set of symptoms that points to one cause | A single symptom |
| Path MTU discovery | Senders learn the smallest MTU on a path from ICMP "fragmentation needed" messages | MSS clamping (a router rewriting TCP's segment size) |
| Asymmetric route | Forward and return traffic take different paths | Load balancing over equal paths (ECMP), which is usually symmetric per flow |
| Reverse-path filter | A router check that drops packets arriving on an interface it would not use to reply | A firewall rule |
| Stale ARP entry | A cached MAC address that is no longer correct | A failed ARP entry (no answer at all) |
| Confirmation bias | Favouring evidence that fits what you already believe | Experience |
| Incident note | Short factual record written right after restoring service | Postmortem (deeper review, C22) |

## 5. Architecture and working principles

The seven-layer checklist and the half-split technique are most useful when you can see the whole decision flow at once. The diagram below places triage, the layer tests, the half-split and the incident note in a single flowchart so you can see which result leads where.

```mermaid
%% C04-D25 Layered troubleshooting decision flow
flowchart TD
    T["Triage<br/>what fails, for whom,<br/>since when, what changed?"] --> R["Reproduce as the user<br/>and write down the exact error"]
    R --> L1{"1 Link<br/>interface UP, neighbour<br/>MAC resolved?"}
    L1 -- no --> FIX
    L1 -- yes --> L2{"2 Address<br/>right IP, mask,<br/>no duplicate?"}
    L2 -- no --> FIX
    L2 -- yes --> L3{"3 Route<br/>gateway reachable,<br/>path there AND back?"}
    L3 -- no --> HS
    L3 -- yes --> L4{"4 Name<br/>does DNS return<br/>the right address?"}
    L4 -- no --> FIX
    L4 -- yes --> L5{"5 Port<br/>TCP connect works,<br/>nothing drops it?"}
    L5 -- no --> HS
    L5 -- yes --> L6{"6 TLS<br/>handshake and<br/>certificate valid?"}
    L6 -- no --> FIX
    L6 -- yes --> L7{"7 Application<br/>right status code<br/>and full response?"}
    L7 -- no --> HS
    L7 -- yes --> DONE["Symptom gone?<br/>re-check every layer<br/>for a second fault"]
    HS["Half-split the path<br/>test from the midpoint<br/>(router, LB, server)"] --> FIX
    FIX["Change ONE thing<br/>(note time and reason)"] --> V["Re-test as the user"]
    V -- still failing --> L1
    V -- works --> DONE
    DONE --> N["Write the incident note<br/>timeline, evidence, cause,<br/>fix, prevention"]
```

Three things to notice in the diagram:

1. **Layer failures short-circuit upward.** A "no" at layer 3 skips directly to half-split; there is no value in running layer 4 through 7 until the route is fixed.
2. **Half-split feeds into Fix, not into the layer tests directly.** You half-split to find *where* a layer fails, then apply one fix, then restart the whole checklist from layer 1 to verify you have not introduced a new fault.
3. **The loop is intentional.** After a fix, "still failing" takes you back to the top. This prevents premature closure when multiple faults are injected (as the gauntlet does).

## 6. Real-world engineering examples

### Example 1 — DHCP pool exhaustion: new tills cannot connect

Brewbase is opening four new tills in Shop 11. The installer plugs them in. Three tills appear on the network; the fourth shows a 169.254.x.x address and cannot reach `shop.brewbase.test`.

**Triage:** fails for one specific device, only since today (new device), no error text other than "can't load the page". Scope: Shop 11's fourth till only.

**Checklist:**

- Layer 1: `ip -br link` on the till shows `eth0 UP`. The switch port is active.
- Layer 2: `ip -br addr` shows `169.254.147.23/16`. That is an APIPA address, which a device self-assigns when it gets no DHCP response. The fault is here.
- Layer 4 (jump to cause): DHCP server log on the router: `dnsmasq: DHCPDISCOVER from 52:54:00:ab:cd:ef no address available`. The lease file shows all 50 addresses in the `10.23.11.100–10.23.11.149` pool are occupied by the existing tills and a few forgotten test devices. The pool is exhausted.

**Fix:** Remove the stale leases for three test devices that no longer exist (`dhcp_lease` file, `dnsmasq --clear-leases`), expand the pool to `10.23.11.100–10.23.11.179`, and restart dnsmasq.

**Verification:** `sudo dhclient -v eth0` on the fourth till receives a lease of `10.23.11.152`. `curl -sv https://shop.brewbase.test` returns `200`.

**What to watch for:** DHCP pool size should be at least twice the expected device count to allow for temporary duplicates during re-provisioning. Add monitoring for `available_addresses < 10` in the DHCP server.

### Example 2 — MTU black hole: large TLS handshakes hang over a VPN link

An engineer in the head office can browse `https://brewbase.internal` from her laptop, but the page never fully loads — the browser spinner runs for about thirty seconds then shows an empty body. Small API calls to `https://brewbase.internal/healthz` return instantly.

**Triage:** fails for one user (head office, over VPN), since the VPN provider changed their infrastructure last week. Small requests work; large ones hang.

**Checklist:**

- Layer 3: `ping -c 3 10.23.0.1` succeeds. `ip route get 10.23.0.1` shows the VPN interface. So far so good.
- Layer 5: `nc -zv 10.23.0.1 443` succeeds — the TCP connect works.
- Layer 6: `openssl s_client -connect brewbase.internal:443 -servername brewbase.internal` hangs after `CONNECTED` and never prints the certificate. This is the layer 6 symptom of an MTU black hole: the TLS server's first flight (certificate chain, ~6 KB) is bigger than one packet, so it is split into multiple IP fragments — but the VPN's inner MTU is 1420 bytes, not 1500, and an ICMP "fragmentation needed" message is blocked by the new VPN provider's firewall policy.

**Decisive test:** `ping -M do -s 1420 10.23.0.1` succeeds; `ping -M do -s 1472 10.23.0.1` times out silently (no ICMP error returned to the sender). That proves an MTU of 1428 bytes (1420 + 8 ICMP header) somewhere on the path.

**Fix:** On the VPN router (`r1`), clamp the TCP MSS for traffic leaving the VPN interface: `nft add rule ip filter FORWARD oif vpn0 tcp flags syn tcp option maxseg size set rt mtu`. The router will now rewrite the MSS in every SYN so endpoints never send segments larger than the VPN MTU.

**Verification:** `openssl s_client` completes the handshake and prints the certificate. The browser loads the page fully.

### Example 3 — Firewall blocking DNS on a new VLAN migration

After migrating Shop 9 from VLAN 10 to VLAN 90, tills can reach the internet but not `shop.brewbase.test`. `curl https://10.23.0.5` (direct IP) returns `200`; `curl https://shop.brewbase.test` fails with `Could not resolve host`.

**Triage:** affects all Shop 9 tills (whole shop scope), since the VLAN migration this morning.

**Checklist:**

- Layer 1–3: all pass (links up, correct addresses, gateway reachable, internet works).
- Layer 4: `dig shop.brewbase.test` times out. `dig @8.8.8.8 shop.brewbase.test` works. So the internal resolver at `10.23.0.53` is unreachable from the new VLAN.

**Decisive test:** `nc -zvu 10.23.0.53 53` times out. `nft list ruleset` on the firewall between VLAN 90 and the DNS server shows no rule permitting UDP/53 from `10.23.90.0/24`. The firewall template for the new VLAN omitted the DNS permit.

**Fix:** Add `nft add rule ip filter FORWARD iif vlan90 oif lan ip daddr 10.23.0.53 udp dport 53 accept` and the equivalent TCP rule.

**Verification:** `dig shop.brewbase.test` from a till in Shop 9 returns `10.23.0.5`. `curl https://shop.brewbase.test` returns `200`.

## 7. Technical demonstration

The following walkthrough traces a session on the lab VM. A script has broken the Brewbase network in one or more places. We apply the method from triage to incident note.

**Step 0 — Triage from a note:**

```text
Ticket: "Shop 2 tills can't open the ordering site. All other shops fine."
Since: 09:15 today (10 minutes after a firewall policy push).
```

Reproduce from the till namespace:

```bash
sudo ip netns exec h2 curl -sv https://shop.brewbase.test 2>&1 | head -40
```

Suppose the output shows `* Could not resolve host: shop.brewbase.test`.

**Step 1 — Layer 1 (Link):**

```bash
sudo ip netns exec h2 ip -br link
# Expected: eth0  UP  52:54:00:ab:cd:ef
sudo ip netns exec h2 ip neigh
# Check that the gateway's MAC is in REACHABLE or STALE state
```

If the interface is UP and the gateway MAC is present, layer 1 is fine.

**Step 2 — Layer 2 (Address):**

```bash
sudo ip netns exec h2 ip -br addr
# Check for a 169.254.x.x self-assigned address (DHCP failure) or a wrong subnet mask
```

Address looks correct (`10.23.2.11/24`). No 169.254 prefix. Layer 2 passes.

**Step 3 — Layer 3 (Route):**

```bash
sudo ip netns exec h2 ping -c 3 10.23.0.1   # gateway
sudo ip netns exec h2 ip route get 10.23.0.1
sudo ip netns exec h2 traceroute -n 10.23.0.1
# Also run mtr for a live view of per-hop loss:
sudo ip netns exec h2 mtr -rwc 10 10.23.0.1
```

Suppose all succeed. Layer 3 passes.

**Step 4 — Layer 4 (Name):**

```bash
sudo ip netns exec h2 dig shop.brewbase.test
# Suppose: ;; connection timed out; no servers could be reached
sudo ip netns exec h2 dig @10.23.0.53 shop.brewbase.test
# Suppose: same timeout
```

DNS is broken. The fault is at layer 4. Now half-split to find where.

**Half-split — where does DNS fail?**

```bash
# From the DNS server itself (dns1 namespace):
sudo ip netns exec dns1 dig shop.brewbase.test
# Returns the correct answer. So the DNS server works.

# From h2 to dns1 on port 53:
sudo ip netns exec h2 nc -zvu -w 2 10.23.0.53 53
# Times out.
```

UDP/53 is blocked between h2 and dns1. Check firewall counters:

```bash
sudo ip netns exec r1 nft list ruleset
# Look for a rule touching 10.23.2.0/24 or port 53; check counters
```

A rule added this morning drops UDP/53 from `10.23.2.0/24` to `10.23.0.53`. Counter is non-zero and rising.

**Fix and verify:**

```bash
# Delete the offending rule (adjust handle number from nft list output):
sudo ip netns exec r1 nft delete rule ip filter FORWARD handle 42

# Re-test as the user:
sudo ip netns exec h2 dig shop.brewbase.test
# Returns 10.23.0.5

sudo ip netns exec h2 curl -sv https://shop.brewbase.test 2>&1 | grep -E '< HTTP|SSL'
# Returns HTTP/1.1 200
```

**Layer 5 — Port (for completeness):**

```bash
sudo ip netns exec h2 nc -zv 10.23.0.5 443
sudo ip netns exec lb1 ss -ltnp | grep ':443'
```

**Layer 6 — TLS:**

```bash
sudo ip netns exec h2 openssl s_client -connect shop.brewbase.test:443 -servername shop.brewbase.test </dev/null 2>&1 | grep -E 'Verify|notAfter'
# Verify return code: 0 (ok)
```

**Layer 7 — Application:**

```bash
sudo ip netns exec h2 curl -o /dev/null -sw '%{http_code} %{size_download}\n' https://shop.brewbase.test
# 200 25312
# Check HAProxy stats page:
sudo ip netns exec lb1 curl -s http://127.0.0.1:1936/stats | grep -E 'app[12]|DOWN'
```

All seven layers now pass. Write the incident note.

## 8. Hands-on lab

**Lab: C04-LAB23 — The Troubleshooting Gauntlet**

The gauntlet lab (`labs/LAB23_The_Troubleshooting_Gauntlet/`) builds a Brewbase network inside network namespaces on ubu1 and injects one or more of eight classic faults. Each fault matches one of the fingerprints in section 4.6.

Your task:

1. Run `bash setup.sh` to build the topology and inject the first fault.
2. Work through the seven-layer checklist to find and fix the fault.
3. Run `sudo bash check.sh` to verify your fix.
4. Write an incident note (see section 4.9 template) for each fault you diagnose.
5. Repeat for each remaining fault (the README in the lab directory lists them and how to cycle through).

**Minimum target:** diagnose and fix three faults and produce three completed incident notes.

The lab is fully automated for checking; your incident notes are assessed manually against the rubric in the lab README.

## 9. Common mistakes and troubleshooting

| Mistake | Why it wastes time or hides the fault | What to do instead |
|---|---|---|
| **Fixing without reproducing** | You don't know the symptom is real, can't verify the fix, and may change something that wasn't broken | Reproduce the exact failure with an exact command before touching anything |
| **Testing from the wrong host** | A fault between a till and the router is invisible if you test from the router itself | Test from the user's machine or the nearest equivalent; note where you tested |
| **Fixing multiple things at once** | If the site recovers, you don't know which fix worked; the other change may cause tomorrow's incident | Change one thing, re-test, write down the result, then proceed |
| **Stopping at the first fault found** | Real incidents often have two or three faults, especially after a large change window | After each fix, restart the full seven-layer checklist |
| **Ignoring the return path** | A route can exist in one direction but not the other, causing timeouts that look like a firewall | Run `ip route get DEST` on **every** router, in both directions |
| **Confusing ICMP filtering with real loss in mtr** | A router that rate-limits ICMP time-exceeded looks identical to real packet loss in mtr output | Loss at one hop that does not persist to later hops is ICMP rate limiting; real loss propagates to every hop beyond |
| **Trusting `ping` to prove TCP works** | `ping` uses ICMP; a firewall can permit ICMP and block TCP/443 | Use `nc -zv HOST 443` or `Test-NetConnection HOST -Port 443` to test the specific port |
| **Trusting the status page** | Cloud status pages lag by minutes to hours; your own measurements are more current | Record your measurements and treat the status page as supporting evidence, not proof |

## 10. Best practices

1. **Always reproduce before changing anything.** Write down the exact command and its output. That command is your verification test.
2. **Use the layered checklist in order, bottom-up.** Fixing a layer 7 symptom by restarting the application when the fault is at layer 2 wastes time and hides the evidence.
3. **Change one thing at a time.** Confirm each change with the verification test before the next.
4. **Keep timestamped notes.** A plain text file with one line per observation and change is enough. Notes transfer context if someone else takes over and become the incident note when service is restored.
5. **Keep a "known good" baseline for important paths.** Run the seven-layer checklist on a healthy network, capture the outputs, and store them alongside the network diagram. Without a baseline you can only spot "different", not "wrong".
6. **Write the incident note immediately after service is restored.** Memory fades within an hour. The notes you kept during diagnosis are the raw material; the note takes five minutes to write while the evidence is still open in your terminal.
7. **Think about the return path.** Every path has two directions. A route exists, a firewall permits, and an address is correct — in both directions.
8. **Look at the change log before the terminal.** The most common reason for a sudden fault is a change. Five minutes reading the change log is usually faster than thirty minutes of `tcpdump`.

## 11. Knowledge check

1. **True or false: "The lowest failing layer explains all higher-layer failures."**
   - A. True — fix the lowest failing layer first
   - B. False — each layer fails independently
   - C. True — but only for layers 1 through 4
   - D. False — TLS failures can cause routing failures

2. **What does `* * *` on a traceroute hop always mean?**
   - A. A firewall is dropping packets at that hop
   - B. The link at that hop is overloaded
   - C. Real packet loss is occurring at that hop
   - D. The router at that hop does not send ICMP time-exceeded (or rate-limits it), so no conclusion can be drawn

3. **Which tool shows per-hop loss and latency over many rounds, not just one pass?**
   - A. `ping`
   - B. `traceroute`
   - C. `mtr`
   - D. `tcpdump`

4. **A TCP connection attempt to port 443 returns "Connection refused" immediately (not a timeout). What does this prove about the firewall?**
   - A. The firewall is dropping the SYN
   - B. The firewall is passing the SYN — the port is reachable but nothing is listening (or the target is sending a TCP reset)
   - C. The firewall rule counters are saturated
   - D. The certificate has expired

5. **What does `arping -D -I eth0 10.23.1.10` check?**
   - A. Whether the default route uses eth0
   - B. Whether any other host on the segment is using the same IP address (duplicate address detection)
   - C. Whether the ARP cache on eth0 is stale
   - D. Whether port 53 is open on 10.23.1.10

6. **A device shows the address 169.254.147.23/16. What most likely caused this?**
   - A. The device was deliberately assigned an address in the link-local range
   - B. IPv6 stateless address autoconfiguration is active
   - C. The device received no DHCP response and self-assigned an APIPA address
   - D. The subnet mask was misconfigured as /16 instead of /24

7. **What does `ss -ltnp` show that the older `netstat -tlnp` command does not?**
   - A. Nothing different — they are identical
   - B. The modern kernel socket statistics, including process names, without requiring a separate `/proc` lookup for each socket (faster on systems with many connections)
   - C. It requires root privileges, whereas `netstat` does not
   - D. It only works inside containers

8. **You receive a ticket saying "the network is broken in Shop 5". What is your first step?**
   - A. Restart the shop router
   - B. Run `tcpdump` on the uplink
   - C. Ask the four triage questions (what fails exactly, for whom, since when, what changed) and reproduce the symptom from Shop 5
   - D. Check the firewall change log for today

## 12. Practical assignment

**Task:** Complete the Troubleshooting Gauntlet (C04-LAB23).

For each of **three faults** you are assigned, fill in one incident note using the template below. Submit three completed notes.

```text
--- Incident note: Fault N ---

Title:
  <One sentence: what users saw, where, for how long>

Impact:
  <Who was affected, what they could not do, approximate time span>

Timeline:
  HH:MM  Detected: <how>
  HH:MM  <Key observation>: <command> → <output excerpt>
  HH:MM  <Key observation>: <command> → <output excerpt>
  HH:MM  CHANGE: <exactly what was changed and where>
  HH:MM  Restored: <verification test command> → <result>

Evidence:
  <The command and output snippet that proved the root cause>

Root cause:
  <The condition that produced the symptom, and why it existed>

Fix:
  <Exactly what was changed, on which node>

Verification:
  <User-level test re-run and its result>

Prevention:
  <At least one action that stops this fault recurring or detects it sooner>
```

**Rubric (each note, out of 10):**

| Criterion | Marks |
|---|---|
| Correct root cause identified | 3 |
| Evidence is specific (command + output) | 2 |
| Timeline has timestamps | 1 |
| Fix is exact (node, command or config change) | 2 |
| Verification test is user-level (not just a ping) | 1 |
| Prevention is actionable | 1 |

## 13. Lesson summary

This lesson gave you a **method** for diagnosing network faults quickly and reproducibly under pressure.

The method has four phases. **Triage** (what, who, when, what changed) narrows the search space before you open a terminal and identifies your verification test. **Layered checklist** (link → address → route → name → port → TLS → application) is a bottom-up walk that guarantees coverage; the lowest failing layer tells you which layer to investigate, and fixing anything higher first wastes time. **Half-split** turns "which layer?" into "which box?" by testing from a midpoint along the path, halving the remaining candidates with each test. **Incident note** captures evidence while it is fresh, closes the incident cleanly, and prevents the same fault recurring.

Good troubleshooting discipline rests on three rules: reproduce before changing, change one thing at a time, and keep timestamped notes. These rules protect evidence, make fixes verifiable, and let a colleague take over. The fingerprint table (section 4.6) lets you recognise eight fault patterns from their symptoms — not to skip the checklist, but to know which evidence to collect first once you have identified the layer.

The gauntlet lab gives you eight real faults in a controlled environment. Work through each one with the method, write the incident notes, and you will have the muscle memory to apply it when it matters.

## 14. Further learning

- **"The Practice of Network Engineering" — Russ White and Denise Donohue** (O'Reilly). A practitioner-focused treatment of routing design, troubleshooting methodology, and operational discipline that complements the tool-level skills in this course.
- **"Wireshark Network Analysis" — Laura Chappell** (Protocol Analysis Institute). The definitive reference for reading captures: chapter 11 (TCP analysis), chapter 17 (name resolution) and chapter 22 (application troubleshooting) are most relevant to this lesson.
- **tcpdump(8) man page** — `man tcpdump` on ubu1, or online at [tcpdump.org](https://www.tcpdump.org/manpages/tcpdump.1.html). The display-filter reference and BPF expression syntax are the two sections to bookmark.
- **"Site Reliability Engineering" — Beyer, Jones, Petoff, Murphy (Google, O'Reilly)** — Chapter 12 "Effective Troubleshooting" and Chapter 14 "Managing Incidents" describe how the layered diagnostic method and incident notes scale to large distributed systems. Available free at [sre.google/sre-book/table-of-contents](https://sre.google/sre-book/table-of-contents/).
