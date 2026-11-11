---
id: C01-L09
course: C01
module: C01-M3
title: Applications and services - how software runs
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C01-L08]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 LTS Desktop VM from C01-L05", "Python 3.12 (Ubuntu 24.04's python3)", "bash 5.2", "systemd 255 (systemctl, systemd-run, journalctl)", "file, ldd, ss (preinstalled on Ubuntu 24.04)", "Windows 11 Services console and PowerShell (optional)"]
diagrams: []
labs: [C01-LAB09]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Applications and services - how software runs

## 1. Lesson introduction

Brewbase has just replaced the old server in one of its shops. The shop's morning start-up script runs four small programs: the menu board, the stock report, the "open for orders" switch and the price list. On the old server they worked for years. On the new one, all four fail before the first customer arrives, each with a different message: `bad interpreter`, `ModuleNotFoundError`, `Permission denied`, `No such file or directory`.

Nothing is wrong with the programs' logic. What changed is everything *around* them: which runtime is installed and where, which libraries are present, which permissions the files have, and which folder each program is started from. A program is never just its own file. It needs a loader, libraries, often an interpreter or runtime, the right environment variables and the right working directory, and if it is a background service it also needs a service manager to start it at boot and restart it when it fails.

"It will not start" is one of the most common tickets an operations engineer sees, and the error message almost always says why, if you know how to read it.

**The problem this lesson solves:** without knowing what has to happen between "run this program" and "the program is running", every start-up error looks like a mystery and the only tools are reinstalling and rebooting. With that picture, you can read the error, decide which link in the chain is broken, and fix exactly that link.

## 2. Prerequisites

- You can explain program, process, PID, parent process and exit, and you can use `ps` and `kill` ([C01-L08](L08_Processes_And_Threads_Programs_In_Motion.md)).
- You can work with paths, `ls -l` output and file metadata, and you know that a file's extension does not decide its content ([C01-L07](L07_Files_And_Filesystems.md)).
- You have the Ubuntu 24.04 Desktop VM from [C01-L05](L05_Install_And_Configure_Your_First_Virtual_Machine.md).

**Self-check:**
1. What is the difference between a program and a process?
2. What does `cd` change: the files on disk, or something about your shell process?
3. In `ls -l`, which part of `-rwxr-xr-x` shows that a file may be executed?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what happens between launching an application and seeing it run: the loader, shared libraries and, for scripts, the runtime.
2. **Distinguish** compiled programs from interpreted scripts and managed runtimes, and **identify** which runtime a program needs.
3. **Distinguish** desktop applications from background services, **list** the services running on a machine and **read** a service's status.
4. **Use** environment variables, `PATH` and ports at an outline level to explain how programs are found and how services wait for connections.
5. **Diagnose** why an application will not start from its error message and exit code (missing runtime, missing dependency, wrong path, no execute permission).

## 4. Conceptual explanation

### 4.1 What makes a file runnable

An **executable file** is a file the operating system knows how to turn into a process. Two things decide whether a file is executable.

**Its format.** A compiled program is machine code wrapped in a format the OS loader understands. Each OS has its own, and each starts with a recognisable **magic number** (C01-L07):

| OS | Format | First bytes | Typical names |
|---|---|---|---|
| Linux | ELF (Executable and Linkable Format) | `7F 45 4C 46` (0x7F then the letters `ELF`) | no extension: `/usr/bin/ls` |
| Windows | PE (Portable Executable) | `4D 5A` (the letters `MZ`) | `.exe` |
| macOS | Mach-O | `CF FA ED FE` for 64-bit programs | no extension, inside `.app` bundles |

A machine-code program is built for one **CPU architecture** (x86-64 or ARM64, C01-L02) and one OS. A Linux ELF file for x86-64 will not run on Windows, nor on an ARM64 Linux machine.

**Its permission or association.** On Linux and macOS a file also needs the **execute permission** (the `x` in `-rwxr-xr-x`) for the user running it. Without it, the kernel refuses with `Permission denied`, even if the content is a perfect program. On Windows there is no execute bit; the **extension** decides: `.exe` and `.com` run directly, and `.bat`, `.cmd` and `.ps1` are handed to their interpreters.

### 4.2 The loader: from "run" to running

What happens when you double-click an application, or type its name and press Enter?

1. **Find the file.** If you gave a path (`./menu-board`, `/usr/bin/ls`), that file is used. If you gave a bare name (`ls`), the shell searches the folders in the `PATH` variable (section 4.6).
2. **Create a process.** The parent (your shell or desktop) asks the kernel for a new process (C01-L08).
3. **Check permission and format.** The kernel checks the execute permission and reads the first bytes. If it finds `#!` instead of a binary format, it is a **script** (step 6).
4. **Load the program.** For a binary, the kernel maps the program's code and data into the new process's memory. Most programs are **dynamically linked**: they do not contain all the code they need, so the kernel first starts a small helper named in the file, the **dynamic loader** (on 64-bit x86 Ubuntu, `/lib64/ld-linux-x86-64.so.2`).
5. **Load the libraries.** The dynamic loader finds each **shared library** the program needs, maps it into memory, connects the program's calls to the library's functions, and then jumps to the program's starting point. If a library is missing, the program stops here, before any of its own code has run.
6. **Scripts: start the interpreter.** For a file whose first line is `#!/usr/bin/python3` (a **shebang**), the kernel instead runs `/usr/bin/python3` with the script's path as an argument. The process you see in `ps` is `python3`; the script is just a text file that it reads. If the interpreter named on that line does not exist, you get `bad interpreter: No such file or directory`.
7. **The program runs.** It reads its configuration, opens files relative to its **working directory** (the folder it was started in, inherited from its parent), and for a desktop app, connects to the display and draws its window.

Windows follows the same steps with different names: the loader in `ntdll.dll` loads the `.exe`, then finds each **DLL** it needs, looking first in the application's own folder, then in the system folders, then in `PATH`. A missing DLL produces a dialog saying the code cannot run because a named DLL was not found.

### 4.3 Shared libraries and dependencies

A **library** is a collection of ready-made code (for reading images, compressing data, talking to a database, encrypting network traffic) that many programs use. A **shared library** is one that is kept as a separate file and loaded when the program starts, instead of being copied into every program:

| OS | Shared library files | Example |
|---|---|---|
| Linux | `.so` (shared object), often with a version: `libssl.so.3` | the C library `libc.so.6` |
| Windows | `.dll` (dynamic-link library) | `kernel32.dll` |
| macOS | `.dylib`, or frameworks | `libSystem.B.dylib` |

Sharing saves disk space and memory (one copy in RAM serves every program) and, more importantly, lets one security fix in a library protect every program that uses it after a single update.

Anything a program needs in order to run, but does not contain itself, is a **dependency**: shared libraries, an interpreter, modules for that interpreter, a configuration file, a database to connect to. Dependencies cause most "will not start" problems: the library is missing, or present in an incompatible version (the program expects `libfoo.so.2` but only `libfoo.so.3` is installed). On Windows, years of programs overwriting each other's DLLs earned this the nickname "DLL hell". Package managers (section 4.5) and containers (C12) exist largely to solve it.

Interpreted languages have the same idea one level up: a Python program that says `import requests` needs the `requests` module installed where that Python looks for modules, otherwise it stops with `ModuleNotFoundError`.

### 4.4 Compiled, interpreted and managed

Programmers write **source code**, text in a programming language. It must become something the CPU can execute. There are three common routes:

| Route | How it works | Languages | What you must install to run it | Brewbase example |
|---|---|---|---|---|
| **Compiled** | A **compiler** translates the source into machine code once, before delivery; you run the result directly | C, C++, Go, Rust | Nothing extra (Go usually bundles its libraries into the binary; C programs need their shared libraries) | the `sleep` command used in the lab |
| **Interpreted** | An **interpreter** reads the source (or a quick internal translation of it) every time the program runs | Python, JavaScript (Node.js), Bash, PowerShell | The interpreter, in a suitable version, plus any modules the program imports | `worker` (Python), `orders-api` (Node.js) |
| **Managed runtime** | A compiler produces **bytecode**, an intermediate form for a virtual CPU; a **runtime** (JVM for Java, .NET runtime for C#) runs it and compiles hot parts to machine code while it runs (just-in-time) | Java, Kotlin, C#, F# | The right runtime version (for example a Java 21 runtime, or .NET 8) | `inventory-api` (.NET) |

Trade-offs in one line each: compiled programs start fast and need little installed, but must be built separately for each OS and CPU; interpreted programs run anywhere the interpreter exists and are easy to change, but need the right interpreter and modules; managed runtimes sit in between.

**How to tell what a program needs:**

- `file program` names the format: `ELF 64-bit ... executable` (compiled for Linux), `Python script`, `Bourne-Again shell script`, `PE32+ executable` (Windows), `Java archive data (JAR)`.
- For scripts, the shebang line (`head -n 1 program`) names the interpreter.
- The extension is a hint, not proof: `.py` Python, `.js` JavaScript, `.jar` Java, `.dll` next to a `.runtimeconfig.json` file .NET.
- For dynamically linked binaries, `ldd program` (Linux) lists the shared libraries it needs and where each was found, or `not found`.
- The project's documentation or package (section 4.5) usually states the runtime version.

### 4.5 Installers and package managers, in outline

Software reaches a machine in one of two ways:

- **Installers:** a program that copies the application's files into place, creates shortcuts, registers it with the OS and often installs dependencies. Examples: `.msi` or setup `.exe` files on Windows, `.pkg` files and `.dmg` disk images on macOS.
- **Package managers:** a tool that installs software from trusted online repositories, **resolving dependencies** automatically (if A needs B and C, all three are installed), and can update or remove everything cleanly. Examples: **apt** with `.deb` packages on Ubuntu (C02-L09 teaches it), **dnf** on Rocky Linux, **snap** (Ubuntu's Firefox is a snap), **winget** on Windows, **Homebrew** on macOS. Language ecosystems have their own: **pip** for Python, **npm** for Node.js, **NuGet** for .NET.

Production teams prefer package managers (and, later, container images and infrastructure as code) because the exact versions installed can be written down and repeated on the next server, which is exactly what went wrong in the shop's server replacement.

### 4.6 Environment variables and PATH, in outline

Every process carries a small set of named text values called **environment variables**, which it inherits from its parent. Programs read them for settings: `HOME` (your home folder), `USER`, `LANG` (language and text encoding), and application-specific ones such as Brewbase's `DATABASE_URL`. Because they are inherited, a program started from your terminal sees your terminal's variables, but a service started at boot by a service manager gets a much smaller, different set. That difference explains many "works when I run it, fails as a service" problems.

**`PATH`** is the most important one. It is a list of folders, separated by `:` on Linux and macOS and `;` on Windows. When you type a command name without a path, the shell looks for a file with that name in each folder of `PATH`, in order, and runs the first match. If none matches, you get `command not found` (exit code 127). The current folder is **not** in `PATH` on Linux, which is why you type `./start-shop.sh`, not `start-shop.sh`, to run a script in the folder you are in. On Windows, the current folder is searched first in Command Prompt, and `PATHEXT` lists the extensions (`.EXE`, `.BAT`...) that count as commands.

`#!/usr/bin/env python3` is a shebang that uses `PATH`: the small `env` program searches `PATH` for `python3`, so the script works wherever Python is installed. A shebang with a fixed path such as `#!/opt/brewbase/python3.9/bin/python3` works only on machines where that exact file exists.

### 4.7 Services and daemons

A **desktop application** is started by a person, shows a window, runs as that person and ends when they close it. A **service** (Windows term) or **daemon** (Linux and macOS term) is a program that runs in the background with no window and no terminal, usually starts at boot before anyone logs in, often runs as a dedicated system account, and keeps running to provide something to other programs or other computers: a web server, a database, the print spooler, the network manager, Brewbase's orders API.

Services need someone to start them, watch them, restart them if they crash and stop them cleanly at shutdown. That is the **service manager**:

| OS | Service manager | How you look at services |
|---|---|---|
| Ubuntu and most Linux | **systemd** (PID 1) | `systemctl status NAME`, `systemctl list-units --type=service`; logs with `journalctl -u NAME` |
| Windows | **Service Control Manager** | **Services** console (`services.msc`), Task Manager → Services page, PowerShell `Get-Service` |
| macOS | **launchd** (PID 1) | `launchctl list` |

systemd describes each service in a small text file called a **unit file** (for example `/usr/lib/systemd/system/NetworkManager.service`) that says which program to run, as which user, in which working directory, with which environment, and what to do if it fails. Two separate ideas are often confused:

- **Enabled / disabled**: whether the service is set to **start at boot**. (`systemctl is-enabled`; on Windows, the Startup Type: Automatic, Manual or Disabled.)
- **Active / inactive / failed**: whether it is **running right now**. (`systemctl is-active`; on Windows, the Status column.)

A service can be enabled but currently failed, or running but not enabled (it will not come back after a reboot). C02-L11 teaches you to write and manage systemd services; here you only read them.

### 4.8 Ports in outline: how a service waits for connections

Many services exist to answer requests from other programs, often over the network. To receive them, a service asks the OS to **listen** on a **port**: a number from 1 to 65535 that, together with the machine's IP address, identifies one listening program. The OS delivers each incoming connection for that port to that program. Some well-known defaults: 22 for SSH, 80 for HTTP, 443 for HTTPS, 5432 for PostgreSQL. Brewbase's `orders-api` listens on 3000 and `web` on 8080.

A listening service is usually a sleeping process (C01-L08): it uses no CPU until a connection arrives. Only one program can listen on a given address and port at a time; a second one fails with `Address already in use`, a classic start-up error. On Linux, `ss -ltn` lists listening TCP ports (`-l` listening, `-t` TCP, `-n` numbers instead of names), and adding `-p` shows which process owns each one. C01-L10 follows a request to such a service, and C04 explains ports and protocols properly.

### 4.9 Reading error messages and exit codes

When a program ends, it returns an **exit code** (exit status) to its parent: **0 means success**, anything else means some kind of failure. In bash, `echo $?` prints the exit code of the last command; in PowerShell, `$LASTEXITCODE` holds the last native program's code. Some values have agreed meanings:

| Exit code | Meaning in Linux shells | Typical message |
|---|---|---|
| 0 | Success | (none) |
| 1 | General error, chosen by the program (Python uses it for an unhandled error) | A traceback or an error line |
| 2 | Misuse: wrong arguments (many command-line tools) | `ls: cannot access 'x': No such file or directory` |
| 126 | Found but **could not be executed** | `Permission denied`; `bad interpreter: No such file or directory` |
| 127 | **Command not found**, or a missing shared library | `command not found`; `error while loading shared libraries` |
| 128 + n | Ended by signal n (C01-L08) | 137 = SIGKILL, 143 = SIGTERM |

**How to read an error message:**

1. **Read from the bottom.** In a Python traceback, the last line names the error type and the detail (`ModuleNotFoundError: No module named 'brewcalc'`); the lines above show where in the code it happened.
2. **Find the noun.** Errors almost always name the thing that is wrong: a file, a library, a module, a port, a permission.
3. **Classify it.** Not found (program, interpreter, library, module, data file), not allowed (permission), already in use (port, lock file), wrong version, bad configuration.
4. **Check the context.** Who ran it, from which working directory, with which environment? A relative path in an error means "relative to the working directory".

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Executable | A file the OS can turn into a process (right format, plus permission on Linux/macOS) | Any file ending in `.exe` |
| Loader / dynamic loader | OS code that maps a program into memory and links its shared libraries | The installer |
| Shared library | Code in a separate file (`.so`, `.dll`, `.dylib`) loaded by many programs at run time | A Python module (same idea, different level) |
| Dependency | Something a program needs but does not contain | A program's configuration |
| Compiler | Translates source code to machine code before running | Interpreter (translates while running) |
| Interpreter / runtime | Program that runs scripts or bytecode (Python, Node.js, JVM, .NET) | The operating system |
| Shebang | `#!` first line of a script naming its interpreter | A comment (it looks like one) |
| Environment variable | Named value a process inherits from its parent (`PATH`, `HOME`) | A shell variable that is not exported |
| PATH | List of folders searched for commands typed without a path | The current working directory |
| Service / daemon | Background program with no window, usually started at boot by a service manager | A desktop app minimised to the tray |
| Enabled vs active | Starts at boot vs running now | Each other |
| Port | Number identifying a listening program on a machine | A physical socket on the computer |
| Exit code | Number a process returns when it ends; 0 = success | The PID |

## 5. Architecture and working principles

Every start-up, whether a double-click or a service at boot, is a chain of links. Any broken link stops the program, and each one fails with a typical message:

| Link | What must be true | When it breaks (Linux) | Typical exit code |
|---|---|---|---|
| 1. Find | The name is in a `PATH` folder, or the path given is correct | `command not found`; `No such file or directory` | 127 |
| 2. Permission | The user may execute the file | `Permission denied` | 126 |
| 3. Format | The file is a binary for this OS and CPU, or has a valid `#!` line | `Exec format error`; `cannot execute binary file` | 126 |
| 4. Interpreter | The interpreter named in the shebang exists | `bad interpreter: No such file or directory` | 126 |
| 5. Libraries and modules | Every shared library and module can be found, in a compatible version | `error while loading shared libraries`; `ModuleNotFoundError` | 127 / 1 |
| 6. Environment and working directory | Variables, configuration files and relative paths point to the right places | `FileNotFoundError`; `KeyError`; "missing setting" messages | usually 1 |
| 7. Resources | Ports free, permissions on data and log folders, database reachable | `Address already in use`; `Connection refused`; `PermissionError` | usually 1 |

**A service at boot follows the same chain, with one extra actor.** On Ubuntu:

1. The kernel starts systemd as PID 1.
2. systemd reads the unit files of all **enabled** services and works out the order (a web app after the network, for example).
3. For each service, it creates the process with the user, working directory and environment written in the unit file, not yours.
4. The links above happen exactly as for a command you type. If one breaks, systemd marks the service **failed**, records the exit code and the program's output in the **journal**, and, if the unit file says so, tries again after a delay.
5. While the service runs, systemd watches its main PID; at shutdown it sends SIGTERM, waits, then SIGKILL (C01-L08).

This is why the first two commands for any broken Linux service are `systemctl status NAME` (which link failed and with which exit code) and `journalctl -u NAME` (the program's own words).

## 6. Real-world engineering examples

**The server swap.** A team moved a Python reporting service to a new server. It failed immediately: `bad interpreter: No such file or directory`. The script's shebang named `/usr/bin/python3.9`, which existed on the old server but not on the new one, where Python 3.12 was installed. Changing the shebang to `#!/usr/bin/env python3` fixed the start; testing showed the code also ran correctly on the newer Python. The lasting lesson was to list the runtime version in the service's documentation and deployment scripts, so that the next server is built to match on purpose, not by luck.

**Works in my terminal, fails as a service.** A developer runs Brewbase's worker by hand from its project folder, and it works. Installed as a systemd service, it fails at boot with `FileNotFoundError: 'config.yaml'`. In the terminal, the working directory was the project folder, so the relative path `config.yaml` was found; systemd started the service in `/` (its default for system services) with a minimal environment. The fix was to set the working directory in the unit file and, better still, make the program find its configuration through an absolute path or an environment variable. You will practise exactly this distinction in the lab.

**A missing library after a clean install.** An operations engineer installs a database client tool by copying its binary from another machine instead of using the package manager. It stops at once with `error while loading shared libraries: libpq.so.5: cannot open shared object file`. The binary was fine; the PostgreSQL client library it links against was never installed. `ldd` showed `libpq.so.5 => not found`. Installing the program through the package manager pulled the library in as a dependency, and the copied binary was removed.

## 7. Technical demonstration

Run these in your Ubuntu 24.04 VM (terminal: **Ctrl+Alt+T**) unless the heading says otherwise. Addresses, PIDs, dates and versions in your output will differ.

### 7.1 What kind of program is this? (Ubuntu 24.04)

```bash
file /usr/bin/ls /usr/bin/python3
ldd /usr/bin/ls
head -c 4 /usr/bin/ls | od -A n -t x1     # the first four bytes, in hex
```

```text
/usr/bin/ls:      ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked, interpreter /lib64/ld-linux-x86-64.so.2, BuildID[sha1]=..., for GNU/Linux 3.2.0, stripped
/usr/bin/python3: symbolic link to python3.12
	linux-vdso.so.1 (0x00007ffd2b5f1000)
	libselinux.so.1 => /lib/x86_64-linux-gnu/libselinux.so.1 (0x000079a1c3f4c000)
	libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x000079a1c3c00000)
	libpcre2-8.so.0 => /lib/x86_64-linux-gnu/libpcre2-8.so.0 (0x000079a1c3b66000)
	/lib64/ld-linux-x86-64.so.2 (0x000079a1c3fa5000)
 7f 45 4c 46
```

- `file` reads the content, not the name. `pie executable` and `dynamically linked` mean the program is loaded by the dynamic loader named after `interpreter`. `python3` is a **symbolic link** (a shortcut, C02 covers links) to the real `python3.12`.
- `ldd` lists each shared library, `=>` where it was found, and the address it was loaded at (different each time). `linux-vdso.so.1` is provided by the kernel itself and has no file. A missing library would show `=> not found`.
- `od -t x1` prints bytes in hex: `7f 45 4c 46` is 0x7F followed by `E`, `L`, `F`.
- On an Apple Silicon (ARM64) VM, you will see `ARM aarch64` and `/lib/ld-linux-aarch64.so.1` instead.

**Safety note:** use `ldd` only on programs you trust; for untrusted files, `file` is the safe first look.

### 7.2 How a command is found (Ubuntu 24.04)

```bash
echo "$PATH"
command -v python3 ls
type cd
python
echo "exit code: $?"
```

```text
/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games:/usr/local/games:/snap/bin
/usr/bin/python3
/usr/bin/ls
cd is a shell builtin
Command 'python' not found, did you mean:
  command 'python3' from deb python3
  command 'python' from deb python-is-python3
exit code: 127
```

- `PATH` is searched left to right. Yours may also start with your own `~/.local/bin` if that folder exists.
- `command -v` prints what would run for each name. `type` also explains shell **builtins** (commands built into bash, such as `cd`, which must change the shell process's own working directory and so cannot be separate programs).
- Ubuntu 24.04 has no `python` command, only `python3`. Its "command-not-found" helper suggests packages; the exit code is 127.

**Windows (PowerShell):** `$env:Path -split ';'` lists the folders, `Get-Command python` shows which file would run, and `where.exe python` lists every match in order. On the machine used to check this lesson, it listed the real `python.exe` first and the Microsoft Store shortcut in `WindowsApps` second; if only the Store shortcut exists, typing `python` opens the Store instead of running Python.

### 7.3 Exit codes and error messages (Ubuntu 24.04)

```bash
ls /nonexistent; echo "exit: $?"
python3 -c 'import brewcalc'; echo "exit: $?"
printf 'echo hi\n' > hello.sh; ./hello.sh; echo "exit: $?"
chmod u+x hello.sh; ./hello.sh; echo "exit: $?"
rm hello.sh
```

```text
ls: cannot access '/nonexistent': No such file or directory
exit: 2
Traceback (most recent call last):
  File "<string>", line 1, in <module>
ModuleNotFoundError: No module named 'brewcalc'
exit: 1
bash: ./hello.sh: Permission denied
exit: 126
hi
exit: 0
```

- `ls` uses exit code 2 for "could not access" problems.
- Python's last traceback line names the error type and the missing module; Python exits with 1 for any unhandled error.
- A new file has no execute permission, so the kernel refuses (126). `chmod u+x` gives the **u**ser (owner) e**x**ecute permission. (`./` is needed because the current folder is not in `PATH`.)

**Windows (PowerShell):** `python -c "import sys; sys.exit(3)"; $LASTEXITCODE` prints `3`. In Command Prompt the same value is in `%ERRORLEVEL%`.

### 7.4 Looking at services (Ubuntu 24.04, then Windows)

```bash
systemctl status NetworkManager --no-pager
systemctl is-enabled NetworkManager; systemctl is-active NetworkManager
systemctl list-units --type=service --state=running --no-pager | head -n 5
```

```text
● NetworkManager.service - Network Manager
     Loaded: loaded (/usr/lib/systemd/system/NetworkManager.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-11-12 08:02:11 UTC; 2h 14min ago
       Docs: man:NetworkManager(8)
   Main PID: 812 (NetworkManager)
      Tasks: 4 (limit: 4553)
     Memory: 11.2M (peak: 13.0M)
        CPU: 1.204s
     CGroup: /system.slice/NetworkManager.service
             └─812 /usr/sbin/NetworkManager --no-daemon
...
enabled
active
  UNIT                     LOAD   ACTIVE SUB     DESCRIPTION
  accounts-daemon.service  loaded active running Accounts Service
  avahi-daemon.service     loaded active running Avahi mDNS/DNS-SD Stack
  ...
```

How to read the status:

- The dot is green for running and the first line gives the unit name and description.
- **Loaded**: where the unit file is, and `enabled` (starts at boot). `preset` is the distribution's default.
- **Active**: `active (running)` and since when. A broken service shows `failed` here, with `(Result: exit-code)`.
- **Main PID**: the process systemd watches. **Tasks** counts its processes and threads; **Memory** and **CPU** are totals for the service.
- **CGroup**: every process belonging to the service, here just one.
- The last lines (shown as `...`) are the latest log messages from the journal; `journalctl -u NetworkManager --no-pager | tail` shows more.

**Windows 11 (PowerShell):**

```powershell
Get-Service -Name Spooler | Select-Object Name, Status, StartType
(Get-Service | Where-Object Status -eq 'Running' | Measure-Object).Count
```

```text
Name     Status StartType
----     ------ ---------
Spooler Running Automatic

147
```

`Status` is the "active" idea and `StartType` the "enabled" idea. The count is how many services are running (147 on the machine used to check this lesson; yours will differ). The **Services** console (`services.msc`) shows the same with descriptions and the account each runs as. On **macOS**, `launchctl list | head` shows launchd jobs with their PID and last exit status.

### 7.5 A service waiting on a port (Ubuntu 24.04)

Python includes a tiny web server, good enough to see listening in action:

```bash
mkdir -p ~/l09-demo && cd ~/l09-demo
python3 -m http.server 8000 --bind 127.0.0.1 &
sleep 1
ss -ltnp | grep 8000
```

```text
[1] 3550
Serving HTTP on 127.0.0.1 port 8000 (http://127.0.0.1:8000/) ...
LISTEN 0      5          127.0.0.1:8000       0.0.0.0:*    users:(("python3",pid=3550,fd=3))
```

- `-m http.server 8000` runs Python's built-in web server module on port 8000; `--bind 127.0.0.1` accepts connections only from this machine (C01-L12 explains why that matters).
- `ss -ltnp`: listening (`l`), TCP (`t`), numeric (`n`), with process (`p`). The line shows the state `LISTEN`, the address and port, and the owning process and PID. `-p` shows details only for your own processes unless you use `sudo`.

Open `http://127.0.0.1:8000` in Firefox in the VM: you see a listing of the empty folder, and the terminal prints a log line such as `127.0.0.1 - - [12/Nov/2026 10:20:01] "GET / HTTP/1.1" 200 -`. Stop it and clean up:

```bash
kill %1
cd ~ && rm -r ~/l09-demo
```

**Common error:** starting a second server on port 8000 fails with `OSError: [Errno 98] Address already in use`. Find the owner with `ss -ltnp | grep 8000` and stop it, or choose another port.

## 8. Hands-on lab

The full lab is in [`../labs/LAB09_The_Application_That_Will_Not_Start/README.md`](../labs/LAB09_The_Application_That_Will_Not_Start/README.md). Summary:

- **Objective:** compare the processes created by a compiled program and an interpreted script, read real services with `systemctl`, then repair four broken Brewbase apps from their error messages alone.
- **Environment and cost:** your Ubuntu 24.04 VM from C01-L05; free; about 50 minutes; no `sudo`.
- **Broken start:** `setup.sh` installs the apps in `~/c01-lab09` and breaks each one differently (wrong runtime path in the shebang, missing library, no execute permission, wrong working directory for a data file). `./start-shop.sh` shows the symptoms.
- **Validation:** `bash check.sh` fails right after setup and passes when all four apps print their success message, the fixes are proper fixes, and `fixes.txt` explains each fix in one sentence.
- **Cleanup:** `bash cleanup.sh`, then `bash check.sh --cleaned`.

**Browser practice:** this lesson's page has an in-browser Linux terminal where you can run a small service in the background and find its process, port and log.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `command not found` (127) for a program you just installed | Its folder is not in `PATH`, or the shell has not noticed yet | Run it by full path; check `echo $PATH`; open a new terminal |
| `./script.sh: Permission denied` (126) | No execute permission | `chmod u+x script.sh`, or run it with its interpreter: `bash script.sh` |
| `bad interpreter: No such file or directory` (126) | The shebang names an interpreter that does not exist here | Fix the first line, for example `#!/usr/bin/env python3` |
| `/bin/bash^M: bad interpreter` | The script was saved with Windows line endings (CR LF) | Convert it to LF line endings (C01-L13 explains line endings) |
| `error while loading shared libraries: libX.so.N` (127) | A shared library is missing or the wrong version | `ldd program` to see what is `not found`; install the package that provides it |
| `ModuleNotFoundError: No module named 'x'` | The module is not installed for the Python that runs the script | Install it for that Python, or put it where the program looks |
| `FileNotFoundError` naming a relative path | The program was started from a different working directory | Start it from the right folder, or make the program use absolute paths |
| `Exec format error` | A binary for another OS or CPU (for example x86-64 on ARM64) | Get the build for this platform |
| `Address already in use` | Another process already listens on that port | `ss -ltnp` to find it; stop it or use another port |
| Works by hand, fails as a service | Different user, working directory or environment under the service manager | Compare with `systemctl show NAME -p User -p WorkingDirectory -p Environment`; set them in the unit (C02-L11) |

**A diagnosis routine for "it will not start"** (you will use it in the lab):

1. **Reproduce** it and capture the full message and exit code (`echo $?`, or `systemctl status`).
2. **Read from the bottom** and find the noun: which file, library, module, port or permission?
3. **Place it in the chain** (section 5): find, permission, format, interpreter, libraries, environment, resources.
4. **Check one thing** with one command (`ls -l`, `head -n 1`, `ldd`, `command -v`, `pwd`, `ss -ltnp`).
5. **Make the smallest fix** for that cause, run it again, and confirm success, not just a different error. Then write one sentence about cause and fix.

**Security mistakes to avoid:** do not "fix" permission errors with `chmod 777` (everyone may change and run the file) or by running the program with `sudo`; give exactly the permission needed to exactly the user who needs it. Do not install libraries or DLLs downloaded from random websites to silence an error; use the package manager or the vendor's installer.

## 10. Best practices

- **Read the whole error before changing anything**, and change one thing at a time.
- **Prefer `#!/usr/bin/env python3`** (or the distribution's documented interpreter path) over fixed paths to custom installs.
- **Install software and libraries with a package manager**, and record the versions you depend on, so that the next server can be built the same way.
- **Make programs independent of the working directory**: build paths from the program's own location or from configuration, not from wherever it happens to be started.
- **Run services under a service manager**, never in a terminal left open "with nohup". The manager starts them at boot, restarts them on failure, captures their logs and stops them cleanly.
- **Check both "enabled" and "active"** after any change to a service: running now is not the same as surviving a reboot.
- **Keep exit codes meaningful in your own scripts**: exit 0 only on success, so that other tools (and you) can trust them.

## 11. Knowledge check

1. **(Multiple choice)** You run `./report.py` and get `bash: ./report.py: /usr/bin/python3.8: bad interpreter: No such file or directory`. What is missing?
   a) The file `report.py` b) Execute permission on `report.py` c) The interpreter named in the script's first line d) A Python module
2. **(Multiple choice)** Which statement about `PATH` is correct?
   a) It lists folders searched for commands typed without a path.
   b) It is the folder the current process was started in.
   c) On Linux it always includes the current folder.
   d) It is used only by services.
