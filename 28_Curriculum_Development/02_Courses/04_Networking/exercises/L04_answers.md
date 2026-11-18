# C04-L04 Knowledge check: answers

1. **c) 14.** A /28 has 4 host bits: 2⁴ = 16 addresses. Subtract 2 (network + broadcast) = 14 usable hosts.

2. **c) 172.16.5.128.** The /26 mask is 255.255.255.192. 130 in binary is 10000010; AND with 11000000 = 10000000 = 128. Network address is 172.16.5.128.

3. **b) 172.16.0.0/12.** Docker's default bridge network uses addresses from the 172.16.0.0/12 range (specifically 172.17.0.0/16 for the default bridge). The /8 range (10.0.0.0) is typically used for larger cloud VPCs.

4. **c) The frame is sent to the default gateway.** 10.0.2.5 AND 255.255.255.0 = 10.0.2.0, which is different from 10.0.1.0 (the host's network). Different network → route to default gateway.

5. **a) A packet to this address is delivered to every host in 10.1.0.0/24.** The broadcast address (all host bits = 1) causes every device on the subnet to receive and process the packet. It is not a gateway or reserved address.

6. **c) 192.168.13.254.** A /22 covers 4 × /24 blocks. 192.168.10.0/22 spans 192.168.10.0 through 192.168.13.255. Broadcast is 192.168.13.255; last usable host is 192.168.13.254.

7. **b) DHCP failed and the server assigned itself an APIPA address.** APIPA (Automatic Private IP Addressing, Windows) or zeroconf (Linux) assigns a 169.254.x.x address when no DHCP response is received. This is a production incident indicator.

8. **c) Apply bitwise AND with the mask to both IPs and compare results.** This is the kernel's exact algorithm. If both ANDs produce the same result, they are on the same network; otherwise, the destination is remote and the packet goes to the gateway.
