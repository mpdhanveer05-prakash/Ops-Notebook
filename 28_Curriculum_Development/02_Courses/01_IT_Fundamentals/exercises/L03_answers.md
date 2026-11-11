# C01-L03 Knowledge check: answers

1. **c) Calculating the totals in a spreadsheet.** That is the spreadsheet application's own work, done in user mode. Scheduling (a), permission checks (b) and talking to hardware through drivers (d) are kernel jobs.

2. **b) It makes a system call, and the kernel reads the file for it after checking permissions.** User-mode programs cannot touch the disk controller (a) or another process's memory (d). The firmware (c) is finished once the OS has booted.

3. **a) 3, 2, 4, 1, 5.** UEFI firmware runs first and loads the boot loader (GRUB); GRUB loads the kernel; the kernel starts the first process (systemd); systemd starts the services, including the login screen.

4. **The CPU enforces two privilege levels.** In kernel mode any instruction is allowed, including those that control devices and memory mappings; in user mode the CPU refuses them, and each program can only reach its own memory. A browser runs in user mode, so when it misbehaves the CPU traps the bad access, the kernel ends that one process, and everything else carries on. Most drivers run in kernel mode as part of the kernel, so a driver bug can corrupt kernel memory or hang the hardware, and the whole machine stops (a Windows stop error or a Linux kernel panic).

5. **Each process gets its own private address space that the kernel maps onto real RAM.** The kernel keeps a page table per process, and the CPU's memory management unit translates every address through it. A process has no mapping for another process's pages, so there is no address it could use to reach them. (Paging is the related ability to move rarely used pages out to a swap or page file and bring them back on a page fault.)

6. Suggested answers (any well-reasoned alternative is acceptable):
   - **(a) Head-office laptops: Windows 11.** Staff need Microsoft 365 desktop apps and central management alongside the rest of the Windows estate; it is what office users and the support team know.
   - **(b) Cloud servers for the API and database: Linux** (for example Ubuntu 24.04 LTS). No per-server licence fee, small and scriptable, runs headless, and it is the default and best-supported choice on every cloud and for containers.
   - **(c) Domain controllers: Windows Server.** Active Directory domain controllers run only on Windows Server.

7. **Depends on your computer; the method is what is marked.**
   - *Windows 11:* `winver` or Settings → System → About gives the edition, version (for example 25H2) and OS build (for example 26200.xxxx); the support end date comes from Microsoft's Windows 11 release information page for that version and edition (for example, 25H2 Home/Pro: 12 October 2027).
   - *macOS:* Apple menu → About This Mac gives the version and build; Apple publishes no end date, so the evidence is that Software Update still offers updates.
   - *Linux:* `cat /etc/os-release` and `uname -r`; the Ubuntu release-cycle page gives the end of standard support (24.04 LTS: May 2029).
   A complete answer names the tool for each fact and states "supported" or "not supported" with the date checked.

8. **Two of these risks:** newly found security holes are no longer fixed, so an attacker can use published exploits against it; new versions of applications, browsers and drivers stop supporting it, so things break one by one; it can fail audits, insurance or payment-card requirements. **What changed:** since 14 October 2025 Windows 10 no longer receives regular security updates (only paid Extended Security Updates, for a limited time), technical help or feature fixes. "It works" today says nothing about whether it is safe.

9. **The driver layer.** The hardware is detected (it appears in Device Manager), but the kernel has no working driver for it. First checks: (1) open the device's properties and read the **Device status** message and error code on the **General** tab, then look at the **Driver** tab to see whether a driver is installed; (2) install or update the driver from Windows Update (optional updates) or the adapter maker's site, then unplug and replug. If another USB port or computer behaves the same, you have ruled out the port.
