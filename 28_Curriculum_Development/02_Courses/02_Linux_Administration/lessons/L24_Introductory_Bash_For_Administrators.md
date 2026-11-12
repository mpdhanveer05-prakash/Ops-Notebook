---
id: C02-L24
course: C02
module: C02-M8
title: Introductory Bash for administrators
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L06, C02-L05]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2 (Ubuntu 24.04) / 5.1 (Rocky 9)", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive; ShellCheck from EPEL on Rocky)", "useradd, groupadd, chage, getent, id (shadow-utils / passwd and glibc)", "A text editor in the terminal (nano or vim)"]
diagrams: []
labs: [C02-LAB24]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Introductory Bash for administrators

## 1. Lesson introduction

On Monday, five new people join the Brewbase operations team. Each needs an account on ubu1 and rocky1, the right group, their full name recorded, and a password-age policy. By hand that is about thirty commands per server, typed from a spreadsheet, and the third time you do it you type `opps` instead of `ops`, or forget `chage` for one person, and nobody notices for months. Next month two more people join, and someone else does it slightly differently.

A **script** turns that procedure into a file that runs the same way every time. You write the steps once, test them, and from then on onboarding is one command: `sudo ./onboard.sh new-starters.csv`. The script can check its own input, refuse bad lines, skip people who already exist, and print a summary. It also *documents* the procedure: anyone can read exactly what happens.

**The problem this lesson solves:** you will write your first useful administration scripts in Bash, the shell you have been typing into since C02-L03. You will learn the small set of features that cover most administration scripts: a shebang, variables and quoting, arguments, `if` with tests, exit codes, loops over the lines of a file, simple `&&` and `||` guards, and ShellCheck as a safety net. Depth (quoting rules, error handling, functions, scheduling and testing) is the subject of C06; this lesson gets you to a safe, working script.

## 2. Prerequisites

- You are comfortable at the Bash prompt: commands, options, arguments, pipes and redirection, `echo`, `cat`, `grep` (C02-L03, C02-L05).
- You can create users and groups with `useradd`, `groupadd`, `usermod`, set password ageing with `chage`, and read `/etc/passwd` and `getent` output (C02-L06).
- You can use `sudo` and know why account management needs root (C02-L06).
- You can edit a file in the terminal with `nano` or `vim` (C02-L03).
- ubu1 running; the lab also works on rocky1.

**Self-check:**
1. What does `cmd > file 2>&1` do?
2. Which command adds an existing user `ravi` to the supplementary group `ops` without removing his other groups?
3. Where are a user's full name and home directory stored, and which command shows that line?

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** a Bash script with a shebang, comments, variables and arguments, and make it executable.
2. **Use** `if`, tests (`[[ ]]`, `-f`, `-d`, `-z`) and exit codes so that a script checks its own work and reports success or failure correctly.
3. **Loop** over the lines of an input file (a CSV) to perform a repeated administrative action safely.
4. **Run** ShellCheck on a script and **fix** the warnings it reports.

## 4. Conceptual explanation

### 4.1 Why script?

| Doing it by hand | Doing it with a script |
|---|---|
| Each run depends on memory and attention | Each run executes the same steps |
| Mistakes differ every time and are hard to spot | A mistake is in one place, visible, and fixed once |
| The procedure lives in someone's head or a wiki page that drifts | The script *is* the procedure, and it can be reviewed and versioned (C09) |
| Ten servers = ten times the work | Ten servers = the same command ten times (or one Ansible run, C14) |

Scripts are worth writing when a task is **repeated**, **error-prone**, or **needs to be identical** across servers. They are not worth it for a one-off you will never do again. A good administration script is short, readable, checks its inputs, says what it did, and is **safe to run twice** (running it again does not break or duplicate anything; this property is called **idempotence**).

### 4.2 Anatomy of a script

```bash
#!/usr/bin/env bash
# greet.sh - greet someone by name (C02-L24 first script)
name=$1
echo "Hello, $name. Today is $(date +%A)."
```

