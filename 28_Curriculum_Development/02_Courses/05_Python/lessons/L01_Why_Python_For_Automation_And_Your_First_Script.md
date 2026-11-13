---
id: C05-L01
course: C05
module: C05-M1
title: Why Python for automation, and your first script
level: foundation
type: hands-on
estimated_minutes: 90
prerequisites: [C02-L03, C02-L09]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02), or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (Ubuntu 24.04 ships 3.12.3; examples recorded with 3.13)", "VS Code with the Python extension (optional)", "In-browser Python on the course website"]
diagrams: [C05-D01]
labs: [C05-LAB01]
browser: {runtime: python, mode: full}
deprecations: [DEP-40a]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Why Python for automation, and your first script

## 1. Lesson introduction

Every Monday morning a Brewbase operations engineer logs in to six servers, runs `df -h`, `uptime` and `systemctl status orders-api` on each, copies the interesting numbers into a chat message and posts it to the team. It takes forty minutes. It is also exactly the kind of work a computer does better: the same commands, the same comparisons, the same report, every week.

You already know one way to automate it: a Bash script (C02, C06). Bash is excellent at gluing commands together. It becomes painful when the job needs **structured data** (a JSON answer from an API, a YAML inventory), **arithmetic and decisions** over many values, **error handling** more precise than "a command failed", or **tests**. That is where most operations teams reach for Python.

**The problem this lesson solves:** you will understand where Python fits beside Bash and Go, install and identify a supported Python interpreter without breaking the one your operating system depends on, run Python three ways (interactively, from a file, and as an executable script), and read the error report Python prints when something goes wrong. By the end you will have written `hostinfo.py`, a small host report that the rest of the course builds on.

No programming experience is assumed. If you have written Bash scripts, you will recognise many ideas; this lesson points out where Python differs.

## 2. Prerequisites

- You can open a terminal, move between directories, list files and edit a text file on Linux (C02-L03).
- You know what a process, an exit status and the `PATH` variable are, and you can run a command with `sudo` (C02-L09, C02-L03).
- ubu1 (Ubuntu Server 24.04 from C02-L02) or Ubuntu 24.04 under WSL2. If neither is available yet, the in-browser Python on this lesson's web page runs every example in sections 4 and 7 except the shebang steps.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain where Python fits beside Bash and Go in day-to-day infrastructure automation.
2. Install a supported CPython version and confirm which interpreter a command will run.
3. Run code in the interactive interpreter, from a file and as an executable script with a shebang line.
4. Read a simple traceback and identify the file, line and error type it reports.

## 4. Conceptual explanation

### 4.1 What Python is, in operations terms

**Python** is a general-purpose programming language. You write instructions in a plain text file (a **source file**, by convention ending in `.py`), and a program called the **Python interpreter** reads that file and carries out the instructions. The interpreter almost everyone uses is **CPython**, the reference implementation written in C and published by the Python Software Foundation. When this course says "Python" it means CPython 3.12 or newer.

Python is **interpreted** in the practical sense that you never run a separate compile step: you run `python3 script.py` and the interpreter does the rest. (Internally it does compile your code to an intermediate form called bytecode, section 5.1.) It is **dynamically typed**: a variable can hold a number now and a string later, and mistakes of that kind show up when the line runs, not before. Those two properties make Python quick to write and quick to change, which is why it suits automation.

### 4.2 Where Python fits beside Bash and Go

Operations teams typically use three languages for automation. None of them is "best"; each is the cheapest choice for a certain shape of job.

| Job | Usually best in | Why |
|---|---|---|
| Run a few commands in order, pipe text between them, react to exit codes | **Bash** | Commands are first-class; no libraries or interpreter version to manage; on every Linux machine |
| Parse JSON or YAML, call a REST API, compute and compare many values, produce a report | **Python** | Rich data structures, a large standard library (JSON, HTTP, dates, files), readable error handling, easy testing |
| Build a long-running agent, a fast CLI distributed as one file, a Kubernetes controller or Terraform provider | **Go** | Compiles to a single static binary with no runtime to install; fast; strong concurrency; the language of most cloud-native tools |

