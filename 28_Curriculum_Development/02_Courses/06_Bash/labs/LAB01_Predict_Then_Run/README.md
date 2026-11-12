# C06-LAB01 Predict, then run

> Lesson: [C06-L01 How Bash reads a command line](../../lessons/L01_How_Bash_Reads_A_Command_Line.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft (scripts run in Git Bash on the author's workstation; not yet run on the course VMs or in CI)

## Objective

For 20 provided command lines involving spaces, globs, empty variables and nested substitutions, write down the exact argument list each one produces **before** running it. Then check yourself with `printargs` and `set -x`, predict five of the lines again under `dash`, and explain every miss. Success: at least 17 of the 20 Bash predictions correct and a written explanation for every wrong prediction.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, Bash 5.2, dash as `/bin/sh`). Free. Nothing outside `~/c06-lab01` is changed. rocky1 works for the Bash part, but install `dash` from EPEL first, and note that Bash 5.1 there also matches `.` and `..` with `.*` (line 10).

## Prerequisites

- C06-L01 sections 4 and 7.
- No `sudo` needed.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 (Ubuntu 24.04) | |
| dash | 0.5.12 (Ubuntu 24.04) | `/bin/sh` on Ubuntu |
| printargs | Provided | A five-line POSIX `sh` script that prints `N: <arg1> <arg2> ...` |

## What you will build (sketch)

```text
~/c06-lab01/
├── bin/printargs        helper: prints the number of arguments and each one in <>
├── sandbox/             a.txt  b.txt  "c d.txt"  notes.md  .env   (the lines run here)
├── preamble.sh          the variables every line can use
├── lines.txt            the 20 command lines (line N = id NN)
├── predictions.txt      YOUR predictions, written before running anything
└── misses.md            YOUR explanation of each wrong prediction
```

## Steps

1. **Prepare.** From this lab folder run:

   ```bash
   bash setup.sh
   cd ~/c06-lab01 && cat preamble.sh
   ```

   ```text
   name='Ada Lovelace'
   empty=''
   pat='*.txt'
   greeting='  hello   world  '
   list='a.txt,b.txt'
   ```

   Every line is run as `bash -c ". ../preamble.sh; LINE"` inside `sandbox/` with `LC_ALL=C`, so these variables exist and globs sort in byte order.

2. **Predict, on paper first.** Open `lines.txt` (20 lines) and, for each, write in `predictions.txt` exactly what `printargs` will print, after the id. Format: `05 3: <x> <y> <z>`; zero arguments is `NN 0:`; write `NN ERROR` if you think the shell fails before `printargs` prints anything. Work through the pipeline of lesson section 4.3 for each word: braces, then variables and substitutions, then splitting (unquoted only), then globbing (unquoted only), then quote removal.

3. **Predict five under dash.** Lines 16-20 are run again with `dash -c`. Fill in `d16` to `d20`. Ask for each: does dash support this feature at all?

4. **Run and compare.** Only now run the lines yourself:

   ```bash
   cd ~/c06-lab01/sandbox
   export PATH="$HOME/c06-lab01/bin:$PATH" LC_ALL=C
   . ../preamble.sh
   set -x
   printargs $name
   set +x
   ```

   ```text
   + printargs Ada Lovelace
   2: <Ada> <Lovelace>
   + set +x
   ```

   The `+` line is the command *after* expansion; compare it with your prediction. For dash lines use `dash -c '. ../preamble.sh; printargs file{A,B}.conf'`. Line 19 changes IFS: run it in a subshell, `( IFS=,; printargs $list )`, so the rest of your session is not affected.

5. **Explain every miss** in `misses.md`, one line per id, starting with the id: `07 I expected the quotes to ... but ...`. Do **not** change a wrong prediction to make it pass; the checker counts what you wrote.

6. **Check:** `bash ~/path/to/LAB01_Predict_Then_Run/check.sh` (from the lab folder: `bash check.sh`).

## Validation

`check.sh` runs all 20 lines with Bash and lines 16-20 with dash in the sandbox, compares the real output with each prediction, and prints:

```text
PASS bash: 18 of 20 predictions correct (17 needed)
INFO dash: 4 of 5 predictions correct
PASS misses.md explains every miss (07 12 d17)
All checks passed.
```

It passes when at least 17 Bash predictions are right and every wrong id (including dash ids) has a line in `misses.md` that starts with that id followed by an explanation. Exit status 0 on success, 1 otherwise.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `printargs: command not found` when trying lines | `bin` not in PATH | `export PATH="$HOME/c06-lab01/bin:$PATH"` |
| Your glob order differs from the checker's | Locale sorting | `export LC_ALL=C` before trying lines |
| Line 10 shows `<.> <..> <.env>` | Bash 5.1 or older (rocky1) | Expected there; the checker's answer is for Bash 5.2 on Ubuntu 24.04 |
| Every later line behaves oddly after trying line 19 | IFS is still `,` in your shell | `unset IFS`, or run line 19 in `( ... )` |
| `FAIL dash is not installed` | Not Ubuntu | `sudo dnf install dash` (EPEL) on Rocky |
| A correct-looking prediction counts as wrong | Spaces differ inside `< >` or after the colon | Copy the exact spacing; line 12 keeps every space |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Write three new lines of your own that you are *sure* will surprise a colleague, and explain them.
- Run lines 1-15 under dash as well. Which ones differ, and why only those?
- Set `PS4='+ ${LINENO}: '` and run `bash -x -c '. ../preamble.sh; printargs $(printf "%s\n" "$name")'`. How many trace lines appear, and why?