- **Shebang** (`#!` on the first line): tells the kernel which interpreter runs the file when you execute it directly. `#!/usr/bin/env bash` finds `bash` through the `PATH`, which works on every Linux distribution and on macOS; `#!/bin/bash` also works on both lab VMs. Without a shebang, the file would be run by whatever shell started it, which may not be Bash.
- **Comments** start with `#`. The first lines should say what the script does and how to use it.
- **Commands** are exactly what you would type at the prompt, one per line.

There are two ways to run it:

| Command | What happens | Needs |
|---|---|---|
| `bash greet.sh Asha` | You start Bash and give it the file to read | Read permission only |
| `./greet.sh Asha` | The kernel reads the shebang and starts Bash for you | Execute permission: `chmod +x greet.sh` |
| `greet.sh Asha` | Only works if the script's directory is in `PATH` (for example `~/bin` or `/usr/local/bin`) | Execute permission and a `PATH` entry |

`./` means "in the current directory". The shell does not search the current directory for commands (a safety feature), so `greet.sh` alone gives "command not found".

### 4.3 Variables and quoting basics

A **variable** holds a string: `name=asha` (no spaces around `=`). You read it with `$name` or `${name}`. A few rules prevent most beginner bugs:

- **No spaces around `=`.** `name = asha` runs a command called `name` with two arguments.
- **Double-quote variables when you use them: `"$name"`.** Without quotes, the shell splits the value at spaces and expands `*` and `?` as filename patterns. A file called `monthly report.txt` in an unquoted `$f` becomes two arguments, `monthly` and `report.txt`, and `rm $f` would try to delete two files that do not exist (or, worse, that do).
- **Single quotes keep everything literal:** `'$name'` prints `$name`. Double quotes allow `$variables` and `$(commands)` inside.
- **Command substitution** `$(command)` inserts a command's output: `today=$(date +%F)`.
- **Default values:** `${2:-80}` means "the second argument, or 80 if it is empty or missing".

By convention, script-internal variables are lowercase (`limit`, `csv`) and environment variables are uppercase (`HOME`, `PATH`). The full quoting rules and parameter expansion are C06-L02; "always double-quote your variables" is enough for now.

### 4.4 Arguments

When a script runs, its arguments are in **positional parameters**: `$1` is the first, `$2` the second, and so on. `$#` is the number of arguments, `$0` is the name the script was called by, and `"$@"` is all arguments, each kept separate. In `./greet.sh Asha Rao`, `$1` is `Asha` and `$2` is `Rao`; to pass a name with a space as one argument, quote it: `./greet.sh "Asha Rao"`.

Check arguments at the top of every script, and print a **usage** line when they are wrong:

```bash
if [[ $# -lt 1 ]]; then
  echo "usage: $0 MOUNTPOINT [LIMIT_PERCENT]" >&2
  exit 2
fi
```

`>&2` sends the message to **standard error**, where error messages belong, so it is not mixed into output someone may be processing.

### 4.5 Exit codes, `$?` and `if`

Every command ends with an **exit status**: a number from 0 to 255. **0 means success**; anything else means failure, and the number can say which failure. The shell keeps the last status in `$?`.

