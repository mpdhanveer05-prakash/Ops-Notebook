---
id: C06-L04
course: C06
module: C06-M2
title: Loops and reading input safely
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C06-L03]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2", "GNU findutils 4.9 (find, xargs)", "gzip 1.12", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive)"]
diagrams: []
labs: [C06-LAB04]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Loops and reading input safely

## 1. Lesson introduction

On Monday morning the Brewbase on-call engineer wants one number: how many errors did the services log last week? The logs are a week of daily files, two already compressed by logrotate, one renamed by hand to `brewbase 2026-11-04 (rotated).log`. The quick script she writes says 0. A second attempt prints the right count per file and then `TOTAL 0`. A third forgets one error, the very last line of a file that a crashing process wrote without a final newline.

Each of those is a classic loop bug: a loop over `ls` output split a name at its spaces; a `while` loop at the end of a pipe ran in a subshell, so its total vanished; `read` returned "false" for the last, unterminated line. None of them produce an error message. They produce wrong numbers, which is worse.

**The problem this lesson solves:** you will learn to loop over arrays, globs, ranges and command output without breaking on whitespace; to read files and command output line by line with `while IFS= read -r`, including a last line without a newline; why variables set inside a piped loop disappear and how process substitution and `mapfile` avoid it; and how to handle file lists from `find` safely with null delimiters. In the lab you write the weekly error count that matches an expected report exactly.

## 2. Prerequisites

- C06-L01 (word splitting, globbing) and C06-L02 (arrays, `"${arr[@]}"`).
- C06-L03 (exit statuses: `read` and `while` depend on them).
- C02-L05: pipes and redirection; `find` basics.

**Self-check:**
1. What does `for f in *.log` do in a directory with no `.log` files?
2. What does `"${files[@]}"` expand to for a three-element array?
3. What does the exit status of `read` mean?

## 3. Learning objectives

After this lesson you will be able to:

1. **Iterate** over arrays, globs, ranges and command output without breaking on whitespace.
2. **Read** files and command output line by line with `while IFS= read -r`, including a last line without a newline.
3. **Explain** why variables set inside a pipeline loop disappear and **avoid** it with process substitution or `mapfile`.
4. **Process** null-delimited file lists from `find` safely.

## 4. Conceptual explanation

### 4.1 `for` loops: what the list is

`for name in WORDS; do ...; done` runs the body once per word. The words are produced by the normal expansion pipeline (C06-L01), so the list decides everything:

| Loop | Safe? | Why |
|---|---|---|
| `for s in "${servers[@]}"` | Yes | One iteration per array element, spaces kept |
| `for f in "$dir"/*.log` | Yes | Globbing produces whole file names; never split |
| `for i in {1..10}` | Yes | Brace expansion of literal numbers |
| `for ((i = 0; i < n; i++))` | Yes | C-style arithmetic loop; works with variables |
| `for f in $(ls *.log)` | **No** | Output is split on spaces and newlines, then globbed |
| `for line in $(cat file)` | **No** | Iterates over *words*, not lines |

Ranges: `{1..10}` and `{01..10}` (zero-padded) are fast but cannot use variables, because brace expansion runs first. With a variable, use the C-style loop or `seq`: `for i in $(seq 1 "$n")` is acceptable because `seq` prints only numbers, which split predictably. `seq -w` pads, `seq 0 5 20` steps by 5.

With globs, decide what happens when nothing matches (C06-L01): `shopt -s nullglob` before the loop, or `[[ -e $f ]] || continue` as the first line.

### 4.2 `while`, `until`, `break` and `continue`

`while COMMAND; do ...; done` repeats as long as the command succeeds (status 0); `until` repeats as long as it fails. Any command works: `while (( attempts < 5 ))`, `until curl -fsS "$url" >/dev/null`, `while read -r line`.

