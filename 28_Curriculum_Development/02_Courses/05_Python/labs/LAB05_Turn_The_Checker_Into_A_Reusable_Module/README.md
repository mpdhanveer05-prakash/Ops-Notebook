# C05-LAB05 Turn the checker into a reusable module

> Lesson: [C05-L05 Functions, modules and the standard library](../../lessons/L05_Functions_Modules_And_The_Standard_Library.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft (`setup.sh`, `solution.sh` and `check.sh` were run with CPython 3.13 on Windows under Git Bash: the module tests, import checks and both TCP-port cases passed; the check that runs `check_host.py` needs `os.getloadavg` and therefore has not run on Windows, so the full `check.sh` has not yet run on Linux or in CI)

## Objective

Refactor the one-file LAB03 checker into a reusable `checks` module with one documented function per check, a thin `check_host.py` that uses it, and a second script `check_ports.py` that imports the same module to test TCP ports. Success: importing any of the three files has no side effects, the module's functions pass a set of assertions, and both scripts run.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+. Free. Work in `~/c05-lab05`.

## Prerequisites

- C05-L05 sections 4.1 to 4.7 and 7.1 to 7.6; the LAB03 checker (C05-L03) for the behaviour you are preserving.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | `os.getloadavg()` exists on Linux and macOS only |

## What you will build (sketch)

```text
checks.py          library: no prints, no sys.exit, nothing runs on import
  classify(value, warn, crit)        -> 0, 1 or 2
  check_disk(mount, warn=80, crit=90)  -> (status, "disk / 45%")
  check_load(warn=4, crit=8)           -> (status, "load 0.70")
  check_tcp(host, port, timeout=2.0)   -> (0, "tcp host:port open") or (2, "tcp host:port <ErrorName>")
  summarise(results)                   -> (worst status, "STATE - msg1; msg2; ...")

check_host.py      thin script: main(argv) -> int, __main__ guard     (disks + load)
check_ports.py     thin script: reads host:port lines from a file      (TCP checks)
```

## Steps

1. **Set up:** `bash setup.sh`. It copies the LAB03 checker as `check_host_lab03.py` and a `targets.txt` into `~/c05-lab05`. Run `python3 check_host_lab03.py` to see the behaviour you must preserve.
2. **Create `checks.py`.** Start with a module docstring. Define the constants `OK, WARNING, CRITICAL = 0, 1, 2` and write the five functions with the signatures in the sketch. Every function needs a **docstring** and **type hints**. `classify` is the old `if`/`elif` chain turned into a function that returns a number. `check_disk` and `check_load` call `classify` and return `(status, message)`; `check_tcp` uses `socket.create_connection` with a timeout and catches `OSError`. `summarise` returns the highest status and a line that starts with the label (`OK`, `WARNING`, `CRITICAL`) followed by ` - ` and the messages joined with `; `.
3. **Import safety.** Check: `python3 -c "import checks; print('imported')"` must print only `imported`.
4. **Create `check_host.py`.** Import `checks`; `main(argv)` reads `DISK_WARN`, `DISK_CRIT`, `LOAD_WARN` and `LOAD_CRIT` from the environment (defaults 80, 90, 4, 8), builds the list of results for the mounts (default `/`) and the load, calls `summarise`, prints the line and returns the status. End the file with the `__main__` guard: `sys.exit(main(sys.argv[1:]))`.
5. **Create `check_ports.py`.** Read `TARGETS_FILE` (one `host:port` per line; `#` comments and blank lines ignored; use `rpartition(":")` to split), call `checks.check_tcp(host, port, timeout=1.0)` for each, summarise, print, return the status. Return 3 with a usage message when the argument count is wrong.
6. **Try it:** `python3 check_host.py /`; `python3 check_ports.py targets.txt` (port 22 on localhost may be closed on your machine: a CRITICAL line is a correct result); start `python3 -m http.server 18080 --bind 127.0.0.1` in another terminal and point a one-line targets file at `127.0.0.1:18080`.
7. **Check:** `bash check.sh`.

## Validation

`check.sh` verifies, in order:

1. `checks.py`, `check_host.py` and `check_ports.py` exist, and importing each prints nothing and does not exit.
2. Plain assertions on the module: every function exists and has a docstring; `classify` returns 0, 1, 1, 2, 2 at the boundary values 10, 80, 89.9, 90 and 99 (80/90 thresholds); `check_disk("/", 101, 102)` is OK and `check_disk("/", -1, 0)` is CRITICAL; `check_tcp` is OK on a listening local port and CRITICAL once it is closed; `summarise` returns the worst status and a message beginning with its label.
3. Both scripts contain `import checks` (or `from checks import`) and a `__main__` guard.
4. `check_host.py /` prints a line that starts with `OK -`, `WARNING -` or `CRITICAL -`.
5. `check_ports.py` exits 0 with one open port and 2 with a mixed open/closed list.

Each result prints `PASS` or `FAIL`; the script exits non-zero on any failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `import checks` prints output | Top-level `print` or a call outside a function | Move it into `main()` in the script; the library should only define functions |
| `ModuleNotFoundError: No module named 'checks'` | Running from another folder | `cd ~/c05-lab05` |
| `AttributeError: module 'checks' has no attribute ...` | Name misspelled, or a stale file called `checks.py` elsewhere on `sys.path` | `python3 -c "import checks; print(checks.__file__)"` |
| `FAIL ... has no docstring` | A function lacks its first-line string | Add `"""..."""` as the first statement |
| `check_tcp` hangs for a long time | No timeout on `create_connection` | Pass `timeout=timeout` |
| Closed port reported as OK | `except OSError` swallowed, then returned OK | Return `CRITICAL` from the `except` branch |
| `AttributeError: ... getloadavg` | Windows or the browser | Use ubu1/WSL2 |
| Status lost when summarising | `max` applied to messages, not statuses | `max(status for status, _ in results)` |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab05`; `bash check.sh --cleaned` confirms. Keep `checks.py`: later labs import it.

## Stretch goals

- Give `check_disk` an optional `free_gb` threshold and test it with an assertion script of your own.
- Add a `check_age(path, max_days)` function that uses `pathlib` and `time` and returns `(status, message)`.
- Put the files in a `brewops/` package with `__init__.py` and change the imports to `from brewops import checks`.
