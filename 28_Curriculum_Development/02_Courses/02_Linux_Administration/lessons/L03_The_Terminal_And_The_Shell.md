---
id: C02-L03
course: C02
module: C02-M1
title: The terminal and the shell
level: beginner
type: hands-on
estimated_minutes: 105
prerequisites: [C02-L02]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02), Bash 5.2", "rocky1: Rocky Linux 9 (C02-L02), Bash 5.1, for comparison", "man-db and the manual pages (installed on both)", "tldr 0.9 (installed in C02-LAB02 on ubu1)", "A terminal on your host: Windows Terminal, macOS Terminal or any Linux terminal, with the OpenSSH client"]
diagrams: []
labs: [C02-LAB03]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# The terminal and the shell

## 1. Lesson introduction

It is two in the morning and an alert says the Brewbase orders server is slow. You open a terminal, connect to the server over SSH, and the screen shows `learner@ubu1:~$` and a blinking cursor. There is no menu, no help button and no mouse. Everything you will do in the next twenty minutes (look at processes, read logs, restart a service) happens by typing commands into that prompt. Halfway through, a command you ran prints garbage and the screen fills with strange symbols; another one never returns. Engineers who know their shell shrug and carry on; the rest close the window and lose their place.

This lesson makes the shell yours. You will learn what the pieces are called (terminal, console, shell, command) and why the difference matters, how to read a command line before running it, how to find help for any command without leaving the server, and how to work quickly and recover when something goes wrong. These are the habits every later lesson relies on, and the ones interviewers watch for when they hand you a broken server.

**The problem this lesson solves:** a learner who treats the command line as a list of memorised incantations gets stuck the moment something differs from the tutorial. A learner who can read a command's structure, look things up with `man` and `--help`, and recover a stuck terminal can work on any Linux system, including ones they have never seen.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Log in to ubu1 and rocky1, from the console and over SSH from your host | [C02-L02](L02_Build_A_Reproducible_Linux_Lab_Ubuntu_Server_And_Rocky_Linux.md) |
| Explain what a process is, and that it can run in the foreground or background and be ended by a signal | [C01-L08](../../01_IT_Fundamentals/lessons/L08_Processes_And_Threads_Programs_In_Motion.md), sections 4.8-4.9 |
| Explain, in outline, environment variables, PATH and how a command is found | [C01-L09](../../01_IT_Fundamentals/lessons/L09_Applications_And_Services_How_Software_Runs.md), sections 4.6 and 7.2 |

**Refresher (from C01-L09).** When you type a command name, something has to find the program to run. On Linux the shell looks through the directories listed in the **PATH** environment variable, in order, and runs the first matching executable file. This lesson shows the steps before that search and the tools that reveal which program was chosen.

**Self-check:**
1. What is the difference between a program and a process?
2. Which key combination usually stops a running command in a terminal?
3. What does the `~` in `learner@ubu1:~$` stand for?

Answers: (1) a program is a file on disk; a process is a running instance of it, with its own PID and memory (C01-L08). (2) Ctrl+C. (3) The user's home directory, `/home/learner` (C01-L07).

## 3. Learning objectives

After this lesson you will be able to:

1. **Distinguish** terminal, console, shell and command, and **identify** the shell in use and the login shell of a user.
2. **Break** a command line into command, options and arguments, and **predict** what it will do before running it.
3. **Find** help for any command with `man`, `--help`, `help`, `apropos` and `tldr`, and **choose** the right manual section.
4. **Use** tab completion, history search and keyboard shortcuts to work quickly, and **recover** from a stuck or garbled terminal.
5. **Read** the most important environment variables and **apply** copy-paste safety habits.

## 4. Conceptual explanation

### 4.1 Terminal, console, shell and command

Four words are used loosely in everyday speech. Engineers keep them apart, because each one fails in a different way.

| Word | What it is | Examples | When it goes wrong |
|---|---|---|---|
| **Terminal** (terminal emulator) | A program that shows text and sends your keystrokes; it draws the window, fonts and colours | Windows Terminal, macOS Terminal, GNOME Terminal | Wrong font, garbled characters, copy and paste problems |
| **Console** (virtual console) | The text screen a Linux machine shows on its own display, with no graphical desktop; several can exist at once | The VM window of ubu1 (`tty1`); Ctrl+Alt+F2 opens `tty2` | Only usable if you can see the machine's screen (or the hypervisor's window) |
| **SSH session** | A terminal connected over the network to a shell on another machine | `ssh learner@192.168.56.11` from your host | Network or SSH problems (C02-L19, C02-L20) |
| **Shell** | The program that reads the command line you type, interprets it and starts other programs | Bash (both course servers), zsh, dash, fish | Syntax errors, unexpected expansion, a stuck job |
| **Command** | What the shell runs: a program on disk or something built into the shell | `ls`, `cd`, `systemctl` | The command itself fails: wrong option, missing file, no permission |

