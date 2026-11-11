# C01-L04 Practical assignment: reference solution

Open only after you have a complete answer of your own.

**1. Hypervisor**
- **Hyper-V, a type 1 hypervisor.** Reasons: it is included in Windows 11 Pro at no cost; it runs Windows Server guests very well (same vendor, integration drivers built in) and Ubuntu has Hyper-V drivers in its kernel; its virtual switches cover every network need here (external, internal, private, plus the Default Switch for NAT).
- **Consequence:** once Hyper-V's hypervisor is on, Windows runs on top of it, so VirtualBox (or VMware Workstation) on the same PC can only run through the Windows Hypervisor Platform, more slowly.
- **Also accepted:** VirtualBox 7.x (type 2), with the reasons "free, cross-platform, the trainer may already know it, host-only networking is simple", provided the answer notes that Hyper-V-based Windows features should be switched off for best VirtualBox performance.

**2. What is promised** (checked with Python)

| Resource | Calculation | Total | Host | Verdict |
|---|---|---|---|---|
| vCPUs | 4 × 2 + 4 | **12 vCPUs** | 16 logical processors | Ratio 0.75 : 1, not over-committed |
| RAM | 4 × 4 GiB + 8 GiB | **24 GiB** | 32 GiB | 8 GiB left for Windows 11: not over-committed, adequate if the trainer keeps host applications light |
| Disk (maximum) | 4 × 40 GiB + 60 GiB | **220 GiB = 236.2 GB** | 600 GB free (= 558.8 GiB) | Fits even if every disk fills (about 39% of free space); snapshots add more |

**3. Provisioning.** Thin (dynamically expanding) disks: they start small and the totals fit anyway. Risk: snapshots and growth fill the host SSD and every VM fails at once. Watch: check free space on the SSD weekly (File Explorer or `Get-Volume`) and delete snapshots after each course.

**4. Networking**

| Need | Mode | Why |
|---|---|---|
| VMs talk to each other and the PC privately | Hyper-V **internal** switch (VirtualBox: host-only network) | Private network inside the PC; nothing outside can reach it |
| Every VM downloads updates | **Default Switch** (NAT) as a second adapter (VirtualBox: NAT) | Outgoing internet access that works on any network |
| Trainees' laptops open the web page | **External** switch (bridged) on the one web-server VM | The VM gets its own office-network address that trainees can reach. Alternative: NAT port forwarding on the PC plus a Windows firewall rule |

Sketch (any equivalent drawing is fine):

```text
 Office network ─────────────── trainees' laptops
      │ (external switch, bridged: web VM only)
 ┌────┴──────────────── Training PC (Windows 11 Pro + Hyper-V) ──────────────┐
 │  ubu1 (web)   ubu2   ubu3   ubu4   winsrv1                               │
 │    └──────┴──────┴──────┴──────┴── internal switch (private lab network) ─┤
 │    └──────┴──────┴──────┴──────┴── Default Switch (NAT) → internet        │
 └──────────────────────────────────────────────────────────────────────────┘
```

**5. Ten copies of the web application: containers.** They share one kernel and start as processes in about a second, and each copy needs megabytes, not a 40 GiB disk and 4 GiB of RAM. On this PC, run them inside one of the Ubuntu VMs (which provides the Linux kernel), or with a tool such as Docker Desktop, which runs its own small Linux VM.

**6. VMware Workstation Pro.** Yes: since 11 November 2024 Workstation Pro is free for all uses, including commercial training. The trainer must register a Broadcom account and download it from Broadcom's support portal; note that it would also run on top of Hyper-V's hypervisor if Hyper-V stays enabled.

**Marking notes**
- Accept 236 GB (rounded); accept the disk percentage as 37-40% depending on whether the learner compared GiB with GiB or GB with GB.
- A network design that relies only on NAT for trainee access, without port forwarding, does not meet the criterion.
- An answer that says "Hyper-V is type 2 because you install it from Windows features" is a key error; refer the learner to section 4.2.
- A container answer that ignores where the Linux kernel comes from is acceptable but should be mentioned in feedback.