| Command | Exit status |
|---|---|
| `grep -q ravi users.csv` (found) | 0 |
| `grep -q zoe users.csv` (not found) | 1 |
| `grep -q x nofile` (error: no such file) | 2 |
| `id ravi` (user exists / does not) | 0 / 1 |
| `useradd ravi` when `ravi` exists | 9 (useradd's "username already in use") |

`if` runs a command and branches on its exit status, not on "true/false" values:

```bash
if id "$user" >/dev/null 2>&1; then
  echo "skip: $user already exists"
else
  useradd "$user"
fi
```

`>/dev/null 2>&1` discards both output streams: you only want the status. Your own scripts should set a meaningful status with `exit N`: 0 for success, 1 or 2 for the failures you define, documented in the header. Then other scripts, monitoring checks (C25) and CI pipelines (C11) can act on the result. A script that prints "ERROR" but exits 0 is lying to every program that calls it.

### 4.6 Tests: `[[ ]]`

`[[ ... ]]` is a Bash command that evaluates a condition and exits 0 (true) or 1 (false). Its most useful tests for administration:

| Test | True when |
|---|---|
| `[[ -f $path ]]` | `path` exists and is a regular file |
| `[[ -d $path ]]` | `path` exists and is a directory |
| `[[ -e $path ]]` | `path` exists (any type) |
| `[[ -r $path ]]`, `-w`, `-x` | Readable, writable, executable by you |
| `[[ -z $s ]]` / `[[ -n $s ]]` | String is empty / not empty |
| `[[ $a == $b ]]` / `!=` | Strings equal / different (`==` also accepts patterns: `[[ $f == *.csv ]]`) |
| `[[ $s =~ ^[a-z]+$ ]]` | String matches a regular expression (regex depth is C06) |
| `[[ $n -lt 10 ]]`, `-le`, `-eq`, `-ne`, `-ge`, `-gt` | Integer comparisons |
| `[[ ! ... ]]`, `&&`, `\|\|` inside | Not, and, or |

Spaces matter: `[[ -f $f ]]`, not `[[-f $f]]`. Inside `[[ ]]` an unquoted variable is not split, which is why it is safer than the older `[ ]` (also called `test`), which you will meet in older scripts: `[ -f "$f" ]` needs the quotes. Use `[[ ]]` in Bash scripts.

### 4.7 Loops: `for` and `while read`

A **`for` loop** repeats commands for each item in a list:

```bash
for server in ubu1 rocky1; do
  ssh "$server" uptime
done
```

To loop over **files**, use a glob, never the output of `ls`: `for f in /var/log/brewbase/*.log; do ...; done` handles names with spaces correctly.

To process an input file **line by line**, use **`while read`**:

```bash
while IFS=, read -r user group full_name; do
  echo "user=$user group=$group name=$full_name"
done < users.csv
```

- `< users.csv` feeds the file to the loop's standard input.
- `read` reads one line and splits it into the variables you name. **`IFS=,`** (internal field separator) makes it split at commas, for this command only. The **last** variable receives the rest of the line, so a fourth comma-separated field would end up inside `full_name` unless you add a fourth variable to catch it.
- **`-r`** stops `read` from treating backslashes as escape characters. Always use it.
- A file whose last line has no newline at the end would lose that line; `|| [[ -n $user ]]` after `read` keeps it. Files saved on Windows end lines with `\r\n`; the `\r` sticks to the last field (`${full_name%$'\r'}` removes it).

This is the minimum for simple CSV files you control: no commas or quotes inside fields. Real CSV with quoted fields needs a proper parser (Python's `csv` module, C05), and the safe-reading details are C06-L04.

### 4.8 `&&` and `||` as guards

`a && b` runs `b` only if `a` succeeded; `a || b` runs `b` only if `a` failed. They make short guards readable:

```bash
mkdir -p "$backup_dir" && cp -p /etc/fstab "$backup_dir/"
[[ -f $csv ]] || { echo "error: $csv not found" >&2; exit 1; }
cd "$dir" || exit 1
```

The braces `{ ...; }` group several commands after `||`. Avoid long chains like `a && b || c` as a replacement for `if`: if `b` fails, `c` runs too. When there are two branches, write an `if`.

`cd "$dir" || exit 1` deserves a habit of its own: if `cd` fails and the script continues, every following command runs in the wrong directory. A cleanup script that runs `rm -rf ./*` after a failed `cd` deletes the wrong files. (C06 adds `set -e` and traps, which stop a script on the first failure; they have subtleties that belong there.)

### 4.9 ShellCheck: a safety net

**ShellCheck** reads a script without running it and reports likely bugs: unquoted variables, `cd` without a failure check, loops over `ls`, wrong test syntax, unused variables and many more. Each finding has a code (`SC2086`) with an explanation page on its website. Install it with `sudo apt install shellcheck` (Ubuntu) or `sudo dnf install ShellCheck` after enabling EPEL (Rocky), and run `shellcheck script.sh`. No output and exit status 0 means no findings.

Treat its warnings as review comments from a careful colleague: fix them, or, rarely, disable one for one line with a comment explaining why (`# shellcheck disable=SC2086  # word splitting wanted here`). ShellCheck in depth, together with the `shfmt` formatter and running both in CI, is C06-L20.

### 4.10 Where C06 takes over

This lesson stops at scripts you run by hand. C06 adds: the full quoting and expansion rules (C06-L02), safe input reading (C06-L04), functions, `set -euo pipefail` and traps, argument parsing with `getopts`, logging, testing scripts, and **scheduling** them with cron (C06-L17) and systemd timers (C06-L18). The onboarding script you write in the lab is deliberately run by hand.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Script | A text file of commands run by an interpreter | A compiled program |
| Shebang | `#!` first line naming the interpreter | A comment |
| Positional parameters | `$1`, `$2`, ... the script's arguments; `$#` their count | Environment variables |
| Exit status | 0 = success, 1-255 = failure; last one in `$?` | Output text |
| `[[ ]]` | Bash test command (files, strings, numbers) | `[ ]`/`test` (older, needs more quoting) |
| `IFS` | Characters `read` uses to split a line into fields | A file format |
| Idempotent | Running it again changes nothing that is already right | "Runs without errors" |
| Guard | A short check that stops the script early (`... \|\| exit 1`) | An `if` with two branches |
| ShellCheck | Static analyser that finds bugs in shell scripts | A test that runs the script |

## 5. Architecture and working principles

### 5.1 What happens when you run `./onboard.sh users.csv`

```text
 you type:  ./onboard.sh users.csv
   1. the shell asks the kernel to execute ./onboard.sh  (needs the x permission)
   2. the kernel reads the first line "#!/usr/bin/env bash" and starts: /usr/bin/env bash ./onboard.sh users.csv
   3. a NEW bash process reads the file line by line; $0=./onboard.sh  $1=users.csv  $#=1
   4. for each command line, bash expands it in a fixed order:
        $variables and $(commands)  ->  word splitting (unquoted only)  ->  filename globbing (unquoted only)
   5. it runs the resulting command, waits, and stores its exit status in $?
   6. if / && / || / while use that status to decide what runs next
   7. "exit N" (or the end of the file) ends the process; N (or the last status) goes back to your shell's $?
```

Two consequences matter every day:

- **The script runs in a child process.** It cannot change your interactive shell: a `cd` or a variable set inside the script is gone when it ends. (`source script.sh` runs it in the current shell, which is how configuration files are loaded, not how tools are run.)
- **Quoting decides step 4.** Inside double quotes, a variable's value stays one word and is never globbed. That single rule is why ShellCheck's most common warning (SC2086) asks for quotes.

### 5.2 Working principles for administration scripts

- **Validate first, change later.** Check arguments, files and every input line before running anything that modifies the system.
- **Make it idempotent.** Test whether the thing already exists (`getent group`, `id`, `[[ -d ]]`) before creating it, so a second run is harmless and a half-finished run can simply be repeated.
- **Say what you did.** One line per change, a summary at the end, errors on standard error.
- **Fail visibly.** A non-zero exit status for every failure you can detect, documented in the header.
- **Least privilege:** the script needs root only for the account commands; it should refuse to run without it rather than fail halfway.
- **Lint before you trust it:** ShellCheck clean, tested on a test CSV and a test VM (snapshot first) before it touches real accounts.

## 6. Real-world engineering examples

**The onboarding spreadsheet.** A support team keeps new-starter details in a spreadsheet and creates Linux accounts by hand on six jump hosts. Audits keep finding differences: one host missing a user, another with the wrong group. An engineer exports the sheet as CSV and writes a 60-line script like the one in this lesson's lab; it runs on all six hosts in a minute, and the differences disappear. The script later becomes the first Ansible role the team writes (C14), because the logic, "ensure this group, ensure this user", was already idempotent.

**The cleanup that ran in the wrong directory.** A log-cleanup script starts with `cd /var/log/app` and then deletes old files with a relative pattern. On a new server the directory does not exist yet; `cd` fails, the script carries on in the home directory of the account running it, and deletes old files there. The fix is one guard, `cd /var/log/app || exit 1`, which ShellCheck flags (SC2164) on the first run. The team adds ShellCheck to its review checklist.

**The health check that always said OK.** A disk-check script prints "WARNING: disk full" but always exits 0. The monitoring system that runs it only looks at the exit status, so nobody is ever alerted, and a full disk takes a service down. Making the script exit 1 on warning fixes the alerting. Exit statuses are an interface; other programs depend on them.

## 7. Technical demonstration

The scripts below are written for **ubu1** (Ubuntu 24.04) and work unchanged on rocky1. Create a folder for them: `mkdir -p ~/scripts && cd ~/scripts`.

> **About the outputs:** the outputs below were produced by running these exact scripts with GNU Bash 5.2 and ShellCheck 0.11.0 (in Git Bash on the authors' workstation, not yet on the course VMs). On ubu1 the `df` percentage and the day name will differ, and ShellCheck 0.9.0 from the Ubuntu archive may word or order its messages slightly differently.

### 7.1 A first script, and quoting arguments

```bash
# ubu1: create greet.sh with nano, paste the four lines from section 4.2, save, then:
chmod +x greet.sh
./greet.sh Asha
./greet.sh "Asha Rao"
./greet.sh Asha Rao
```

```text
Hello, Asha. Today is Thursday.
Hello, Asha Rao. Today is Thursday.
Hello, Asha. Today is Thursday.
```

In the third call `Rao` became `$2`, which the script ignores. Quoting on the command line decides what counts as one argument.

### 7.2 Quoting variables: the file with a space

```bash
# ubu1
mkdir -p reports && touch "reports/monthly report.txt" reports/weekly.txt
f="reports/monthly report.txt"
ls -l $f
ls -l "$f"
```

```text
ls: cannot access 'reports/monthly': No such file or directory
ls: cannot access 'report.txt': No such file or directory
-rw-r--r-- 1 asha asha 0 Nov 12 11:20 'reports/monthly report.txt'
```

Unquoted, one file name became two arguments. With `rm` instead of `ls`, the unquoted version could delete the wrong files.

### 7.3 Exit statuses and tests

```bash
# ubu1, in ~/scripts with users.csv from the lab (or any file)
printf 'username,group,full name\nravi,ops,Ravi Kumar\nmeera,ops,Meera Iyer\njonas,dev,Jonas Berg\n' > users.csv
grep -q ravi users.csv; echo "found: $?"
grep -q zoe users.csv; echo "not found: $?"
grep -q x nofile 2>/dev/null; echo "error: $?"
[[ -f users.csv ]]; echo "-f: $?"
[[ -d users.csv ]]; echo "-d: $?"
empty=""; [[ -z $empty ]]; echo "-z: $?"
```

```text
found: 0
not found: 1
error: 2
-f: 0
-d: 1
-z: 0
```

`grep` distinguishes "not found" (1) from "could not search" (2), and a test is just a command whose status is 0 for true and 1 for false.

### 7.4 A script that checks its own work: check-disk.sh

```bash
#!/usr/bin/env bash
# check-disk.sh - warn when a filesystem is fuller than a limit
# Usage: ./check-disk.sh MOUNTPOINT [LIMIT_PERCENT]
if [[ $# -lt 1 ]]; then
  echo "usage: $0 MOUNTPOINT [LIMIT_PERCENT]" >&2
  exit 2
fi
mountpoint=$1
limit=${2:-80}
if [[ ! -d $mountpoint ]]; then
  echo "error: $mountpoint is not a directory" >&2
  exit 2
fi
used=$(df -P "$mountpoint" | awk 'NR == 2 { sub(/%/, "", $5); print $5 }')
if [[ $used -ge $limit ]]; then
  echo "WARNING: $mountpoint is ${used}% full (limit ${limit}%)"
  exit 1
fi
echo "OK: $mountpoint is ${used}% full (limit ${limit}%)"
exit 0
```

`df -P` prints one line per filesystem in a stable format; `awk` takes the second line's fifth column (`Use%`) and removes the `%` sign (C02-L14 and C06 cover `df` and `awk`).

```bash
# ubu1
chmod +x check-disk.sh
./check-disk.sh / 99; echo "exit $?"
./check-disk.sh / 1; echo "exit $?"
./check-disk.sh /nope; echo "exit $?"
./check-disk.sh; echo "exit $?"
```

```text
OK: / is 33% full (limit 99%)
exit 0
WARNING: / is 33% full (limit 1%)
exit 1
error: /nope is not a directory
exit 2
usage: ./check-disk.sh MOUNTPOINT [LIMIT_PERCENT]
exit 2
```

Three outcomes, three documented exit statuses: 0 healthy, 1 over the limit, 2 used wrongly. A monitoring system could run this script and alert on status 1.

### 7.5 Looping over a CSV file

```bash
#!/usr/bin/env bash
# list-users.sh - print one line per account in a CSV file of username,group,full name
csv=${1:?usage: list-users.sh FILE.csv}
while IFS=, read -r user group full_name; do
  if [[ $user == username ]]; then
    continue                       # skip the header line
  fi
  echo "would create '$user' (${full_name}) in group '$group'"
done < "$csv"
```

```bash
# ubu1
chmod +x list-users.sh && ./list-users.sh users.csv
```

```text
would create 'ravi' (Ravi Kumar) in group 'ops'
would create 'meera' (Meera Iyer) in group 'ops'
would create 'jonas' (Jonas Berg) in group 'dev'
```

`${1:?message}` stops the script with the message if no argument was given. `continue` jumps to the next loop iteration. This "dry run" loop is the skeleton of the lab's onboarding script: replace `echo` with checks and `useradd`.

### 7.6 ShellCheck in action

A deliberately careless cleanup script:

```bash
#!/usr/bin/env bash
# unsafe.sh - clean old reports (deliberately buggy, for ShellCheck)
dir=$1
cd $dir
for f in $(ls *.txt); do
  echo removing $f
done
```

```bash
# ubu1
sudo apt install -y shellcheck      # Rocky: sudo dnf install -y epel-release && sudo dnf install -y ShellCheck
shellcheck unsafe.sh; echo "exit $?"
```

```text
In unsafe.sh line 4:
cd $dir
^-----^ SC2164 (warning): Use 'cd ... || exit' or 'cd ... || return' in case cd fails.
   ^--^ SC2086 (info): Double quote to prevent globbing and word splitting.

Did you mean:
cd "$dir" || exit


In unsafe.sh line 5:
for f in $(ls *.txt); do
         ^---------^ SC2045 (error): Iterating over ls output is fragile. Use globs.
              ^-- SC2035 (info): Use ./*glob* or -- *glob* so names with dashes won't become options.


In unsafe.sh line 6:
  echo removing $f
                ^-- SC2086 (info): Double quote to prevent globbing and word splitting.

Did you mean:
  echo removing "$f"

For more information:
  https://www.shellcheck.net/wiki/SC2045 -- Iterating over ls output is fragi...
  https://www.shellcheck.net/wiki/SC2164 -- Use 'cd ... || exit' or 'cd ... |...
  https://www.shellcheck.net/wiki/SC2035 -- Use ./*glob* or -- *glob* so name...
exit 1
```

Every finding is a real bug: an unquoted directory name, a `cd` whose failure is ignored, a loop that breaks on spaces in file names. The fixed version:

```bash
#!/usr/bin/env bash
# safe.sh - list the reports in a folder (ShellCheck-clean version of unsafe.sh)
dir=$1
cd "$dir" || exit 1
for f in ./*.txt; do
  echo "would remove $f"
done
```

```bash
# ubu1
shellcheck safe.sh && echo "no findings"
bash safe.sh reports
```

```text
no findings
would remove ./monthly report.txt
would remove ./weekly.txt
```

The file with a space is handled as one name.

## 8. Hands-on lab

The full lab is in [`../labs/LAB24_Automate_Account_Onboarding/README.md`](../labs/LAB24_Automate_Account_Onboarding/README.md). Summary:

- **Objective:** write `onboard.sh`, which reads a CSV of `username,group,full name`, creates missing groups and users, skips existing users with a message, sets a 90-day maximum password age, reports malformed lines, prints a summary and is safe to run twice.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes.
- **You will:** run `setup.sh` (installs ShellCheck, creates `~/lab24` with a sample CSV and an empty script), build the script step by step from the lesson's patterns, test it on the sample CSV, and run `check.sh`.
- **Validation:** `check.sh` runs your script three times with its own data (a CSV with Windows line endings, the same file again, and a file with malformed lines), checks accounts, groups, full names, homes, shells, password age, idempotence, exit statuses, messages, and that ShellCheck reports nothing.

**Browser practice:** the whole lab also runs in this lesson's in-browser Linux terminal, with the same check, if you cannot use your VM.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `bash: ./script.sh: Permission denied` | No execute permission | `chmod +x script.sh`, or run `bash script.sh` |
| `script.sh: command not found` | Current directory is not searched | `./script.sh` |
| `/usr/bin/env: 'bash\r': No such file or directory` | Script saved with Windows line endings | `sed -i 's/\r$//' script.sh` (or save with LF in your editor) |
| `name: command not found` on a line like `name = asha` | Spaces around `=` | `name=asha` |
| `[[-f: command not found` | Missing spaces inside the brackets | `[[ -f $f ]]` |
| `integer expression expected` | A number test on an empty or non-numeric value | Check the variable first (`[[ -n $used ]]`), quote, print it while debugging |
| Last line of the CSV ignored | No newline at the end of the file | `while IFS=, read -r a b c \|\| [[ -n $a ]]; do` |
| Full name ends with a strange character | `\r` from a Windows-edited CSV | `full_name=${full_name%$'\r'}` |
| Script "works" but changes nothing | Ran without `sudo` and errors went unnoticed | Refuse to run without root (`[[ $EUID -ne 0 ]]`), report errors, exit non-zero |
| A second run creates duplicates or errors | No existence checks | `getent group`, `id user` before creating |

**Debugging:** run with `bash -x script.sh args` to print every command after expansion (prefixed with `+`); add `echo` lines showing variable values; test with a small CSV first; take a snapshot before running account scripts on a real server.

**Security mistakes:** putting passwords in scripts or CSV files (this lab creates accounts without passwords; people log in with keys or set a password through a separate process); running a script from the internet with `sudo` without reading it; making a script world-writable (anyone could change what root runs).

## 10. Best practices

- **Header comment:** purpose, usage, input format, exit statuses.
- **Validate, then act; check, then create.** The two habits that make scripts safe and idempotent.
- **Quote every variable expansion** unless you can explain why not.
- **Meaningful exit statuses** and messages on standard error.
- **ShellCheck clean** before anyone else runs it; `bash -x` when something surprises you.
- **Small and boring beats clever.** Readable `if` blocks over dense one-liners; a reviewer should understand the script in two minutes.
- **Keep scripts in Git** (C09) with their test data, and move to C06's error handling, functions and tests as soon as a script grows beyond a page.

## 11. Knowledge check

1. **(Multiple choice)** Which first line makes `./backup.sh` run with Bash on both Ubuntu and Rocky, even if Bash were installed somewhere other than `/bin`?
   a) `# bash` b) `#!/usr/bin/env bash` c) `#!bash` d) `!#/bin/bash`
