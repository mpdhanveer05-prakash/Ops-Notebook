# C02-LAB03 Shell orientation challenge

> Lesson: [C02-L03 The terminal and the shell](../../lessons/L03_The_Terminal_And_The_Shell.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

Answer 15 questions about ubu1 using only the shell and the help installed on it: `type`, `command -v`, `man`, `whatis`, `apropos`, `--help`, `help` and your own keyboard. On the way, a file deliberately garbles your terminal and you recover it without closing the window. A checker accepts the lab at 13 or more correct answers.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, C02-L02), reached over SSH from your host. Free. No `sudo` needed; everything the lab creates is in `~/c02-lab03`. No web searches: the point is to find everything on the server.

## Prerequisites

- C02-L03 sections 4.1-4.9 read.
- The course labs copied to `~/c02-labs` on ubu1 (C02-LAB02 step D1).
- The baseline packages from C02-LAB02 (`tldr` is optional here).

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Bash | 5.2 (Ubuntu 24.04) | `type`, `help`, `history` are builtins |
| man-db | 2.12 | `man`, `whatis`, `apropos` |
| coreutils | 9.4 | `ls --help` |
| `cat -v`, `less`, `reset` | Preinstalled | For the garbled file |

## What you will build (sketch)

```text
~/c02-lab03/
├── answers.txt          ← 15 questions as key=? lines; you replace each ?
└── do-not-cat-me.txt    ← contains a hidden word and a terminal-scrambling escape sequence
```

## Steps

### Step 1: set up

```bash
# ubu1
cd ~/c02-labs/LAB03_Shell_Orientation_Challenge
bash setup.sh
```

```text
Lab ready in /home/learner/c02-lab03. Answer the questions in /home/learner/c02-lab03/answers.txt, then run: bash check.sh
```

Open the questions in the pager to read them: `less ~/c02-lab03/answers.txt` (`q` quits). Each question is a comment line starting with `#`, followed by its `key=?` line.

### Step 2: answer the questions

Keep a second SSH session open (a second terminal tab with `ssh learner@192.168.56.11`): one for exploring, one for editing. Edit the answers with `nano ~/c02-lab03/answers.txt` (Ctrl+O, Enter saves; Ctrl+X exits). Replace each `?` with your answer, with no spaces around `=`. Some guidance, without giving answers away:

| Questions | Where to look |
|---|---|
| 1-2 (shells) | `echo $SHELL`; `cat /etc/shells`; count only the lines that start with `/` |
| 3-5 (kinds of command) | `type`, `type -a`, `command -v` (lesson section 4.5) |
| 6-7 (manual sections) | `whatis passwd`; `man man` lists the sections near its top |
| 8-9 (`ls` options) | `ls --help \| less` and search with `/size` and `/time`; capital letters matter |
| 10 (a command you do not know yet) | `apropos` with a word from the question |
| 11 (help for builtins) | try `man cd` and read what it says |
| 12-14 (keys) | lesson sections 4.7 and 4.8. Write them like `Ctrl+X` |
| 15 (hidden word) | Step 3 |

### Step 3: the garbled file

First see what happens when you display it naively:

```bash
cd ~/c02-lab03
cat do-not-cat-me.txt
```

The first line prints normally; after that, lower-case letters turn into line-drawing symbols, including your prompt and what you type. The terminal received the bytes `ESC ( 0`, which switch it to its line-drawing character set. The server is fine; only the display changed.

Type `reset` and press Enter, even though the letters look wrong. The screen clears and returns to normal (it can take a second).

Now look at the file safely, so that control characters are shown instead of obeyed:

```bash
cat -v do-not-cat-me.txt
```

```text
Brewbase barista notes
^[(0the hidden word is: crema
nothing after this line looks normal until you type: reset
```

`^[` is how `cat -v` writes the Escape byte. Your hidden word is chosen at random by `setup.sh` and may differ from `crema`. (`less do-not-cat-me.txt` is also safe: it shows `ESC` in reverse video.)

### Step 4: check your answers

```bash
cd ~/c02-labs/LAB03_Shell_Orientation_Challenge
bash check.sh
```

Example with two answers wrong:

```text
PASS 1 login_shell is /bin/bash
PASS 2 shells_count is 9
PASS 3 cd is a shell builtin
MISS 4 echo_type: 'builtin' (hint: type -a echo)
PASS 5 passwd_path is /usr/bin/passwd
PASS 6 /etc/passwd's format is in section 5
PASS 7 administration commands are section 8
MISS 8 ls_size_option: '-s' (hint: ls --help | less, search with /size)
PASS 9 ls -t sorts by time
PASS 10 chage changes password expiry
PASS 11 help documents builtins
PASS 12 Ctrl+R searches history
PASS 13 Ctrl+Z suspends
PASS 14 Ctrl+D sends end of input
PASS 15 hidden_word is crema
PASS score 13/15 (13 needed)
```

Answers about the system (your login shell, how many shells are listed, where `passwd` lives, the hidden word) are computed from ubu1 itself when the checker runs, so the expected values may differ from this example. Key names are accepted in several spellings (`Ctrl+R`, `ctrl-r`, `^R`). Fix the `MISS` lines and run it again until you have all 15; the lab passes at 13.

## Validation

Your lab is complete when:

- [ ] `bash check.sh` ends with `PASS score N/15 (13 needed)` with N of at least 13 (aim for 15).
- [ ] You recovered the garbled terminal with `reset` without closing the window or the SSH session.
- [ ] For each answer, you can name the command that gave it to you.

`check.sh` exits 0 at 13 or more and 1 below that.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL ... answers.txt not found: run setup.sh first` | `setup.sh` not run, or run as another user | Run `bash setup.sh` as `learner` |
| `MISS 1 login_shell` with `/bin/bash` written | The account's shell is recorded differently | Compare with `getent passwd learner` (the last field) |
| `MISS 2 shells_count` | Comment lines counted | Count only lines starting with `/`: `grep -c '^/' /etc/shells` |
| `MISS 8` with `-s` | Lower-case `-s` prints allocated sizes; it does not sort | Read `ls --help` again: options are case-sensitive |
| `reset` seemed to do nothing | It was mistyped while the letters looked wrong | Type it again slowly and press Enter; or close the tab and SSH in again (the hidden word is still in the file) |
| `apropos` prints `nothing appropriate` | The manual index has not been built yet on a brand-new server | `sudo mandb`, then try again |
| Answers look right but are not recognised | Spaces around `=`, or the answer on another line | One `key=value` per line, as in the template |

## Cleanup

```bash
cd ~/c02-labs/LAB03_Shell_Orientation_Challenge
bash cleanup.sh
bash check.sh --cleaned
```

```text
removed /home/learner/c02-lab03
PASS /home/learner/c02-lab03 removed
```

`cleanup.sh` deletes the folder only if it finds the marker file `setup.sh` created.

## Stretch goals

- Run the same 15 questions on rocky1 (`bash setup.sh` there). Which answers change, and why? (Look at `/etc/shells`, `man cd` and `type ls`.)
- Find the manual page that describes the filesystem layout (`apropos hierarchy`) and read it: it is the subject of C02-L04.
- Make the line-drawing effect visible in a controlled way: `printf '\033(0lqqk\nx  x\nmqqj\n\033(B'` draws a small box and switches back with `ESC ( B`.
- Use `tldr` for `find`, `tar` and `ssh`, then compare each with the man page's SYNOPSIS. What does `tldr` leave out?
