---
id: C06-L02
course: C06
module: C06-M1
title: Variables, quoting and parameter expansion
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L01]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2 (Ubuntu 24.04) / 5.1 (Rocky 9)", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive)"]
diagrams: []
labs: [C06-LAB02]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Variables, quoting and parameter expansion

## 1. Lesson introduction

Every night Brewbase's point-of-sale system exports receipts into a shared folder, and every morning a finance script imports them. The export tool was written by a supplier and names files however it likes: `Receipt 2026-11-03 [Store 4].CSV`, `-receipt 2026-11-04.csv`, even a name with a line break in it after someone pasted a store name from a spreadsheet. The import script chokes on a different file each week.

You could pipe every name through `sed`, `tr` and `awk`, starting three processes per file and fighting their own quoting rules. Or you could use what Bash already has: **parameter expansion**, a small language inside `${ }` that can take a value apart, change case, remove prefixes and suffixes, substitute text, supply defaults and refuse to continue when something required is missing, all without starting a single process.

**The problem this lesson solves:** you will learn exactly how Bash stores and quotes values, how to pass configuration to child processes, how to keep lists in arrays instead of space-separated strings, and how to transform values with parameter expansion. In the lab you use only these tools to build a renamer that copes with spaces, brackets, leading dashes and newlines, and that is safe to run twice.

## 2. Prerequisites

- C06-L01: the expansion pipeline, word splitting, globbing and `printargs`. This lesson is the practical consequence of it.
- C02-L24: you have written scripts with `$1`, `"$var"` and `${2:-default}`.

**Self-check:**
1. Why does `printargs $empty` receive zero arguments but `printargs "$empty"` receive one?
2. What does `name = asha` do in Bash, and why?
3. Which stages of the pipeline does a pair of double quotes switch off?

## 3. Learning objectives

After this lesson you will be able to:

1. **Apply** single, double and ANSI-C quoting correctly and **explain** when each is required.
2. **Use** parameter expansion for defaults, required values, length, substring and pattern removal or replacement.
3. **Distinguish** shell variables from environment variables and **pass** configuration to child processes.
4. **Store** lists in indexed and associative arrays and **iterate** over them safely.

## 4. Conceptual explanation

### 4.1 Assignment rules

A Bash variable is a name bound to a string (Bash has no number or boolean type for ordinary variables; arithmetic interprets strings as integers when asked). Assignment has strict syntax:

```bash
release_dir=/srv/brewbase-web/releases     # correct
release_dir = /srv/...                      # WRONG: runs a command named release_dir
release_dir= /srv/...                       # WRONG: runs /srv/... with release_dir set to empty
```

There are **no spaces around `=`**. The second line is tokenised as three words, so Bash looks for a command `release_dir`. The third is a legal but different construct: `NAME=value command` sets a variable *only for that one command* (used deliberately in 4.5).

The value side of an assignment is expanded (parameters, command substitution, arithmetic, quote removal), but it is **not** word-split or globbed. `files=*.txt` stores the literal text `*.txt`, and `copy=$original` keeps spaces even without quotes. Quoting the right side is still a good habit and is required when the value contains literal spaces: `title="Store 4"`.

**Naming conventions:** letters, digits and underscores, not starting with a digit; names are case-sensitive. Use `lower_case` for your script's own variables and leave `UPPER_CASE` for environment variables and Bash's own (`PATH`, `HOME`, `IFS`, `PWD`), so you never overwrite one by accident. Calling a script variable `PATH` or `USER` is a classic way to break everything after it.

**`readonly`** (or `declare -r`) makes a variable constant. Assigning to it later fails with an error and the value stays as it was, which is what you want for values such as `readonly BACKUP_ROOT=/srv/backups`. (The failed assignment does not stop a plain script by itself; with `set -e`, C06-L07, it does.)

### 4.2 The quoting toolbox

You met the three quoting forms in C06-L01 through the pipeline. Here is what each is *for*:

