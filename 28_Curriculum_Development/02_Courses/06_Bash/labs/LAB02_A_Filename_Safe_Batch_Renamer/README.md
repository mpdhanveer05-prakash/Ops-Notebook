# C06-LAB02 A filename-safe batch renamer

> Lesson: [C06-L02 Variables, quoting and parameter expansion](../../lessons/L02_Variables_Quoting_And_Parameter_Expansion.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (scripts run in Git Bash on the author's workstation; not yet run on the course VMs or in CI)

## Objective

Write `rename-receipts.sh`, which renames a directory of Brewbase receipt exports to one normalised naming scheme using **only parameter expansion** (no `sed`, `tr`, `awk`, `perl` or `rename`), with a `--dry-run` mode. Success: the checker's own fixture is renamed exactly as expected, a second run changes nothing, and an existing file is never overwritten.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, Bash 5.2). Free. Everything happens in `~/c06-lab02` and in temporary directories the checker creates and removes.

## Prerequisites

- C06-L02, especially sections 4.4, 4.6 and 7.9.
- ShellCheck installed (`sudo apt-get install -y shellcheck`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 (Ubuntu 24.04) | `${var,,}` needs Bash 4 or later |
| GNU coreutils `mv` | 9.4 | `mv -n --` never overwrites and stops option parsing |
| ShellCheck | 0.9.0 (Ubuntu archive) | |

## The specification

`rename-receipts.sh [--dry-run] DIR`:

1. Considers only regular files directly in `DIR` whose name ends in `.csv` in any letter case. Everything else (for example `notes.txt`) is left alone.
2. Computes the new name: lower case; every character other than `a-z`, `0-9` and `.` becomes `-`; runs of `-` collapse to one; leading and trailing `-` and `.` are removed from the part before `.csv`; the extension is `.csv`.
3. Files already named correctly are not touched. If the new name already exists, the file is **skipped** with a message on standard error, and the script exits **1** at the end.
4. With `--dry-run`, prints `would rename: OLD -> NEW` lines and changes nothing; otherwise renames and prints `renamed: OLD -> NEW`. Show names with `printf %q` so a newline in a name is visible.
5. Prints a summary line. Exit status: 0 success, 1 something was skipped, 2 usage error (missing or extra arguments, `DIR` not a directory).
6. Is ShellCheck clean.

## What you will build (sketch)

```text
~/c06-lab02/receipts/                          after ./rename-receipts.sh receipts
  "  Receipt   2026-11-08 .csv"         ->      receipt-2026-11-08.csv
  "-receipt 2026-11-04.csv"             ->      receipt-2026-11-04.csv
  "RECEIPT_2026-11-06 (copy).csv"       ->      receipt-2026-11-06-copy.csv
  "Receipt 2026-11-03 [Store 4].CSV"    ->      receipt-2026-11-03-store-4.csv
  "Receipt [2026-11-09] --final--.Csv"  ->      receipt-2026-11-09-final.csv
  $'receipt\n2026-11-05.csv'            ->      receipt-2026-11-05.csv
  receipt-2026-11-07.csv                        (unchanged)
  notes.txt                                     (not a .csv: ignored)
```

## Steps

1. **Prepare:** `bash setup.sh`, then look at the names safely with `ls -b ~/c06-lab02/receipts`. `ls -b` prints escapes for unusual characters; the name containing a newline shows as `receipt\n2026-11-05.csv`.
2. **Write the normaliser first:** a function `normalise` that takes one name and prints the new one, built from lesson section 7.9. Test it by hand: `normalise '-receipt 2026-11-04.csv'`.
3. **Loop safely:** `shopt -s nullglob`, then `for path in "$dir"/*; do`. Take the base name with `${path##*/}`; skip non-files and non-`.csv` names (`[[ ${old,,} == *.csv ]]`). Never loop over `ls` output or `$(...)`: the newline name would break it.
4. **Rename without overwriting:** test `[[ -e $dir/$new ]]` and skip with a message to `>&2`; otherwise `mv -n -- "$path" "$dir/$new"`. The `--` matters for `-receipt 2026-11-04.csv`.
5. **Add `--dry-run`** as an optional first argument, and the usage check.
6. **Try it:** `./rename-receipts.sh --dry-run receipts`, then for real, then a second time (expect `0 to rename`). Run `bash setup.sh` to recreate the fixture whenever you want to start over.
7. **Check:** `bash check.sh` from this lab folder.

## Validation

`check.sh` never uses your `receipts/` folder. It builds fresh fixtures in a temporary directory and checks that a dry run changes nothing and names the planned files, that a real run gives exactly the names in `files/expected-after.txt` with contents kept, that a second run changes nothing, that an existing target is not overwritten (exit 1 and a stderr message), that no arguments gives exit 2, that no external text tools are used, and that ShellCheck is clean. A full pass ends with `All checks passed.`; when names differ it prints a `diff`. Test another script with `LAB02_SCRIPT=/path/to/script bash check.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `mv: invalid option -- 'r'` | Name starting with `-` | `mv -n -- "$path" "$dir/$new"` |
| The newline file becomes two "files" in your loop | Looping over `ls` or `$(...)` output | Loop over the glob `"$dir"/*` |
| `receipt-2026-11-08-.csv` | Trailing `-` not trimmed | Trim the stem (`${n%.csv}`) before adding `.csv` |
| Loop runs once with `receipts/*` | Empty directory, no `nullglob` | `shopt -s nullglob` |
| `FAIL ... uses sed/tr/awk` | The checker looks for these words in your script, comments included | Use parameter expansion; reword comments |
| `bad substitution` | Run with `sh` or an old Bash | `bash rename-receipts.sh`, Bash 4+ |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add `--verbose` that also prints files left unchanged and why.
- Keep the store number: `Receipt 2026-11-03 [Store 4].CSV` should become `store-4_2026-11-03.csv`.
- Accept several directories and report a per-directory summary using an associative array.
