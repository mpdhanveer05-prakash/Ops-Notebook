# C02-L22 Knowledge check: answers

1. **c) Disk I/O.** The load (5.8 on 2 CPUs) is high, but almost none of it is CPU demand: `r` is 0-1 and `us` is 3%. Five tasks are in uninterruptible sleep (`b` = 5), which Linux counts in the load average, and 70% of CPU time is iowait. Next steps: `iostat -xz 1` to see which device has high `await` and `aqu-sz`, `pidstat -d 1` to see who is doing the I/O, and `si`/`so` to rule out swapping as the source of the I/O.

2. **c) `si` and `so` are non-zero in every line of `vmstat 1`.** Pages moving between RAM and swap continuously is memory saturation happening now. (a) Low `free` is normal: Linux uses spare memory for cache, and `available` is the useful number. (b) `swpd` is how much swap is occupied, possibly by pages swapped out long ago and never needed again. (d) A large cache is healthy.

3. **`%iowait` is the share of time a CPU was idle while at least one I/O request was outstanding.** The CPU had nothing runnable because the tasks that wanted to run were waiting for the disk (or network storage). Adding CPUs adds more idle CPUs waiting for the same slow device; the work would not finish sooner. Fix the I/O side: faster or less contended storage, fewer synchronous writes, caching, or less I/O. Note also that iowait can *hide*: if a CPU-bound process soaks up the idle time, iowait drops although the disk is just as slow.

4. (a) `sudo systemctl enable --now sysstat` (pulls in `sysstat-collect.timer`; check with `systemctl list-timers 'sysstat*'`). (b) `sar -W` (today's file is the default; `sar -S` shows swap space usage, `-W` the activity). (c) `sar -u -f /var/log/sysstat/sa11 -s 03:00:00 -e 04:00:00` (on Rocky, `/var/log/sa/sa11`).

5. Run `mpstat -P ALL 1` (or `top` and press `1`) and `pidstat -u 1 -p <PID of the job>` (or `pidstat 1` to list all). **Confirmation:** one CPU near 100% `%usr` (+`%sys`) while the others are mostly idle, and the job's process at about 100% `%CPU` in `pidstat`. The job is single-threaded and limited by the speed of one CPU: 25% overall is exactly one of four CPUs. More CPUs will not help; a faster CPU, parallelising the job, or making it do less work will.

6. **No, not on this evidence.** `%util` only says that *some* request was in flight during almost the whole interval. NVMe and SSD-backed virtual disks process many requests in parallel, so they can be 100% "utilised" with headroom left. The latency (`w_await` 0.4 ms) is excellent and the queue (`aqu-sz` 0.9) is below one request on average, so nothing is waiting. Saturation would show as `await` rising (tens of ms or more) and `aqu-sz` growing while throughput stops increasing.

7. **About 6.** Requests in the system ≈ arrival rate × time in system = (400 + 100) per second × 0.012 s = **6** requests on average (Little's law, as in section 5.2). If `await` doubled to 24 ms at the same 500 requests/s, about **12** would be queued or in service: a growing queue at constant load is the signature of a device becoming saturated (or slower).

8. **Utilisation** (how busy is it?), **saturation** (is work waiting for it?) and **errors** (is it failing?), asked for each resource: CPU, memory, disk and network. This is a simplified form of the **USE method**, taught fully in **C22-L14**.
