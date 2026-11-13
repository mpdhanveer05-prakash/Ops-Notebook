# C05-LAB06 Log archiver for Brewbase services

> Lesson: [C05-L06 Files, paths and directories](../../lessons/L06_Files_Paths_And_Directories.md) · Tier: `local` · Cost: free · About 75 minutes · Status: draft (`setup.sh`, `solution.sh` and `check.sh` were run with CPython 3.13 on Windows under Git Bash and all 20 checks passed; not yet run on Ubuntu 24.04 or in CI)

## Objective

Write `archive_logs.py`, a script that compresses Brewbase service logs older than N days into dated `.gz` files, keeps only the newest M archives per service, and supports `--dry-run`. Success: running it twice against a generated log directory gives the same final state (it is idempotent), and a dry run changes nothing.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+. Free. Work in `~/c05-lab06` on the Linux file system (not under `/mnt/c`).

## Prerequisites

- C05-L06 sections 4.1 to 4.7, 7.1 to 7.5 and 7.7 (`argparse`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | standard library only: `pathlib`, `gzip`, `shutil`, `tempfile`, `argparse` |

## The data

`setup.sh` creates `~/c05-lab06/logs/` with three services, each with 15 daily logs whose **modification times match their dates** (0 to 14 days old), and a `manifest.json` of their checksums:

```text
logs/
  orders-api/orders-api-20261110.log ... (15 files, newest = today)
  menu-api/menu-api-YYYYMMDD.log ...
  web/web-YYYYMMDD.log ...
```

(The dates in your tree are relative to the day you run `setup.sh`.)

## What you will build (sketch)

```text
archive_logs.py LOGDIR [--days N] [--keep M] [--dry-run]       defaults: --days 7, --keep 5

for each service directory under LOGDIR:
   for each *.log older than N days:
        gzip it to  <service>/archive/<name>.log.gz   (temporary file + os.replace, keep mtime), delete the original
   keep the newest M archives, delete the older ones
--dry-run prints "would compress ..." and "would delete ..." and changes nothing
```

## Steps

1. **Set up:** `bash setup.sh`. Look around: `ls ~/c05-lab06/logs/orders-api`, `stat ~/c05-lab06/logs/orders-api/*.log | head`.
2. **Skeleton:** create `~/c05-lab06/archive_logs.py` with `argparse` for `logdir` (a `Path`), `--days` (int, default 7), `--keep` (int, default 5) and `--dry-run`. Print an error to stderr and return exit code 2 when `logdir` is not a directory. Use `main()` and the `__main__` guard.
3. **Find candidates:** for each service directory (`sorted(p for p in logdir.iterdir() if p.is_dir())`) list `service_dir.glob("*.log")` (one level only: archives live in a subdirectory and must not be matched again). A log is old when `st_mtime < time.time() - days * 86400`.
4. **Compress safely:** write to a temporary file in the **archive directory** (`tempfile.mkstemp(dir=archive, ...)`), stream with `shutil.copyfileobj` through `gzip.GzipFile`, copy the original's timestamps with `shutil.copystat`, `os.replace` the temporary file to `<name>.log.gz`, and only then delete the original. If anything fails, delete the temporary file.
5. **Retention:** collect the archive names (existing plus those just created or planned), sort by name (the date is in the name, so name order is date order), and delete all but the newest `--keep`.
6. **Dry run:** the same code path, printing `would compress SRC -> DEST` and `would delete ARCHIVE` and skipping every change. Archives that a real run would create must still be counted when deciding what to prune, so the plan matches the real run.
7. **Try it:** `python3 archive_logs.py ~/c05-lab06/logs --days 3 --keep 5 --dry-run`, then without `--dry-run`, then again. The second run must print no actions.
8. **Check:** `bash check.sh`.

## Validation

`check.sh` runs your script in a fresh sandbox with `--days 3 --keep 5` and verifies:

- `--dry-run` exits 0, prints something, and leaves every file (size, time, SHA-256) unchanged;
- the real run exits 0; per service the 3 newest logs (ages 0 to 2 days) are untouched, `archive/` holds exactly the 5 newest compressed days (ages 3 to 7), the decompressed content equals the original, the originals of archived and pruned days are gone, and no temporary files remain;
- a second run exits 0 and changes nothing.

Each result prints `PASS` or `FAIL`; the script exits non-zero if any fails.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `--dry-run changes nothing` fails | A directory or file was created or deleted in dry-run | Guard `mkdir`, compression and deletion with `if not args.dry_run` |
| Second run deletes or compresses more | Pruning based on the files seen in this run only, or `glob("**/*.log")` re-reading archives | `glob("*.log")` on one level; prune on the full archive set |
| Archive content differs from the original | Read in text mode, or wrote an empty file | Open the source with `"rb"`; use `shutil.copyfileobj` |
| `Invalid cross-device link` | Temporary file in `/tmp` | `tempfile.mkstemp(dir=archive)` |
| Leftover `.tmp-` files after an error | Missing cleanup | `try/except BaseException`: unlink the temporary file, then `raise` |
| Today's log was compressed | Used `<=` or compared dates instead of mtime, or cutoff computed wrongly | `st_mtime < time.time() - days * 86400` |
| Plan in dry-run differs from the real run | Dry-run ignores the archives that would exist | Merge existing and planned archives before pruning |
| `PermissionError` under `/mnt/c` | Working on the Windows drive from WSL2 | Work in `~/c05-lab06` |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab06`; `bash check.sh --cleaned` confirms. Copy `archive_logs.py` first if you want to keep it (C05-LAB09 and later labs reuse similar code).

## Stretch goals

- Add `--min-age-hours` and test with `os.utime` fixtures in a `tempfile.TemporaryDirectory`.
- Print a summary line: files compressed, bytes saved (original size minus archive size), archives deleted.
- Refuse to run when `logdir` is `/`, your home directory or a path that does not contain any `*.log` file.