| Form | Inside it | Use it for |
|---|---|---|
| `'single'` | Nothing is special; not even `\`. A single quote cannot appear inside. | Fixed text: patterns for `grep`/`sed`/`awk`, `PS4`, `trap` commands, JSON snippets |
| `"double"` | `$`, `` ` ``, `\` (before `$ ` `` ` `` `" \` newline) and `!` interactively keep their meaning | Every variable or substitution: `"$file"`, `"$(date +%F)"`, `"Deploying $version to $host"` |
| `$'ansi-c'` | Backslash escapes are interpreted: `\n`, `\t`, `\e`, `\x41`, `\'` | Literal control characters: a tab or newline separator, `IFS=$'\n'`, `${name%$'\r'}` |
| `\c` | The one next character | Occasional single characters: `\$`, `\"`, a space in a typed path |

Two practical techniques:

- **A single quote inside single quotes:** end the quote, add an escaped quote, start again: `'it'\''s'` is the three parts `it`, `'`, `s` joined into one word. Or use `$'it\'s'` or `"it's"`.
- **Mixing quotes in one word:** `'literal $'"$value"` is one word made of a single-quoted part and a double-quoted part. This is how you build a command string that contains both fixed `$` signs and real values.

`$'...'` is Bash (and zsh, and recent dash), not traditional POSIX; in a `#!/bin/sh` script use `printf` to produce control characters.

### 4.3 `"$@"`, `"$*"` and `$@`

Inside a script or function, the positional parameters `$1`, `$2`, ... are the arguments. `$#` is how many there are. To refer to *all* of them there are three forms that look alike and behave very differently:

| Form | With arguments `"a b"` and `c` | Use |
|---|---|---|
| `"$@"` | Two words: `<a b> <c>` | Almost always: forward the arguments exactly as received |
| `"$*"` | One word: `<a b c>` (joined with the first character of IFS) | Building one message string: `log "called with: $*"` |
| `$@` or `$*` unquoted | Three words: `<a> <b> <c>` (split again, and globbed) | Never deliberately |

`"$@"` is special: it is the only expansion that produces *several* words while still being quoted, one per original argument. If there are no arguments it produces no words at all (not one empty word). The same rule holds for arrays: `"${arr[@]}"` versus `"${arr[*]}"`.

### 4.4 Parameter expansion

`$name` is short for `${name}`. Braces are required when the name is followed by characters that could belong to it (`"${version}_build"`, otherwise Bash looks for a variable `version_build`), for positional parameters above 9 (`${10}`), and for every operator below.

**Defaults and required values.** The colon versions treat an *empty* value like an unset one; without the colon only *unset* counts.

| Expansion | If `var` is unset or empty | If `var` has a value |
|---|---|---|
| `${var:-word}` | Gives `word` (does not change `var`) | Gives the value |
| `${var:=word}` | Assigns `word` to `var`, gives it | Gives the value |
| `${var:?message}` | Prints `message` to stderr; a script **exits** with status 1 | Gives the value |
| `${var:+word}` | Gives nothing | Gives `word` |
| `${var-word}` and others without `:` | Only *unset* triggers; an empty value is kept | |

Typical uses: `port=${PORT:-8080}` (configurable with a default), `: "${DB_HOST:?DB_HOST must be set}"` at the top of a script (the `:` builtin does nothing with its arguments, so the line exists only for the check), and `${verbose:+--verbose}` (add a flag only when a variable is set).

**Length and substrings.**

| Expansion | Meaning |
|---|---|
| `${#var}` | Length in characters |
| `${var:offset}` | From `offset` (0-based) to the end |
| `${var:offset:length}` | `length` characters from `offset` |
| `${var: -3}` | The last 3 characters (the space before `-` is required, otherwise it means `:-`) |

**Removing a prefix or suffix with a glob pattern.** The patterns are the same globs as in C06-L01 (`*`, `?`, `[...]`), matched against the value:

| Expansion | Removes | Memory aid |
|---|---|---|
| `${var#pattern}` | The **shortest** match from the **start** | `#` is left of `$` on a US keyboard |
| `${var##pattern}` | The **longest** match from the start | double = greedy |
| `${var%pattern}` | The shortest match from the **end** | `%` is right of `$` |
| `${var%%pattern}` | The longest match from the end | |

With `file=/srv/brewbase-web/releases/2026-11-03_build.42.tar.gz`:

- `${file##*/}` removes everything up to the last `/`: `2026-11-03_build.42.tar.gz` (what `basename` does).
- `${file%/*}` removes the last `/` and what follows: `/srv/brewbase-web/releases` (what `dirname` does, for paths with a slash).
- `${file%.tar.gz}` removes a known extension; `${file%%.*}` removes from the *first* dot.

**Replacing.**

| Expansion | Meaning |
|---|---|
| `${var/pattern/string}` | Replace the first match |
| `${var//pattern/string}` | Replace every match |
| `${var/#pattern/string}`, `${var/%pattern/string}` | Replace only at the start or the end |
| `${var//pattern}` | Delete every match |

**Case modification** (Bash 4+): `${var,,}` all lower case, `${var^^}` all upper case, `${var^}` first character upper.

Parameter expansion runs inside Bash, so it is fast and immune to the quoting problems of passing data to external programs. Quote the result like any expansion: `"${file##*/}"`. A quoted *pattern* part matches literally: `${name%"$suffix"}` removes the exact text of `$suffix` even if it contains `*`.

### 4.5 Shell variables and environment variables

Every process has an **environment**: a list of `NAME=value` strings the kernel copies to each child process when it starts. A Bash variable you create is a **shell variable**, visible only inside the current shell. **`export`** marks it to be copied into the environment of every command the shell starts from then on.

```text
shell (bash)
├── shell variables:  release=42   colour=blue         <- only this shell
└── exported:         PATH  HOME  LANG  BB_ENV=staging  <- copied to every child
         │
         └── child process (python, curl, another bash): sees PATH HOME LANG BB_ENV, not release
```

Rules that follow from "copied at start":

- A child **cannot** change its parent's variables. A script that runs `export PATH=...` changes only its own PATH; your interactive shell is untouched when it ends. (`source script.sh` runs the file in the *current* shell, which is how `.bashrc` and configuration files work.)
- `NAME=value command` puts `NAME` into that one command's environment without changing the shell: `LC_ALL=C sort file`, `BB_ENV=test ./deploy.sh`.
- `env` (or `printenv`) prints the current environment; `env -i command` runs a command with an **empty** environment, which C06-L06 uses to reproduce "works in my shell, fails under cron". `declare -p name` shows a variable and its attributes (`-x` means exported).

Export only what child processes need (configuration for a program you start). Keep everything else as plain shell variables. Inside functions, **`local`** limits a variable to that function and the functions it calls; C06-L05 covers it properly. Without `local`, every variable in a function is global to the script.

### 4.6 Arrays

A string with spaces is a poor list: `servers="ubu1 rocky1 build box"` cannot hold an item containing a space, and using it requires unquoted expansion, with all its splitting and globbing. Bash **indexed arrays** hold a real list of strings:

```bash
servers=(ubu1 rocky1 "build box")   # three elements
servers+=(db1)                      # append
echo "${servers[0]}"                # first element: ubu1
echo "${servers[-1]}"               # last element (Bash 4.3+): db1
echo "${#servers[@]}"               # number of elements: 4
echo "${!servers[@]}"               # the indices: 0 1 2 3
for s in "${servers[@]}"; do ...    # one iteration per element, spaces kept
```

`"${servers[@]}"` follows the `"$@"` rule: one word per element, nothing split. `${servers[*]}` joins them; `$servers` alone is only element 0, a frequent mistake. Arrays can be sparse (`unset 'servers[1]'` leaves indices 0, 2, 3), which is why you loop over `"${arr[@]}"` or `"${!arr[@]}"` rather than counting from 0.

Arrays are the right way to **build a command line** piece by piece:

```bash
opts=(--archive --compress)
[[ $dry_run == true ]] && opts+=(--dry-run)
rsync "${opts[@]}" "$src/" "$dest/"
```

Each option stays one argument even if it contains a space; no `eval` and no unquoted variables are needed.

**Associative arrays** (Bash 4+) map string keys to values and must be declared with `declare -A`:

```bash
declare -A ports=([web]=80 [orders]=8080)
ports[ssh]=22
echo "${ports[orders]}"             # 8080
for name in "${!ports[@]}"; do echo "$name=${ports[$name]}"; done
```

Keys come out in no particular order; pipe to `sort` if order matters. Test for a key with `[[ -v ports[web] ]]`. Arrays cannot be exported to child processes (only strings can live in the environment).