A useful rule of thumb from this course: **if a Bash script grows beyond about a page, starts parsing JSON with `grep`, or needs arrays of records, rewrite it in Python.** If a Python tool must be installed on hundreds of machines without a Python runtime, or must handle thousands of concurrent connections, consider Go.

Typical Python jobs in operations work, all of which appear later in this course:

- **Glue:** run system commands, check their results and decide what to do next (C05-L09).
- **Structured data:** read an inventory in YAML, a Terraform state file in JSON, a CSV export from a billing system (C05-L10, C05-L11).
- **APIs:** create tickets, query a cloud provider, post to a chat webhook (C05-L12 onwards).
- **Tools:** command-line tools with subcommands, tests and packaging that colleagues install (C05-L15 onwards).

Python is also the language of Ansible modules, many cloud SDKs (boto3 for AWS) and a large share of internal tooling, which is why every career path in this programme includes this course.

### 4.3 Versions, release cadence and end of life

Python 3 has a **new feature release every October** (3.12 in October 2023, 3.13 in October 2024, 3.14 in October 2025, 3.15 in October 2026). Each release receives bug fixes for about two years and then **security fixes only** until roughly five years after its release, when it reaches **end of life (EOL)**. After EOL there are no more fixes at all, not even for security problems.

| Version | Released | End of life | Status in November 2026 |
|---|---|---|---|
| 3.9 | Oct 2020 | Oct 2025 | **End of life: do not use** |
| 3.10 | Oct 2021 | Oct 2026 | **End of life: do not use** |
| 3.11 | Oct 2022 | Oct 2027 | Security fixes only |
| 3.12 | Oct 2023 | Oct 2028 | Security fixes only; Ubuntu 24.04 ships 3.12.3 (patched by Ubuntu) |
| 3.13 | Oct 2024 | Oct 2029 | Bug fixes and security |
| 3.14 | Oct 2025 | Oct 2030 | Bug fixes and security |

**This course uses 3.12 or newer.** Everything here works on 3.12; examples were recorded with 3.13. Check the current table on the official "Status of Python versions" page before choosing a version for production, because these dates move forward every year.

> **What changed.** Older tutorials tell you to type `python` and `pip`, use Python 2 syntax such as `print "hello"`, or install packages with `sudo pip install`. Python 2 reached end of life in January 2020. On Ubuntu 24.04 the command `python` does not exist unless you install the `python-is-python3` package, and `sudo pip install` is blocked by design (section 4.4). Ubuntu 20.04, which shipped Python 3.8, left standard support in May 2025 (DEP-40a): if a guide is written for 20.04, expect older Python behaviour.

### 4.4 System Python versus your own interpreter

Ubuntu itself is partly written in Python: tools such as `apt` helpers, `cloud-init`, `netplan` and `ubuntu-advantage` run on `/usr/bin/python3`. That interpreter and its libraries belong to the operating system. If you upgrade, remove or add libraries to it with `sudo pip install`, you can break the tools that keep the server running, and the next `apt upgrade` may silently undo your change.

For that reason Ubuntu 24.04 marks its Python as **externally managed** (a standard called PEP 668). Try to install a package into it with pip and you get `error: externally-managed-environment` instead of a broken system. The rules for this course:

1. **Use the system `python3` to run scripts** that need only the standard library. That is fine and is what this lesson does.
2. **Never install packages into the system Python** with pip. When a project needs extra packages, create a **virtual environment** (a private folder with its own packages, C05-L17) or use a tool that does it for you.
3. **If you need a newer Python than the OS provides,** install it alongside, not over, the system one.

### 4.5 Ways to install Python

| Method | Command (Ubuntu 24.04) | When to use |
|---|---|---|
| OS package manager | `sudo apt install python3 python3-venv` | Default. Supported by Ubuntu's security updates; version fixed for the life of the release (3.12) |
| uv | `curl -LsSf https://astral.sh/uv/install.sh \| sh`, then `uv python install 3.13` | You need a newer or exact version per project; also manages virtual environments very quickly |
| pyenv | install pyenv, then `pyenv install 3.13` | Several versions side by side, switched per directory; compiles Python from source (needs build packages) |
| Official installer | python.org download | Windows and macOS desktops |