3. **(Conceptual)** Explain the difference between a compiled program and an interpreted script, and say what must be installed on a server to run each. Give one example language for each.
4. **(Conceptual)** What is a shared library, and give one advantage and one risk of sharing libraries between programs.
5. **(Scenario)** `systemctl status brewbase-web` shows `Loaded: ... ; disabled; ...` and `Active: active (running)`. What will happen after the next reboot, and what would you check or change?
6. **(Practical)** A program fails with `error while loading shared libraries: libpq.so.5: cannot open shared object file: No such file or directory`. Which command shows all the libraries it needs and which are missing, and what is the right way to fix it?
7. **(Scenario)** A script works when you run it from its own folder but fails with `FileNotFoundError: [Errno 2] No such file or directory: 'data/menu.json'` when the start-up script runs it. Explain why, and give two different fixes.
8. **(Practical)** After a command fails you see exit code 127. After another, 126. What does each mean, and name one typical cause of each.
9. **(Conceptual)** How does a web service "wait for connections", and how can you find out which process is listening on port 8000 on Ubuntu?

Answers with explanations: [`../exercises/L09_answers.md`](../exercises/L09_answers.md)

## 12. Practical assignment

**Triage five start-up failures.** You are on the Brewbase operations rota. Overnight, five reports arrived, each with only the message the reporter copied. For each one, write: (a) which link of the start-up chain failed (section 5), (b) the most likely cause, (c) one command you would run first to confirm it (with the OS), and (d) the fix you would make.

