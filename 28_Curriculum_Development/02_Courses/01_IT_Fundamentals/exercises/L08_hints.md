# C01-L08 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: which columns prove "CPU-bound"?</summary>

Look for two things together: a state letter that means "running or ready" and a `%CPU` near the maximum one single-threaded process can use. Then check `ELAPSED`: in `ps`, `%CPU` is the average since the process started, so a high value after an hour means it has been busy for the whole hour.
</details>

<details><summary>Hint 2: building the family tree</summary>

Start from PID 4388 and look for every row whose `PPID` is 4388. Then repeat for that row's PID, and so on. A command line that starts with a dash (`-bash`) is a *login shell*: someone logged in and typed commands there. A parent at 0% CPU in state S with busy children is usually waiting for them to finish.
</details>

<details><summary>Hint 3: why is the API slow?</summary>

Count the cores and count the threads that always want to run. When a request arrives, the API's thread becomes ready to run. What does it have to wait for before it gets a time slice?
</details>

<details><summary>Hint 4: I/O-bound and zombie</summary>

Which state letter means "waiting for hardware and cannot be interrupted"? Which one means "finished, not yet collected"? A zombie's `RSS` and `%CPU` tell you whether it costs anything.
</details>

<details><summary>Hint 5: unit conversion</summary>

`ps` reports `RSS` in KiB. Divide by 1,024 to get MiB, and compare with 4 GiB = 4,096 MiB.
</details>

<details><summary>Hint 6: the stop procedure</summary>

Five steps: confirm and tell the owner, record the evidence, polite signal to the right PID and wait, forced signal only for whatever is still running, verify and report. Think about which PID is best placed to stop the others cleanly.
</details>
