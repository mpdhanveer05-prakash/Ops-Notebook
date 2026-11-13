# C05-L21 Running automation unattended and safely: knowledge check answers

1. **c) `fcntl.flock(fd, LOCK_EX | LOCK_NB)` on a file kept open.** The kernel owns the lock and releases it when the process ends, however it ends, including `kill -9`. A marker file (a) or a PID file (b) is left behind by a killed process and blocks every later run until someone deletes it (a stale lock); they also have a check-then-create race unless created exclusively. `sleep` (d) is a guess, not a guard.

2. **Idempotency.** `os.mkdir(path)` succeeds once and raises `FileExistsError` on every later run, so a re-run of the job crashes. `Path(path).mkdir(parents=True, exist_ok=True)` has the same end state whether the directory existed or not and never raises for that reason: running it once or ten times leaves the system identical. A `Persistent=true` timer runs a missed job at the next boot, and people re-run failed jobs by hand, so a job will in practice run more times than you planned; if each extra run is harmless it is not an incident.

3. **Relative path.** A system service starts in `/` unless told otherwise, so `data/access.log` meant `/data/access.log` (and cron would use the user's home directory). Fix 1: set `WorkingDirectory=/opt/brewops` in the unit. Fix 2 (more robust, because it works however the script is started): build the path in the script from `Path(__file__).resolve().parent.parent / "data" / "access.log"`.

4. **No shell in `ExecStart=`.** systemd runs the program directly, without a shell, so `>` and `/var/log/report.txt` reach Python as ordinary arguments, and `argparse` rejects them with `unrecognized arguments` (exit 2). Fix 1: delete the redirection; standard output and error already go to the journal (`journalctl -u ...`). Fix 2: if a file is really required, use `StandardOutput=append:/var/log/report.txt` in the unit, or call a shell explicitly: `ExecStart=/bin/sh -c '/opt/brewops/venv/bin/python /opt/brewops/bin/report.py > /var/log/report.txt'`. By contrast `status=203/EXEC` means systemd could not execute the program at all: the path does not exist or the file is not executable (or the interpreter named in a shebang is missing).

5. **Race and atomic step.**

   ```python
   if not marker.exists():            # check
       marker.write_text("pid")       # act: another process can run between these lines
   ```

   Atomic version:

   ```python
   try:
       with open(marker, "x") as fh:  # create only if absent, in one step
           fh.write("pid\n")
   except FileExistsError:
       ...                            # someone else was first
   ```

   `FileExistsError` tells you someone else was first. (For a long-running job, prefer `flock` so the claim disappears if the process dies.)

6. **Unreadable secret.** The script's own `open()` runs as the service user (`brewops`), so a `root:root 0600` file is unreadable to it. Fix 1 (keep the script): `chown brewops: /etc/brewops/token` and keep mode 600. Fix 2 (change the delivery): put the value in a file that `EnvironmentFile=` reads, or use `LoadCredential=token:/etc/brewops/token` and read `$CREDENTIALS_DIRECTORY/token`. **`EnvironmentFile=` is read by systemd itself (as root)** before it drops to `User=`, so a root-only file works there; the script's `open()` does not run as root.

7. **Duplicates and exit code.** (1) Make each notification idempotent: record the IDs already notified (a small state file or the order's own `notified` flag) and skip them on a re-run. (2) Make runs exclusive: a `flock`, so two overlapping runs cannot both notify. Use exit code `75` (`EX_TEMPFAIL`) for "skipped, another run active" and add `SuccessExitStatus=75` to the unit so a skipped overlap is not reported as a failure. Full marks for either "state file" or "re-read status before acting" plus the lock.

8. **`systemd-run`.**

   ```bash
   sudo systemd-run --wait --pipe --collect -p User=brewops -p WorkingDirectory=/opt/brewops \
     -p EnvironmentFile=/etc/brewops/report.env \
     /opt/brewops/venv/bin/python /opt/brewops/bin/nightly_report.py --dry-run
   ```

   `--wait` blocks until the run ends and prints the result, `--pipe` connects its standard streams to your terminal, `--collect` removes the transient unit even if it failed, and each `-p` sets a unit property exactly as the same line would in a unit file. This reproduces the scheduler's context (user, directory, environment) instead of yours.
