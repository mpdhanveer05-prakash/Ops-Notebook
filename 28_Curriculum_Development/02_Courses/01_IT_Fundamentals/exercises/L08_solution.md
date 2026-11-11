# C01-L08 Practical assignment: reference solution

Open only after you have a complete answer of your own.

**1. CPU-bound processes**

PIDs **4410** and **4411** (the two `rebuild_report.py` workers):
- `STAT` is `R`: running or ready to run.
- `%CPU` is about 99% each, the most one single-threaded process can use (`NLWP` is 1).
- `ELAPSED` is just over an hour, so the 99% average means they have been busy for the whole hour, not for a moment.

**2. Family tree and which PID to signal first**

```text
4388  (the login session's parent, for example the SSH server process for this login)
 └── 4390  -bash                       login shell (the leading dash), state Ss
      └── 4402  python3 rebuild_report.py   parent of the report job, S, 0.0% CPU
           ├── 4410  python3 rebuild_report.py   worker, R, 99.2%
           └── 4411  python3 rebuild_report.py   worker, R, 98.7%
```

Signal **4402** first with SIGTERM. It is the parent that started the workers and is waiting for them (state S, 0% CPU), so it is the process that knows how to stop them and tidy up (for example delete a half-built report). Killing the workers directly might leave the parent waiting forever, make it start new workers, or leave partial output.

**3. Why the orders API is slow**

The VM has **2** cores and there are **2** CPU-bound workers that always want to run, so both cores are permanently occupied. When a till request arrives, the API's thread becomes ready but has to wait in the scheduler's queue until a time slice becomes free. The scheduler is fair, so the API still gets turns, but every request now waits behind the workers, and requests that need several slices wait several times. Its own `%CPU` is low (1.1%) because it needs little CPU; its problem is *waiting* for CPU, not using it. The load average would be at least 2 on this 2-core machine.

**4. The I/O-bound process**

PID **6001**, `rsync` copying images to `/mnt/backup`: state `D` (uninterruptible sleep, waiting for the disk or network storage) and only 2.1% CPU. A faster CPU would not speed it up; faster storage would.

**5. PID 5120**

A **zombie** (state `Z`, `<defunct>`): a child of the orders API (PPID 2210) that has finished but has not been collected by its parent. It is **not** causing the slowness: it uses no CPU and its RSS is 0. `kill -9 5120` would do nothing because it is already dead. It disappears when the orders API collects it or when the orders API is restarted (PID 1 then adopts and collects it). One zombie is harmless; report it to the API's developers, and investigate if the number grows.

**6. Orders API memory**

412,800 KiB ÷ 1,024 = **403.1 MiB**, about 9.8% of 4,096 MiB. Not a concern right now; nothing in the snapshot shows memory pressure. It is worth watching the trend over days (a leak would show as steady growth).

**7. Safe stop procedure (example)**

1. **Confirm and tell.** Check who owns the job (`ps -o user= -p 4402`) and contact them (the analyst) and the on-call lead: "your report is slowing the tills; we plan to stop it".
2. **Record the evidence.** Save the snapshot and the time; note PIDs 4402, 4410, 4411, their state and CPU.
3. **Polite stop.** `kill -TERM 4402`, then wait about 30 seconds and check with `ps -o pid,ppid,stat,cmd -p 4402,4410,4411`.
4. **Escalate only if needed.** If workers are still there, `kill -TERM 4410 4411` and wait again; use `kill -KILL` only for any PID still present after that, and note that its output is probably incomplete.
5. **Verify and report.** Confirm none of the three PIDs remain, the load average falls below 2 and the tills respond normally; tell the analyst and the shop. Suggest running the report at night with a lower priority (for example `nice -n 19`) or on another machine.

**Marking notes**
- Accept 4388 described in any reasonable way (SSH server, terminal emulator, "the session's parent"); what matters is that 4390 is the login shell and 4402 the parent of both workers.
- Accept signalling the workers first only if the answer explains the risk to the parent's clean-up and still sends SIGTERM before SIGKILL.
- Reject any procedure whose first signal is SIGKILL, or which has no verification step.
- Accept 403 MiB or 403.1 MiB; reject 412.8 MiB or 0.41 GB without a unit explanation.