2. **(Multiple choice)** `f="old logs.txt"`. Which command removes exactly that one file?
   a) `rm $f` b) `rm '$f'` c) `rm "$f"` d) `rm $(f)`
3. **(Conceptual)** What is an exit status, and why must a script that detects a problem exit with a non-zero status rather than only printing "ERROR"?
4. **(Practical)** Write a guard, one line at the top of a script, that stops with a usage message on standard error and exit status 2 unless exactly two arguments are given.
5. **(Practical)** Write a `while read` loop that prints only the usernames from a file `staff.csv` with lines `username,group,full name`, skipping a header line that starts with `username`.
6. **(Scenario)** Your onboarding script works the first time. The second time, it prints `useradd: user 'ravi' already exists` for every line and exits with status 9. What is missing, and how do you fix it?
7. **(Scenario)** ShellCheck reports `SC2164: Use 'cd ... || exit' or 'cd ... || return' in case cd fails.` for `cd /srv/reports` followed by `rm -f ./*.tmp`. Explain the danger in one sentence and show the fix.
8. **(Practical)** What does `${2:-80}` mean, and what would `${1:?usage: x FILE}` do when the script is run without arguments?

Answers with explanations: [`../exercises/L24_answers.md`](../exercises/L24_answers.md)

## 12. Practical assignment

