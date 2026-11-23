# L02 Knowledge Check — Answers

1. **Why is a Generation 2 VM required for Windows Server 2025?**
   Generation 2 provides UEFI firmware, Secure Boot, and synthetic (high-performance) network and storage drivers. Windows Server 2025 requires UEFI and TPM 2.0 at setup; Generation 1 VMs use legacy BIOS firmware and cannot satisfy these requirements without workarounds.

2. **What is the purpose of the internal virtual switch in this lab?**
   An internal switch connects the VMs to each other and to the Hyper-V host but isolates them from the physical LAN. This prevents the evaluation VMs from interfering with the production network and prevents external machines from connecting to the lab without going through the host.

3. **What does the New-NetNat command add to the network configuration?**
   New-NetNat creates a NAT rule that translates outbound connections from the internal subnet (192.168.10.0/24) to the host's external IP address. Without NAT, the VMs cannot reach the internet because they are on a private address range that is not routable on the LAN.

4. **Which sconfig option sets a static IP address?**
   Option 8 — Network Settings. It presents a sub-menu to select the network adapter and choose between DHCP and a static address. Enter the IP, subnet mask, and default gateway values from the lab IP plan.

5. **What command verifies the evaluation licence status and remaining days?**
   `slmgr /dlv` run from an elevated command prompt. It displays the licence description, licence status, and for evaluation licences the remaining evaluation time in days, hours, and minutes.

6. **What is the difference between a standard checkpoint and a production checkpoint?**
   A standard (classic) checkpoint saves the VM's RAM along with the disk state, allowing fast restore but creating a large checkpoint file. A production checkpoint triggers the guest's Volume Shadow Copy Service (VSS) to create an application-consistent backup on disk without saving RAM; the VM must be restarted to restore from it. Production checkpoints are safer for domain controllers.

7. **What static IP is assigned to APP01 in the Brewbase lab plan?**
   192.168.10.20, with subnet mask 255.255.255.0 (/24) and default gateway 192.168.10.1.

8. **Why do DC01 and DC02 initially point to themselves for DNS?**
   Before the domain exists, there is no Windows DNS server. Each DC must point to itself so that Active Directory Domain Services can register its SRV records during promotion and so that the AD DS promotion wizard can locate the DNS server. After promotion, DC01 should point to DC02 for DNS, and DC02 should point to DC01, so each has a healthy secondary in case the other is offline.