1. On an Ubuntu server, the inventory sync tool stops immediately:
   ```text
   /opt/brewbase/bin/stock-sync: error while loading shared libraries: libpq.so.5: cannot open shared object file: No such file or directory
   ```
2. On a developer's freshly installed Ubuntu VM, the orders API's start script stops at once with exit code 127:
   ```text
   /opt/brewbase/orders-api/start.sh: line 4: node: command not found
   ```
3. On the Ubuntu back-office server:
   ```text
   × brewbase-worker.service - Brewbase worker
        Loaded: loaded (/etc/systemd/system/brewbase-worker.service; enabled; preset: enabled)
        Active: failed (Result: exit-code) since Thu 2026-11-12 06:00:03 UTC
       Process: 1874 ExecStart=/opt/brewbase/worker.py (code=exited, status=203/EXEC)
   ```
   The journal adds: `Failed to execute /opt/brewbase/worker.py: Permission denied`. (systemd uses the special status 203/EXEC when it could not execute the program at all.)
4. On a shop's Ubuntu till, the price list fails only when started at boot, never when the shop manager runs it from its folder:
   ```text
   FileNotFoundError: [Errno 2] No such file or directory: 'prices.csv'
   ```
5. On the same server as item 3, a colleague starts a second copy of the web front end for testing:
   ```text
   OSError: [Errno 98] Address already in use
   ```

