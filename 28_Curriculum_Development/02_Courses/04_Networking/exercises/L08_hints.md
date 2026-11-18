# C04-L08 Practical assignment: hints

<details><summary>Hint 1: VLAN plan design</summary>

Start by listing every category of device (tills, servers, phones, management). Each category should be isolated if it has different trust levels or traffic patterns. Assign VLAN IDs in a memorable scheme (e.g. VLAN 10=tills, 20=servers, 30=phones, 99=management). Assign each VLAN its own /24 subnet and choose a gateway IP (usually .1).
</details>

<details><summary>Hint 2: seeing 802.1Q tags in tcpdump</summary>

By default, `tcpdump` strips VLAN tags before displaying. Use `-e` to show Ethernet headers including the tag: `sudo tcpdump -i eth0.10 -e`. You will see `vlan 10` in the output for tagged frames. Alternatively capture on the parent interface (`eth0`) where the raw tagged frames are visible.
</details>

<details><summary>Hint 3: router-on-a-stick frame flow</summary>

Trace these steps: (1) Till ARP for the gateway sub-interface IP (which is in VLAN 10). (2) The frame leaves the till untagged, the access port tags it VLAN 10, the trunk carries it tagged to the router. (3) The router's eth0.10 sub-interface receives and strips the VLAN 10 tag. (4) The router looks up the destination in its routing table and finds it via eth0.20. (5) It sends a new frame out eth0.20 (which re-tags it VLAN 20), the trunk carries it to the switch, the switch strips the VLAN 20 tag and delivers it to the server's access port.
</details>
