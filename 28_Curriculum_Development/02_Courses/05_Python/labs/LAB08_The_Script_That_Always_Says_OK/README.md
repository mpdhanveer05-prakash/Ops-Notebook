# C05-LAB08 The script that always says OK

> Lesson: [C05-L08 Exceptions, logging and debugging](../../lessons/L08_Exceptions_Logging_And_Debugging.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft (setup, check and solution were run with CPython 3.13 under Git Bash on Windows: the check failed after setup and passed after the solution; they have not yet run on Ubuntu 24.04 or in CI)

## Scenario

Monitoring runs `verify_backups.py` at 06:00 and has been green for three weeks. Yesterday's restore drill found that `orders-db.sql.gz` has been missing for eleven days. The script that was supposed to catch that says everything is fine. Find out why, fix it, and leave an incident note.

## Objective

Starting from a verification script that reports success while backups are missing, find three separate faults with `pdb` and `logging`, fix them, and write a five-line incident note. Success: the fixed script exits non-zero for each of three injected faults and logs the cause on standard error.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+ (standard library only). Free. Work in `~/c05-lab08` (created by `setup.sh`, removed by `cleanup.sh`). On a machine where the command is `python` rather than `python3`, run the scripts with `PYTHON=python bash setup.sh` and so on.

## Prerequisites

- C05-L08 sections 4.3 to 4.9 and 7.2, 7.5, 7.7 and 7.8.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | standard library only: `hashlib`, `logging`, `pdb` |

## Files you are given

| File | Purpose |
|---|---|
| `~/c05-lab08/verify_backups.py` | The faulty script. Reads `$BACKUP_DIR/manifest.txt` (lines of `name size sha256`) and checks each listed backup. |
| `~/c05-lab08/make_backups.py` | Makes a backup directory: `python3 make_backups.py DIR [healthy\|missing\|corrupt\|bad-manifest]`. |
| `~/c05-lab08/backups/` | A directory in which `orders-db.sql.gz` is missing. |

## Steps

1. **Set up and see the symptom:** `bash setup.sh`. It installs the script, builds `backups/` with one backup missing, runs the script and shows `backup verification OK: 0 backups checked` and exit status 0. Two facts are already suspicious: it says OK although a file is missing, and it checked **0** backups although the manifest lists three.
2. **Read the script** top to bottom. List every place where an error could be hidden or a result ignored. (There are three.)
3. **Find fault 1 with the debugger:** run `BACKUP_DIR=~/c05-lab08/backups python3 -m pdb ~/c05-lab08/verify_backups.py`, set a breakpoint inside `load_manifest` (`b load_manifest`, then `c`), step with `n`, and print what `open` and the loop do. Then temporarily replace `except: pass` by `except Exception: raise` and run again. Write down the exception type and message you see.
4. **Fix fault 1:** open the manifest as UTF-8, and replace the bare `except:` with handlers for the specific exceptions (`OSError`, `UnicodeDecodeError`, and a malformed line). Define a `ManifestError`, chain the cause with `from`, and let `main` decide what to do with it.
5. **Find and fix fault 2:** in `verify`, `except Exception: continue` discards errors for each backup, and `problems` is counted but never used. Log each problem with `log.error(...)` (name the file and the reason), count failed backups, and handle `FileNotFoundError` separately from other `OSError`s.
6. **Find and fix fault 3:** the script always prints OK and calls `sys.exit(0)`. Make `main()` return 0 when all backups verify, 1 when any backup is missing or damaged, and 2 when the manifest cannot be read; finish with `sys.exit(main())`.
7. **Logging:** configure `logging` in `main` (level from `LOG_LEVEL`, default `INFO`; messages to standard error); log the cause of every failure; keep the final one-line result on standard output.
8. **Try the faults yourself:** `python3 make_backups.py /tmp/b healthy` then `BACKUP_DIR=/tmp/b python3 verify_backups.py; echo $?`. Repeat with `missing`, `corrupt` and `bad-manifest`.
9. **Write `~/c05-lab08/INCIDENT.md`**: five lines saying the impact, the three causes and the fix.
10. **Check:** `bash check.sh`.

## Validation

`check.sh` runs your script against freshly generated directories:

| Case | Fault injected | Exit | Standard output | Standard error must mention |
|---|---|---|---|---|
| healthy | none | 0 | says `3 backups` verified | |
| A | `orders-db.sql.gz` deleted | 1 | no `OK` | `orders-db.sql.gz` |
| B | one byte of `menu-db.sql.gz` flipped (same size) | 1 | no `OK` | `menu-db.sql.gz` |
| C | manifest written in Latin-1 with a truncated last line | 2 | no `OK` | `manifest` |

It also fails if a bare `except:` remains in the script, if the script crashes with a traceback instead of logging the cause, or if `INCIDENT.md` has fewer than five non-blank lines. Right after `setup.sh` the check must **fail**; after your fix it must pass.

## Troubleshooting

- `python3: command not found` (Windows Git Bash): set `PYTHON=python`.
- Case C still reports exit 1: you handled the decoding error but still count it as a bad backup; it is "cannot verify" and must return 2.
- `check.sh` says the cause is not on stderr: make sure the logging handler writes to standard error (the default for `StreamHandler`), not to standard output.
- You edited the script and then re-ran `setup.sh`: your copy was saved as `verify_backups.py.mine`.

## Reference solution and cleanup

`bash solution.sh` installs a fixed `verify_backups.py` and an `INCIDENT.md` (try the lab yourself first); `bash cleanup.sh` removes `~/c05-lab08`; `bash check.sh --cleaned` confirms it.
