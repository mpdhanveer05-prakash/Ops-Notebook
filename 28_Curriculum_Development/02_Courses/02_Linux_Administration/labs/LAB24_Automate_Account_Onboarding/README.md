# C02-LAB24 Automate account onboarding

> Lesson: [C02-L24 Introductory Bash for administrators](../../lessons/L24_Introductory_Bash_For_Administrators.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (scripts not yet run on the course VMs)

## Objective

Write `onboard.sh`, a Bash script that reads a CSV file of new team members and creates their groups and accounts the same way every time, safely enough to run twice. The checker tests it with its own data, including a file with Windows line endings and a file with malformed lines.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) or rocky1 (Rocky Linux 9). Free. The script creates real accounts, so **take a snapshot first** (`before-lab24`). The checker uses only accounts whose names start with `lab24` and removes them before each run.

## Prerequisites

- C02-L24 read, especially sections 4.3-4.9 and 7.5.
- `useradd`, `groupadd`, `chage` and `getent` from C02-L06.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 (Ubuntu 24.04), 5.1 (Rocky 9) | |
| ShellCheck | 0.9.0 (Ubuntu archive); `ShellCheck` package from EPEL on Rocky | Installed by `setup.sh` |
| shadow utilities | Distribution versions | `useradd`, `groupadd`, `chage` |

## The specification

`onboard.sh` must:

1. Start with a shebang and a header comment (purpose, usage, CSV format, exit statuses), and be executable.
2. Take exactly one argument, the CSV file; print a usage line to standard error and exit 1 if it is missing or the file does not exist; refuse to run unless it is root (exit 1).
3. Read lines of `username,group,full name`. Skip a header line starting with `username` and empty lines. Tolerate Windows line endings and a last line without a newline.
4. Treat a line as **malformed** if it does not have exactly three non-empty fields, or if the user or group name is not a valid name (lowercase letter first, then lowercase letters, digits, `_` or `-`). Report each malformed line with its line number on standard error, **continue** with the next line, and at the end exit with status **2**.
5. Create the group if it does not exist.
6. If the user already exists, print a line containing `skip` and the username, and do nothing else for that line.
7. Otherwise create the user with a home directory, `/bin/bash` as shell, the full name as comment, and the group as a supplementary group; then set the maximum password age to **90 days**.
8. Print one line per change and a summary at the end (created, skipped, errors), and exit 0 if there were no errors.
9. Pass ShellCheck with no findings.

## What you will build (sketch)

```text
users.csv ──► onboard.sh ──► for each line: validate ─► group exists? (groupadd) ─► user exists? skip : useradd + chage
                    │                                                                         │
                    └──────────────── messages + summary + exit status (0 ok, 1 usage, 2 bad lines) ◄┘
```

## Steps

### Step 1: setup

```bash
# ubu1 (or rocky1)
cd ~/c02-labs/LAB24_Automate_Account_Onboarding
bash setup.sh
```

```text
== 1/2 ShellCheck
version: 0.9.0
== 2/2 work folder /home/asha/lab24
...
-rwxr-xr-x 1 asha asha  85 Nov 12 11:40 onboard.sh
-rw-r--r-- 1 asha asha 102 Nov 12 11:40 users.csv
```

### Step 2: argument and root checks

Open `~/lab24/onboard.sh`. Below the existing two lines, add the header comment, then the checks for item 2 of the specification (lesson 4.4, 4.5). Test: `~/lab24/onboard.sh` (usage, exit 1), `~/lab24/onboard.sh nofile.csv` (exit 1), `~/lab24/onboard.sh ~/lab24/users.csv` without sudo (refuses, exit 1). Check each with `echo $?`.

### Step 3: the loop as a dry run

Add a `while IFS=, read -r ...` loop (lesson 7.5) that only **prints** what it would do for each line, skipping the header. Run it with `sudo`. Then add the validation of item 4: test it with a copy of `users.csv` into which you insert a line with two fields and a line with an uppercase name.

### Step 4: create groups and users

Replace the dry-run `echo` with the checks and commands of items 5-7 (`getent group`, `groupadd`, `id`, `useradd`, `chage`). Add the counters and summary of item 8. Run it for real:

```bash
# ubu1
sudo ~/lab24/onboard.sh ~/lab24/users.csv; echo "exit $?"
getent passwd ravi meera jonas
id ravi
sudo chage -l ravi | grep Maximum
```

Run it a **second time** and confirm that it only skips, and still exits 0.

### Step 5: ShellCheck

```bash
shellcheck ~/lab24/onboard.sh
```

Fix every finding (lesson 4.9). No output means done.

## Validation

```bash
bash check.sh
```

```text
PASS script: /home/asha/lab24/onboard.sh is executable
PASS script: shebang '#!/usr/bin/env bash'
PASS shellcheck: no warnings
PASS run 1: exit status 0
PASS run 1: lab24amir is in lab24ops
PASS run 1: lab24amir full name 'Amir Haddad'
PASS run 1: lab24amir has home /home/lab24amir and shell /bin/bash
PASS run 1: lab24amir password expires after 90 days
...
PASS run 1: prints what it did
PASS run 2: exit status 0 (safe to run twice)
PASS run 2: no accounts added or removed
PASS run 2: reports existing users as skipped
PASS run 3: malformed CSV gives exit status 2
PASS run 3: the valid line (lab24dana) was still processed
PASS run 3: no accounts from malformed lines
PASS run 3: explains the bad lines
All checks passed.
```

The checker's test CSV (`files/test-users.csv`) has Windows line endings on purpose; its malformed CSV (`files/test-malformed.csv`) mixes a valid line with a two-field line, a four-field line, an empty line and an invalid name. To test a script stored elsewhere: `LAB24_SCRIPT=/path/to/onboard.sh bash check.sh`. `solution.sh` installs a reference script; compare after you pass.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `check.sh`: full name is `'Amir Haddad\r'`-like or fails to match | Windows line ending kept in the last field | `full_name=${full_name%$'\r'}` |
| Run 1 fails for `lab24chen` only | Last line handling, or the group created after `useradd` | Create the group before the user; check line counting |
| Run 2 exits 9 | `useradd` called for an existing user | `id "$user"` check before `useradd` |
| Run 3 exits 0 | Errors counted but not used for the exit status | `exit 2` when the error counter is above 0 |
| Run 3: `lab24dana` missing | The script stops at the first bad line | Report and `continue` instead of `exit` inside the loop |
| `useradd: group 'X' does not exist` | Group check missing or after `useradd` | `getent group "$group" \|\| groupadd "$group"` first |
| `shellcheck: N finding(s)` | Unquoted variables, `read` without `-r`, ... | Run `shellcheck` and follow each SC code's advice |

## Cleanup

`bash cleanup.sh` removes the `lab24*` test accounts and groups and `~/lab24`; `bash check.sh --cleaned` confirms. Accounts you created from your own `users.csv` (ravi, meera, jonas) are kept: remove them with `sudo userdel -r NAME` and their groups with `sudo groupdel NAME` if they were only for practice. Keep a copy of your `onboard.sh` (in your P01 repository).

## Stretch goals

1. Add a `--dry-run` option as the second argument that prints what would happen without changing anything.
2. Make the 90-day value configurable with an optional `MAX_DAYS` environment variable (`${MAX_DAYS:-90}`), validated as a number.
3. Onboard the same people on rocky1 from ubu1: copy the script and CSV with `scp`, run it with `ssh -t rocky1 'sudo ~/onboard.sh ~/users.csv'`, and confirm that the same script works on both distributions.