On Rocky Linux 9 (rocky1) the package is also called `python3` (3.9, which is end of life upstream but receives Red Hat backported fixes until the end of RHEL 9); install a newer one with `sudo dnf install python3.12`. That difference matters in practice: a script tested on Ubuntu with 3.12 features may fail on a Rocky host where `python3` is 3.9. Always check which interpreter a command will run (section 7.2).

### 4.6 Three ways to run Python

- **The interactive interpreter (REPL).** Type `python3` with no arguments. You get a `>>>` prompt; each line you type is **R**ead, **E**valuated, its result **P**rinted, in a **L**oop. Ideal for trying one idea. Leave with `exit()` or Ctrl+D.
- **A file.** `python3 hostinfo.py` runs every line of the file from top to bottom and exits.
- **An executable script.** Add a **shebang line** as the very first line, `#!/usr/bin/env python3`, make the file executable with `chmod +x`, and run it as `./hostinfo.py`. The kernel reads the shebang and starts the named interpreter with your file as its argument, exactly as with Bash scripts in C02.

`#!/usr/bin/env python3` asks the `env` program to find `python3` on your `PATH`. That respects a virtual environment or a pyenv version that is active, which a hard-coded `#!/usr/bin/python3` would ignore.

### 4.7 The first pieces of syntax

- **`print(...)`** writes its arguments to standard output, separated by spaces, followed by a newline. `print("disk", 42)` prints `disk 42`.
- **Comments** start with `#` and run to the end of the line. Python ignores them; people read them.
- **Strings** are text in quotes: `"orders-api"` or `'orders-api'` (no difference in Python, unlike Bash).
- **Indentation is syntax.** Where Bash uses `then ... fi`, Python uses a colon and an indented block. The block ends where the indentation ends. Use four spaces per level; never mix tabs and spaces.

```python
if percent > 90:
    print("WARNING: disk almost full")   # inside the if: indented
print("done")                            # after the if: not indented
```

- **Calling a function** uses parentheses: `round(31.98, 1)` gives `32.0`.
- **Importing a module** makes extra functionality available: `import shutil` gives you `shutil.disk_usage("/")`. The modules that come with Python form the **standard library**; you will use it constantly.

### 4.8 Tracebacks: Python's error report

When a line fails, Python stops and prints a **traceback**: the chain of calls that led to the failure, oldest first, and on the **last line** the **exception type** and message. Read it from the bottom up:

1. **Last line:** what went wrong (`AttributeError: ... Did you mean: 'total'?`).
2. **The line above:** the source line that failed, often with `^^^^` markers under the exact expression (Python 3.11 and newer).
3. **`File "...", line N, in ...`:** which file and line, and which function (`<module>` means top-level code, not inside a function).

Syntax errors are reported differently: Python finds them before running anything, so there is no "most recent call" list, just the file, line, a caret and the `SyntaxError` or `IndentationError` message. Section 7.5 walks through real examples.

### Key terms

- **CPython:** the reference Python interpreter; what `python3` runs.
- **Interpreter:** the program that reads and executes Python source.
- **REPL:** the interactive `>>>` prompt.
- **Standard library:** modules shipped with Python (`shutil`, `platform`, `json`, ...).
- **Shebang:** the `#!` first line telling the kernel which interpreter runs a script.
- **System Python:** the interpreter the OS installs and depends on; do not modify it.
- **Externally managed environment (PEP 668):** the marker that makes pip refuse to install into the system Python.
- **End of life (EOL):** the date after which a version gets no fixes.
- **Traceback:** Python's error report; read the last line first.
- **Exception:** the object describing an error, such as `NameError` or `FileNotFoundError`.

## 5. Architecture and working principles

### 5.1 How a Python script runs

