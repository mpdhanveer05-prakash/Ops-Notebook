# C06-LAB07 The backup that always succeeded

> Lesson: [C06-L07 Strict mode, exit codes and failure handling](../../lessons/L07_Strict_Mode_Exit_Codes_And_Failure_Handling.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Broken start · Status: draft (setup, check, solution and cleanup ran in Git Bash on the author's workstation; not yet run on the course VMs or in CI)

## Objective

`~/c06-lab07/backup.sh` has reported `backup OK` every night for weeks. The archives are empty, and once a clean-up step deleted the whole backups folder. Find why each failure was hidden, fix the script, and prove that every failure now surfaces. Success: the harness injects each failure and the script exits non-zero with a clear message every time, without deleting older archives.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, Bash 5.2). Free. Everything runs in `~/c06-lab07` and in temporary sandboxes the harness creates and removes. No `sudo`.

## Prerequisites

- C06-L07 sections 4 and 7.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 | `inherit_errexit` needs 4.4+ |
| GNU tar / gzip | 1.35 / 1.12 | |
| ShellCheck | 0.9.0 | finds two of the three bugs |

## What you will build (sketch)

```text
~/c06-lab07/
├── backup.sh       the script as found: set -e only
├── backup.conf     SRC_DIR, DEST_DIR, PRUNE_DIR (sourced)
├── menu/           the data to back up
└── backups/        menu-*.tar.gz, an older archive and staging/

 harness sandboxes:      normal | A missing SRC_DIR | B gzip fails | C archive unreadable | D PRUNE_DIR missing
 required result:        exit 0 | exit != 0, a message, no "backup OK", older archives still there
```

## Steps

1. **Install and run it:** `bash setup.sh`. The script prints `archive holds 5 entries` and `backup OK: ...`. Look inside: `tar -tzf ~/c06-lab07/backups/menu-*.tar.gz`.
2. **See the hidden failures:** `bash check.sh`. Expect `FAIL` for A, C, D and ShellCheck (B passes even now: why?).
3. **Reproduce each one yourself** in a copy of the config, for example `cp backup.conf /tmp/bad.conf`, change `SRC_DIR` to a missing directory, then `BACKUP_CONF=/tmp/bad.conf bash -x ./backup.sh; echo $?`. Watch the trace for the step whose result is wrong.
4. **Read ShellCheck:** `shellcheck backup.sh` reports SC2155 and SC2115. Explain to yourself what each means for this script.
5. **Fix the script:**
   - strict mode (`set -euo pipefail`, `shopt -s inherit_errexit`) and a `die` function;
   - validate the configuration (all three settings non-empty, directories exist) before doing anything;
   - check the `tar | gzip` pipeline explicitly, remove the partial archive on failure, report which stage failed (`PIPESTATUS`);
   - declare and assign separately in `verify_archive`, and fail if the archive lists 0 entries;
   - guard the `rm -rf` with `${DEST_DIR:?}/${PRUNE_DIR:?}` and `--`.
6. **Optional, recommended:** write `~/c06-lab07/test-backup.sh` that reproduces one failure (for example a missing `SRC_DIR`) and asserts a non-zero exit. That is how you keep the fix from regressing.
7. **Check:** `bash check.sh` until `All checks passed.` (Your earlier version is kept as `backup.sh.mine` if you re-run `setup.sh`.)

## Validation

`check.sh` builds a fresh sandbox per case and runs your script with `BACKUP_CONF` pointing at the sandbox's config:

| Case | Injection | Required |
|---|---|---|
| normal | none | exit 0, archive contains `menu/items/drinks.csv` |
| A | `SRC_DIR` points to a missing directory | exit non-zero, no `backup OK`, message on stderr |
| B | a `gzip` that fails is first in `PATH` | exit non-zero, no `backup OK` |
| C | a `tar` that cannot list archives is first in `PATH` | exit non-zero, no `backup OK` |
| D | the `PRUNE_DIR` line is deleted from the config | exit non-zero, message naming `PRUNE_DIR`, older archives still present |

Plus ShellCheck with no findings. After `setup.sh` the check **fails** (broken start); after a correct fix it passes. Test another script with `LAB07_SCRIPT=/path bash check.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A still passes silently | `pipefail` missing, or the pipeline is inside an `if` whose else does nothing | `set -o pipefail` and handle the failure |
| C still exits 0 | `local files=$(...)` | `local files; files=$(...) \|\| die ...` |
| D: archives deleted although you added `set -u` | The config may set `PRUNE_DIR=` (empty), which `set -u` does not catch | Validate non-empty settings at the top and use `${PRUNE_DIR:?}` |
| D fails with "message does not name PRUNE_DIR" | Generic message | Name the missing setting |
| `normal run` fails after your changes | Over-strict check, e.g. `grep` in a pipeline returning 1 | Run with `bash -x`, read the last lines |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add a restore test: extract one file from the new archive into a temporary directory and compare it with the source (`cmp`).
- Add a lock so two backups never run at once, and a `trap` that removes a partial archive on Ctrl+C (C06-L08).
- Make the script log its result to the journal with `logger -t brewbase-backup` (C06-L08).