A useful picture: the terminal is a **window**, the shell is the **interpreter** sitting behind it, and commands are the **work** it starts. Your Windows Terminal on the host runs `ssh`, which connects to ubu1, where the SSH server starts a Bash shell for you; every command you type travels through all three.

The kernel represents each terminal as a device file (C02-L04 explains device files). A virtual console is `/dev/tty1`, `/dev/tty2` and so on; an SSH session gets a **pseudo-terminal** such as `/dev/pts/0`. The `tty` command prints which one your shell is attached to, and `who` lists everyone logged in and on which terminal. On a VM, the hypervisor usually catches Ctrl+Alt+F2 itself; in VirtualBox press the **Host key** (right Ctrl on Windows and Linux, left Cmd on a Mac) together with F2 to switch ubu1's console to `tty2`, and Host+F1 to come back.

### 4.2 Which shell are you running?

A **shell** is an ordinary program; several exist, and each user account names one as its **login shell**, the shell started when that user logs in. Both course servers use **Bash** (the GNU *Bourne-Again SHell*) as the default login shell, which is also what this course teaches.

- **`/etc/shells`** lists the shells the system accepts as login shells. Tools that change a user's shell refuse anything not listed there.
- **`echo $SHELL`** prints the *login shell* recorded for your account. It does not change if you start another shell by hand.
- **`echo $0`** or **`ps -p $$`** shows the shell you are *actually* running now (`$$` is the current shell's process ID).
- **`/bin/sh`** is the name scripts use for "a POSIX shell". On Ubuntu it is a link to **dash**, a smaller, faster shell without Bash's extras; on Rocky it is a link to Bash. A script that starts with `#!/bin/sh` but uses Bash-only features works on Rocky and fails on Ubuntu, a classic cross-family bug (C06 covers scripting portability).

Other shells you may meet: **zsh** (the default on macOS since 2019, popular with developers), **fish** (friendly, but not POSIX-compatible) and **BusyBox `ash`** on Alpine containers. What you learn here about command structure, help and history carries over to all of them.

### 4.3 Reading the prompt

The **prompt** is the text the shell prints when it is ready for a command. Its format is set by the `PS1` variable and differs between the families, but carries the same information:

```text
learner@ubu1:~$          Ubuntu: user @ host : current directory, then $
[learner@rocky1 ~]$      Rocky:  [user @ host  current directory] then $
root@ubu1:/etc#          a root shell: the last character is #
```

- **User and host** tell you *who* you are and *where* you are. With several SSH sessions open, the hostname in the prompt is what stops you running a command on the wrong server.
- **The current directory** is shown in full, or abbreviated with `~` for your home directory (Rocky shows only the last component, so `/etc/ssh` appears as `ssh`).
- **`$`** means an ordinary user; **`#`** means root, the all-powerful account. Seeing `#` should make you slow down. In this course you will almost always work as `learner` and use `sudo` for single commands (C02-L06).

In documentation, a leading `$` or `#` shows which kind of user should type the command; do not type the symbol itself.

### 4.4 The anatomy of a command line

Every command line has the same structure:

```text
ls  -l -h  --sort=size  /var/log  /etc/hostname
│   │      │            └──────────┴── arguments: what to work on
│   │      └── long option with a value
│   └── short options (-l: long listing, -h: human-readable sizes)
└── command
```

- **The command** is the first word: the program or built-in to run.
- **Options** (also called flags or switches) change *how* the command behaves. **Short options** are a dash and one letter (`-l`) and can usually be combined (`-lh` is the same as `-l -h`). **Long options** are two dashes and a word (`--human-readable`), easier to read in scripts. Some options take a **value**: `-n 5`, `-n5`, `--lines=5` or `--lines 5`, depending on the program.
- **Arguments** (or operands) say *what* to work on: files, directories, user names, URLs.

The shell splits the line into **words** at spaces before running anything, which is why a file name containing a space must be quoted (`ls -l "menu draft.txt"`); C02-L05 covers quoting and awkward names, and C06 the full expansion rules. The program itself decides what its options mean: there is no universal rule that `-h` means "help" (for `ls` it means human-readable sizes), which is why you check the help before guessing.

**Predicting a command.** Before pressing Enter on anything that changes the system, read it left to right: *what program?* *what options, and what does each do?* *which arguments, and are they the ones I mean?* For example, `rm -r -i old-logs` is `rm` (remove), `-r` (recursive: directories and everything in them), `-i` (ask before each removal), and the argument `old-logs`. If you cannot explain every part, look it up first (section 4.6).

**Options versus arguments that start with a dash.** A program normally treats every word starting with `-` as an option. The special word **`--`** means "end of options": everything after it is an argument, even `-rf`. You will need this in C02-LAB05.

### 4.5 Builtins, external commands and how the shell finds them

Not every command is a program on disk. When you press Enter, Bash looks the first word up in this order and uses the first match:

1. **Aliases**: short names you (or your distribution) defined for longer commands. Ubuntu's default `~/.bashrc` defines `alias ls='ls --color=auto'`, so `ls` shows colours.
2. **Shell keywords**: grammar words such as `if`, `for`, `while`.
3. **Functions** defined in the shell.
4. **Builtins**: commands implemented *inside* Bash itself, such as `cd`, `echo`, `export`, `history`, `type`, `help`, `jobs`.
5. **External commands**: executable files found by searching the directories in **PATH**, left to right (`/usr/local/bin` before `/usr/bin`, so a locally installed version wins).

Some commands *must* be builtins. `cd` changes the current directory of the shell process; an external program runs in a separate child process (C01-L08) and could only change its own directory, which disappears when it exits. Others, like `echo`, exist both as a builtin (fast, used by default) and as a file (`/usr/bin/echo`, used by programs that are not Bash).

Three tools answer "what will run if I type this?":

| Command | What it tells you | Notes |
|---|---|---|
| `type name` | How Bash will interpret `name`: alias, keyword, function, builtin or file | A builtin, so it knows about aliases and builtins. `type -a` lists every match; `type -t` prints one word |
| `command -v name` | The path or name Bash would run | POSIX-standard; the reliable choice inside scripts |
| `which name` | The first matching file in PATH | An external program: it knows nothing about aliases or builtins, so `which cd` finds nothing |

When a command is "not found", PATH is the first suspect: `echo $PATH` shows the search list, and `ls -l /usr/sbin/name` checks whether the file exists in a directory that is not on it. Administrative tools live in `/usr/sbin`, which is on an ordinary user's PATH on both course distributions but may be missing in minimal containers.

### 4.6 Finding help without leaving the server

Production servers rarely have a browser, and the internet's answer may be for another distribution or version (C02-L01). The help installed *on the server* matches the exact version that is installed. Learn these five tools in this order:

**1. `command --help`**: most programs print a summary of their options. Fast, and right for "which option was it?". Pipe long output into a pager: `ls --help | less`.

**2. `man command`**: the **manual page**, the authoritative reference. Manual pages are organised in numbered **sections**, because the same name can mean different things:

| Section | Contents | Example |
|---|---|---|
| 1 | User commands | `man 1 passwd`: the `passwd` command |
| 2 | System calls (kernel functions) | `man 2 open` |
| 3 | Library functions | `man 3 printf` (the C function, not the command) |
| 4 | Special files, usually in `/dev` | `man 4 null` |
| 5 | **File formats and configuration files** | `man 5 passwd`: the format of `/etc/passwd`; `man 5 sshd_config` |
| 6 | Games | |
| 7 | Overviews, conventions and miscellany | `man 7 hier` (the filesystem hierarchy, next lesson) |
| 8 | **System administration commands** (mostly for root) | `man 8 useradd`, `man 8 sshd` |

`man passwd` shows the first section that has a page (1); `man 5 passwd` asks for the file format. A page's header shows the name and section, as in `PASSWD(5)`, and the **SYNOPSIS** at the top uses a compact notation: `[ ]` around something optional, `...` for "may repeat", `|` between alternatives.

Inside `man` you are in a **pager** (normally `less`): **Space** or **f** pages forward, **b** back, **/word** searches forward and **n**/**N** jump to the next/previous match, **g**/**G** go to the start/end, **h** shows help and **q** quits. The same keys work in `less` everywhere.

**3. `apropos keyword`** (the same as `man -k keyword`) searches the one-line descriptions of all manual pages, for when you know *what* you want to do but not the command's name: `apropos expiry` finds `chage`. **`whatis name`** (`man -f name`) prints just the one-line description of each page with that name, showing which sections exist. Both read an index that is rebuilt daily; on a brand-new server run `sudo mandb` if they find nothing.

**4. `help builtin`**: builtins have no manual page of their own (on Ubuntu, `man cd` says *No manual entry for cd*). Bash documents them itself: `help cd`, `help history`, or `help` alone for the list. Rocky packages a general page for builtins, so `man cd` opens it there.

**5. `tldr command`**: community-written, example-first summaries: "the five ways people actually use `tar`". On ubu1, run `tldr --update` once to download the pages. It is a fast reminder, not a reference: when the exact behaviour matters, read the man page.

Two more sources exist: **`info`** pages (fuller manuals for GNU tools such as `info coreutils`) and **`/usr/share/doc/package/`** (README files, changelogs and examples shipped with packages).

### 4.7 Working fast: completion, history and shortcuts

**Tab completion.** Press **Tab** after the first few letters of a command, file name, user name or option and Bash completes it, or completes as far as it is unique. Press **Tab twice** to list the possibilities. With the `bash-completion` package (installed in C02-LAB02) completion understands many commands' options and arguments: `systemctl res<Tab>` completes `restart`, and `sudo apt install tre<Tab>` completes package names. Completion is also a **correctness tool**: if a path will not complete, it does not exist as typed.

**History.** Bash keeps the commands you type, saved in `~/.bash_history` when the shell exits.

| Keys or command | Effect |
|---|---|
| Up / Down arrows | Step through previous commands |
| **Ctrl+R**, then type | Reverse incremental search: finds the most recent command containing what you type; Ctrl+R again for older matches; Enter runs it, Right arrow or Esc lets you edit first, Ctrl+G cancels |
| `history` | List recent commands with numbers; `history 20` the last 20 |
| `!!` | The previous command, for example `sudo !!` after a "Permission denied" |
| `!42` | Command number 42 from `history` |
| `!$` | The last argument of the previous command (`mkdir reports` then `cd !$`) |

Ubuntu keeps 1,000 commands in memory and 2,000 in the file (`HISTSIZE` and `HISTFILESIZE` in `~/.bashrc`), and sets `HISTCONTROL=ignoreboth`, which skips duplicate lines and **lines starting with a space**. Typing a space before a command that contains a secret keeps it out of the history file; better still, do not put secrets on command lines at all (C02-L06 and C21).

**Line-editing shortcuts** (Bash's default *emacs* mode):

| Keys | Effect |
|---|---|
| Ctrl+A / Ctrl+E | Jump to the start / end of the line |
| Alt+B / Alt+F | Move back / forward one word |
| Ctrl+W | Delete the word before the cursor |
| Ctrl+U / Ctrl+K | Delete from the cursor to the start / to the end of the line |
| Ctrl+Y | Paste back what Ctrl+U, Ctrl+K or Ctrl+W deleted |
| Ctrl+L | Clear the screen (the same as `clear`) |

### 4.8 Recovering a stuck or garbled terminal

Sooner or later the prompt does not come back. Work through these in order; each one is a different cause.

| What you see | What is happening | What to do |
|---|---|---|
| A command runs and never finishes | The foreground process is still working, or waiting | **Ctrl+C** sends the interrupt signal (SIGINT); well-behaved programs stop |
| A `>` prompt instead of `$` | Bash is waiting for you to finish the line: an unclosed quote or bracket, or a line ending in `\` | Close the quote, or press **Ctrl+C** to abandon the line |
| A program is waiting for input you did not mean to give (`cat` with no file, `sort` alone) | It is reading from the keyboard | **Ctrl+D** sends "end of input"; at an empty prompt Ctrl+D logs you out, so use it deliberately |
| You want the prompt back but not to lose the program | | **Ctrl+Z** suspends it (SIGTSTP); `jobs` lists suspended jobs, `fg` resumes in the foreground, `bg` in the background (C01-L08 section 4.8). Do not leave jobs suspended by accident: they hold files and memory |
| Nothing you type appears, but the command finished | You pressed **Ctrl+S**, which freezes terminal output (flow control) | **Ctrl+Q** resumes it |
| Letters appear as line-drawing symbols, or nothing you type is shown | A program (often `cat` on a binary file) sent control sequences that changed the terminal's character set or switched off echo | Type `reset` and press Enter, even if you cannot see it; `stty sane` is a lighter alternative |
| An SSH session is frozen (network dropped) | The connection is dead but your terminal does not know yet | Press **Enter**, then type **`~.`** (tilde, full stop): the SSH client's own escape that closes the session |

The garbled-terminal case surprises everyone once. Terminals interpret certain byte sequences as commands ("switch to the line-drawing character set", "stop showing typed characters"). Binary files contain such bytes by chance, so `cat`-ing a binary file can scramble the display. `reset` reinitialises the terminal. To look at an unknown file safely, use `less` (which warns about binary files) or `cat -v` (which prints control characters visibly as `^[`). You will meet exactly this in C02-LAB03.

### 4.9 Environment variables at a glance

A **variable** is a named value the shell keeps; an **environment variable** is one that is also passed to every program the shell starts (C01-L09). You read a variable by putting `$` in front of its name. The ones you need now:

| Variable | Holds | Example on ubu1 |
|---|---|---|
| `HOME` | Your home directory; `cd` with no argument goes there; `~` expands to it | `/home/learner` |
| `USER` | Your user name | `learner` |
| `SHELL` | Your login shell | `/bin/bash` |
| `PWD` | The current directory (what `pwd` prints) | `/home/learner` |
| `PATH` | Directories searched for commands, separated by `:` | `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games:/usr/local/games:/snap/bin` |

`echo $HOME` prints one; `printenv` (or `env`) prints the whole environment; `printenv PATH` prints one without the `$`. Setting, exporting and using variables in scripts is C06-L02's subject; until then, read them but do not change PATH by hand.

### 4.10 Copy-paste safety

Tutorials, chat messages and runbooks invite you to paste commands. Treat every paste as code you are about to run as yourself, often with `sudo`:

- **Read before you paste, and read again before you press Enter.** If you cannot explain each part (section 4.4), do not run it.
- **What you see is not always what you copy.** A web page can hide text or replace what lands in your clipboard ("pastejacking"); a document can turn `--` into a dash `–` and straight quotes into curly quotes `“ ”`, which the shell does not understand. Paste into a text editor first if the source is not trusted.
- **Multi-line pastes.** Since Bash 5.1, *bracketed paste* is on by default (it is on both course servers): a pasted block is inserted but not run until you press Enter, so you can still read it. Older systems and some terminals run each pasted line immediately.
- **Beware `curl ... | bash`.** It downloads a script and runs it without letting you read it. Download it, read it, then run it.
- **Never paste secrets into a shell command line**: they end up in history files, in process listings other users can see, and in screenshots.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Terminal emulator | Program that displays text and passes keystrokes to a shell | The shell itself |
| Virtual console | The machine's own text screen (`/dev/tty1`...) | An SSH session (`/dev/pts/N`) |
| Shell | Program that interprets command lines and starts other programs (Bash) | The terminal window it runs in |
| Login shell | The shell recorded for a user in `/etc/passwd`, started at login | The shell currently running (`echo $0`) |
| Option | A word starting with `-` or `--` that changes how a command behaves | An argument (what the command works on) |
| Builtin | A command implemented inside the shell (`cd`, `echo`, `help`) | An external program found through PATH |
| PATH | Ordered list of directories searched for commands | A file path |
| Manual section | Numbered part of the manual (1 commands, 5 file formats, 8 admin commands) | A heading inside one manual page |
| Pager | Program that shows long text one screen at a time (`less`) | An editor (a pager cannot change the file) |
| Signal | A short notification the kernel delivers to a process (SIGINT from Ctrl+C) | An error message |
| Environment variable | Named value passed to every program the shell starts | A shell variable that is not exported |

## 5. Architecture and working principles

What happens between pressing Enter and seeing the next prompt (this lesson has no separate diagram; the steps below are the whole picture):

```text
 you type:  ls -lh /var/log      [Enter]
   │
 1 terminal sends the characters to the shell (through the pseudo-terminal /dev/pts/N)
 2 Bash's line editor (readline) collects the line; Tab, Ctrl+R and arrows act here
 3 the line is saved to history
 4 the line is split into words and expanded (~, $VAR, *.log ... : C02-L05, C06)
 5 the first word is looked up: alias → keyword → function → builtin → PATH search
 6 builtin?  Bash runs it itself (cd, echo, help)
   external? Bash starts a child process for /usr/bin/ls with the other words as arguments
 7 Bash waits; the child writes to the terminal and exits with a status (0 = success)
 8 the status is stored in $? and Bash prints the prompt again
```

Three consequences you will use constantly:

- **The program never sees your quotes, `~` or `*`.** The shell expands them first (step 4). `ls *.log` gives `ls` a list of file names, not a star. When a command behaves strangely, ask what the shell turned the line into (`echo` it first).
- **Each external command is a separate process** (step 6), started with a copy of your environment. That is why `cd` must be a builtin and why a program cannot change your shell's variables.
- **Every command reports success or failure** through its exit status (step 7). `echo $?` immediately after a command shows it; scripts (C02-L24) and `&&`/`||` depend on it.

Signals fit into the same picture. When you press Ctrl+C, the terminal driver in the kernel sends SIGINT to the **foreground** process (the child in step 7), not to Bash; Bash survives and prints a new prompt. Ctrl+Z sends SIGTSTP the same way.

## 6. Real-world engineering examples

**The wrong server.** An engineer has four SSH sessions open: staging and production for two services. They run a cleanup command in what they believe is staging. The prompt said `deploy@prod-db-2`. Teams prevent this with prompts that show the environment in colour (for example a red `PROD` tag set in `PS1`) and with the habit of reading the prompt before every destructive command. Your prompt already shows user and host; make reading it automatic.

**"Command not found" after an upgrade.** After a server image update, a scheduled job fails with `backup-tool: command not found`. Interactive logins work. `type backup-tool` in a login shell shows `/usr/local/bin/backup-tool`; the scheduler runs jobs with a minimal PATH that does not include `/usr/local/bin`. The fix is to use the full path in the job (C06-L17). The diagnosis took two minutes because the engineer knew how command lookup works.

**Help at 30,000 feet.** A support engineer on a flight with no internet needs to change an SSH setting on a customer's appliance. `man 5 sshd_config`, `/PermitRootLogin` and `n` give the exact meaning of the option for the version installed, more reliably than a remembered blog post written for another release.

## 7. Technical demonstration

All commands run on **ubu1** as `learner` over SSH unless marked Rocky. Outputs are from Ubuntu 24.04; dates, terminal numbers and counts on your system will differ. None of these commands changes the system.

### 7.1 Where am I, and which shell?

```bash
tty
who
echo $SHELL
echo $0
ps -p $$
cat /etc/shells
```

```text
/dev/pts/0
learner  tty1         2026-11-12 09:02
learner  pts/0        2026-11-12 09:15 (192.168.56.1)
/bin/bash
-bash
    PID TTY          TIME CMD
   1342 pts/0    00:00:00 bash
# /etc/shells: valid login shells
/bin/sh
/usr/bin/sh
/bin/bash
/usr/bin/bash
/bin/rbash
/usr/bin/rbash
/usr/bin/dash
/usr/bin/tmux
/usr/bin/screen
```

- `tty` shows a pseudo-terminal (`pts/0`): this shell came in over SSH. On the VM's own screen it would print `/dev/tty1`.
- `who` shows two logins by `learner`: one on the console (`tty1`) and one over SSH from your host (`192.168.56.1`).
- `echo $0` prints `-bash`: the leading dash marks a **login shell**, one started by logging in rather than by typing `bash`.
- `/etc/shells` lists each shell under both `/bin` and `/usr/bin`, because on modern systems `/bin` is a link to `/usr/bin` (C02-L04). The exact list depends on installed packages; Rocky's has only the four `sh` and `bash` entries.

### 7.2 What kind of command is it?

```bash
type cd
type ls
type -a echo
type -t history
which passwd
command -v cd
which cd; echo "exit status: $?"
```

```text
cd is a shell builtin
ls is aliased to `ls --color=auto'
echo is a shell builtin
echo is /usr/bin/echo
echo is /bin/echo
builtin
/usr/bin/passwd
cd
exit status: 1
```

`type ls` reveals Ubuntu's alias. `type -a echo` finds the builtin first and then the same file twice, through `/usr/bin` and `/bin`, because both are on PATH. `which cd` prints nothing and fails (exit status 1), because `which` only searches PATH and `cd` is not a file; `command -v cd` knows about builtins and prints `cd`.

### 7.3 Getting help

```bash
ls --help | head -n 5
whatis passwd
apropos expiry
help cd | head -n 2
```

```text
Usage: ls [OPTION]... [FILE]...
List information about the FILEs (the current directory by default).
Sort entries alphabetically if none of -cftuvSUX nor --sort is specified.

Mandatory arguments to long options are mandatory for short options too.
passwd (1)           - change user password
passwd (5)           - the password file
chage (1)            - change user password expiry information
cd: cd [-L|[-P [-e]] [-@]] [dir]
    Change the shell working directory.
```

`|` (a pipe, C02-L05) sends one command's output into the next; `head -n 5` keeps the first five lines. `whatis` shows that `passwd` has pages in sections 1 and 5 (on Ubuntu you will usually also see a `passwd (1ssl)` line from OpenSSL's documentation). Now open a real page and practise the pager keys:

```bash
man 5 passwd
```

Inside: press `/` and type `shell`, Enter, then `n` for the next match; `g` back to the top; `q` to quit. Then try `man man` and read the section list near the top: it is the table in section 4.6.

**tldr**, after a one-time download of the pages (ubu1 only; needs internet through NAT):

```bash
tldr --update
tldr tar
```

The output is a short title, a one-line description and six to eight examples, each a sentence followed by an indented command, for example *"[c]reate an archive and write it to a [f]ile"* followed by `tar cf path/to/target.tar path/to/file1 path/to/file2 ...`. If `tldr` says no page was found, run `tldr --update` again.

**Common errors.** `No manual entry for cd`: a builtin; use `help cd`. `nothing appropriate` from `apropos`: the index is empty or the word is not in any description; try a synonym, or `sudo mandb` on a new server. `man: command not found`: a minimal container image; install `man-db`.

### 7.4 History and completion

```bash
history | tail -n 3
!!
echo "first argument" second-argument
echo !$
```

```text
   57  help cd | head -n 2
   58  man 5 passwd
   59  history | tail -n 3
history | tail -n 3
   57  help cd | head -n 2
   58  man 5 passwd
   59  history | tail -n 3
first argument second-argument
echo second-argument
second-argument
```

Bash prints the expanded command before running it when you use `!!` or `!$`, so you can see what actually ran. The second listing is the same as the first because Ubuntu's `HISTCONTROL=ignoreboth` does not store a command that repeats the previous one. Now press **Ctrl+R** and type `passwd`: the prompt changes to ``(reverse-i-search)`passwd': man 5 passwd``. Press Ctrl+R again to go further back, Esc to edit the found line, or Ctrl+G to give up.

For completion, type `sys` and press Tab twice: Bash lists every command starting with `sys` (`systemctl`, `systemd-analyze`, ...). Type `systemctl st` and press Tab twice: with bash-completion you see `start`, `status`, `stop`.

### 7.5 Stopping, suspending and resuming

```bash
sleep 300
```

Press **Ctrl+Z**:

```text
^Z
[1]+  Stopped                 sleep 300
```

```bash
jobs
fg
```

```text
[1]+  Stopped                 sleep 300
sleep 300
```

`fg` brings it back to the foreground (the terminal is busy again). Press **Ctrl+C** to end it. Now type `cat` with no argument and press Enter: it waits for input. Type a line and Enter (it is echoed back), then **Ctrl+D** to end the input. Finally type `echo "unfinished` and press Enter: the prompt becomes `>` because the quote is open; press Ctrl+C to abandon the line.

### 7.6 A garbled terminal and `reset`

This deliberately breaks your terminal's character set, then repairs it:

```bash
printf '\033(0'
echo "hello learner"
```

Your next lines, including the prompt, now show lower-case letters as line-drawing symbols, so `hello learner` appears as `␤␊┌┌⎺ ┌␊▒⎼┼␊⎼`. The bytes `ESC ( 0` told the terminal to switch to its line-drawing character set; the shell and the server are fine. Type, carefully and even if it looks wrong:

```bash
reset
```

The screen clears and the prompt is normal again. `cat -v` would have shown the cause safely: `^[(0` is how `cat -v` prints those three bytes.

### 7.7 Environment variables

```bash
echo "$USER on $(hostname) in $PWD, home $HOME"
printenv PATH
```

```text
learner on ubu1 in /home/learner, home /home/learner
/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games:/usr/local/games:/snap/bin
```

`$(hostname)` is **command substitution**: the shell runs `hostname` and puts its output into the line (C06 covers it). On rocky1, PATH also includes `~/.local/bin` and `~/bin` at the front, and has no `/snap/bin` or games directories.

## 8. Hands-on lab

The full lab is in [`../labs/LAB03_Shell_Orientation_Challenge/README.md`](../labs/LAB03_Shell_Orientation_Challenge/README.md). Summary:

- **Objective:** answer 15 questions about ubu1 using only the shell and its help system, and recover from a deliberately garbled terminal on the way.
- **Environment and cost:** ubu1 (C02-L02), over SSH; free; about 45 minutes. No sudo needed.
- **You will:** run `setup.sh`, which creates `~/c02-lab03/answers.txt` and a file that scrambles your terminal; find each answer with `type`, `man`, `--help`, `apropos`, `help` and your own shell; recover the terminal with `reset`; run the checker.
- **Validation:** `bash check.sh` prints `PASS` or `MISS` for each question and accepts the lab at 13 of 15 or better.

**Browser practice:** this lesson's page has a Linux terminal in the browser where you can practise prompts, history, help and the keyboard shortcuts with no setup. Its system is not Ubuntu, so some outputs differ; the real lab runs on ubu1.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `ls: cannot access '-l': No such file or directory` | A space was missing or extra: `ls - l`, or the option came after `--` | Retype; options are attached to their dash |
| `command not found` for a command you just installed | It lives in a directory not on your PATH, or the shell cached an old location | `type name`; `ls -l /usr/sbin/name`; `hash -r` clears Bash's cache of command locations |
| `man` opens the wrong page (the C function instead of the command) | Several sections have that name | Name the section: `man 1 printf` vs `man 3 printf`; `whatis printf` lists them |
| The prompt shows `>` and nothing works | An unclosed quote or a line ending in `\` | Close the quote or press Ctrl+C |
| The terminal shows symbols instead of letters | Control sequences from a binary file or a deliberate `ESC ( 0` | `reset` (type it even if you cannot read it) |
| Typing shows nothing at all | Ctrl+S froze output, or echo was turned off | Ctrl+Q; then `reset` |
| Ctrl+D logged you out of the server | It sends end-of-input to the shell at an empty prompt | Log in again; use Ctrl+C to clear a line |
| A "finished" program is still holding a file or port | It was suspended with Ctrl+Z, not ended | `jobs`, then `fg` and Ctrl+C, or `kill %1` |
| A pasted command fails with odd quote or dash characters | Curly quotes or en-dashes from a word processor or web page | Retype the quotes and dashes; paste via a plain-text editor |
| `sudo !!` ran something unexpected | The previous command was not the one you thought | Check with `history 3` first, or press the Up arrow and edit |

**Debugging procedure for "this command does not do what I expect":** (1) read the prompt: right user, right host, right directory? (2) `type` the command: alias, builtin or which file? (3) `--help` or `man`: what do the options really mean in *this* version? (4) `echo` the line to see what the shell expands it into; (5) `echo $?` after running it to see the exit status.

**Security mistakes.** Pasting commands you have not read; putting passwords on command lines (they land in history and process lists); working in a root shell (`#`) for routine tasks; running `curl | bash` from an untrusted site.

## 10. Best practices

- **Read the prompt before every command that changes something.** User, host and directory, every time.
- **Look things up on the server first** (`--help`, `man`, `help`): the installed documentation matches the installed version.
- **Prefer long options in anything you save** (scripts, runbooks, tickets): `--recursive` is self-explanatory; `-r` needs a lookup. Short options are fine interactively.
- **Use completion as a check**: if a path or option will not complete, it is probably wrong.
- **Search history instead of retyping** (Ctrl+R): fewer typos, and you rerun exactly what worked.
- **End programs deliberately**: Ctrl+C or the program's own quit key; do not leave suspended jobs behind.
- **Keep secrets out of the shell**: no passwords in commands; a leading space keeps a line out of history on Ubuntu, but the better habit is not to type secrets at all.
- **Paste only what you have read**, and never paste into a root shell.

## 11. Knowledge check

1. **(Multiple choice)** Which of these is the shell?
   a) Windows Terminal b) `/dev/pts/0` c) Bash d) `ls`