### 4.7 Arithmetic

Bash does integer arithmetic (no fractions) in two forms:

- `$(( expression ))` is an **expansion**: it is replaced by the result. `total=$(( a + b * 2 ))`.
- `(( expression ))` is a **command**: it evaluates and sets the exit status, 0 if the result is non-zero and 1 if it is zero. `(( count++ ))`, `if (( retries > 3 )); then`.

Inside both, variable names do not need `$`, and the operators are C-like: `+ - * / %` (`/` truncates: `7 / 2` is 3), `**` power, `++`, `+=`, comparison `< <= == !=`, logical `&& || !`, and the conditional `a ? b : c`. Numbers starting with `0` are **octal**: `$(( 08 + 1 ))` is an error ("value too great for base"). Strip leading zeros, or write `10#$day`, when working with dates such as `08`. For decimals use `awk` or `bc`, or reconsider whether the script should be Python (C06-L22).

One trap for later: `(( count++ ))` when `count` is 0 evaluates to 0, so the command "fails" with status 1. Under `set -e` (C06-L07) that stops the script. `count=$(( count + 1 ))` never fails.

### 4.8 Command substitution

`$(command)` runs `command` in a subshell and is replaced by its standard output, with **all trailing newlines removed**. Older scripts use backticks, `` `command` ``, which nest badly and treat backslashes strangely; always use `$( )`. Points to remember:

- Quote it like a variable: `today="$(date +%F)"` (in an assignment quotes are optional, but needed everywhere else).
- Only standard output is captured; error messages still reach the terminal unless you redirect `2>&1` inside.
- Trailing newlines vanish, which is usually what you want (`$(hostname)` has no newline), but means you cannot capture output that genuinely ends in blank lines. The trick is to add a sentinel: `out=$(cmd; printf x); out=${out%x}`.
- The exit status of the command is available in `$?` after a plain assignment `v=$(cmd)`. C06-L07 shows where it gets lost.

### 4.9 `printf` instead of `echo`

`echo` looks simple but is not portable or predictable: Bash's `echo` takes `-n` and `-e`, dash's interprets backslashes always and has no `-e`, and `echo "$var"` misbehaves if `$var` is `-n` or `-e`. **`printf`** behaves the same in every shell:

```bash
printf '%s\n' "$value"                     # print any value safely, one per line
printf '%-8s|%5.1f|%03d\n' web 3.14159 7   # web     |  3.1|007
printf '%s\n' "${servers[@]}"              # the format repeats for every argument
printf -v stamp '%(%F %T)T' -1             # Bash: current time into a variable, no date process
printf '%q\n' "$name"                      # shell-quoted form, safe to show names with newlines
```

The format string is single-quoted and contains the `%` placeholders; the data always goes in separate arguments, never into the format (a `%` in data would be interpreted). Use `echo` only for fixed text.

### Key terms

- **Shell variable**: a name and string value inside one shell process.
- **Environment variable**: a variable copied to child processes because it was exported.
- **Positional parameters**: `$1`, `$2`, ..., `$#`, `"$@"`.
- **Parameter expansion**: the `${...}` operators that read and transform a value.
- **ANSI-C quoting**: `$'...'`, a quote form that interprets backslash escapes.
- **Indexed array / associative array**: a list of strings by number / a map of strings by key.
- **Arithmetic expansion / arithmetic command**: `$(( ))` gives a value; `(( ))` gives an exit status.
- **Command substitution**: `$( )`, replaced by a command's output minus trailing newlines.
- **Idempotent**: running it again changes nothing more.

## 5. Architecture and working principles

### 5.1 Where a value lives and how it travels

```text
 script.sh (bash process)
 ┌──────────────────────────────────────────────────────────────────┐
 │ positional:  $1="Receipt 4.CSV"  $#=1  "$@"                      │
 │ shell vars:  dir=receipts  dry_run=false   (readonly LIMIT=100)  │
 │ arrays:      files=( "a b.csv" "-x.csv" )  declare -A seen=(...)  │
 │ exported:    PATH HOME LANG  BB_ENV=staging                      │
 │                                                                  │
 │  "${name,,}"  "${f##*/}"  "${#files[@]}"   <- computed in-process  │
 │  "$(date +%F)"            <- subshell, output captured            │
 │  mv -- "$old" "$new"      <- child: gets argv + exported vars     │
 └──────────────────────────────────────────────────────────────────┘
```

