# C04-L23 Reference solutions — incident note examples

The notes below are reference solutions for the practical assignment in C04-L23 section 12. Each note corresponds to one fault from the gauntlet (C04-LAB23). Your notes will differ in timestamps and specific values; the rubric awards marks for correct root cause, specific evidence, timestamps, exact fix, user-level verification, and an actionable prevention.

---

## Fault 1 — Wrong DNS record

```text
Title:       shop.brewbase.test resolved to a stale IP; Shop 2 clients could not reach
             the ordering site for approximately 25 minutes (09:15–09:40).
Impact:      All tills in Shop 2 (h1, h2 namespaces). No orders could be placed.
Timeline:
  09:15  Reproduce: sudo ip netns exec h1 curl -sv https://shop.brewbase.test
         → curl: (6) Could not resolve host: shop.brewbase.test  [timeout]
  09:16  L1 ok (eth0 UP), L2 ok (10.23.1.11/24), L3 ok (ping gateway succeeds)
  09:17  L4: sudo ip netns exec h1 dig shop.brewbase.test
         → ;; ANSWER SECTION: shop.brewbase.test. 300 IN A 10.23.9.99
         (documented address is 10.23.0.5; 10.23.9.99 is the retired pre-migration LB)
  09:18  CHANGE: sudo ip netns exec dns1 sed -i 's/10.23.9.99/10.23.0.5/'
         /etc/dnsmasq.d/brewbase.conf && sudo ip netns exec dns1 kill -HUP 1
  09:20  Restored: sudo ip netns exec h1 curl -o /dev/null -sw '%{http_code}\n'
         https://shop.brewbase.test → 200

Evidence:    sudo ip netns exec h1 dig shop.brewbase.test
             →  shop.brewbase.test.  300  IN  A  10.23.9.99
             (should be 10.23.0.5)

Root cause:  The dnsmasq A record for shop.brewbase.test was not updated when the load
             balancer was migrated from 10.23.9.99 to 10.23.0.5 last week. The stale
             record was served to all clients that query the internal resolver.

Fix:         On dns1: updated /etc/dnsmasq.d/brewbase.conf, changed A record from
             10.23.9.99 to 10.23.0.5, sent SIGHUP to dnsmasq to reload.

Verification:sudo ip netns exec h1 curl -o /dev/null -sw '%{http_code}\n'
             https://shop.brewbase.test → 200

Prevention:  Add a DNS record update step to the load-balancer migration runbook.
             Add a monitoring check that resolves shop.brewbase.test from an internal
             resolver every minute and alerts if the returned address is not in the
             documented set.
```

---

## Fault 2 — MTU black hole

```text
Title:       Large responses from shop.brewbase.test hung indefinitely for Shop 2 clients
             over the VPN link for approximately 40 minutes (10:05–10:45).
Impact:      Clients in h2 namespace. The ordering site loaded the login page (small)
             but hung after submitting credentials (large TLS certificate chain).
Timeline:
  10:05  Reproduce: sudo ip netns exec h2 curl -sv https://shop.brewbase.test
         → SYN+SYN-ACK+ACK complete; then hangs after ClientHello
  10:08  L1-L3 pass. L5: nc -zv 10.23.0.5 443 → succeeded
  10:09  L6: openssl s_client -connect shop.brewbase.test:443 -servername
         shop.brewbase.test → CONNECTED but certificate never arrives; hangs
  10:11  MTU test: ping -M do -s 1472 10.23.0.5 → 100% loss (no ICMP error)
         ping -M do -s 1372 10.23.0.5 → 3/3 received
         → MTU black hole confirmed between 1380 and 1480 bytes
  10:13  tracepath 10.23.0.5 → reports path MTU of 1420 at second hop (r1 → r2 WAN link)
  10:15  CHANGE: on r1, clamp MSS for traffic leaving the WAN interface:
         sudo ip netns exec r1 nft add rule ip filter FORWARD oif eth1 \
           tcp flags syn tcp option maxseg size set 1380
  10:17  Restored: openssl s_client completes handshake; curl → 200, 25 kB body

Evidence:    sudo ip netns exec h2 ping -M do -s 1472 10.23.0.5 → 100% loss
             sudo ip netns exec h2 ping -M do -s 1372 10.23.0.5 → 3/3 success
             tracepath reports MTU 1420 at the r1→r2 hop

Root cause:  The WAN link between r1 and r2 has an MTU of 1420 bytes (VPN
             encapsulation overhead). A firewall policy on r2 blocks ICMP type 3
             code 4 ("fragmentation needed"), so path MTU discovery never informs
             the sender. Large segments are dropped silently, stalling any transfer
             larger than one packet.

Fix:         On r1: added an nftables rule to clamp the TCP MSS to 1380 for all
             traffic leaving the WAN interface, so TCP endpoints never send segments
             that exceed the VPN MTU.

Verification:sudo ip netns exec h2 curl -o /dev/null -sw '%{http_code} %{size_download}\n'
             https://shop.brewbase.test → 200 25312

Prevention:  Set TCP MSS clamping on both WAN-facing interfaces at build time.
             Add a monitoring check that downloads the full ordering site page
             (not just the health endpoint) from each shop every five minutes.
```

