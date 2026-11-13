# C05-LAB01 Set up a Python toolchain and write a host report script

> Lesson: [C05-L01 Why Python for automation, and your first script](../../lessons/L01_Why_Python_For_Automation_And_Your_First_Script.md) · Tier: `local` · Cost: free · About 30 minutes · Status: draft (setup, solution, check and cleanup ran in Git Bash on Windows with CPython 3.13; not yet run on ubu1 or in CI)

## Objective

Confirm you have a supported Python (3.12 or newer), create a project folder and write `hostinfo.py`, a report of hostname, OS release, kernel, Python version and current user that uses only the standard library. Success: the script runs as `./hostinfo.py` and its output matches what `hostname`, `uname -r` and `whoami` report.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) or Ubuntu 24.04 under WSL2. Free. Everything happens in `~/c05-lab01`. No `sudo` unless Python is missing.

## Prerequisites

- C05-L01 sections 4 and 7.
- A terminal on ubu1 or WSL2 and an editor (`nano` or VS Code).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 (Ubuntu 24.04), 3.13 | 3.12+ required; `platform.freedesktop_os_release()` needs 3.10+ |
| Bash | 5.2 | runs the lab scripts |

## What you will build (sketch)

```text
~/c05-lab01/
└── hostinfo.py      #!/usr/bin/env python3, executable

$ ./hostinfo.py
hostname: ubu1                 <- must equal: hostname
os: Ubuntu 24.04.1 LTS         <- PRETTY_NAME in /etc/os-release
kernel: 6.8.0-48-generic       <- uname -r
python: 3.12.3                 <- python3 --version
user: learner                  <- whoami
```

## Steps

1. **Check Python and create the folder:** `bash setup.sh`. Expected: `python3 is 3.12.3 at /usr/bin/python3` and `Created /home/<you>/c05-lab01`. If it says Python is missing, run `sudo apt update && sudo apt install -y python3`, then run setup again.
2. **Find out which interpreter you will use:** `which python3` and `python3 -c 'import sys; print(sys.executable, sys.version)'`. Note the version; you will see it again in the report.
3. **Try the pieces in the REPL:** `python3`, then `import socket, platform, getpass` and evaluate `socket.gethostname()`, `platform.release()`, `platform.freedesktop_os_release()["PRETTY_NAME"]`, `platform.python_version()`, `getpass.getuser()`. Compare each with `hostname`, `uname -r`, `cat /etc/os-release`, `whoami` in a second terminal. Leave with `exit()`.
4. **Write the script:** `cd ~/c05-lab01 && nano hostinfo.py`. First line `#!/usr/bin/env python3`, then a docstring, the imports and five `print` lines in the exact form `name: value` (`hostname`, `os`, `kernel`, `python`, `user`).
5. **Run it as a file:** `python3 hostinfo.py`. Fix any traceback: read the last line first.
6. **Make it executable and run it as a script:** `chmod +x hostinfo.py && ./hostinfo.py; echo "exit $?"`. Expected: the five lines and `exit 0`.
7. **Check:** `bash check.sh`.

## Validation

`bash check.sh` prints one `PASS` or `FAIL` line per check and exits 0 only if all pass:

| Check | Compared with |
|---|---|
| first line is `#!/usr/bin/env python3` | exact text |
| `hostinfo.py` is executable and `./hostinfo.py` exits 0 | |
| `hostname:` line | `hostname` |
| `kernel:` line | `uname -r` |
| `user:` line | `whoami` |
| `python:` line | `platform.python_version()` of `python3` |
| `os:` line | `PRETTY_NAME` from `/etc/os-release` |

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL first line should be #!/usr/bin/env python3` | blank line, space or comment before the shebang | make the shebang the very first line |
| `./hostinfo.py: Permission denied` | no execute bit | `chmod +x hostinfo.py` |
| `/usr/bin/env: 'python3\r'` | CRLF line endings | `sed -i 's/\r$//' hostinfo.py` |
| `FAIL os: expected 'Ubuntu 24.04.1 LTS', got ''` | the line is written `os = ...` or `OS:` | print exactly `os:` followed by a space and the value |
| `AttributeError: module 'platform' has no attribute 'freedesktop_os_release'` | Python older than 3.10 | use a supported Python (step 1) |
| kernel mismatch on Windows Git Bash | Git Bash's `uname -r` reports MSYS, not Windows | run the lab on ubu1 or WSL2 |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab01`; `bash check.sh --cleaned` confirms. Keep a copy of `hostinfo.py` if you want it for later lessons.

## Stretch goals

- Add `uptime:` read from `/proc/uptime` (first number, seconds) formatted as hours.
- Add `ip:` using `socket.gethostbyname(socket.gethostname())` and explain why it may print `127.0.1.1` on Ubuntu (look at `/etc/hosts`).
- Run the script with a second interpreter (`uv run --python 3.13 hostinfo.py` if you installed uv) and compare the `python:` line.
