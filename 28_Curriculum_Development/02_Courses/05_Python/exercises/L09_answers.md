# C05-L09 Knowledge check: answers

1. **It never checked the exit code.** `subprocess.run` does not raise on failure by default; `systemctl` exited non-zero (for example 5, "unit not found", or 1 for a permission problem) and the script carried on. Fix either with `check=True` (and handle `CalledProcessError`) or by testing `result.returncode != 0` and reporting `result.stderr`. Capture output (`capture_output=True, text=True`) so the error message is available, and add a `timeout`.

2. (a) **`FileNotFoundError`** - there is no program called `gti`; the child never started. (b) **`subprocess.CalledProcessError`** - `false` exits 1 and `check=True` turns that into an exception (`e.returncode == 1`). (c) **`subprocess.TimeoutExpired`** - after 1 second `run` kills `sleep` and raises.

3. With `shell=True` the string `tar czf /backup/x; rm -rf /srv/data #.tgz /srv/data` goes to `/bin/sh -c`. The shell splits it at `;` into two commands: `tar czf /backup/x` (which fails - no files to archive) and `rm -rf /srv/data`; `#` turns the rest into a comment. The data directory is deleted. Safe version:
   ```python
   subprocess.run(["tar", "czf", f"/backup/{name}.tgz", "/srv/data"], check=True, timeout=3600)
   ```
   `tar` now receives the odd name as part of one file-name argument. Validating `name` (for example against `^[A-Za-z0-9._-]+$`) adds defence in depth.

4. `['ssh', 'deploy@web1', 'sudo systemctl reload nginx']` - **two arguments** after the program name. The single quotes group the remote command into one string. (Note that ssh itself then hands that string to a shell on the remote host, so remote commands still need `shlex.quote` for any data you insert.)

5. **`env=` replaces the whole environment,** so the child has no `PATH` and cannot find the program (and has no `HOME`, `LANG`, ...). Correct: `subprocess.run(cmd, env={**os.environ, "HTTPS_PROXY": "http://proxy:3128"}, ...)`.

6. (a) **Library:** `shutil.disk_usage("/var")` - no parsing, no process. (b) **Command:** `systemctl show UNIT --property=ActiveState` (or `is-active`) - `systemctl` is the supported interface to systemd. (A D-Bus library could do it but adds a dependency for little gain.) (c) **Library:** `socket.create_connection(("db1", 5432), timeout=3)` - a direct test with a clear exception. (d) **Command:** `git rev-parse HEAD` with `check=True` and a timeout; it is one call, Git is installed wherever you deploy from, and GitPython would itself call `git`. A library choice is fine if you already depend on it.

7. Cause 1: **the tool buffers output** when stdout is a pipe, sending it in large blocks. Fix: the tool's line-buffered option, `stdbuf -oL`, or `PYTHONUNBUFFERED=1`/`-u` for Python tools. Cause 2: **the progress goes to stderr**, which you are not reading (and which may even fill and block the child). Fix: `stderr=subprocess.STDOUT` so one loop reads both.

8. Print a report that names the command that timed out (for example `error: ss: no answer after 5s, killed`) on stderr, and **exit non-zero** - a documented "unknown/tool failure" code such as 3. Exiting 0 tells the monitoring agent everything is fine when in fact the check could not be done; the problem stays invisible until something else breaks.