```mermaid
%% C05-D01 How a Python script runs (source to interpreter to OS)
%% Used in: C05-L01. Alt text: Running ./hostinfo.py: the shell asks the kernel to execute the file, the kernel reads the shebang and starts /usr/bin/env, env finds python3 on PATH, the interpreter compiles the source to bytecode and runs it, and every file, network or clock access goes through system calls to the kernel before output and an exit status return to the shell.
flowchart LR
    U["You type ./hostinfo.py"] --> SH["Shell (bash)"]
    SH -->|"execve(./hostinfo.py)"| K1["Kernel reads first line:<br/>#!/usr/bin/env python3"]
    K1 -->|"starts /usr/bin/env python3 ./hostinfo.py"| ENV["env searches PATH<br/>for python3"]
    ENV -->|"first match, e.g. /usr/bin/python3"| PY["CPython interpreter"]
    subgraph INTERP["Inside the interpreter"]
        PY --> C["Compile source to bytecode<br/>(syntax errors stop here)"]
        C --> VM["Bytecode loop runs statements<br/>(runtime errors raise exceptions)"]
        VM --> LIB["Standard library modules<br/>socket, platform, getpass"]
    end
    LIB -->|"system calls: uname, open, write"| K2["Kernel"]
    K2 --> OUT["stdout text and exit status 0 / 1"]
    OUT --> SH
```

*Figure C05-D01: from `./hostinfo.py` to output and an exit status.*

1. The shell asks the kernel to execute `./hostinfo.py` (the `execve` system call from C02). The file must have the execute permission.
2. The kernel sees the file starts with `#!`, so it runs the program named there, `/usr/bin/env`, passing `python3` and the script path as arguments.
3. `env` searches the directories in `PATH` in order and starts the first `python3` it finds. This is why `which python3` (section 7.2) tells you which interpreter a script will use.
4. CPython reads the whole file and **compiles** it to bytecode. If the file has a syntax error, nothing runs: you get a `SyntaxError` and exit status 1. For imported modules the bytecode is cached in `__pycache__/` folders; that is why those folders appear next to your modules later in the course.
5. The interpreter's main loop executes the bytecode statement by statement, top to bottom. A failing statement **raises an exception**; if nothing handles it, the interpreter prints the traceback to standard error and exits with status 1.
6. Everything that touches the outside world (reading `/etc/os-release`, asking for the hostname, writing to the terminal) goes through standard-library modules, which make system calls to the kernel.
7. When the last line has run, the interpreter exits with status 0, and the shell gets the prompt back.

*Alt text: Running ./hostinfo.py: the shell asks the kernel to execute the file, the kernel reads the shebang and starts /usr/bin/env, env finds python3 on PATH, the interpreter compiles the source to bytecode and runs it, and every file, network or clock access goes through system calls to the kernel before output and an exit status return to the shell.*

### 5.2 Working principles

- **The interpreter, not the file, decides behaviour.** The same `.py` file can behave differently under 3.9 and 3.13. Print `sys.version` in reports and record the version in labs.
- **Exit status is the interface to automation.** Cron, systemd, CI pipelines and monitoring all read the exit status (C02-L09). A Python script exits 0 when it reaches the end and 1 when an exception escapes; C05-L03 and C05-L08 show how to choose the status deliberately.
- **Standard library first.** Everything in this lesson's lab uses only modules that ship with Python, so it runs on any machine with `python3` and needs no installation step.
- **Leave the system interpreter alone.** Run with it; never pip-install into it.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The 300-line Bash report.** A team's weekly capacity report started as ten lines of `df` and `awk`. Two years later it is 300 lines, parses JSON from the cloud CLI with `grep -o` and breaks whenever a field order changes. Rewritten in Python with `json.loads` and a dictionary per server, it is 120 lines, has tests and survives field order changes. The Bash version was right for the first year; it outgrew its language.
- **"Works on my laptop."** An engineer writes a script on a laptop with Python 3.13 using a feature added in 3.11. The cron job on a Rocky Linux 9 server runs `/usr/bin/python3`, which is 3.9, and fails every night with a `SyntaxError`. The fix is to run `python3 --version` on the target, set the shebang deliberately and test there (section 7.2).
- **The broken server after `sudo pip install`.** On an older Ubuntu release, someone upgrades a library in the system Python with `sudo pip install --upgrade`. The next morning `cloud-init` fails on reboot because it depended on the old version. Ubuntu 24.04's externally-managed marker exists to prevent exactly this.
- **Go for the agent, Python for the report.** A platform team ships a metrics agent to 2,000 hosts. It is written in Go so it installs as one binary with no runtime. The weekly analysis of what those agents report is written in Python, because it changes every month and mostly reshapes JSON.

