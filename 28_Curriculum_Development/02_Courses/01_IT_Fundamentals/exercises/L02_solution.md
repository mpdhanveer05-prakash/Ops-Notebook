# C01-L02 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## 1. Totals

| | Laptop BX-14 | Server R2-200 |
|---|---|---|
| Cores | 10 (2 performance + 8 efficiency) | 2 × 16 = **32** |
| Threads | 12 | 2 × 32 = **64** |
| RAM | 16 GB (16 GiB), **not ECC**, soldered | 256 GB (256 GiB) **ECC**, expandable to 2 TB |
| Storage types | One NVMe SSD (512 GB) | SATA SSD (2 × 480 GB, mirrored), NVMe SSD (4 × 3.84 TB), HDD (2 × 8 TB) |

## 2. Server features the laptop lacks (any four)

| Feature | Failure or problem it addresses |
|---|---|
| 2 × redundant hot-swap power supplies | One power supply or one power circuit fails; the server keeps running and the failed unit is replaced live |
| ECC memory | Single-bit memory errors are corrected and logged, preventing silent data corruption and crashes, and warning of a failing module |
| Hot-swap drives, boot drives in RAID 1 | A drive fails; data survives on its mirror and the drive is replaced without shutting down |
| BMC with web console and Redfish (out-of-band management) | The OS crashes or hangs; engineers can see the console, restart or reinstall remotely without visiting the data centre |
| 2 × 25 GbE network ports | A cable, port or switch fails; the second link keeps the server reachable (and both give far more bandwidth than Wi-Fi) |
| Separate management port | Management traffic stays on a private network, and remote access still works when the main network is misconfigured |
| 16 memory slots up to 2 TB | Memory can grow with the workload; the laptop's 16 GB is soldered and fixed |
| Rack form factor built for 24/7 cooling | Sustained full load without overheating or throttling |

## 3. How many VMs fit

```text
CPU:  64 threads − 4 reserved = 60 threads ÷ 2 vCPUs per VM = 30 VMs
RAM:  256 GiB − 16 GiB reserved = 240 GiB ÷ 4 GiB per VM  = 60 VMs
```

**30 VMs fit, and CPU (threads) is the limit.** RAM would allow twice as many. (Many real hypervisors allow some CPU over-commitment, which C01-L06 discusses, but Brewbase's rule forbids it here.)

## 4. Storage placement

- **(a) Hypervisor: the 2 × 480 GB SATA SSDs in RAID 1.** The hypervisor needs little space and modest speed but must survive a drive failure; the mirrored pair provides that, and keeps the fast drives free for VMs.
- **(b) VM disks and the database VM: the 4 × 3.84 TB NVMe SSDs.** VM disks, and the database in particular, make many small random reads and writes, which need NVMe's low latency and high parallelism; hot-swap allows a failed drive to be replaced live. (A good answer also mentions combining them with RAID so one failure does not lose data.)
- **(c) 30 days of backups: the 2 × 8 TB HDDs.** Backups are large, mostly written sequentially and rarely read, so the cheapest cost per terabyte matters most. (A strong answer notes that backups inside the same server are not enough on their own: a copy must also go elsewhere, as C01-L17 and C24 explain.)

## 5. 1,000 random reads

```text
HDD:   1,000 × 8 ms   = 8,000 ms = 8 seconds
NVMe:  1,000 × 0.1 ms = 100 ms   = 0.1 seconds
Ratio: 8 s ÷ 0.1 s = 80 times faster on NVMe
```

On the HDD, every random read needs the head to move to the right track and the platter to rotate to the right position: milliseconds of mechanical movement. The NVMe SSD has no moving parts and reaches any block electronically in a fraction of a millisecond, over a fast PCIe connection. Both sit below RAM in the memory hierarchy, but the HDD is the slowest local level, so a report that depends on random reads is dominated by the disk.

## 6. Note to the IT lead (example)

> The BX-14 is a good developer laptop: it has a fast processor for its size and a fast SSD, and it is portable. It is not built to run the shops' back-office systems around the clock: it has one power adapter, memory that cannot correct its own errors, a single drive, and no way to restart it remotely if it freezes, and its 16 GB of memory cannot be expanded, so it could host only about three small virtual machines. The R2-200 server has duplicate power supplies, self-correcting memory, replaceable drives and remote management, so it is the right machine for the rack.

## Marking notes

- **Part 1:** threads for the server must be 64, not 32 or 128. Accept "16 GiB" or "16 GB" for the laptop with a note that memory sizes are binary.
- **Part 2:** a feature without a failure it addresses earns half credit.
- **Part 3:** must show both limits; the answer "60 VMs" (ignoring CPU) fails. Accept 31 if the learner forgot the 4-thread reservation, with feedback.
- **Part 4:** each choice must name a property (random-read speed, cost per TB, redundancy). Putting the database on HDD fails.
- **Part 5:** both times with units and a ratio of 80. Accept "about 80 times" or "two orders of magnitude".
- **Part 6:** at least two server features in plain words; terms such as "ECC" or "BMC" must be explained if used. The "about three VMs" estimate is optional (16 GiB minus at least 4 GiB for the laptop leaves room for three 4 GiB VMs).