- `break` leaves the innermost loop; `break 2` leaves two levels.
- `continue` skips to the next iteration.
- `while true; do ...; done` loops forever; use it only with a `break` you can reason about, and usually with a `sleep`.

### 4.3 Reading lines: `while IFS= read -r line`

`read` reads **one line** from standard input into variables and returns 0, or returns non-zero at end of input. Three details make the difference between correct and almost correct:

| Part | Without it |
|---|---|
| `-r` | Backslashes are treated as escape characters and removed: `C:\temp` becomes `C:temp` |
| `IFS=` (empty, only for this `read`) | Leading and trailing spaces and tabs are stripped from the line |
| `< file` after `done` | (Reading from the wrong input; see 4.5) |

So the standard line loop is:

```bash
while IFS= read -r line; do
  printf '%s\n' "$line"
done < "$file"
```

`IFS= read` uses the one-command assignment form from C06-L02: IFS is empty for `read` only, not for the rest of the loop.

**The last line without a newline.** `read` returns non-zero when it hits end of file *even if it has already read some characters into the variable*. A file whose last line has no `\n` (common for files written by `printf`, some editors, and processes that crashed mid-write) therefore loses its last line silently. The fix tests whether `read` got data:

```bash
while IFS= read -r line || [[ -n $line ]]; do
```

The loop continues if `read` succeeded **or** the variable is not empty.

### 4.4 Splitting fields while reading

Give `read` several variable names and it splits the line on IFS: each name gets one field, and **the last name gets the rest of the line**. Set IFS to the separator for that `read` only:

```bash
while IFS=, read -r name port cmd; do ...; done < services.csv
while IFS=: read -r user _ uid _ _ home shell; do ...; done < /etc/passwd
while IFS=' ' read -r ts level service message; do ...; done < app.log
```

