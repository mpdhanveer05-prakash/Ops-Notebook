# C02-L10 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: one ps command for three PIDs</summary>

`-p` accepts a comma-separated list, and `-o` takes exactly the columns you want: `ps -o pid,ppid,stat,ni,%cpu,rss,cmd -p A,B,C`. `$!` after each `&` gives you the PID; `jobs -l` shows them too.
</details>

<details><summary>Hint 2: is a process still there?</summary>

`kill -0 PID` sends no signal; it succeeds (exit 0) if the process exists and you may signal it. Use it in a loop with `sleep 1`.
</details>

<details><summary>Hint 3: script structure</summary>

Check arguments first (`$#`), then whether the PID exists. Print `tr '\0' ' ' < /proc/PID/cmdline`. Send TERM, loop up to SECONDS times, return early when `kill -0` fails. After the loop, if it still exists, send KILL and check once more.
</details>

<details><summary>Hint 4: workload B</summary>

`SIG_IGN` means the program ignores SIGTERM entirely (no message). Your script should wait the full time and then use SIGKILL. Confirm with `grep SigIgn /proc/PID/status`: bit 14 (counting from 0) is SIGTERM, so the mask contains 0x4000.
</details>

<details><summary>Hint 5: workload C must survive</summary>

It was started with `nohup`, so it already survives logout. Do not stop it. Prove it at the end with `pgrep -af 'while sleep 2'` from a new login.
</details>