---

## Fault 4 — Firewall drop

```text
Title:       TCP/443 connections from Shop 2 (VLAN 20) to the load balancer timed out;
             ordering site unreachable for approximately 15 minutes (11:30–11:45).
Impact:      All tills in Shop 2 (h1, h2). Complete loss of ordering site access.
Timeline:
  11:30  Reproduce: sudo ip netns exec h1 nc -zv -w 5 10.23.0.5 443
         → (timeout after 5 s, no output)
  11:31  L1-L4 pass (addresses correct, DNS resolves to 10.23.0.5)
  11:32  L5: nc -zv times out. tcpdump on h1: SYNs leave eth0; nothing returns.
         tcpdump on r1 eth1 (WAN): SYNs arrive from h1 and are forwarded.
         tcpdump on r2 eth0 (LAN): SYNs never arrive.
         → Fault is at r1 (drop between WAN and r1 output) or on r1→r2 link.
  11:34  sudo ip netns exec r1 nft list ruleset:
         table ip filter { chain FORWARD { ... tcp dport 443 drop counter; ... } }
         Counter: packets 12 bytes 720 (and rising with each retry)
  11:35  CHANGE: sudo ip netns exec r1 nft delete rule ip filter FORWARD handle 17
  11:36  Restored: nc -zv 10.23.0.5 443 → succeeded
         curl → 200

Evidence:    sudo ip netns exec r1 nft list ruleset
             → chain FORWARD { tcp dport 443 drop counter packets 12 bytes 720 }
             Counter increases with each retry; confirms the rule is matching.

Root cause:  A firewall rule pushed to r1 this morning (firewall policy update at
             11:15) dropped all traffic destined for TCP/443. The intent was to
             block external port scanning; the rule was applied to the FORWARD chain
             without a source-address restriction, so it also blocked internal shop
             traffic.

Fix:         On r1: deleted the overly broad FORWARD rule (nft delete rule, handle 17).
             A replacement rule scoped to external sources will be pushed after change review.

Verification:sudo ip netns exec h1 curl -o /dev/null -sw '%{http_code}\n'
             https://shop.brewbase.test → 200

Prevention:  Add a post-deployment smoke test to the firewall change pipeline that
             checks TCP/443 reachability from each shop subnet before marking a
             policy push as successful.
```

---

## Fault 7 — Load-balancer health check wrong