**Then** write a three-sentence note to the shop managers (no jargon) explaining why the till's price list failed at boot and what has been changed.

**Acceptance criteria:**

- Each of the five items names a link from section 5 that matches the message.
- Each "first command" would actually confirm the cause, and states its OS.
- No fix uses `chmod 777`, `sudo` to run the application itself, or a library downloaded from an untrusted website.
- Item 4's fix explains the working directory, and the note to managers is understandable without technical terms.

Hints (open only after a real attempt): [`../exercises/L09_hints.md`](../exercises/L09_hints.md) · Reference solution (open last): [`../exercises/L09_solution.md`](../exercises/L09_solution.md)

## 13. Lesson summary

- A program runs only if a chain holds: it is **found** (path or `PATH`), **allowed** (execute permission), in the right **format** for this OS and CPU, its **interpreter** exists, its **libraries and modules** load, and its **environment and working directory** are right.
- The **loader** maps a binary into memory and the **dynamic loader** links its **shared libraries** (`.so`, `.dll`, `.dylib`); a missing one stops the program before its own code runs.
- **Compiled** programs (C, Go) run directly; **interpreted** scripts (Python, JavaScript) need their interpreter, named by the **shebang**; **managed** programs (Java, .NET) need their runtime.
- **Package managers** install software with its dependencies and make setups repeatable; installers do it one application at a time.
- **Environment variables** are inherited from the parent; services get a different, smaller set than your terminal.
- **Services/daemons** run in the background under a service manager (systemd, Windows SCM, launchd); **enabled** means "starts at boot", **active** means "running now". Many wait for connections on a **port**.
- Read errors **from the bottom**, find the noun, and use the **exit code**: 0 success, 126 cannot execute, 127 not found, 128 + n killed by signal n.

## 14. Further learning

Optional. Our lesson is complete without these.

- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the shell lectures cover `PATH`, permissions, environment variables and exit codes in more depth.
- [The Twelve-Factor App](https://12factor.net/) (Adam Wiggins and contributors): the "Dependencies" and "Config" chapters explain why services should declare their dependencies and read settings from the environment.
- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short articles on Linux, services and related concepts.