Use `_` for fields you ignore. Two limits: IFS splitting knows nothing about quoting, so `"Brewbase, Ltd",42` splits inside the quotes (real CSV needs a CSV parser, for example Python's `csv` module, C06-L22); and with whitespace IFS, several spaces in a row count as one separator, which is usually what you want for log fields. Remove Windows `\r` from the last field with `${cmd%$'\r'}`.

### 4.5 Where the input comes from, and the vanishing variable

There are three ways to feed a `while read` loop, and they are not equivalent:

```bash
while IFS= read -r line; do ...; done < file               # 1 redirect a file
cmd | while IFS= read -r line; do ...; done                # 2 pipe
while IFS= read -r line; do ...; done < <(cmd)             # 3 process substitution
```

**Every part of a pipeline runs in its own subshell** (a child copy of the shell). In form 2 the whole `while` loop is a child: it can read every variable from before, but anything it *sets* (a counter, a total, an array) is set in the child and lost when the pipeline ends. No error, just the old value:

```text
n=0; printf 'a\nb\nc\n' | while read -r _; do n=$((n+1)); done; echo "$n"     ->  0
```

Fixes:

- **Process substitution** `< <(cmd)` (form 3). `<(cmd)` runs `cmd` and gives the loop a file name (such as `/dev/fd/63`) connected to its output; the first `<` redirects the loop's input from it. The loop runs in the **current** shell, so variables survive. The space between `<` and `<(` is required.
- **`shopt -s lastpipe`** makes Bash run the *last* part of a pipeline in the current shell. It only works when job control is off, which is true in scripts but not at an interactive prompt, so it confuses people testing by hand; prefer process substitution.
- **`mapfile -t arr < <(cmd)`** (also called `readarray`) reads all lines into an array in one step; then loop over the array. `-t` removes the trailing newline from each element. `mapfile` keeps an unterminated last line, and it is much faster than a `read` loop for large inputs. Use it when the whole input fits comfortably in memory.

A related trap: commands inside a `while read` loop that also read standard input (`ssh`, `ffmpeg`, `read` without a redirect) **consume the rest of the loop's input**, so the loop stops after one iteration. Give them other input (`ssh -n host cmd`, `cmd < /dev/null`) or read the loop from another file descriptor: `while IFS= read -r line <&3; do ...; done 3< file`.

### 4.6 Null-delimited file lists

A file name on Linux can contain any byte except `/` and the null byte (`\0`), including spaces and newlines. Any newline-separated list of names is therefore ambiguous; the null byte is the only safe separator. The tools agree:

| Tool | Writes or reads null-separated |
|---|---|
| `find ... -print0` | writes names ending in `\0` |
| `read -r -d ''` | reads up to the next `\0` (an empty delimiter means null) |
| `xargs -0` | reads null-separated arguments |
| `sort -z`, `grep -z`, `mapfile -d ''` | null-separated input and output |

Patterns:

```bash
# loop in the current shell
while IFS= read -r -d '' f; do
  printf 'found %q\n' "$f"
done < <(find "$dir" -type f -name '*.log' -print0)

# hand all names to one command, in batches
find "$dir" -type f -name '*.log' -print0 | xargs -0 gzip --

# or let find do it without a pipe at all
find "$dir" -type f -name '*.log' -exec gzip -- {} +
```

`-exec ... {} +` passes many names per command, like `xargs`, and is the simplest safe choice when you only need to run one command per batch. Use the `while read -d ''` loop when the body needs shell logic.

### 4.7 Why parsing `ls` is wrong

`ls` is for people. Its output replaces unusual characters with `?` or quotes them depending on whether it writes to a terminal, its columns change with the terminal width and locale, and splitting it on whitespace breaks names with spaces and newlines. ShellCheck reports it as SC2045 (looping) and SC2012 (parsing). Every job people use `ls` for in scripts has a correct tool:

| Instead of | Use |
|---|---|
| `for f in $(ls *.log)` | `for f in ./*.log` |
| `ls | wc -l` to count | `files=(./*); echo "${#files[@]}"` (with `nullglob`) |
| `ls -t | head -1` for the newest | a `-nt` loop (C06-L03 assignment) or `find -printf '%T@ %p\0'` and `sort -z` |
| `ls -l` to get sizes or owners | `stat -c '%s %U' -- "$f"` |

### Key terms

- **Subshell**: a child copy of the shell; changes inside it do not reach the parent.
- **Process substitution**: `<(cmd)`, a file name connected to a command's output.
- **`lastpipe`**: shell option that runs a pipeline's last command in the current shell (scripts only).
- **`mapfile`/`readarray`**: builtin that reads lines into an array.
- **Null delimiter**: the `\0` byte, the only character that cannot occur in a path.
- **Field splitting with `read`**: assigning IFS-separated fields to several names; the last gets the rest.

## 5. Architecture and working principles

### 5.1 Where a loop runs decides what survives

```text
 cmd | while read ...; done            while read ...; done < <(cmd)
 ┌───────────┐   ┌──────────────────┐       ┌──────────────────────────────┐
 │ subshell  │──▶│ subshell: loop   │       │ CURRENT shell: loop          │
 │ cmd       │   │ total=$((...))   │       │ total=$((...))   (survives)  │
 └───────────┘   └──────────────────┘       └──────────────▲───────────────┘
 parent shell: total unchanged                             │ /dev/fd/63
                                             ┌─────────────┴──┐
                                             │ subshell: cmd   │
                                             └────────────────┘
```

1. In a pipeline, Bash forks a child for each command, including the loop.
2. With process substitution only `cmd` runs in a child; the loop reads its output through a file descriptor and stays in the current shell.
3. Anything the loop computes, totals, arrays, flags, is therefore visible after `done` only in the second form (or with `lastpipe` in a script, or by collecting with `mapfile` first).

### 5.2 Working principles

- **Loop over things, not over text:** arrays, globs and null-delimited lists, never split command output.
- **The line loop has four parts:** `IFS=`, `-r`, `|| [[ -n $line ]]`, and the input redirected after `done`.
- **Keep loops that set variables in the current shell:** `< <(cmd)` or `mapfile`.
- **Protect the loop's input** from commands in the body that read stdin.
- **Decide on empty input:** `nullglob`, or a check, so the body never sees a literal pattern.
- **Use the right tool for big data:** a Bash `read` loop handles thousands of lines comfortably; for millions, use `grep -c`, `awk` (C06-L11) or `mapfile`.

## 6. Real-world engineering examples

**The cleanup that skipped half the files.** A nightly job ran `for f in $(find /srv/uploads -mtime +30); do rm "$f"; done`. Customer uploads with spaces in their names were split into fragments that did not exist, so they were never deleted and the disk slowly filled. The replacement, `find /srv/uploads -type f -mtime +30 -delete` (or `-print0 | xargs -0 rm --`), handled every name.

**The report whose total was always zero.** A capacity script summed directory sizes with `du -s /srv/* | while read -r size dir; do total=$((total + size)); done; echo "$total"`. Every line was processed and the total printed 0, because the loop ran in a subshell. `done < <(du -s /srv/*)` fixed it; nobody had noticed for months because the per-directory lines looked right.

**The SSH loop that stopped after one host.** `while read -r host; do ssh "$host" uptime; done < hosts.txt` checked only the first host: `ssh` read the rest of `hosts.txt` as its own standard input. `ssh -n` fixed it.

## 7. Technical demonstration

Commands for **ubu1** (Bash 5.2), in a scratch directory: `mkdir -p ~/l04 && cd ~/l04`.

> **About the outputs:** produced with GNU Bash 5.3 and GNU findutils in Git Bash on the author's workstation, not yet on ubu1; Bash 5.2 gives the same results.

### 7.1 The last line without a newline

```bash
printf 'one\ntwo\nthree' > nonl.txt
while IFS= read -r l; do echo "[$l]"; done < nonl.txt
echo ---
while IFS= read -r l || [[ -n $l ]]; do echo "[$l]"; done < nonl.txt
```

```text
[one]
[two]
---
[one]
[two]
[three]
```

### 7.2 Fields

```bash
printf 'web,80,nginx\norders,3000,python app\n' > svc.csv
while IFS=, read -r name port cmd; do printf '%s -> %s (%s)\n' "$name" "$port" "$cmd"; done < svc.csv
```

```text
web -> 80 (nginx)
orders -> 3000 (python app)
```

### 7.3 The vanishing counter and three fixes

```bash
n=0; printf 'a\nb\nc\n' | while read -r _; do n=$((n+1)); done; echo "pipe: n=$n"
n=0; while read -r _; do n=$((n+1)); done < <(printf 'a\nb\nc\n'); echo "procsub: n=$n"
bash -c 'shopt -s lastpipe; n=0; printf "a\nb\nc\n" | while read -r _; do n=$((n+1)); done; echo "lastpipe: n=$n"'
mapfile -t lines < nonl.txt; echo "${#lines[@]} lines, last: ${lines[-1]}"
```

```text
pipe: n=0
procsub: n=3
lastpipe: n=3
3 lines, last: three
```

`lastpipe` was demonstrated in a `bash -c` child because it has no effect at an interactive prompt.

### 7.4 Awkward names: `ls` versus null delimiters

```bash
touch "a b.log" $'new\nline.log' plain.log
for f in $(ls *.log); do echo "<$f>"; done
echo ---
count=0
while IFS= read -r -d '' f; do count=$((count+1)); printf '%q\n' "$f"; done < <(find . -name '*.log' -print0 | sort -z)
echo "count=$count"
```

```text
<a>
<b.log>
<new>
<line.log>
<plain.log>
---
./a\ b.log
$'./new\nline.log'
./plain.log
count=3
```

Three files became five "names" with `ls`; the null-delimited loop found exactly three and the count survived.

### 7.5 Ranges and loop control

```bash
for i in {1..3}; do printf '%s ' "$i"; done
for ((i = 0; i < 6; i += 2)); do printf '%s ' "$i"; done; echo
n=3; for i in $(seq 1 "$n"); do printf '%s ' "$i"; done; echo
i=0; until (( i >= 3 )); do i=$((i+1)); [[ $i == 2 ]] && continue; echo "i=$i"; done
```

```text
1 2 3 0 2 4 
1 2 3 
i=1
i=3
```

### 7.6 Reading compressed and plain logs the same way

```bash
read_log() { if [[ $1 == *.gz ]]; then gzip -dc -- "$1"; else cat -- "$1"; fi; }
errors=0
while IFS=' ' read -r _ts level _rest || [[ -n $_ts ]]; do
  [[ $level == ERROR ]] && errors=$((errors + 1))
done < <(read_log /var/log/brewbase/orders.log.1.gz)
echo "errors=$errors"
```

`gzip -dc` decompresses to standard output (`zcat` does the same). Testing the *level field* rather than grepping for the word `ERROR` avoids counting an INFO line whose message says "retrying after ERROR". The lab's log files contain exactly that trap. (Use any `.gz` log you have, for example one under `/var/log`; the path above is illustrative.)

## 8. Hands-on lab

The full lab is in [`../labs/LAB04_Batch_Process_A_Week_Of_Logs/README.md`](../labs/LAB04_Batch_Process_A_Week_Of_Logs/README.md). Summary:

- **Objective:** write `count-errors.sh DIR`, which counts the lines whose level field is `ERROR` in every daily Brewbase log (plain and gzip-compressed, some with spaces in their names, one without a trailing newline) and prints a per-file count and a total kept in a variable outside the loop.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 45 minutes; no `sudo`.
- **You will:** run `setup.sh` (generates `~/c06-lab04/logs` and copies `expected-report.txt`), write the script, compare with `diff`, and run `check.sh`.
- **Validation:** `check.sh` regenerates the logs, compares your output byte for byte with the expected report, repeats the run with a directory path containing a space, checks the usage error, that `ls` is not parsed, and ShellCheck.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A total or counter is 0 or unchanged after the loop | Loop at the end of a pipe runs in a subshell | `done < <(cmd)`, or `mapfile` first |
| The last line of some files is ignored | No trailing newline; `read` returned non-zero | `while IFS= read -r line \|\| [[ -n $line ]]` |
| Names with spaces split into pieces | `for f in $(ls ...)` or `$(find ...)` | Glob loop, or `find -print0` with `read -d ''` |
| Leading spaces or backslashes disappear | Missing `IFS=` or `-r` | `IFS= read -r` |
| Loop stops after the first line | A command in the body read the loop's stdin (`ssh`, `read`) | `ssh -n`, `< /dev/null`, or read the loop from fd 3 |
| Loop runs once with a literal `*.log` | No match | `shopt -s nullglob` or `[[ -e $f ]] \|\| continue` |
| `{1..$n}` printed literally | Brace expansion before variables | `for ((i=1; i<=n; i++))` or `seq` |
| Last CSV field ends in `^M` | Windows line endings | `${field%$'\r'}` |
| Script is slow on a 2 GB log | A Bash loop processes one line at a time | `grep -c`, `awk` (C06-L11) |

**Debugging:** print what each iteration receives with `printf '<%s>\n' "$line"` or `printf '%q\n'`; check files for a missing final newline with `tail -c 1 file | od -c`; run with `bash -x` on a small sample.

## 10. Best practices

- Loop over arrays, globs and null-delimited lists; never over `ls` or unquoted `$(...)`.
- Write the full line loop every time: `while IFS= read -r line || [[ -n $line ]]; do ...; done < "$file"`.
- Feed loops that set variables with `< <(cmd)`; use `mapfile -t` for moderate amounts of data.
- Use `find ... -exec cmd {} +` or `-print0 | xargs -0` for bulk actions on files.
- Set `LC_ALL=C` when output order must be reproducible.
- Keep stdin-hungry commands away from the loop's input.

## 11. Knowledge check

1. **(Multiple choice)** Which loop processes every line of `hosts.txt`, keeping leading spaces and backslashes? a) `for h in $(cat hosts.txt)` b) `while read h; do ...; done < hosts.txt` c) `while IFS= read -r h; do ...; done < hosts.txt` d) `cat hosts.txt | for h; do ...; done`
2. **(Scenario)** `total=0; du -s /srv/* | while read -r size _; do total=$((total+size)); done; echo $total` prints 0. Explain and give two fixes.
3. **(Practical)** Write a loop that prints every line of `notes.txt`, including a last line that has no newline.
4. **(Conceptual)** Why is the null byte the only safe separator for lists of file names?
5. **(Practical)** Write a command that compresses every `*.log` file older than 7 days under `/srv/brewbase/logs`, safe for any file name, without a shell loop.
6. **(Scenario)** `while read -r host; do ssh "$host" df -h /; done < hosts.txt` reports only the first host. Why, and how do you fix it?
7. **(Multiple choice)** With `IFS=, read -r a b <<< "x,y,z"`, what is `b`? a) `y` b) `y,z` c) `z` d) empty
8. **(Conceptual)** Give two reasons not to parse `ls` output in scripts, and the replacement for counting files in a directory.

