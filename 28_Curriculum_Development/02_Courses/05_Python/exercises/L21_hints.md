# C05-L21 Running automation unattended and safely: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the shape of the wrapper</summary>

Do not rewrite the report. `brewctl.cli.main(argv)` returns an exit code and prints JSON when given `--output json`. Capture its output with `contextlib.redirect_stdout(io.StringIO())`, keep the return code, and make your wrapper's job the *safety*: configuration check, lock, atomic write, exit code.
</details>

<details>
<summary>Hint 2: the single-instance lock</summary>

`fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)` then `fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)`. A held lock raises `BlockingIOError`. Keep `fd` in a variable that lives to the end of `main()`. Put the lock file in `/run/<name>/`, created by `RuntimeDirectory=`. Test with `--hold 5` (sleep while holding the lock) and a second run started two seconds later.
</details>

<details>
<summary>Hint 3: refusing a loose token file</summary>

`mode = path.stat().st_mode & 0o777` and `if mode & 0o077:` raise `PermissionError`. Create the fake token with `chown brewctl: file; chmod 600 file`, then try `chmod 644` and watch your script refuse it.
</details>

<details>
<summary>Hint 4: the unit file</summary>

Copy the structure from lab LAB21's `solution/brewops-report.service`: `Type=oneshot`, `User=`, `WorkingDirectory=`, `EnvironmentFile=`, `ExecStart=` with the venv's python and the script as **absolute** paths, `StateDirectory=`, `RuntimeDirectory=`. Run `sudo systemctl daemon-reload` after every edit and read `systemctl cat` to see what is really in effect.
</details>

<details>
<summary>Hint 5: choosing limit values</summary>

Run the job three times, note how long it takes and how much memory it uses (`systemctl show -p MemoryPeak` after a run on systemd 255, or `/usr/bin/time -v`), then set `TimeoutStartSec` to a generous multiple and `MemoryMax` well above the peak. Write the reason in a comment beside each line.
</details>

<details>
<summary>Hint 6: the runbook</summary>

Answer in this order: where do I see the last run, how do I run it exactly like the scheduler (`systemd-run`), what does each exit code mean, what can I safely try, who do I tell. Keep it to fifteen lines; if it needs more, the job is too complicated.
</details>
