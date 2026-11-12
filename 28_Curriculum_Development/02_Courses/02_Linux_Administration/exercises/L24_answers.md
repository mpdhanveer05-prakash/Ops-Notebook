# C02-L24 Knowledge check: answers

1. **b) `#!/usr/bin/env bash`.** The shebang must be the first two characters `#!`, followed by the interpreter's path. `env` searches the `PATH` for `bash`, so it works wherever Bash is installed. (a) is a comment, (c) is not an absolute path, so the kernel cannot run it, and (d) has the characters reversed. `#!/bin/bash` would also work on both lab VMs, but not on systems where Bash lives elsewhere.

2. **c) `rm "$f"`.** Double quotes keep the value as one word: `old logs.txt`. (a) splits it into `old` and `logs.txt` and tries to remove two (possibly existing!) files. (b) single quotes prevent expansion, so it tries to remove a file literally named `$f`. (d) `$(f)` runs a command named `f`.

3. **An exit status is the number a program returns when it ends: 0 for success, 1-255 for failure.** Other programs, `if` statements, `&&`/`||` chains, CI pipelines and monitoring systems decide what to do from that number, not from the text. A script that prints "ERROR" but exits 0 tells all of them that everything worked, so failures go unnoticed (the lesson's "health check that always said OK" example). Use distinct non-zero values for distinct failures and document them.

4. `[[ $# -eq 2 ]] || { echo "usage: $0 SOURCE DEST" >&2; exit 2; }`. `$#` is the number of arguments; `||` runs the block only when the test fails; the braces group the two commands; `>&2` sends the message to standard error. An `if` block with the same content is equally correct.

5. Example:
   ```bash
   while IFS=, read -r user group full_name; do
     if [[ $user == username ]]; then
       continue
     fi
     echo "$user"
   done < staff.csv
   ```
   `IFS=,` splits at commas, `-r` keeps backslashes literal, and the header is skipped with `continue`. (`group` and `full_name` are read but unused; ShellCheck may note that, and you could name them `_`.) Add `|| [[ -n $user ]]` after `read` if the last line may lack a newline.

6. **The script does not check whether the user exists before creating it, so it is not idempotent.** Before `useradd`, test with `if id "$user" >/dev/null 2>&1; then echo "skip: $user already exists"; continue; fi` (and similarly `getent group "$group"` before `groupadd`). Then a second run skips existing accounts, still exits 0, and only reports genuine errors with a non-zero status.

7. **If `/srv/reports` does not exist or is not accessible, `cd` fails, the script continues in its current directory, and `rm -f ./*.tmp` deletes `.tmp` files there instead.** Fix: `cd /srv/reports || exit 1` (or use absolute paths: `rm -f /srv/reports/*.tmp`).

8. **`${2:-80}`** expands to the second argument, or to `80` if it is missing or empty: a default value. **`${1:?usage: x FILE}`**, when `$1` is missing or empty, prints `usage: x FILE` (prefixed with the script name and the parameter) to standard error and stops the script with a non-zero status; when `$1` is set it simply expands to it.
