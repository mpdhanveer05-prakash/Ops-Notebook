# C01-L08 Knowledge check: answers

1. **b) A process is a running instance of a program; one program can run as several processes at once.** (a) confuses the file with the running instance. (c) is the wrong way round: threads *share* the process's memory; each thread only has its own stack and registers. (d) is false: a restarted program is a new process with a new PID.

2. **b) S (sleeping).** The editor is waiting for an event (your key press) and uses no CPU until it arrives. R would mean it is running or ready to run, T that it was paused, Z that it has finished and not been collected.

3. **Processes for isolation and robustness; threads for responsiveness and parallel work.** Separate processes mean (any two of): a crashing tab does not take down the whole browser; a malicious page cannot read the memory of another site's process; parts such as graphics or networking can be restricted (sandboxed) to only the permissions they need; the operating system can measure and limit each part separately. Each process has many threads so that one slow job (decoding an image, waiting for the network, running a script) does not freeze the others, and so that work can run in parallel on several cores.

4. **About half a core each; `top` shows about 50% for each.** 4 cores shared by 8 equally ready threads gives 4 ÷ 8 = 0.5 of a core per thread over time. Because `top` counts 100% as one whole core, each thread appears at about 50%, and the overall CPU line shows about 0% idle.

5. **One logical processor is completely busy.** Task Manager shows a process's CPU as a share of *all* logical processors, so 100 ÷ 8 = 12.5% is one logical processor at full use. A program that should be idle but is pinned there most likely has a thread stuck in a busy loop (CPU-bound). Look at the per-processor graphs, then at the process's details (and, if it is your own program, its logs).

6. **`ps -o pid,ppid,stat,nlwp -p 2048`** (adding `cmd` is useful but not required). `-p` selects the process by PID; `-o` chooses the columns: PID, parent PID, state and number of threads. `grep -E 'PPid|State|Threads' /proc/2048/status` is also acceptable (it shows the same facts except its own PID).

7. **`kill -9` gives the program no chance to clean up.** Files it was writing may be left half-written or corrupt, work in progress (an order taken from a queue, a database transaction) can be lost, temporary files and lock files stay behind and may stop the program from starting again, and other systems are not told it has gone. They should identify the process, send SIGTERM (`kill PID`), wait a reasonable time, check whether it ended, and only then use `kill -9`. For a service, they should stop it through its service manager.

8. **A zombie is a process that has already finished, but whose parent has not collected its exit status.** Only a small entry in the process table remains. `kill -9` does nothing because there is no running program left to kill. It disappears when its parent collects it (calls `wait`) or when the parent itself ends, after which PID 1 adopts the zombie and collects it. So the fix is to fix or restart the parent.

9. **A memory leak.** Resident memory growing steadily for days and never shrinking, with normal CPU, means the program keeps asking for heap memory and never releases it. Short term: plan a controlled restart of the orders API (politely, through its service manager) before the machine starts swapping, and keep watching the graph. Long term: report it to the developers with the evidence (the growth rate, about 1.1 GiB over 72 hours, roughly 16 MiB an hour) so they can find and fix the leak in the code; a monitoring alert on the trend would catch it earlier next time.
