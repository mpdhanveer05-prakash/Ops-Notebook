# C02-L10 Knowledge check: answers

1. **b) `D`.** Uninterruptible sleep means the process is waiting inside the kernel (usually for disk or network storage); signals, including SIGKILL, are delivered only when that wait ends. `S` sleeps can be interrupted, `T` is stopped and dies at once on SIGKILL, and `Z` is already dead.

2. **Tasks are waiting for I/O, not for CPU.** The load is close to the 4 CPUs and rising (1.20 → 3.10 → 3.90), but the CPUs are almost entirely in `wa` (waiting for I/O) and barely idle. Load average counts processes in `D` state as well as runnable ones, so slow or saturated storage raises it. Look for `D` processes (`ps -eo stat,pid,cmd | grep '^D'`) and at disk activity (C02-L22); adding CPUs would not help.

3. **RSS** (resident set size) is the memory a process has in RAM right now; **VSZ** (virtual size) is all the address space it has mapped, including reserved but unused memory and shared libraries. VSZ is often huge and says little. Use RSS (`ps -eo pid,rss,cmd --sort=-rss | head`, or `top` sorted with `M`) to find memory users, remembering that shared library pages are counted in every process that uses them.

4. **Commands:**
   ```bash
   pgrep -af brewbase-export          # PID and full command line
   pstree -s -p PID                   # parent chain up to PID 1
   kill -TERM PID                     # polite stop (same as kill PID)
   ```
   `pgrep -f` matches the whole command line, so it finds scripts run by an interpreter. Check the match before signalling.

5. **A reload applies the new configuration without stopping the process**, so open connections and in-flight work continue and there is no gap in service; a restart drops them and risks not coming back if the new configuration is broken. For a systemd service: `sudo systemctl reload SERVICE` (it sends whatever the unit's `ExecReload=` defines, often SIGHUP). For a plain process: `kill -HUP PID`, only if its documentation says HUP means reload; otherwise HUP may terminate it.

6. **A zombie has already exited**: there is no running code to receive a signal, only a process-table entry holding the exit status for its parent. Find the parent (`ps -o ppid= -p ZPID`) and make it reap: some programs do on SIGCHLD; otherwise restart or stop the parent. When the parent exits, PID 1 adopts and reaps the zombies at once.

7. **Ctrl+Z** (suspends it: `[1]+ Stopped`), then **`bg %1`** (it continues in the background), then **`disown -h %1`** (bash will not send it SIGHUP at logout; plain `disown %1` removes it from the job table, which also works). Its output still goes to the terminal, which disappears at logout, so if the script writes to the terminal, prefer to restart it next time with `nohup ./rebuild-index.sh > rebuild.log 2>&1 &` or inside `tmux`.

8. **`sudo renice -n 19 -p PID`** (and, for its children, `-g PGID` or each PID; `pgrep -P PID` lists children). Choose 19 (lowest priority) or at least 10: it then gets CPU only when the API has none to use, and still finishes. Add `sudo ionice -c3 -p PID` if it also does heavy disk I/O. Killing it would lose the work for no gain.

9. **`sudo lsof +L1`** (open files whose link count is below 1, i.e. deleted) or **`sudo lsof | grep '(deleted)'`**, and `sudo ls -l /proc/*/fd 2>/dev/null | grep deleted` (or for a suspect PID, `ls -l /proc/PID/fd | grep deleted`). The space is freed when the process closes the file: restart the process or make it reopen its log (often SIGHUP or `systemctl reload`).

10. **143 − 128 = 15: SIGTERM. 130 − 128 = 2: SIGINT** (Ctrl+C). Shells report 128 + the signal number for processes ended by a signal.
