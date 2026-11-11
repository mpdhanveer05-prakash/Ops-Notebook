# C01-L09 Practical assignment: reference solution

Open only after you have a complete answer of your own.

| # | (a) Link that failed | (b) Most likely cause | (c) First command (OS) | (d) Fix |
|---|---|---|---|---|
| 1 | Libraries (link 5) | The PostgreSQL client library `libpq.so.5` is not installed (the binary was probably copied rather than installed) | `ldd /opt/brewbase/bin/stock-sync` (Ubuntu): shows `libpq.so.5 => not found` | Install the package that provides the library with the package manager (on Ubuntu, the PostgreSQL client library package; apt is taught in C02-L09), or reinstall the tool through its package so dependencies come with it. Then rerun and confirm it starts |
| 2 | Find (link 1); exit code 127 | Node.js is not installed on the fresh VM, or its folder is not in `PATH` | `command -v node` (Ubuntu): prints nothing if it is not found | Install the Node.js runtime version the project documents (through the package manager or the project's documented method), open a new terminal, confirm `node --version`, then rerun the start script |
| 3 | Permission (link 2) | `/opt/brewbase/worker.py` lacks execute permission, so systemd could not execute it (203/EXEC with `Permission denied`) | `ls -l /opt/brewbase/worker.py` (Ubuntu): no `x` in the permissions | Give execute permission to the owner and the service's user only as needed (for example `chmod 755` or `u+x`, using `sudo` for the `chmod` because the file is in `/opt`; never `chmod 777`), check the shebang names an existing interpreter, then restart the service and check `systemctl status` shows `active (running)` |
| 4 | Environment and working directory (link 6) | The program opens `prices.csv` by a relative path. From the manager's folder that works; at boot the service manager starts it in another working directory (`/` by default for system services), so the file is not found | `systemctl show <service> -p WorkingDirectory` and `systemctl status <service>` (Ubuntu) | Set the service's working directory to the program's folder (in a systemd unit, `WorkingDirectory=`, C02-L11) or, better, change the program to locate `prices.csv` from its own location or a configured absolute path. Reboot (or restart the service) and confirm it starts |
| 5 | Resources (link 7) | The first web front end (or another program) already listens on the same port | `ss -ltnp` (Ubuntu), with `sudo` if the owner is another user | Start the test copy on a different port, or stop the other program if it should not be running. Do not stop the production copy to make room for a test |

**Example note to shop managers (item 4)**

> This morning the till's price list did not appear when the till started, although it worked when opened by hand. The program was looking for its price file in the wrong folder when the till started it automatically. We have told the till exactly where the price file is, and the price list now appears every time the till starts.

**Marking notes**
- Item 1: accept "missing dependency" as the link name. Reject fixes that copy `libpq.so.5` from another machine or a website.
- Item 2: accept either "not installed" or "not in PATH" if the first command distinguishes them (`command -v node`, `ls` of the expected install folder).
- Item 3: the answer must connect 203/EXEC and `Permission denied` to the execute permission. Using `sudo` to change the permission is fine; running the worker itself with `sudo`, or `chmod 777`, fails the criterion.
- Item 4: the answer must mention the working directory; "file missing" alone is not enough because the file exists.
- Item 5: any first command that shows listening ports is acceptable (`ss -ltnp`, `ss -ltn`, `lsof -i :PORT`).