## 7. Technical demonstration

All commands are for Ubuntu 24.04 (ubu1 or WSL2) unless stated. Python outputs were recorded by running the code with CPython 3.13; the Ubuntu-specific outputs in 7.1 to 7.3 (paths, package hints, disk sizes) show what Ubuntu 24.04 prints, and your sizes and dates will differ.

### 7.1 Is Python there, and which version?

```bash
python3 --version
```

```text
Python 3.12.3
```

If you get `Command 'python3' not found`, install it: `sudo apt update && sudo apt install -y python3 python3-venv`. Now try `python`:

```bash
python --version
```

```text
Command 'python' not found, did you mean:
  command 'python3' from deb python3
  command 'python' from deb python-is-python3
```

That is expected on Ubuntu 24.04. Use `python3` in commands and shebangs. (On Windows the command is usually `python` or `py`, and `python3` may open the Microsoft Store; that is a Windows-only quirk.)

### 7.2 Which interpreter will a command run?

```bash
which python3
ls -l "$(which python3)"
python3 -c 'import sys; print(sys.executable); print(sys.version)'
```

```text
/usr/bin/python3
lrwxrwxrwx 1 root root 10 Aug  8  2024 /usr/bin/python3 -> python3.12
/usr/bin/python3
3.12.3 (main, ...) [GCC 13.2.0]
```

- `which` searches `PATH` exactly as `env` does in the shebang, so it tells you what `./script.py` will run.
- `-c 'code'` runs a one-line program, handy in scripts and checks.
- `sys.executable` is the full path of the running interpreter; `sys.version` the exact version and build.

If you later install Python 3.13 with uv or pyenv, or activate a virtual environment, `which python3` changes: the new location appears earlier in `PATH`. `type -a python3` lists every match in order.

### 7.3 The REPL

```bash
python3
```

```text
Python 3.12.3 (main, ...) [GCC 13.2.0] on linux
Type "help", "copyright", "credits" or "license" for more information.
>>>
```

Type expressions and press Enter. The REPL prints each result:

```text
>>> 2 ** 10
1024
>>> 7 / 2
3.5
>>> 7 // 2
3
>>> "brew" * 2
'brewbrew'
>>> import shutil
>>> shutil.disk_usage("/")
usage(total=31526391808, used=10087260160, free=19806240768)
>>> exit()
```

(Your disk numbers will differ.) `/` always gives a decimal result, `//` divides and rounds down, `**` is a power. The REPL shows strings with quotes (`'brewbrew'`) because it displays values, whereas `print` shows the text itself. Python 3.13's REPL adds colour and multi-line editing; the behaviour is the same.

### 7.4 Running a file

Create a project folder and a first script. Any editor works; `nano` is fine on a server.

```bash
mkdir -p ~/c05 && cd ~/c05
nano disk_report.py
```

```python
import shutil

# How full is the root filesystem?
usage = shutil.disk_usage("/")
percent = usage.used / usage.total * 100
print("root filesystem used:", round(percent, 1), "%")
if percent > 90:
    print("WARNING: disk almost full")
```

```bash
python3 disk_report.py
```

```text
root filesystem used: 32.0 %
```

Line by line: `import shutil` loads the standard-library module for high-level file operations. `shutil.disk_usage("/")` returns three numbers in bytes, which we reach with `.used` and `.total`. The next line computes a percentage and stores it in the **variable** `percent` (a name for a value; C05-L02 covers variables properly). `print` with several arguments separates them with spaces. The `if` block runs only when the condition is true, and the indented `print` belongs to it.

