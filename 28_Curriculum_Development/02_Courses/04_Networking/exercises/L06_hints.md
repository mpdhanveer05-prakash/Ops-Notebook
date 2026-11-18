# C04-L06 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the address plan</summary>

Start from the two prefixes you are allowed to use: `10.6.0.0/16` and `fd00:6::/48`. In `fd00:6::/48` the first three groups (`fd00:0006:0000`) are fixed, so your subnet ID goes in the **fourth** group: `fd00:6:0:10::/64` and `fd00:6:0:20::/64` are valid; `fd00:6:10::/64` is not inside the /48. Check each prefix with `ipaddress.ip_network(p).subnet_of(ipaddress.ip_network('fd00:6::/48'))`.
</details>

<details><summary>Hint 2: building the topology</summary>

Copy the lab's `files/dualstack.sh` as a starting point and save it under a new name (for example `shop6.sh`) in a folder of your own. Change the IPv4 and IPv6 addresses to your plan. Bring the lab topology down first (`sudo netlab down dualstack`), because both use the node names `h1`, `r1` and `h2`. Then run `sudo NETLAB_TOPOLOGY_PATH="$PWD" netlab up shop6`.
</details>

<details><summary>Hint 3: radvd</summary>

You need one `interface` block per router interface, each with `AdvSendAdvert on;` and one `prefix` block for that LAN's /64. Short intervals (`MinRtrAdvInterval 3; MaxRtrAdvInterval 10;`) make testing faster. Start it inside the router namespace with its own config and PID file: `sudo ip netns exec r1 radvd -C <file> -p <pidfile>`. If hosts get no addresses, check the router has IPv6 forwarding on and capture `icmp6` on a host.
</details>

<details><summary>Hint 4: a server on both stacks</summary>

`python3 -m http.server 8080 --bind ::` creates one dual-stack socket. `ss -ltn` inside the server's namespace should show `*:8080`.
</details>

<details><summary>Hint 5: evidence and the capture</summary>

For the capture, run `tcpdump -ni eth0 -vv icmp6` on a host while you restart `radvd`. The `-vv` output shows the RA's flags, router lifetime and the prefix option (with its valid and preferred lifetimes and the flags `onlink, auto`). To see an NS/NA pair, flush the host's neighbour cache (`ip -6 neigh flush dev eth0`) and ping the router.
</details>