1. Arguments arrive as positional parameters. Copy them into named variables early (`dir=$1`), which documents what they mean.
2. Shell variables and arrays stay inside the process. Parameter expansion transforms them without starting anything.
3. Command substitution starts a subshell and brings back text; it costs a process and loses trailing newlines.
4. External commands receive exactly two things from you: their argv (built from quoted expansions or arrays) and the exported environment.

### 5.2 Working principles

- **Quote every expansion**, including `"${arr[@]}"` and `"$(cmd)"`.
- **Lists go in arrays,** never in space-separated strings.
- **Configuration in, with defaults:** `port=${PORT:-8080}`; required values checked once at the top with `${VAR:?}`.
- **Export only what children need;** lower-case names for script variables.
- **Prefer parameter expansion to `sed`/`cut`/`basename` for single values;** use the external tools for whole files.
- **`printf`, not `echo`,** for anything containing data.
- **End option parsing with `--`** when passing file names that may start with `-`: `mv -- "$old" "$new"`.

## 6. Real-world engineering examples

**The build number that became octal.** A release script computed the next version from a date part with `$(( $(date +%m) + 1 ))`. It worked until August, when `date +%m` returned `08` and Bash refused it ("value too great for base"). Changing to `$(( 10#$(date +%m) + 1 ))` fixed it. Arithmetic on any value that can have a leading zero (months, days, zero-padded build numbers) needs `10#`.

**The deploy that lost its options.** A wrapper built `OPTS="--exclude '*.log' --delete"` and ran `rsync $OPTS src/ dest/`. The single quotes inside the string were passed to rsync literally (quotes from a value are data, C06-L01), so logs were not excluded. Rewriting it as an array, `opts=(--exclude '*.log' --delete)` and `rsync "${opts[@]}" ...`, made each option exactly one argument.

**The environment variable that was never exported.** A team set `HTTPS_PROXY=http://proxy.internal:3128` in a CI step's script and then ran `curl`, which ignored it: the variable was a shell variable, never exported. `export HTTPS_PROXY=...` (or `HTTPS_PROXY=... curl ...` for one command) fixed it. `declare -p HTTPS_PROXY` shows `declare -x` only when it is exported.

## 7. Technical demonstration

Run these on **ubu1** (Bash 5.2). Use an interactive shell or a scratch script; `printargs` from C06-L01 helps.

> **About the outputs:** produced by running these commands with GNU Bash 5.3 in Git Bash on the author's workstation, not yet on ubu1; Bash 5.2 gives the same output for everything shown. 

### 7.1 Taking a path apart

```bash
file="/srv/brewbase-web/releases/2026-11-03_build.42.tar.gz"
echo "${file##*/}"
echo "${file%/*}"
echo "${file%%.*}"
echo "${file%.tar.gz}"
echo "${#file}"
```

```text
2026-11-03_build.42.tar.gz
/srv/brewbase-web/releases
/srv/brewbase-web/releases/2026-11-03_build
/srv/brewbase-web/releases/2026-11-03_build.42
53
```

### 7.2 Case, replacement and substrings

```bash
v="Brewbase Orders"
echo "${v,,} | ${v^^} | ${v// /_} | ${v/Orders/Web} | ${v:0:8} | ${v: -6}"
```

```text
brewbase orders | BREWBASE ORDERS | Brewbase_Orders | Brewbase Web | Brewbase | Orders
```

### 7.3 Defaults and required values

```bash
unset port; echo "${port:-8080} [${port}]"
echo "${port:=8080} [${port}]"
empty=""; echo "[${empty-x}] [${empty:-x}] [${empty+set}] [${empty:+alt}]"
( : "${DB_HOST:?DB_HOST must be set}" ); echo "rc=$?"
```

```text
8080 []
8080 [8080]
[] [x] [set] []
bash: DB_HOST: DB_HOST must be set
rc=1
```

`:-` did not change `port`; `:=` did. For `empty`, the forms without a colon treat "set but empty" as set. The `${DB_HOST:?}` check ran in a subshell `( )` here so it could not end your interactive shell; in a script it ends the script.