2. **(Multiple choice)** Which manual section documents the format of `/etc/ssh/sshd_config`?
   a) 1 b) 5 c) 7 d) 8
3. **(Output interpretation)** What does each part of `[learner@rocky1 log]$` tell you? Which directory might you be in?
4. **(Practical)** Break this command line into command, options and arguments, and say what it will do: `tail -n 20 --follow /var/log/syslog`
5. **(Conceptual)** Why must `cd` be a shell builtin rather than a program in `/usr/bin`?
6. **(Practical)** `which cd` prints nothing, but `cd /tmp` works. Explain, and name a command that does report something useful about `cd`.
7. **(Scenario)** You ran `cat` on a file called `core.dump`; now every letter you type appears as a symbol. What happened and what do you type?
8. **(Scenario)** A colleague says "I pressed Ctrl+Z to stop the backup script, and now the disk is still filling up". Explain what Ctrl+Z did and how to really stop the script.
9. **(Practical)** You remember running a long `find` command yesterday but not its options. How do you get it back without retyping it?
10. **(Conceptual)** Give two reasons not to paste a command from a web page directly into a server's root shell.

Answers with explanations: [`../exercises/L03_answers.md`](../exercises/L03_answers.md)

## 12. Practical assignment

**A one-page shell cheat sheet for the Brewbase on-call rota.** New on-call engineers keep asking the same questions. Write `~/oncall-shell-cheatsheet.md` on ubu1, using only information you found *on the server* (man pages, `--help`, `help`, `tldr`), with these sections:

1. **Where am I?** Four commands that tell you user, host, terminal and current directory, each with a one-line explanation and its output on ubu1.
2. **What is this command?** How to tell an alias, builtin and program apart, with the output of `type` for `ls`, `cd`, `echo` and `systemctl` on ubu1.
3. **Finding help.** For `journalctl` (which you will meet in C02-L12): the manual section it is in; the option that shows only the last N lines (from `--help` or `man`); and the man page section/name that documents its configuration file (hint: `apropos journald`).
4. **Recovering the terminal.** A table of at least six "what you see / what to press" rows.
5. **Five history tricks** with an example of each.

**Acceptance criteria:**
- Every command in the sheet runs without error on ubu1, and every output shown is copied from ubu1.
- The `journalctl` answers are correct for Ubuntu 24.04 (they can be checked with `man journalctl` and `man -k journald`).
- The recovery table includes Ctrl+C, Ctrl+D, Ctrl+Z with `fg`, Ctrl+Q, `reset` and the SSH escape `~.`.
- The sheet contains no passwords and no commands you cannot explain.

Hints (open only after a real attempt): [`../exercises/L03_hints.md`](../exercises/L03_hints.md) · Reference solution (open last): [`../exercises/L03_solution.md`](../exercises/L03_solution.md)

## 13. Lesson summary

