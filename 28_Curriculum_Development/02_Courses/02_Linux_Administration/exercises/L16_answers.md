# C02-L16 Knowledge check: answers

1. **d) `available`.** It estimates how much memory can be given to new work without swapping: free memory plus the page cache and reclaimable kernel caches the kernel can drop. `free` (a) ignores reclaimable cache and is normally small; `used` (b) is what is taken; `buff/cache` (c) is mostly, but not entirely, reclaimable (shared memory and dirty pages are not immediately).

2. **b) It uses about 176 MiB of RAM right now** (180,000 KiB / 1,024). VSZ is the size of its virtual address space, much of which is reserved or mapped but not resident, so (a) is wrong. Nothing in the figures shows swapping (c) or an imminent OOM kill (d).

3. **No, not now.** `swpd 820000` means about 800 MiB of pages were swapped out at some point, but `si 0 so 0` means nothing is moving between RAM and swap: the swapped pages are not needed. Memory pressure shows as *sustained* non-zero `si`/`so` (with low free/cache and rising `wa`). Keep watching, but no action is needed.

4. ```bash
   sudo fallocate -l 2G /swap2            # or: sudo dd if=/dev/zero of=/swap2 bs=1M count=2048
   sudo chmod 600 /swap2
   sudo mkswap /swap2
   sudo swapon /swap2
   echo '/swap2 none swap sw 0 0' | sudo tee -a /etc/fstab
   echo 'vm.swappiness = 10' | sudo tee /etc/sysctl.d/99-swappiness.conf
   sudo sysctl -p /etc/sysctl.d/99-swappiness.conf
   swapon --show; sysctl vm.swappiness
   ```

5. `vm.swappiness` (0-200, default 60) sets how strongly the kernel prefers swapping out anonymous memory versus dropping page cache when it has to reclaim memory. Low values keep application memory in RAM longer and sacrifice cache; high values swap more readily. It does **not** mean "start swapping when memory is X% used", and 0 does not completely disable swap.

6. (a) The **whole-system OOM killer**: `Out of memory` means the machine as a whole ran out of RAM and swap, and the kernel chose the victim among all processes. (b) The **cgroup OOM killer**: `Memory cgroup out of memory` means a cgroup (for example a systemd service with `MemoryMax=`) hit its limit, and the victim was chosen inside that cgroup only; the rest of the machine was not short of memory. The memory report between the lines also shows `constraint=CONSTRAINT_MEMCG` and the cgroup path in case (b).

7. RAM plus swap is 6 GiB = 6,144 MiB. The process uses 2,800 + 200 = 3,000 MiB, so its badness is about 3,000 / 6,144 x 1,000 = **488**. `oom_score_adj = -300` subtracts 300, giving about **188**: still a candidate, but now less likely to be chosen than any process with a higher badness.

8. Removing the limit hides the problem and widens its impact. The three `oom-kill` results show the service grows beyond 256 MiB: either a leak or a genuine need. Without the limit it would keep growing until the **whole server** runs out of memory and the kernel might kill something more important, after a period of thrashing. Instead: look at the evidence (`journalctl -k` sizes at each kill, `systemctl status` memory over time, the service's own logs) to decide whether it is a leak (fix the code or configuration; C02-L17) or a real requirement (raise the limit deliberately, with measured headroom, perhaps adding `MemoryHigh=`), and add an alert on OOM kills.