Compare it with the Bash equivalent, `df --output=pcent / | tail -1`: the Bash version is shorter for this one number. Python wins once you need the number for further decisions, several mounts, a JSON report or tests.

### 7.5 Reading tracebacks

Introduce a typo: change `usage.total` to `usage.totl` and run the file again.

```text
Traceback (most recent call last):
  File "/home/learner/c05/disk_report.py", line 5, in <module>
    percent = usage.used / usage.totl * 100
                           ^^^^^^^^^^
AttributeError: 'usage' object has no attribute 'totl'. Did you mean: 'total'?
```

Read it bottom-up:

1. **Type:** `AttributeError`, an attribute (the part after a dot) does not exist. Python 3.10+ even suggests the closest name.
2. **Where in the line:** the carets point at `usage.totl`.
3. **Where in the code:** `disk_report.py`, line 5, `in <module>` (top-level code, not inside a function).

Nothing after line 5 ran, and the exit status is 1 (`echo $?` prints `1`), so cron or CI would see a failure.

Now a **syntax error**. Make the `print` line `print("root filesystem used:", round(percent, 1), "%"` (remove the last parenthesis):

```text
  File "/home/learner/c05/disk_report.py", line 6
    print("root filesystem used:", round(percent, 1), "%"
         ^
SyntaxError: '(' was never closed
```

There is no "most recent call" header: Python refused to start because it could not compile the file. And an **indentation error**, from removing the four spaces before the last `print`:

```text
  File "/home/learner/c05/disk_report.py", line 8
    print("WARNING: disk almost full")
    ^^^^^
IndentationError: expected an indented block after 'if' statement on line 7
```

Undo each change before continuing. Other exception types you will meet in the first weeks: `NameError` (a misspelt variable), `TypeError` (`"42" + 1`, C05-L02), `FileNotFoundError` and `PermissionError` (C05-L06), `KeyError` (C05-L04). The reading method is always the same.

### 7.6 Making it an executable script

```bash
sed -i '1i #!/usr/bin/env python3' disk_report.py
head -n 2 disk_report.py
chmod +x disk_report.py
./disk_report.py; echo "exit status $?"
```

```text
#!/usr/bin/env python3
import shutil
root filesystem used: 32.0 %
exit status 0
```

`sed -i '1i ...'` inserts the shebang as line 1 (it must be the very first line, with no blank line or space before `#!`). Without `chmod +x` you get `bash: ./disk_report.py: Permission denied`. If you see `/usr/bin/env: 'python3\r': No such file or directory`, the file was saved with Windows line endings (CRLF); convert it with `sed -i 's/\r$//' disk_report.py` and set your editor to LF.

### 7.7 The lab script: `hostinfo.py`

The lab asks for a report of hostname, OS release, kernel, Python version and user, using only the standard library:

```python
#!/usr/bin/env python3
"""Print a short report about this host: name, OS, kernel, Python and user."""
import getpass
import platform
import socket

# The OS name comes from /etc/os-release on Linux (Python 3.10+).
try:
    os_name = platform.freedesktop_os_release()["PRETTY_NAME"]
except OSError:
    os_name = platform.system()  # not a Linux system with /etc/os-release

print("hostname:", socket.gethostname())
print("os:", os_name)
print("kernel:", platform.release())
print("python:", platform.python_version())
print("user:", getpass.getuser())
```

On ubu1 it prints something like:

```text
hostname: ubu1
os: Ubuntu 24.04.1 LTS
kernel: 6.8.0-48-generic
python: 3.12.3
user: learner
```

The text in triple quotes under the shebang is a **docstring**, a description of the file that tools can read. `try`/`except OSError` says "if reading `/etc/os-release` fails, use a simpler answer"; C05-L08 explains exceptions properly. Each value should agree with `hostname`, `uname -r` and `whoami`, which is exactly what the lab's check compares. (On Windows the same script prints `os: Windows` and a Windows release number for `kernel`, so the comparison with Git Bash's `uname -r` does not hold there.)