```text
Title:       Every request to shop.brewbase.test returned 503; ordering site completely
             unavailable for approximately 20 minutes (14:00–14:20).
Impact:      All clients. lb1 returned 503 to every request despite app1 and app2 running.
Timeline:
  14:00  Reproduce: sudo ip netns exec h1 curl -sv https://shop.brewbase.test
         → HTTP/1.1 503 Service Unavailable
  14:01  L1-L6 pass (TLS handshake completes, certificate valid)
  14:02  L7: curl -sv → 503. HAProxy stats:
         sudo ip netns exec lb1 curl -s http://127.0.0.1:1936/stats | grep app
         → app1 DOWN L7STS/404; app2 DOWN L7STS/404
  14:03  Test backends directly:
         sudo ip netns exec lb1 curl -sv http://10.23.0.11:8080/health
         → HTTP/1.1 404 Not Found
         sudo ip netns exec lb1 curl -sv http://10.23.0.11:8080/healthz
         → HTTP/1.1 200 OK
  14:04  grep -n httpchk /etc/haproxy/haproxy.cfg inside lb1:
         option httpchk GET /health   ← should be /healthz
  14:05  CHANGE: sudo ip netns exec lb1 sed -i 's|GET /health$|GET /healthz|'
         /etc/haproxy/haproxy.cfg
         sudo ip netns exec lb1 haproxy -f /etc/haproxy/haproxy.cfg -sf $(cat /run/haproxy.pid)
  14:06  Stats page: app1 UP 1/1; app2 UP 1/1
  14:07  Restored: curl → 200

Evidence:    HAProxy stats: app1 DOWN L7STS/404; app2 DOWN L7STS/404
             curl http://10.23.0.11:8080/health → 404
             curl http://10.23.0.11:8080/healthz → 200
             haproxy.cfg: option httpchk GET /health (wrong path)

Root cause:  A code deployment last night renamed the health endpoint from /health
             to /healthz but the HAProxy configuration was not updated. HAProxy's
             health checks received 404 responses and marked all backends DOWN.

Fix:         On lb1: updated option httpchk in /etc/haproxy/haproxy.cfg from
             GET /health to GET /healthz; reloaded HAProxy with graceful reload
             (haproxy -sf).

Verification:sudo ip netns exec h1 curl -o /dev/null -sw '%{http_code}\n'
             https://shop.brewbase.test → 200

Prevention:  Add a deployment gate that checks whether the HAProxy health-check
             path exists on the new application version before promoting to production.
             Store the health endpoint path in a shared configuration file read by
             both the application Dockerfile and the haproxy.cfg template.
```

---

## Fault 8 — Expired certificate

```text
Title:       All HTTPS connections to shop.brewbase.test failed with "certificate has
             expired"; ordering site unavailable for approximately 10 minutes (08:00–08:10).
Impact:      All clients on all shops. The certificate expiry was not auto-renewed.
Timeline:
  08:00  Reproduce: sudo ip netns exec h1 curl -sv https://shop.brewbase.test
         → curl: (60) SSL certificate problem: certificate has expired
  08:01  L1-L5 pass (TCP/443 connects)
  08:02  L6: openssl s_client -connect shop.brewbase.test:443
         -servername shop.brewbase.test </dev/null 2>&1 | grep -E 'verify|notAfter'
         → verify error:num=10:certificate has expired
         → notAfter=Nov 17 00:00:00 2026 GMT  (yesterday)
  08:03  grep ssl /etc/haproxy/haproxy.cfg inside lb1 → bind *:443 ssl crt
         /etc/haproxy/certs/shop.pem
  08:04  CHANGE: Regenerate the certificate with a 365-day validity using the same
         CA key (see solution.sh for the exact openssl command):
         openssl req -new -key /etc/haproxy/certs/shop.key -subj "..." | \
           openssl x509 -req -CA /etc/ssl/lab-ca.crt -CAkey /etc/ssl/lab-ca.key \
           -days 365 -out /etc/haproxy/certs/shop.crt
         cat shop.crt shop.key > /etc/haproxy/certs/shop.pem
         sudo ip netns exec lb1 haproxy -f /etc/haproxy/haproxy.cfg \
           -sf $(cat /run/haproxy.pid)
  08:09  openssl s_client → Verify return code: 0 (ok); notAfter shows next year
  08:10  Restored: curl → 200

Evidence:    openssl s_client output:
             verify error:num=10:certificate has expired
             notAfter=Nov 17 00:00:00 2026 GMT

Root cause:  The TLS certificate for shop.brewbase.test expired at midnight. The
             certificate renewal job (certbot) failed silently six weeks ago due to
             a firewall rule blocking outbound port 80 on lb1, and no alert was
             configured for certificate expiry within 30 days.

Fix:         On lb1: regenerated the certificate for a further 365 days using the
             lab CA key; rebuilt shop.pem (cert + key concatenated); gracefully
             reloaded HAProxy.

Verification:sudo ip netns exec h1 openssl s_client -connect shop.brewbase.test:443
             -servername shop.brewbase.test </dev/null 2>&1 | grep 'Verify return'
             → Verify return code: 0 (ok)

Prevention:  Add a monitoring check that alerts when any public-facing certificate
             has fewer than 30 days until expiry. Fix the certbot outbound firewall
             rule and add a post-renewal smoke test to its systemd timer unit.
```
