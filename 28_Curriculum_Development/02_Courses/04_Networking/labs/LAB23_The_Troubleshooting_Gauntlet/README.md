# C04-LAB23 — The Troubleshooting Gauntlet

## Overview

The gauntlet builds a Brewbase network simulation inside Linux network namespaces on ubu1 and injects one or more of **eight classic faults**, each matching a fingerprint from C04-L23 section 4.6. Your job is to find and fix each fault using the seven-layer diagnostic method, then write a brief incident note for each one.

**Lesson:** C04-L23 (A method for diagnosing "the network is broken")

**Estimated time:** 20 minutes per fault (up to 160 minutes for all eight)

**Cost:** Free

---

## Prerequisites

- Ubuntu Server 24.04 LTS VM **ubu1** (C04-L02).
- C04-L23 completed: you should know the seven-layer checklist, the half-split technique, and the fingerprints in section 4.6.
- The prerequisite lessons for C04-L23: L03 (ARP), L07 (routing), L10 (firewalls), L11 (TCP), L12 (DNS), L13 (DHCP), L14 (HTTP), L15 (TLS), L17 (MTU), L20 (HAProxy), L22 (packet capture).
- About 2 GB free disk space and root access (the lab uses `sudo` for namespaces, `nftables`, `dnsmasq` and `HAProxy`).

---

## Topology

```
h1 (10.23.1.11) ─── sw1 ─── r1 (10.23.0.1) ─── WAN ─── r2 (10.23.0.2) ─── sw2 ─── lb1 (HAProxy)
h2 (10.23.2.11) ─── sw1 ─/                                                       └── app1 (10.23.0.11)
                                                                                  └── app2 (10.23.0.12)
dns1 (10.23.0.53) handles internal DNS for brewbase.test
```

Each node is a Linux network namespace. The shop clients are `h1` and `h2`; `lb1` is the HAProxy load balancer; `app1` and `app2` serve the Brewbase ordering site.

---

## The eight faults

| Fault | Fingerprint (L23 section 4.6) |
|---|---|
| 1. Wrong DNS record | DNS returns a stale or wrong IP for shop.brewbase.test |
| 2. MTU black hole | Large TLS handshakes hang; small requests succeed |
| 3. Asymmetric route | Outbound traffic arrives; replies take a different path and are dropped |
| 4. Firewall drop | TCP connect to port 443 times out instead of returning refused |
| 5. Duplicate IP / stale ARP | Intermittent connections; arping -D gets a reply |
| 6. DHCP pool exhausted | A client gets a 169.254.x.x self-assigned address |
| 7. Load-balancer health check wrong | Every request returns 503 from lb1 |
| 8. Expired certificate | openssl s_client reports `certificate has expired` |

In normal mode `setup.sh` injects **one random fault**. When the environment variable `CI=true` is set, all eight are injected sequentially so `solution.sh` and `check.sh` can exercise every fix in one run.

---

## Setup

```bash
bash setup.sh
```

The script installs required packages (`dnsmasq`, `haproxy`, `nftables`, `iproute2`, `tcpdump`, `openssl`, `curl`), builds the namespace topology, injects the fault(s), and prints a one-line hint about the user-visible symptom without naming the layer.

**To reset and get a different fault:**

```bash
bash cleanup.sh
bash setup.sh
```

---

## Procedure for each fault

1. **Read the symptom line** that `setup.sh` printed (it describes what the user sees, not the cause).
2. **Reproduce the symptom** from a client namespace:
   ```bash
   sudo ip netns exec h1 curl -sv https://shop.brewbase.test 2>&1 | head -40
   ```
3. **Work through the seven-layer checklist** (see C04-L23 section 4.3 or the reference card below).
4. **Half-split the path** once you know which layer fails.
5. **Apply one fix**, re-test from h1, and confirm `200 OK`.
6. **Run the checker:**
   ```bash
   sudo bash check.sh
   ```
   All `PASS` lines means the fault is fully resolved.
7. **Write your incident note** (see template in C04-L23 section 4.9).

---

## Seven-layer reference card

| Layer | Key command on the client (h1 or h2) | Healthy |
|---|---|---|
| 1 Link | `sudo ip netns exec h1 ip -br link` | eth0 UP |
| 2 Address | `sudo ip netns exec h1 ip -br addr` | 10.23.x.x/24, no 169.254 |
| 3 Route | `sudo ip netns exec h1 ping -c 3 10.23.0.1` | replies |
| 3 Path | `sudo ip netns exec h1 mtr -rwc 10 10.23.0.5` | no loss beyond first hop |
| 4 Name | `sudo ip netns exec h1 dig shop.brewbase.test` | 10.23.0.5 |
| 5 Port | `sudo ip netns exec h1 nc -zv 10.23.0.5 443` | succeeded |
| 5 Listen | `sudo ip netns exec lb1 ss -ltnp` | 0.0.0.0:443 LISTEN |
| 6 TLS | `sudo ip netns exec h1 openssl s_client -connect shop.brewbase.test:443 -servername shop.brewbase.test </dev/null` | Verify return code: 0 |
| 7 App | `sudo ip netns exec h1 curl -o /dev/null -sw '%{http_code}\n' https://shop.brewbase.test` | 200 |
| 7 LB stats | `sudo ip netns exec lb1 curl -s http://127.0.0.1:1936/stats \| grep -E 'app[12]'` | UP |

---

## Checking your work

```bash
sudo bash check.sh           # check the current fault
sudo bash check.sh 3         # check fault 3 only (number 1–8 or fault name)
sudo bash check.sh --cleaned # verify cleanup removed all namespaces and state
```

The checker prints `PASS` or `FAIL` for each assertion and exits non-zero on any failure.

---

## Incident note template

Write one note per fault. Use the template from C04-L23 section 4.9:

```text
--- Incident note: Fault N ---

Title:       <one line: what users saw, where, how long>
Impact:      <who was affected, what they could not do, from-to times>
Timeline:    HH:MM  <action/observation>
             HH:MM  <action/observation>
             HH:MM  CHANGE: <what was changed and where>
             HH:MM  Restored: <verification command and result>
Evidence:    <command and output snippet that proved the cause>
Root cause:  <the condition and why it existed>
Fix:         <exactly what was changed, on which node>
Verification:<user-level test re-run and its result>
Prevention:  <action that stops it recurring or detects it sooner>
```

---

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned    # should show PASS for all three checks
```

`cleanup.sh` removes all namespaces, kills any background daemons started by the lab, and deletes `/run/c04-lab23`.

---

## Tips

- **Write your verification test first** (the `curl` line from h1) before you change anything, so you can re-run it after each fix.
- **Check firewall counters, not just rules.** A rule without a `counter` keyword shows nothing: `nft list ruleset` on each router and look for counters that increase while you retry.
- **For MTU faults:** `ping -M do -s 1472 DEST` versus `-s 1372` is the fastest decisive test.
- **For TLS faults:** always pass `-servername` to `openssl s_client`; without it you may see a default certificate that is still valid.
- **For LB faults:** check the HAProxy stats page at `http://127.0.0.1:1936/stats` from inside lb1.
- If you get stuck, `solution.sh` fixes all faults and prints the commands it ran — read it after your attempt, not before.