### 7.4 Quoting forms and `"$@"`

```bash
printf '%s\n' $'tab:\there' 'single $HOME' "double $((2+2))" 'it'\''s'
set -- "a b" c
printf '<%s>' "$@"; echo
printf '<%s>' "$*"; echo
printf '<%s>' $@;   echo
IFS=,; printf '<%s>\n' "$*"; unset IFS
```

```text
tab:	here
single $HOME
double 4
it's
<a b><c>
<a b c>
<a><b><c>
<a b,c>
```

`set --` replaces the positional parameters of your shell, which is a handy way to experiment. `"$*"` joins with the first character of IFS, so `IFS=,` turned it into a comma-joined string, a neat way to build CSV.

### 7.5 Arrays

```bash
servers=(ubu1 rocky1 "build box")
echo "${#servers[@]} | ${servers[2]} | ${servers[-1]} | ${!servers[*]}"
servers+=(db1)
for s in "${servers[@]}"; do printf '[%s]' "$s"; done; echo
declare -A ports=([web]=80 [orders]=8080)
ports[ssh]=22
for k in "${!ports[@]}"; do echo "$k=${ports[$k]}"; done | sort
```

```text
3 | build box | build box | 0 1 2
[ubu1][rocky1][build box][db1]
orders=8080
ssh=22
web=80
```

### 7.6 Arithmetic, command substitution and printf

```bash
x=7; (( x += 3 )); echo "$x $(( x / 4 )) $(( x % 4 )) $(( 2**10 ))"
echo $(( 08 + 1 ))
echo $(( 10#08 + 1 ))
out=$(printf 'line\n\n\n'); printf '[%s]\n' "$out"
printf '%-8s|%5.1f|%03d\n' web 3.14159 7
```

```text
10 2 2 1024
bash: 08: value too great for base (error token is "08")
9
[line]
web     |  3.1|007
```

### 7.7 Shell versus environment variables

```bash
export SHOWME=1; LOCALONLY=1
bash -c 'echo "child sees: SHOWME=${SHOWME-unset} LOCALONLY=${LOCALONLY-unset}"'
GREETING=hi bash -c 'echo "$GREETING"'; echo "after: ${GREETING-unset}"
declare -p SHOWME LOCALONLY
```

```text
child sees: SHOWME=1 LOCALONLY=unset
hi
after: unset
declare -x SHOWME="1"
declare -- LOCALONLY="1"
```

The child Bash saw only the exported variable. `GREETING=hi` existed for one command only.

### 7.8 readonly in a script

```bash
cat > ro.sh <<'EOF'
readonly BACKUP_ROOT=/srv/backups
BACKUP_ROOT=/tmp
echo "still running"
EOF
bash ro.sh; echo "rc=$?"
bash -e ro.sh; echo "rc=$?"
```

```text
ro.sh: line 2: BACKUP_ROOT: readonly variable
still running
rc=0
ro.sh: line 2: BACKUP_ROOT: readonly variable
rc=1
```

The assignment failed and the value stayed `/srv/backups`, but a plain script carries on. With `bash -e` (errexit, C06-L07) the failed assignment stops the script. `readonly` protects the value; stopping the script is the job of error handling.

### 7.9 Normalising one awkward file name

This is the core of the lab, one step at a time:

```bash
n='Receipt [2026-11-09] --final--.Csv'
n=${n,,};                  printf '%s\n' "$n"
n=${n//[^a-z0-9.]/-};      printf '%s\n' "$n"
while [[ $n == *--* ]]; do n=${n//--/-}; done; printf '%s\n' "$n"
stem=${n%.csv}
while [[ $stem == [-.]* ]]; do stem=${stem#?}; done
while [[ $stem == *[-.] ]]; do stem=${stem%?}; done
printf '%s\n' "$stem.csv"
```

```text
receipt [2026-11-09] --final--.csv
receipt--2026-11-09----final--.csv
receipt-2026-11-09-final-.csv
receipt-2026-11-09-final.csv
```

`[^a-z0-9.]` is a glob bracket expression meaning "one character that is not a lower-case letter, digit or dot". `${n//pattern/-}` replaced every such character. The loops collapse repeated dashes and trim the ends; `#?` and `%?` remove one character from the start or end.

