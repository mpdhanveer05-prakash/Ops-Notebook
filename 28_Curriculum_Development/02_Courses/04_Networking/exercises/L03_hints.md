# C04-L03 Practical assignment: hints

Open one hint at a time, and only after a real attempt.

<details><summary>Hint 1: capturing ARP with tcpdump</summary>

Use `sudo tcpdump -i eth0 arp -n` in one terminal while running the ping in another. The `-n` flag prevents reverse DNS lookups which would clutter the output. You should see exactly two ARP packets: one request (broadcast) and one reply (unicast).
</details>

<details><summary>Hint 2: identifying the OUI</summary>

The first three bytes (six hex characters) of a MAC address are the OUI. For example, in `52:54:00:c4:01:25`, the OUI is `52:54:00`. Enter that at macvendors.com or search the IEEE public registry at regauth.standards.ieee.org/rag-web/. QEMU NICs use `52:54:00`.
</details>

<details><summary>Hint 3: reading bridge fdb output</summary>

Each line from `bridge fdb show dev br0` has the form `MAC dev br0 master br0 permanent` or similar. The word `permanent` means the entry was manually configured (like the bridge's own MAC); entries without `permanent` were dynamically learned. The special entry `33:33:xx:xx:xx:xx` entries are IPv6 multicast.
</details>

<details><summary>Hint 4: the step-by-step first communication</summary>

Start from the moment the IP stack decides to send. It checks the routing table: same subnet or not? If same subnet, it needs the destination host's MAC directly. If the ARP cache has no entry, it broadcasts an ARP request. While waiting for the reply, the IP stack queues the original packet. On receiving the ARP reply, it caches the MAC and sends the queued packet inside a unicast frame.
</details>
