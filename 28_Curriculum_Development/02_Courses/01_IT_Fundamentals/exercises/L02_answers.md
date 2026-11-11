# C01-L02 Knowledge check: answers

1. **b) Each core runs two hardware threads (SMT).** Windows counts every hardware thread as a logical processor, so 6 cores with simultaneous multithreading appear as 12. Disabled cores (a) are not shown as logical processors; two CPUs (c) would show "Sockets: 2"; GPUs (d) are never counted as logical processors.

2. **b) RAM is volatile and hundreds of times faster to access than an SSD.** RAM answers in about 100 ns; an NVMe SSD's random read takes roughly 20-100 µs, which is 200 to 1,000 times longer. RAM loses its contents without power (so a is wrong); RAM and flash are different technologies (c); and an SSD is persistent, keeping data without power (d).

3. **b) The SATA interface tops out at about 600 MB/s.** SATA signals at 6 Gbit/s and uses 10 bits on the wire for every 8 bits of data, leaving 600 MB/s at most; real SATA SSDs reach about 550 MB/s. A figure like 3,500 MB/s belongs to an NVMe SSD on PCIe, so the listing is either wrong or describes an M.2 NVMe drive mislabelled as SATA.

4. **Swapping moves the program's working memory from the RAM level of the hierarchy down to the storage level.** RAM answers in about 100 ns; even an NVMe SSD takes tens of microseconds and an HDD several milliseconds, hundreds to tens of thousands of times longer. When the operating system runs out of RAM, it writes less-used memory pages to storage and must read them back whenever a program touches them, so many memory accesses that used to cost nanoseconds now cost micro- or milliseconds. The CPU spends its time waiting, the disk is constantly busy, and everything feels frozen even though the CPU itself is not overloaded.

5. Example answers:
   - **(a) NVMe SSD:** a database making thousands of small random reads per second needs fast random access and many requests in parallel; an HDD manages only 100-200 random reads per second.
   - **(b) HDD:** backups are large, written once a night and rarely read, so the lowest cost per terabyte matters more than speed.
   - **(c) NVMe SSD:** a developer's system drive starts programs, builds code and runs VMs, all of which need fast random access; NVMe costs about the same as SATA SSD today. (A SATA SSD is acceptable if justified by an older laptop that has no NVMe slot.)

6. Any three, each with the failure it addresses:
   - **Redundant, hot-swappable power supplies** on separate circuits: one power supply or power circuit failing does not stop the server.
   - **ECC memory:** corrects single-bit memory errors and reports failing modules, preventing silent data corruption and crashes.
   - **Hot-swappable drives in RAID:** a drive can fail and be replaced without data loss or downtime.
   - **Redundant network ports:** a failed cable, port or switch does not cut the server off.
   - **Out-of-band management (BMC):** engineers can restart, repair or reinstall the server remotely even when its operating system has crashed.
   - **Rack mounting and data-centre cooling:** designed to run at full load 24/7 without overheating; a laptop throttles under sustained load.

   A laptop also has a single disk, a battery that degrades and no way to be managed when it is frozen.

7. **Answers depend on your computer.** A complete answer names a tool for each item, for example: CPU model, cores and logical processors from Task Manager → Performance → CPU (Windows), System Information → Hardware Overview (macOS) or `lscpu` (Linux); total RAM from Task Manager → Memory, About This Mac or `free -h`; disk type from Task Manager → Disk 0 "Type", System Information → Storage or `lsblk -d -o NAME,ROTA,TRAN`. Check: logical processors must be greater than or equal to cores (equal on Apple Silicon or CPUs without SMT), and RAM should be a little below the advertised amount.

8. **About 5.6 ms average rotational latency; roughly 64 random reads per second.**
   ```text
   5,400 rpm ÷ 60 = 90 revolutions per second
   One revolution = 1 ÷ 90 s = 11.11 ms
   Average rotational latency = half a revolution = 5.56 ms
   Average random read ≈ 10 ms seek + 5.56 ms = 15.56 ms
   Reads per second ≈ 1,000 ms ÷ 15.56 ms ≈ 64
   ```
   Compare: a 7,200 rpm drive's average rotational latency is 4.17 ms. Slower-spinning drives are cheaper and quieter but worse at random access.

9. **The tool was built only for x86-64 (amd64), and both failing machines have ARM64 CPUs.** `exec format error` means the operating system was asked to run a file whose machine instructions are not for this CPU's instruction set. Confirm by checking the architecture of each machine (`uname -m` prints `arm64` on the Mac and `aarch64` on the Graviton server, while Windows reports `AMD64` in `$env:PROCESSOR_ARCHITECTURE`) and then looking at the tool's download page or release files: if only an amd64/x86_64 build was downloaded, fetch the arm64/aarch64 build instead. On Linux, `file <program>` also shows which architecture a program was built for.