## 8. Hands-on lab

The full lab is in [`../labs/LAB02_A_Filename_Safe_Batch_Renamer/README.md`](../labs/LAB02_A_Filename_Safe_Batch_Renamer/README.md). Summary:

- **Objective:** write `rename-receipts.sh`, which renames a directory of Brewbase receipt exports (names with spaces, brackets, leading dashes and a newline) to a normalised scheme using only parameter expansion, with a `--dry-run` mode.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 60 minutes; no `sudo`.
- **You will:** run `setup.sh` (creates `~/c06-lab02/receipts` with eight awkward names), build the normalising function from section 7.9, add the loop, collision handling and dry run, and run `check.sh`.
- **Validation:** `check.sh` runs your script on fresh fixtures: dry run changes nothing, a real run produces exactly the expected names, a second run changes nothing, an existing target is never overwritten (exit 1), usage errors exit 2, no `sed`/`tr`/`awk`, and ShellCheck is clean.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `release_dir: command not found` | Spaces around `=` | `release_dir=/srv/...` |
| `mv: invalid option -- 'r'` for a file named `-receipt.csv` | The name was taken as options | `mv -- "$old" "$new"` or `./"$name"` |
| A file name with a space becomes two files in a loop | `for f in $(ls)` or an unquoted `$f` | `for f in "$dir"/*` and `"$f"` |
| `${v: -3}` gives the whole value | Written `${v:-3}` (the default operator) | Keep the space: `${v: -3}` |
| `value too great for base` | A leading zero made the number octal | `$(( 10#$n ))` |
| `bad substitution` | Bash syntax under dash (`sh script.sh`), or Bash 3.2 on macOS for `${v,,}` | Run with Bash 4+ |
| Child program ignores a variable you set | Not exported | `export NAME` or `NAME=value cmd` |
| Only the first element of an array is printed | Used `$arr` | `"${arr[@]}"` |
| Associative array behaves like an indexed one, all keys map to 0 | Forgot `declare -A` | Declare before the first assignment |
| `echo "$var"` prints nothing when `var=-n` | `echo` took it as an option | `printf '%s\n' "$var"` |
| Captured output lost its final blank lines | Command substitution strips trailing newlines | Sentinel trick, or write to a file |

**Debugging:** `declare -p var` shows the exact value and attributes (exported, array, readonly) with quoting; `printf '%q\n' "$var"` reveals hidden characters such as `\r` and newlines; `set -x` shows each expansion's result.

**Security note:** a value from a file name, an HTTP request or a CSV field is untrusted text. Quoting keeps it one argument, `--` keeps it from being an option, and never pass it to `eval` or into a `printf` format string.

## 10. Best practices

- Quote every expansion; use arrays for lists and for building command lines.
- `lower_case` script variables, `UPPER_CASE` only for exported configuration; `readonly` for constants.
- Read configuration from the environment with a default (`${VAR:-default}`) and check required settings once at the start (`: "${VAR:?message}"`).
- Use parameter expansion for single values (base names, extensions, case, defaults) and external tools for whole files.
- `printf` with a single-quoted format for anything containing data; `%q` when showing names to people.
- Use `--` before file name arguments that may start with a dash.
- Keep arithmetic in `$(( ))`; use `10#` for values that may have leading zeros.

## 11. Knowledge check

1. **(Multiple choice)** Which line stores the text `Store 4` in `title`? a) `title = "Store 4"` b) `title=Store 4` c) `title="Store 4"` d) `$title="Store 4"`
2. **(Practical)** With `f=/var/log/brewbase/orders-2026-11-03.log.gz`, write expansions that give `orders-2026-11-03.log.gz`, `/var/log/brewbase` and `orders-2026-11-03`.
3. **(Conceptual)** Explain the difference between `${PORT:-8080}` and `${PORT:=8080}`, and between `${PORT:-8080}` and `${PORT-8080}`.
4. **(Scenario)** A wrapper function calls `rsync $*` and fails for a source directory named `Q4 reports`. What should it use instead, and why does that work?
5. **(Practical)** Write a line that stops a script with the message `BB_ENV must be set` when `BB_ENV` is unset or empty, and otherwise does nothing.
6. **(Multiple choice)** A script sets `BB_ENV=staging` (not exported) and then runs `python3 deploy.py`, which reads `os.environ["BB_ENV"]`. What happens? a) Python sees `staging` b) Python raises a KeyError because the variable is not in its environment c) Bash refuses to run Python d) Python sees an empty string
7. **(Practical)** Create an associative array mapping `web`, `orders` and `inventory` to ports 80, 8080 and 8081, add `ssh` 22, and print `name port` lines sorted by name.
8. **(Scenario)** `day=$(date +%d); next=$(( day + 1 ))` fails on the 8th and 9th of every month. Explain and fix.
9. **(Conceptual)** When would you use `$'...'` quoting? Give two examples.

