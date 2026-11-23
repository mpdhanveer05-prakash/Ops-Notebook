# L02 Knowledge Check — Hints

1. Think about what UEFI and TPM 2.0 provide that BIOS cannot. Check the Windows Server 2025 hardware requirements.

2. "Internal" in Hyper-V means connected to the host and to each other, but isolated from the external network. Consider what that means for a lab environment.

3. The VMs use private (RFC 1918) IP addresses. Without something translating these addresses, they cannot communicate with the internet. What networking technology solves this?

4. sconfig presents a numbered menu. Count the options: computer name is 2, Windows Update is 6, Remote Desktop is 7, network is 8.

5. slmgr.vbs is the Software Licence Manager script. The /dlv switch stands for "display licence verbose".

6. Think about what a RAM snapshot means for size and consistency. A production checkpoint is like a backup that relies on VSS for consistency.

7. Look at the lab IP plan table in section 4. APP01 is the application server in the 192.168.10.x range.

8. Consider the chicken-and-egg problem: before you have a DNS server you need a DNS server to find domain controllers. The first DC resolves this by acting as its own DNS server during promotion.
