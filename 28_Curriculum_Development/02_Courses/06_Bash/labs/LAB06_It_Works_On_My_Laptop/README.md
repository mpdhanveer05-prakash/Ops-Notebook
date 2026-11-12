# C06-LAB06 It works on my laptop

> Lesson: [C06-L06 Debugging scripts that break somewhere else](../../lessons/L06_Debugging_Scripts_That_Break_Somewhere_Else.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Broken start · Status: draft (setup, solution and check ran in Git Bash on the author's workstation without the sudo runs; Git Bash cannot reproduce the CRLF and execute-bit faults, so the broken start is only fully visible on Linux; not yet run on the course VMs or in CI)

## Objective

Four scripts work perfectly in their author's terminal. A deploy copied them to `~/c06-lab06/bin`, and there each one fails. Starting from the failure messages only, find each cause, fix it at the cause, and add a guard that stops it returning. Success: all four scripts pass the harness when run directly with a minimal environment (`env -i`) and as root (`sudo env -i`), and the guards are in place.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, Bash 5.2, dash as `/bin/sh`). Free. Files only in `~/c06-lab06` and temporary folders the checker removes. The checker uses `sudo` for the root runs (run `sudo -v` first).

## Prerequisites

- C06-L06, especially the routine in section 5.1.
- ShellCheck installed.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash / dash | 5.2 / 0.5.12 | |
| file, cat, od, sed | Ubuntu 24.04 | `cat -A`, `file`, `sed -i 's/\r$//'` |
| dos2unix | optional | `sudo apt-get install dos2unix` |
| sudo | 1.9.15 | `secure_path`, `env_reset` |
| ShellCheck | 0.9.0 | |

## The scenario

| Script | What it should print | How it is run by the deploy |
|---|---|---|
| `disk-report.sh` | `disk-report: OK N filesystems` | `./disk-report.sh` |
| `menu-count.sh` | `menu-count: 4 items` | `./menu-count.sh` (and someone keeps typing `sh menu-count.sh`) |
| `sync-status.sh` | `sync-status: bbctl says OK` | `./sync-status.sh` under cron, sudo and CI |
| `welcome-letters.sh CUSTOMERS OUTDIR` | one file per customer, `Dear NAME, welcome to Brewbase.` | `./welcome-letters.sh data/customers.txt OUT` |

The author's `~/.bashrc` additions are in `~/c06-lab06/author.bashrc`. The customer list is `~/c06-lab06/data/customers.txt`.

## What you will build (sketch)

```text
~/c06-lab06/
├── bin/            the four scripts: fix each one here
├── tools/bbctl     the tool sync-status.sh needs
├── data/customers.txt
├── author.bashrc   why it "works on my laptop"
└── .gitattributes  YOU add it: *.sh text eol=lf
```

## Steps

1. **Deploy and watch it fail:** `bash setup.sh`, then `bash check.sh`. Read every `FAIL` line; each starts with the context (`[env]` or `[sudo]`) and shows the start of the script's stderr.
2. **Work one script at a time with the routine:** reproduce exactly (`cd / && env -i PATH=/usr/bin:/bin HOME=$HOME ~/c06-lab06/bin/SCRIPT`), read the first error, then use the tools from the lesson: `cat -A`, `file`, `ls -l`, `type -a`, `bash -x`, `shellcheck`.
3. **Fix at the cause** (not by changing how it is run):
   - a script with Windows line endings: convert it to LF;
   - a Bash script that says `#!/bin/sh`: give it a Bash shebang;
   - a script that depends on an alias and a PATH entry from `.bashrc`: make it find its tool itself (relative to its own location) and use the real command;
   - a script that splits customer names and was deployed without its execute bit: read the file line by line with quoted variables, and fix the mode.
4. **Add the guards:**
   - `~/c06-lab06/.gitattributes` with `*.sh text eol=lf`;
   - in `menu-count.sh`, a POSIX-syntax check that exits **2** with a message containing "bash" when run by another shell (lesson 4.4);
   - in `sync-status.sh`, a `command -v bbctl` check with a clear message;
   - ShellCheck clean for all four.
5. **Prove it in the failing contexts:** `bash check.sh` until `All checks passed.`

## Validation

After `setup.sh`, `check.sh` **must fail** (the faults are real). After your fixes it runs each script under `env -i PATH=/usr/bin:/bin` and `sudo env -i PATH=/usr/bin:/bin` from `/`, checks the exact output (and four correctly named letter files, including `Ben_O'Neil.txt`), then checks: no CR characters in `bin/*.sh`, `.gitattributes`, `dash menu-count.sh` exits 2 with a message mentioning bash, a `command -v` guard in `sync-status.sh`, no alias use, and ShellCheck. On a machine without sudo, `LAB06_NO_SUDO=1 bash check.sh` skips the root runs.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `[sudo]` runs fail with `sudo needs a password` | No cached sudo credentials | `sudo -v` first |
| `sync-status.sh` works as you but not under `[sudo]` | It still uses `$HOME` or your PATH | Locate `tools/` from `BASH_SOURCE` |
| `welcome-letters.sh`: 8 files instead of 4 | Still splitting on spaces | `while IFS= read -r name` and quotes |
| `Permission denied` for `welcome-letters.sh` | Mode 0644 from the deploy | `chmod +x` |
| Guard check fails although the guard exists | The guard uses `[[` or prints without "bash" | POSIX `[ -z "${BASH_VERSION:-}" ]`, exit 2, message mentions bash |
| CR check still fails after editing in an editor | The editor saved CRLF again | `sed -i 's/\r$//'` and set the editor to LF |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Write a Git pre-commit hook that rejects `*.sh` files containing CR (test it in a scratch repository).
- Make `sync-status.sh` set `PATH` explicitly and `LC_ALL=C`, then run it from cron with `* * * * *` for two minutes and read the result with `journalctl` or the cron mail.
- Run your C06-L06 `script-doctor.sh` on the broken copies in this lab's `files/broken/`.