Answers with explanations: [`../exercises/L02_answers.md`](../exercises/L02_answers.md)

## 12. Practical assignment

**Write `service-table.sh`, which prints Brewbase service URLs for one environment.**

**Context.** The platform team wants a quick way to print the URLs of a set of services for a given environment, for runbooks and for pasting into tickets.

**Requirements.**

1. Usage: `BB_ENV=staging ./service-table.sh NAME=PORT ...`, for example `web=80 orders=8080`.
2. `BB_ENV` is **required**: if unset or empty, stop with a clear message (exit status 1 is fine). `BB_DOMAIN` is optional with default `brewbase.test`; `BB_PREFIX` is optional with default empty.
3. With no arguments, print usage to standard error and exit 2. An argument without `=`, with an empty name, or with a port that is not a number from 1 to 65535 prints an error naming the argument (shown safely with `%q`) and exits 2. Ports with leading zeros (`08080`) are accepted as decimal.
4. Store the services in an **associative array** keyed by lower-cased name, and print a table sorted by name: `SERVICE`, `PORT` (right-aligned) and the URL `http://<prefix><name>.<env>.<domain>:<port>/`, then a summary line with the count and the environment in upper case.
5. Use parameter expansion (not `cut`, `sed` or `awk`) to split `NAME=PORT`. `shellcheck` reports nothing.

**Acceptance criteria.**

- `BB_ENV=staging ./service-table.sh Web=80 orders=08080 ssh=22` prints three lines in the order orders, ssh, web, with port 8080 for orders, and `3 service(s) in STAGING`.
- `./service-table.sh a=1` (no `BB_ENV`) stops with a message about `BB_ENV`.
- `BB_ENV=x ./service-table.sh "bad port=abc"` exits 2 and shows `bad\ port=abc`.
- `BB_ENV=dev ./service-table.sh web=99999` exits 2.

Hints (open only after a real attempt): [`../exercises/L02_hints.md`](../exercises/L02_hints.md) · Reference solution (open last): [`../exercises/L02_solution.md`](../exercises/L02_solution.md)

## 13. Lesson summary

- Assignment: `name=value`, no spaces; the right side is expanded but not split or globbed; `readonly` for constants.
- Single quotes: nothing special. Double quotes: `$`, `` ` `` and `\` still work. `$'...'`: backslash escapes become characters.
- `"$@"` forwards arguments exactly; `"$*"` joins them; unquoted forms re-split.
- Parameter expansion: `${v:-d}` `${v:=d}` `${v:?msg}` `${v:+alt}`, `${#v}`, `${v:o:l}`, `${v#p}` `${v##p}` `${v%p}` `${v%%p}`, `${v/p/s}` `${v//p/s}`, `${v,,}` `${v^^}`.
- Shell variables stay in the shell; `export` copies them to children; children never change their parent.
- Indexed arrays `(a b)`, `"${a[@]}"`, `${#a[@]}`; associative arrays need `declare -A`.
- `$(( ))` and `(( ))` are integer arithmetic; `10#` avoids octal surprises.
- `$( )` captures output minus trailing newlines; `printf` beats `echo` for data.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the "Parameters" and "Arrays" pages, and Bash FAQ entries on renaming many files.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "Shell Parameter Expansion" lists every operator in this lesson and a few more.
- [The Linux Command Line (William Shotts)](https://linuxcommand.org/) (William Shotts, LinuxCommand.org): the chapters on strings and numbers and on arrays offer a second set of examples.