**Write `account-report.sh`, a read-only audit of human accounts.**

**Context.** Before onboarding the next group, the team wants to know the state of existing accounts on ubu1 and rocky1. This is a gentle version of skill validation C02-SV4.

**Requirements.**

1. `account-report.sh` takes no arguments (print usage and exit 2 if any are given) and runs **without** changing anything on the system.
2. For every account with UID 1000 or higher (except `nobody`, UID 65534), print one line: username, full name, primary group, supplementary groups, login shell, and whether the account is in `sudo` (Ubuntu) or `wheel` (Rocky).
3. Read the accounts with `getent passwd` and a `while IFS=: read -r ...` loop.
4. If run as root, also print each account's maximum password age (from `getent shadow` or `chage -l`); if not root, print `n/a` and a note at the end.
5. Exit with status 0 if no account has admin rights other than an allow-list you define at the top of the script (for example `allowed_admins="asha"`), and status 1 otherwise, after listing the unexpected admins.
6. ShellCheck reports nothing.

**Acceptance criteria.**

- Running it on ubu1 and rocky1 prints one correct line per human account (compare with `getent passwd` and `id USER`).
- `sudo ./account-report.sh` shows password ages; `./account-report.sh` shows `n/a` and still exits correctly.
- Adding a test user to `sudo`/`wheel` makes it exit 1 and name that user; removing them restores exit 0.
- `shellcheck account-report.sh` prints nothing.
- The script makes no changes (it contains no `useradd`, `usermod`, `chage -M`, redirection into system files, and so on).

