# C01-L04 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: which hypervisors can this PC run?</summary>

The PC runs Windows 11 **Pro**, so Hyper-V is available as well as VirtualBox (section 4.9). One of them is type 1, the other type 2. Think about which one handles a Windows Server guest and a private network between VMs well, and what happens to the other one once Hyper-V's hypervisor is switched on (section 4.2, the box "Why this matters on Windows").
</details>

<details><summary>Hint 2: adding up the promises</summary>

Multiply each VM's figures by the number of VMs, then add the Windows Server VM. Compare vCPUs with **logical processors** (16), not cores. A ratio below 1 : 1 means no CPU over-commitment. For RAM, subtract the total from 32 GiB and ask whether what is left is enough for Windows 11 itself.
</details>

<details><summary>Hint 3: GiB and GB</summary>

The VM disks are in GiB; the free space is in decimal GB. Convert one into the other before comparing: 1 GiB = 1,073,741,824 bytes = about 1.074 GB (C01-L01). Section 7.4's script does the same comparison.
</details>

<details><summary>Hint 4: three network needs, possibly three answers</summary>

Read the table at the end of section 4.5. One requirement is "outgoing only", one is "private, inside this PC", one is "reachable from other computers on the office network". A VM can have more than one virtual network card, each in a different mode.
</details>

<details><summary>Hint 5: ten copies in a few seconds</summary>

How long does a VM take to boot an OS, and how much disk does each copy need? Compare with a container (section 4.7). Also remember that Linux containers need a Linux kernel: where would that kernel come from on this Windows PC?
</details>

<details><summary>Hint 6: VMware in 2026</summary>

Section 4.9's "What changed" box has the date Workstation Pro became free and how it is downloaded.
</details>
