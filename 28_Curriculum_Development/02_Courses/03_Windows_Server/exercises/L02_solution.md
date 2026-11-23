# L02 Knowledge Check — Solutions

1. Windows Server 2025 requires UEFI firmware and TPM 2.0 at setup time — the same requirements as Windows 11. Generation 1 Hyper-V VMs emulate legacy BIOS and do not provide a vTPM. Generation 2 provides synthetic UEFI firmware and an optional vTPM 2.0, satisfying the hardware requirements. It also provides faster network and storage through synthetic devices rather than emulated legacy hardware.

2. The internal switch creates a private network segment that includes the VMs and the Hyper-V host. VMs can communicate with each other and with the host's management OS, but physical machines on the LAN cannot reach the VMs directly. This is the right design for a lab that runs AD DS: you want DNS, DHCP, and AD services contained within the lab, not broadcasting to your production network.

3. New-NetNat creates a NAT table on the Hyper-V host. When a VM sends a packet to the internet, the host rewrites the source address to its own external IP, forwards the packet, and when the reply arrives, rewrites the destination back to the VM's private IP. The internet sees only the host's IP, not the lab VMs.

4. sconfig option 8 opens the Network Settings sub-menu. From there, choose the network adapter, then select "S" for static address entry. The order of prompts is: IP address, then subnet mask, then default gateway. The gateway for all lab VMs is 192.168.10.1 — the host's NAT adapter IP.

5. Run `slmgr /dlv` in an elevated Command Prompt or PowerShell window. The output shows the licence type, partial product key, channel, and for evaluation licences the remaining evaluation period. Keep a note of the expiry date; rebuild scripts can recreate the lab when the evaluation expires.

6. A standard checkpoint captures the VM's memory state along with the disk differencing disk. The snapshot is fast and self-consistent but can be large (RAM size + disk delta). A production checkpoint does not save RAM; instead it triggers VSS inside the guest to flush I/O and mark a consistent on-disk state, then writes only the disk delta. Restoring from a production checkpoint requires rebooting the VM, which is acceptable for a DC. Use production checkpoints for domain controllers to avoid AD database inconsistency issues.

7. APP01 is assigned 192.168.10.20. Set this with sconfig option 8 (Network Settings) or with PowerShell: `New-NetIPAddress -IPAddress 192.168.10.20 -PrefixLength 24 -DefaultGateway 192.168.10.1 -InterfaceIndex (Get-NetAdapter).IfIndex`.

8. Active Directory Domain Services uses DNS SRV records for clients and other DCs to locate domain controllers. During promotion, the AD DS setup wizard creates the DNS zone and registers these records. It needs a reachable DNS server to do this — and before the forest exists, the only DNS server available is the one being created on DC01 itself. Setting DC01's DNS to 127.0.0.1 or 192.168.10.10 (itself) satisfies this requirement. After both DCs are promoted, update each DC to point to the other DC for DNS redundancy.