Hints (open only after a real attempt): [`../exercises/L24_hints.md`](../exercises/L24_hints.md) · Reference solution (open last): [`../exercises/L24_solution.md`](../exercises/L24_solution.md)

## 13. Lesson summary

- Script a task when it is repeated, error-prone or must be identical everywhere; a good script is short, readable, checks its input, reports, and is **idempotent**.
- Start with `#!/usr/bin/env bash` and a header comment; `chmod +x` and run with `./script.sh`, or `bash script.sh`.
- Variables: `name=value` (no spaces), use them as `"$name"`; `$(cmd)` inserts output; `${2:-default}` provides defaults.
- Arguments arrive as `$1`, `$2`, ...; `$#` counts them; check them first and print a usage line to standard error.
- **0 is success.** `$?`, `if cmd; then`, `[[ -f ]] [[ -d ]] [[ -z ]] [[ $a == $b ]] [[ $n -lt 10 ]]`, and your own `exit N`.
- Loop with `for x in list` and `while IFS=, read -r a b c; do ... done < file`; guard with `&&`, `||` and `cd ... || exit 1`.
- **ShellCheck** catches the classic bugs; depth, error handling and scheduling are C06.

## 14. Further learning

Optional. Our lesson is complete without these.

- [The Linux Command Line (William Shotts)](https://linuxcommand.org/) (William Shotts, LinuxCommand.org): the free book's scripting part builds scripts step by step, a good companion before C06.
- [explainshell](https://explainshell.com/) (Idan Kamara): paste any command line from a script you inherited and see each part matched to its manual entry.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): its Bash and scripting sections are a compact list of habits worth adopting.
- [OverTheWire: Bandit](https://overthewire.org/wargames/bandit/) (OverTheWire): later levels practise small scripts and loops under a little pressure.