Answers with explanations: [`../exercises/L04_answers.md`](../exercises/L04_answers.md)

## 12. Practical assignment

**Write `stock-summary.sh`, a per-location stock total from a CSV export.**

**Context.** Brewbase stores export stock counts as CSV files, edited by hand in a spreadsheet before upload: Windows line endings, an occasional blank line, sometimes a typo in a quantity, and no newline after the last line.

**Requirements.**

1. Usage `stock-summary.sh FILE`; lines are `item,qty,location`; the first line may be the header `item,qty,location`. Missing or unreadable file: usage on stderr, exit 2.
2. Tolerate Windows line endings, blank lines and a last line without a newline.
3. A line is invalid if `item` or `location` is empty or `qty` is not a whole number; report it on stderr as `line N skipped: ...`, continue, and exit 1 at the end. Quantities with leading zeros (`05`) are decimal.
4. Sum quantities per location in an associative array and print `location<TAB>total` lines sorted by location (byte order), then `ALL<TAB>total`. Locations may contain spaces.
5. The totals must be computed in the current shell (no piped `while`). ShellCheck clean.

**Acceptance criteria** (test file created with `printf 'item,qty,location\r\nbeans,12,Store 4\r\nmilk,30,Central\r\n\r\ncups,x,Central\r\nsyrup,05,Store 4' > stock.csv`):

- Output is `Central 30`, `Store 4 17`, `ALL 47` (tab-separated), with `line 5 skipped: cups,x,Central` on stderr and exit status 1.
- A file with only valid lines exits 0.

Hints (open only after a real attempt): [`../exercises/L04_hints.md`](../exercises/L04_hints.md) · Reference solution (open last): [`../exercises/L04_solution.md`](../exercises/L04_solution.md)

## 13. Lesson summary

- `for` over arrays, globs, brace ranges or C-style counters; never over split command output.
- `while IFS= read -r line || [[ -n $line ]]; do ...; done < file` reads every line exactly, including an unterminated last one.
- `read` with several names splits fields on IFS; the last name takes the rest.
- Pipelines run loops in subshells; use `< <(cmd)`, `lastpipe` (scripts only) or `mapfile` to keep results.
- File lists: `find -print0` with `read -r -d ''`, `xargs -0` or `-exec {} +`.
- `ls` is for people; globs, `stat` and `find` are for scripts.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the FAQ entries on reading a file line by line and on variables lost after a pipeline.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): the `read` and `mapfile` builtins and "Process Substitution".
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): its file-processing tips cover `find -print0`, `xargs` and friends.