- The **terminal** displays; the **shell** (Bash on both course servers) interprets; **commands** do the work. Consoles are `/dev/ttyN`, SSH sessions `/dev/pts/N`.
- `echo $SHELL` shows your login shell; `/etc/shells` lists allowed shells; Ubuntu's `/bin/sh` is dash, Rocky's is Bash.
- The prompt shows user, host and directory; `$` is an ordinary user, `#` is root.
- A command line is **command, options, arguments**; short options combine (`-lh`), long options read clearly (`--human-readable`), `--` ends options.
- Bash resolves a name as alias, keyword, function, **builtin**, then a file found through **PATH**; `type`, `command -v` and `which` show which.
- Help, in order: `--help`, `man` (sections 1, 5 and 8 most of all), `apropos`/`whatis`, `help` for builtins, `tldr` for examples.
- Work fast with Tab, Ctrl+R and the editing keys; recover with Ctrl+C, Ctrl+D, Ctrl+Z/`fg`, Ctrl+Q, `reset` and `~.`.
- Read variables with `$NAME` (`HOME`, `USER`, `SHELL`, `PWD`, `PATH`), and never paste a command you have not read.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Linux Command Line](https://linuxcommand.org/) (William Shotts, LinuxCommand.org): the free book's first chapters cover the shell, help and keyboard tricks in more depth.
- [explainshell](https://explainshell.com/) (Idan Kamara, open source): paste a command line and see each part matched to its man page; a good way to check your own predictions.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and contributors): a dense list of shell habits worth adopting gradually.
- [OverTheWire: Bandit](https://overthewire.org/wargames/bandit/) (OverTheWire): free browser-and-SSH challenges whose early levels practise exactly these skills.
