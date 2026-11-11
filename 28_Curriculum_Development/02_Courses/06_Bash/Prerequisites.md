# C06 Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

C06 requires **C02 Linux Administration from Scratch**. Specifically:

| You need to be able to... | Taught in |
|---|---|
| Work at the shell prompt: command syntax, help, history, environment variables | C02-L03 |
| Use files, links, `find`, pipes and redirection (`>`, `2>`, `|`, `tee`) | C02-L05 |
| Read and set file permissions and run commands as another user with sudo | C02-L06, C02-L07 |
| Inspect and signal processes | C02-L10 |
| Write, enable and debug a systemd service; read its journal | C02-L11, C02-L12 |
| Write a short script with a shebang, variables, `$1`, `if` and a loop, and run ShellCheck on it | C02-L24 |
| Explain data formats and encodings in outline (CSV, JSON, YAML, UTF-8, line endings) | C01-L13 |

## Recommended

| Knowledge | Where it is taught | Why it helps |
|---|---|---|
| Git basics: commit, branch, hooks | C09 (C09-L02, C09-L14) | Labs keep scripts in a repository; C06-L20 adds a pre-commit hook (a short refresher is included) |
| Networking basics: HTTP status codes, ports | C04, C01-L11 | Health checks and API calls in M1 and M5 |

## Self-assessment (10 questions)

Answer without running anything. The answer key follows.

1. What is the difference between `>` and `>>`?
2. What does `2>&1` do?
3. What does the line `#!/usr/bin/env bash` at the top of a file do?
4. A script contains `name=$1`. What value does `name` get when you run `./greet.sh Asha`?
5. What does the exit status `0` mean, and how do you see the last command's exit status?
6. What is the difference between `'$HOME'` and `"$HOME"` in Bash?
7. What does `chmod +x deploy.sh` do and why might you need it?
8. Write a `for` loop that prints each of the words `red green blue` on its own line.
9. How do you see the log output of a systemd service called `brewbase-orders`?
10. What does `grep -i error app.log | wc -l` print?

### Answer key

1. `>` overwrites the file with the output; `>>` appends to it.
2. Sends standard error to wherever standard output currently goes.
3. Tells the kernel to run the file with the first `bash` found on `PATH`.
4. `Asha`.
5. Success; `echo $?` immediately afterwards.
6. Single quotes keep the text literally (`$HOME`); double quotes expand the variable (for example `/home/asha`).
7. Adds execute permission so the file can be run directly as `./deploy.sh`.
8. `for c in red green blue; do echo "$c"; done` (or `printf '%s\n'` in the body).
9. `journalctl -u brewbase-orders` (add `-f` to follow, `-b` for this boot).
10. The number of lines in `app.log` containing "error" in any letter case.

### What your score means

- **Fewer than 6 correct:** take **C02** first, at least C02-L03, C02-L05, C02-L11, C02-L12 and C02-L24.
- **6-8 correct:** start C06 and review the C02 lessons mapped to the questions you missed.
- **9-10 correct:** start C06. If you already script regularly, see the skip guidance below.

## Hardware, software and accounts

| Item | Requirement | Notes |
|---|---|---|
| VMs | ubu1 (Ubuntu Server 24.04 LTS) and rocky1 (Rocky Linux 9) from C02-L02 | 2 vCPU, 2 GB RAM each is enough |
| Throwaway VM | One fresh Ubuntu 24.04 instance for C06-LAB22 | Multipass or a clone; deleted afterwards |
| Editor | Any editor with Bash support (for example VS Code with bash-language-server, or vim) | Remote editing over SSH or a shared folder |
| Tools | shellcheck, shfmt, jq 1.7+, yq v4 (Mike Farah), gawk, yamllint, bats-core + bats-support + bats-assert, sysstat | Installed during labs; versions recorded in each lab |
| Git | Git 2.4x on the VMs and host | For keeping scripts in a repository |
| Accounts | None | No cloud account, no payment card |

**Low-spec alternative:** all labs except the Rocky comparisons and C06-LAB22 run on ubu1 alone. For C06-LAB22 a container (`docker run -it ubuntu:24.04`) can stand in for the throwaway VM if Docker is already installed; otherwise reuse a snapshot of ubu1 taken before C06.

## Skip guidance for experienced learners

| If you can already... | You may test out of | By passing |
|---|---|---|
| Explain expansion order, word splitting and quoting rules precisely | C06-L01, C06-L02 | C06-LAB01 (17/20 predictions) |
| Write CLIs with getopts, functions, libraries and exit codes | C06-L03 to C06-L05 | C06-SV1 |
| Explain where `set -e` does not stop a script; use traps, flock, retries | C06-M3 | C06-LAB07 without hints |
| Write regexes and grep/sed/awk pipelines fluently | C06-L09 to C06-L12 | C06-LAB10 and C06-LAB12 checkers |
| Read and write YAML/JSON; use jq and yq | C06-M5 | C06-SV3 |
| Schedule with cron and timers and debug missed runs | C06-M6 | C06-LAB19 without hints |
| Lint and test shell with ShellCheck and bats | C06-L20, C06-L21 | C06-LAB21 mutation score |

Experienced scripters can attempt **C06-SV1 to C06-SV4 directly** and then go to project P02. The most commonly over-estimated area is M3: many experienced people rely on `set -e` without knowing its exceptions, so do C06-LAB07 even if you skip the rest.