### 7.8 Editor setup

Any editor works, but a good one catches mistakes as you type. A common setup is **VS Code** with Microsoft's **Python** extension:

1. Install VS Code on your desktop. For ubu1 add the **Remote - SSH** extension; for WSL2 the **WSL** extension. Both run the Python tooling on Linux while you edit on the desktop.
2. Install the **Python** extension. Open the command palette (Ctrl+Shift+P) and run **Python: Select Interpreter**; pick `/usr/bin/python3` (or a virtual environment later).
3. Install a formatter extension such as **Ruff** or **Black Formatter**, then enable **Format On Save** in settings. Formatting on save makes indentation and spacing consistent, so diffs show only real changes.
4. Use **Run Python File** (the triangle) or the integrated terminal. The terminal is closer to how cron and CI run your script, so prefer it for anything you will schedule.

Settings, briefly: `"editor.formatOnSave": true`, `"files.eol": "\n"` (avoids the CRLF problem in 7.6), and the default four-space indentation for Python.

## 8. Hands-on lab

The full lab is in [`../labs/LAB01_Set_Up_A_Python_Toolchain_And_Write_A_Host_Report_Script/README.md`](../labs/LAB01_Set_Up_A_Python_Toolchain_And_Write_A_Host_Report_Script/README.md). Summary:

- **Objective:** confirm a supported Python 3.12+, create a project folder and write `hostinfo.py` that prints hostname, OS release, kernel, Python version and current user with the standard library only.
- **Environment and cost:** ubu1 or WSL2 Ubuntu 24.04 (tier `local`); free; about 30 minutes.
- **You will:** run `setup.sh` (checks the version, creates `~/c05-lab01`), write the script, add the shebang, make it executable and run it as `./hostinfo.py`.
- **Validation:** `check.sh` checks the shebang and execute bit, runs `./hostinfo.py` and compares each line with `hostname`, `uname -r`, `whoami`, `/etc/os-release` and `python3`.

**Browser practice:** this lesson's page has an in-browser Python (it runs CPython compiled to WebAssembly, so nothing is installed). Use it for sections 7.3 to 7.5 and to write a first version of `hostinfo.py`. The browser sandbox reports its own invented host details and cannot run shebang scripts, so finish the lab in a terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Command 'python' not found` | Ubuntu 24.04 has only `python3` | Use `python3`, or `sudo apt install python-is-python3` |
| `error: externally-managed-environment` | `pip install` into the system Python (PEP 668) | Do not override it; use a virtual environment (C05-L17) or `apt install python3-<name>` |
| `SyntaxError` on a script that works on your laptop | Older Python on the server (for example 3.9 on Rocky 9) | `python3 --version` on the target; install a newer Python alongside; test where it runs |
| `bash: ./x.py: Permission denied` | No execute bit | `chmod +x x.py`, or run `python3 x.py` |
| `/usr/bin/env: 'python3\r': No such file or directory` | CRLF line endings from a Windows editor | `sed -i 's/\r$//' x.py`; set the editor to LF |
| Shebang ignored, script runs as shell commands (`import: command not found`) | Shebang not on line 1, or a space before `#!` | Make `#!/usr/bin/env python3` the very first bytes |
| `IndentationError: unexpected indent` or `expected an indented block` | Indentation does not match the structure, or tabs mixed with spaces | Four spaces per level; let the editor convert tabs |
| `NameError: name 'Print' is not defined` | Python is case-sensitive | `print` |
| Script works in VS Code, fails from cron | Different interpreter or working directory | Use the shebang or full interpreter path; avoid relative paths (C05-L06) |

**Debugging approach:** read the last traceback line, go to the file and line it names, and print the values involved (`print(repr(value))`) just before the failing line.

## 10. Best practices

