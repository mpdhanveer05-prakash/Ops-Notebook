# C06-L06 Knowledge check: answers

1. **b) CRLF line endings.** The shebang line ends in a carriage return, so the kernel asks `env` for a program called `bash\r`. `bash backup.sh` ignores the shebang, which hides the problem (although lines with CR may still misbehave). Fix with `dos2unix backup.sh` or `sed -i 's/\r$//' backup.sh`, and add `*.sh text eol=lf` to `.gitattributes`.

2. Show: `cat -A file` (lines end in `^M$`), `file file` ("with CRLF line terminators"), or `od -c file | head` (`\r \n`), or `grep -c $'\r' file`. Fix: `dos2unix file` or `sed -i 's/\r$//' file`.

3. **`aws` is installed in a directory that is in your PATH but not in sudo's `secure_path`** (for example `~/.local/bin` or `/usr/local/aws-cli/bin` added by your `.bashrc`). Fixes: call it by absolute path or set `PATH` at the top of the script; install it into a standard directory such as `/usr/local/bin`; or run the script without sudo if root is not needed. Add `command -v aws >/dev/null || die 3 "aws not found in PATH=$PATH"`.

4. **Because `bash script.sh` changes the context:** it ignores the shebang and does not need the execute bit. It hides a CRLF shebang, a missing or wrong shebang (`#!/bin/sh` with Bash features), and a missing execute bit or a `noexec` mount. The deploy, cron or CI may run the file directly or with `sh`.

5. `PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '` (single quotes so it is expanded at trace time). To trace lines 40-60, add `set -x` before line 40 and `set +x` after line 60 (then run normally), or bisect with those two lines.

6. Any two of: **cron sets `SHELL=/bin/sh` and runs the line through it** (so the cron line itself, quoting, `%` signs and redirections are interpreted by sh); **cron's current directory is `HOME`**, not where you are; there is **no terminal** (tools that need a TTY or prompt behave differently); **`LANG`/locale is unset**; cron uses its own `PATH` (often `/usr/bin:/bin`) unless the crontab sets one; output goes to mail or nowhere; it may run as a different user. C06-L18 covers cron debugging in depth.

7. **c).** It uses only POSIX syntax (`[ ]`, `${VAR:-}`), so dash can parse and run it before reaching any Bash feature, and it prints a message. (b) uses `[[`, which dash does not have: it would fail with `[[: not found` and then continue to the next line. (a) does nothing about the shell. (d) is ignored when someone types `sh script`.

8. **Make the problem observable, then halve the search space repeatedly.** Print or trace the total at the midpoint (for example `declare -p total >&2; exit 0` after line 150). If it is already wrong there, the bug is in lines 1-150; otherwise in 151-300. Move the probe to the middle of the bad half and repeat; after about eight steps one line is left. Use a small input that reproduces the wrong total so each run is fast, and `set -x` around the final candidate region.
