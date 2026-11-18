# C04-L23 Gauntlet hints

Use these hints only after spending at least five minutes on a fault yourself. Each hint narrows the search space without giving the answer.

---

## Fault 1 — Wrong DNS record

<details>
<summary>Hint 1 (layer)</summary>

The fault is at layer 4 (name resolution). The seven-layer checklist passes layers 1–3, so IP reachability is fine.

</details>

<details>
<summary>Hint 2 (tool)</summary>

Run `dig shop.brewbase.test` from h1. Compare the address in the ANSWER section with the address that `curl -sv https://shop.brewbase.test` actually connects to. Are they the same?

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Run `dig @10.23.0.53 shop.brewbase.test` to query the internal resolver directly. Then run `dig @8.8.8.8 shop.brewbase.test` for comparison. If they give different answers, the internal DNS server has a stale or wrong A record.

</details>

---

## Fault 2 — MTU black hole

<details>
<summary>Hint 1 (symptom pattern)</summary>

Small requests succeed; large ones stall or never finish. The TCP connect works, but the TLS handshake (or large response) hangs.

</details>

<details>
<summary>Hint 2 (layer)</summary>

The fault is at layer 3 (route/path). The MTU of a link along the path is smaller than 1500 bytes, and the ICMP "fragmentation needed" message that would inform the sender is being blocked.

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Run `sudo ip netns exec h1 ping -M do -s 1472 10.23.0.5` (the LB). Then try `-s 1372`. If the larger size fails silently and the smaller one works, you have an MTU black hole. Use `tracepath` to find which hop reduces the path MTU.

</details>

---

## Fault 3 — Asymmetric route

<details>
<summary>Hint 1 (symptom pattern)</summary>

TCP SYNs arrive at the destination (you can see them with `tcpdump`), but replies never come back. `ping` times out even though each router "has a route".

</details>

<details>
<summary>Hint 2 (tool)</summary>

Run `ip route get 10.23.1.11` on r2 (the data-centre router). Then run `ip route get 10.23.0.5` on r1 (the shop router). Compare the outgoing interfaces. Do both directions use the same link?

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Run `tcpdump -ni eth0` on each router interface while h1 retries `curl`. If you see SYNs arriving on r2's WAN-facing interface but SYN-ACKs leaving on a *different* interface than the one the shop router uses, the route is asymmetric. Check whether a stateful firewall or `rp_filter=1` is dropping the return traffic.

</details>

---

## Fault 4 — Firewall drop

<details>
<summary>Hint 1 (symptom pattern)</summary>

`nc -zv HOST 443` times out (not "refused"). The wait is about 20–30 seconds (kernel retries SYNs with exponential backoff before giving up).

</details>

<details>
<summary>Hint 2 (tool)</summary>

Run `nft list ruleset` on r1 and r2. Look for rules that touch port 443 and check whether they have a `counter` keyword — if the counter increases while you retry, that rule is matching your traffic.

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Run `sudo ip netns exec h1 tcpdump -ni eth0 host 10.23.0.5 and port 443` while retrying `nc -zv`. If you see SYNs leaving h1 but no SYN-ACK arriving, the packet is being dropped somewhere on the path. Run the same capture on r1 and r2 to find where the SYN disappears.

</details>

---

## Fault 5 — Duplicate IP / stale ARP

<details>
<summary>Hint 1 (symptom pattern)</summary>

Connections work for a few seconds, then fail, then work again after a minute or two. The pattern changes when ARP caches refresh.

</details>

<details>
<summary>Hint 2 (tool)</summary>

Run `arping -D -I eth0 10.23.X.X` from h1 (using the IP address that h1 is trying to reach). If you get a reply from a MAC address other than the expected server's, another host claims that IP.

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Run `ip neigh` on r1 to see the ARP cache. The MAC address for the contested IP should flip between the legitimate server and the duplicate claimant as each one wins an ARP race. After removing the duplicate, flush the router's ARP cache with `ip neigh flush dev eth0` to restore connectivity immediately.

</details>

---

## Fault 6 — DHCP pool exhausted

<details>
<summary>Hint 1 (symptom pattern)</summary>

A client shows a 169.254.x.x address. Existing clients still work. The fault only affects devices that obtained their DHCP lease after the pool was exhausted.

</details>

<details>
<summary>Hint 2 (tool)</summary>

Run `ip -br addr` on the failing client. 169.254.0.0/16 means APIPA — the client self-assigned because it got no DHCP response. Check the DHCP server log on the router's namespace: look for `no address available` or `DHCPDISCOVER` without a following `DHCPOFFER`.

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Look at the DHCP lease file (usually `/var/lib/misc/dnsmasq.leases` or `/var/lib/dnsmasq/dnsmasq.leases` inside the router namespace). Count how many leases exist. If the count equals the pool size, the pool is full. Remove stale leases for devices that no longer exist, expand the pool range, and restart dnsmasq. Then run `dhclient -v eth0` on the failing client to request a new lease.

</details>

---

## Fault 7 — Load-balancer health check wrong

<details>
<summary>Hint 1 (symptom pattern)</summary>

Every request returns `503 Service Unavailable` from lb1, even though the application namespaces (app1, app2) are running.

</details>

<details>
<summary>Hint 2 (tool)</summary>

Check the HAProxy stats page from inside lb1: `curl -s http://127.0.0.1:1936/stats | grep -E 'app[12]'`. Look at the STATUS column. `DOWN` with a reason code like `L7STS/404` means HAProxy's health check path is returning the wrong status code.

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Find out what path HAProxy is configured to check: `grep 'check' /etc/haproxy/haproxy.cfg` inside lb1's namespace. Then test that path directly against each backend: `curl -sv http://10.23.0.11:8080/HEALTH_PATH`. If the app returns `200` on a *different* path than what HAProxy checks, update the `option httpchk` line in haproxy.cfg, reload HAProxy, and check the stats page again.

</details>

---

## Fault 8 — Expired certificate

<details>
<summary>Hint 1 (symptom pattern)</summary>

`curl -v https://shop.brewbase.test` fails with `certificate has expired` or a TLS error. The fault is at layer 6 (TLS).

</details>

<details>
<summary>Hint 2 (tool)</summary>

Run `openssl s_client -connect shop.brewbase.test:443 -servername shop.brewbase.test </dev/null 2>&1 | grep -E 'verify|notAfter'` from h1. The `notAfter` date will be in the past.

</details>

<details>
<summary>Hint 3 (decisive test)</summary>

Find the certificate file on lb1: `grep ssl /etc/haproxy/haproxy.cfg` inside the lb1 namespace. Run `openssl x509 -noout -dates -in /path/to/cert.pem` to confirm expiry. In the lab, `solution.sh` regenerates the certificate with a future expiry date using the same CA key — read that script to see the exact `openssl` command.

</details>