- Choose the language by the job: Bash for short command glue, Python for data, APIs and logic, Go for distributed binaries and long-running agents.
- Use a supported Python (3.12+ today) and record the version your script was tested with.
- Run scripts with the system `python3` if they need only the standard library; never pip-install into it.
- Start scripts with `#!/usr/bin/env python3` and a docstring saying what the script does.
- Prefer the standard library for small tools; every dependency is something to install and update.
- Keep four-space indentation and format on save.
- When something fails, read the traceback from the bottom.

## 11. Knowledge check

1. Which job is the best fit for Python rather than Bash? a) Restart three services in order b) Call a REST API, compare JSON fields across 200 servers and write a report c) Tail a log file d) Rename files with a glob
2. Give two reasons a platform team might write a host agent in Go instead of Python.
3. A server runs Rocky Linux 9. `python3 --version` prints `Python 3.9.x`. A colleague's script uses a feature added in 3.11. What happens when cron runs it, and name two ways to fix it.
4. Why does Ubuntu 24.04 refuse `sudo pip install requests`, and what should you do instead?
5. You type `./report.py` and get `/usr/bin/env: 'python3\r': No such file or directory`. Explain the cause and the fix.
6. Write the command that shows which `python3` a shebang `#!/usr/bin/env python3` will start, and the one-liner that prints that interpreter's full path from inside Python.
7. Read this traceback and state the file, line and error type, and the most likely fix:
   ```text
   Traceback (most recent call last):
     File "/home/learner/c05/check.py", line 12, in <module>
       print("load is", lod)
                        ^^^
   NameError: name 'lod' is not defined. Did you mean: 'load'?
   ```
8. What is the difference between `7 / 2` and `7 // 2` in Python 3, and what does the REPL show for each?

## 12. Practical assignment

**Task: a pre-flight script for new servers.** Before Brewbase installs orders-api on a server, someone checks the basics by hand. Write `preflight.py` that:

1. Is executable and starts with `#!/usr/bin/env python3` and a docstring.
2. Prints, one per line in the form `name: value`: hostname, OS pretty name, kernel, Python version, Python executable path, CPU count (`os.cpu_count()`), and root filesystem free space in GiB with one decimal (`shutil.disk_usage`; 1 GiB = 1024³ bytes).
3. Prints a final line `python: supported` if the running Python is 3.12 or newer and `python: TOO OLD` otherwise (hint: `sys.version_info >= (3, 12)`).
4. Uses only the standard library.

**Acceptance criteria:** `./preflight.py` runs without errors on ubu1; each value agrees with `hostname`, `uname -r`, `nproc`, `df -BG /` (to within rounding) and `which python3`; the supported line is correct; deliberately misspelling one name produces a traceback you can explain (file, line, type).

Hints: [`../exercises/L01_hints.md`](../exercises/L01_hints.md) · Reference solution: [`../exercises/L01_solution.md`](../exercises/L01_solution.md) · Knowledge-check answers: [`../exercises/L01_answers.md`](../exercises/L01_answers.md)

## 13. Lesson summary

- Python is the operations language for structured data, APIs, logic and tested tools; Bash stays best for short command glue and Go for single-binary agents and cloud-native tooling.
- CPython has a feature release every October and about five years of support; 3.9 and 3.10 are end of life, so use 3.12 or newer and check the target's version.
- The system Python belongs to the OS: run scripts with it, never pip-install into it (PEP 668 enforces this on Ubuntu 24.04).
- `which python3` and `sys.executable` tell you which interpreter runs; `#!/usr/bin/env python3` follows `PATH`.
- Run Python in the REPL, as `python3 file.py`, or as `./file.py` with a shebang and `chmod +x`.
- Indentation is syntax; `print` writes to standard output; `import` brings in standard-library modules.
- Read tracebacks from the last line up: exception type and message, then the failing line, then file and line number.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): chapters 1 to 3 cover the interpreter and the first syntax from this lesson in more depth.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the free book's first chapters are a gentle second explanation of running code and reading errors.
- [Python for Everybody (PY4E)](https://www.py4e.com/) (Charles Severance, University of Michigan): video lectures for learners who prefer watching to reading.
