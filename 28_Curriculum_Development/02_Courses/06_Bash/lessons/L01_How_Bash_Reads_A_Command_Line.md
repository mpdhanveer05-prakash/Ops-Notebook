---
id: C06-L01
course: C06
module: C06-M1
title: How Bash reads a command line
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C02-L24, C02-L03]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2 (Ubuntu 24.04) / 5.1 (Rocky 9)", "dash 0.5.12 (/bin/sh on Ubuntu 24.04)", "printargs helper (provided in the lab)"]
diagrams: [C06-D01]
labs: [C06-LAB01]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# How Bash reads a command line

## 1. Lesson introduction

A Brewbase engineer writes a one-line clean-up for the report folder:

```bash
rm $report_dir/*.tmp
```

It works for months. Then someone sets `report_dir="/srv/reports/Q4 drafts"` and the command becomes a request to delete `/srv/reports/Q4` and every file matching `drafts/*.tmp`. Another day `report_dir` is empty and the line becomes `rm /*.tmp`. Nobody changed the command; the *data* changed, and Bash turned the same text into a different list of arguments.

Most "Bash is weird" moments have the same cause: we read a command line as a sentence, while Bash reads it as a recipe that is cut into pieces, expanded in a fixed order, split again and matched against file names before the command ever starts. Once you know the recipe, you can predict exactly which arguments a program will receive, and every quoting rule in the rest of this course becomes logical instead of magical.

**The problem this lesson solves:** you will learn the stages Bash applies to every command line, in order, from tokenising to quote removal; predict the resulting argument list (argv) for awkward input such as spaces, globs and empty variables; check your prediction with `set -x` and a tiny helper; find out *what* will actually run when you type a name (alias, keyword, function, builtin or file on `PATH`); and decide when a script should be written for Bash and when for plain POSIX `sh`.

## 2. Prerequisites

- You have written and run short scripts with variables, `if`, loops and quotes (C02-L24). This lesson does not re-teach that; it explains *why* those rules exist.
- You are comfortable at the prompt with commands, options, arguments, pipes and redirection (C02-L03, C02-L05).
- ubu1 running (rocky1 behaves the same except where noted).

**Self-check:**
1. What is the difference between `rm $f` and `rm "$f"` when `f="old logs.txt"`?
2. What does `$?` contain right after a command finishes?
3. What does `echo *.conf` print in a directory that has no `.conf` files?

If question 3 surprised you, good: this lesson explains it.

## 3. Learning objectives

After this lesson you will be able to:

1. **List** the stages Bash applies to a command line in order, from tokenising to quote removal.
2. **Predict** the words a command receives after expansion, word splitting and globbing, and **verify** the prediction with `set -x`.
3. **Distinguish** builtins, keywords, functions, aliases and external commands and **explain** the lookup order.
4. **Choose** between `bash` and POSIX `sh` for a script and **explain** why `/bin/sh` is `dash` on Ubuntu.

## 4. Conceptual explanation

### 4.1 What a program actually receives

When Bash finally starts a program, it hands the kernel a list of strings called **argv** (argument vector). `argv[0]` is the program name and the rest are its arguments. The program never sees your quotes, your `$` signs or your `*`: it sees only the finished list. `rm` cannot know that `/srv/reports/Q4` and `drafts/*.tmp` were "meant" to be one path; it receives two separate strings.

So every question about Bash quoting is really one question: **what list of strings will this line become?** Throughout the course we answer it with a helper called `printargs` that prints the number of arguments and each one between angle brackets:

```text
$ printargs "a b" c
2: <a b> <c>
```

The lab provides `printargs` as a five-line script, so it behaves exactly like any external program.

### 4.2 Tokens, operators and words

Bash first reads a line and cuts it into **tokens**. There are two kinds:

- **Operators**: control characters that structure the line - `|`, `||`, `&`, `&&`, `;`, `;;`, `(`, `)`, and redirection operators such as `<`, `>`, `>>`, `2>`, `<<`.
- **Words**: everything else, separated by unquoted blanks (spaces and tabs) or operators.

Quotes are processed during this step in one important way: **a quoted blank does not end a word.** `printargs "a b"c` is one word: `a bc`. Quoting is not "putting strings in quotes" as in other languages; it is switching off the special meaning of characters *inside one word*, and a word can mix quoted and unquoted parts.

Bash then recognises **reserved words** (keywords) such as `if`, `then`, `for`, `while`, `case`, `[[`, `{` and `!` when they appear where a command can start. It splits the tokens into **simple commands** (a command name plus arguments and redirections) and **compound commands** (`if`, loops, `{ ...; }`, `( ... )`). Aliases are expanded at this stage too, in interactive shells only (see 4.9).

### 4.3 The expansion order

Each word of a simple command then goes through the expansions, **always in this order**:

| # | Stage | Example input | Becomes |
|---|---|---|---|
| 1 | Brace expansion | `file{A,B}.conf`, `{1..3}` | `fileA.conf fileB.conf`, `1 2 3` |
| 2 | Tilde expansion | `~`, `~ravi` | `/home/you`, `/home/ravi` |
| 3 | Parameter and variable expansion | `$name`, `${name}`, `$1` | the value |
| 4 | Command substitution | `$(hostname)` | the command's output, trailing newlines removed |
| 5 | Arithmetic expansion | `$((3 + 4 * 2))` | `11` |
| 6 | Word splitting | the *unquoted results* of 3, 4 and 5 | several words, split on `IFS` |
| 7 | Pathname expansion (globbing) | unquoted `*`, `?`, `[...]` | matching file names, sorted |
| 8 | Quote removal | `"a b"`, `'x'`, `\$` | `a b`, `x`, `$` |

Stages 2 to 5 happen left to right together in one pass (the manual calls them one step); what matters in practice is that they all happen **before** word splitting and globbing, and that brace expansion happens **first of all**, before variables have values. That last fact explains a classic surprise:

```bash
n=3
echo {1..$n}      # prints {1..3}, not 1 2 3
```

At stage 1 the word is `{1..$n}`, which is not a valid sequence because `$n` is not a number yet, so braces are left alone. Then `$n` becomes `3`, and the result is the literal text `{1..3}`. Use `seq 1 "$n"` or a C-style `for ((i = 1; i <= n; i++))` loop (C06-L04) instead.

### 4.4 Word splitting and IFS

After stages 3-5, Bash looks at the parts of each word that came from an **unquoted** expansion and splits them into separate words wherever it finds a character listed in the **IFS** variable (Internal Field Separator). The default IFS is space, tab and newline. Two rules make splitting predictable:

1. **Only unquoted expansion results are split.** Literal text you typed is never split again (it was already tokenised), and anything inside double quotes is never split.
2. **With the default IFS, runs of blanks count as one separator and leading or trailing blanks disappear.** So `$(echo "one   two")` unquoted becomes two words, `one` and `two`.

And one consequence that catches everyone: **an unquoted expansion that produces an empty string produces no word at all.** `printargs $empty` receives zero arguments; `printargs "$empty"` receives one empty argument. That is why `[ $x = yes ]` fails with `unary operator expected` when `x` is empty: the `[` command receives `= yes ]`.

You can change IFS to split on other characters. With `IFS=:`, the value `root:x:0:0` splits into four words. Non-blank IFS characters behave differently from blanks: each one is a separator by itself, so `a::b` becomes `a`, an empty word, and `b`. Changing IFS for a whole script is a common source of bugs; in C06-L04 you will change it only for a single `read` command, which is the safe way.

### 4.5 Pathname expansion (globbing)

After splitting, every word that contains an unquoted `*`, `?` or `[` is treated as a **pattern** and replaced by the sorted list of matching file names:

| Pattern | Matches |
|---|---|
| `*` | any string, including empty, but not a leading `.` and never `/` |
| `?` | exactly one character |
| `[abc]`, `[a-z]`, `[!0-9]` | one character from (or, with `!` or `^`, not from) the set |

Rules that matter for scripts:

- **Dotfiles are hidden from `*`.** `*` does not match `.env`; you need `.*` or `shopt -s dotglob`. Since Bash 5.2 the option `globskipdots` (on by default) means `.*` never matches `.` and `..`, which earlier versions did.
- **No match means no change.** If nothing matches, Bash leaves the pattern as it is: `rm *.log` in a directory with no logs runs `rm` with the literal argument `*.log`, and `rm` complains that the file does not exist. In a `for f in *.log` loop the body runs once with `f='*.log'`.
- **`shopt -s nullglob`** makes a pattern with no matches expand to nothing. Useful in loops, dangerous with commands that do something different with zero arguments (`ls` with no arguments lists the current directory).
- **`shopt -s failglob`** makes a pattern with no matches an error; the command does not run.
- **Sorting follows the locale.** Results are sorted according to `LC_COLLATE`; in the `C` locale that is byte order (capital letters before lower case), in `en_US.UTF-8` it is closer to dictionary order. Scripts that depend on order should set `LC_ALL=C`.
- **Globbing is not regular expressions.** `*` here means "any string", not "repeat the previous thing" (that is C06-L09).

### 4.6 Quote removal

Finally, Bash removes the quote characters that were not themselves produced by an expansion. `"a b"` becomes `a b`, `'*'` becomes `*`, `\$HOME` becomes `$HOME`. Quotes that came *out of* a variable are just characters: if `q='"x y"'`, then `printargs $q` receives two arguments, `<"x> <y">`, because quotes inside a value are data, not syntax. People who try to "store quotes in a variable" to fix splitting meet this rule; the real fix is arrays (C06-L02).

### 4.7 The three quoting tools, viewed through the pipeline

| Written as | Stages switched off inside it |
|---|---|
| `'single'` | All of them: no expansion of any kind, no splitting, no globbing |
| `"double"` | Brace, tilde, splitting and globbing; `$`, `` ` `` and `\` keep working, so variables and `$( )` still expand |
| `\x` | The special meaning of the one next character |

This is why "always double-quote your expansions" is the main rule of Bash scripting: `"$var"` still gets the value but skips stages 6 and 7, the two that turn data into extra arguments.

### 4.8 Watching the pipeline: `set -x` and PS4

You do not have to guess what a line became. `set -x` (xtrace) makes Bash print every simple command **after** all expansions, just before running it, prefixed with the value of **PS4** (default `+ `). Bash re-quotes the words in the trace so you can see the boundaries: `printargs Hello, Ada Lovelace` in a trace means three words, while `greet 'Ada Lovelace'` means one word containing a space. `set +x` switches tracing off; `bash -x script.sh` traces a whole script without editing it.

PS4 is expanded every time it is printed, so it can carry context. A widely used setting:

```bash
PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '
```

prints the file name, line number and current function in front of every traced command. Use single quotes so the variables are expanded at trace time, not when PS4 is assigned. C06-L06 builds a whole debugging routine on this.

### 4.9 What runs when you type a name: lookup order

After expansion, the first word is the command name. Bash decides what it refers to in this order:

1. **Alias** - a text substitution such as `alias ll='ls -l'`, applied while the line is tokenised. Aliases are expanded only in interactive shells unless a script runs `shopt -s expand_aliases`, which is why an alias from your `.bashrc` "does not exist" inside a script.
2. **Keyword** (reserved word) - `if`, `for`, `while`, `[[`, `time`, `!`. Keywords are syntax, so they are recognised before anything else that runs.
3. **Function** - defined in the current shell with `name() { ...; }`.
4. **Builtin** - a command implemented inside Bash itself: `cd`, `echo`, `printf`, `test`, `[`, `read`, `export`, `type`.
5. **External command** - a file found by searching the directories in **PATH** from left to right. Bash remembers where it found each command in a **hash table**, so later lookups skip the search.

A name containing a slash (`./deploy.sh`, `/usr/bin/echo`) skips all of this and runs that exact file.

`type` shows the answer; `type -a` shows every candidate in order, and `type -t` prints just the kind (`alias`, `keyword`, `function`, `builtin` or `file`):

```text
$ type -a echo
echo is a shell builtin
echo is /usr/bin/echo
echo is /bin/echo
```

On Ubuntu 24.04 `/bin` is a symbolic link to `/usr/bin`, so the same file appears twice because both directories are in PATH. The builtin always wins: `echo hello` never starts `/usr/bin/echo`.

Why builtins exist at all:

- **Some commands must change the shell itself.** `cd` changes the current directory of the shell process; an external program could only change its own directory and then exit. `export`, `read`, `source`, `set` and `exit` are builtins for the same reason.
- **Speed.** `echo`, `printf`, `test` and `[` exist both as builtins and as files (`/usr/bin/[` is a real program). The builtin avoids starting a process, which matters in a loop that runs thousands of times. The external versions exist for programs that are not shells, for example `find -exec test -s {} \;`.
- **`[[` is not `[`.** `[` is a builtin command whose last argument must be `]`; its arguments go through word splitting and globbing like any command, which is why `[ $x = yes ]` breaks on empty values. `[[` is a keyword: Bash parses it specially and does **not** split or glob inside it. C06-L03 compares them in detail.

Tools for controlling lookup:

| You write | Effect |
|---|---|
| `\ls` or `'ls'` | Quoting any part of the name skips alias expansion |
| `command ls` | Skips aliases and functions; runs the builtin or the PATH file |
| `builtin echo` | Runs only the builtin (used inside a function that wraps it) |
| `command -v name` | Prints how `name` would be resolved; exit status 1 if not found (the portable way to test whether a tool is installed) |
| `hash` | Shows the remembered paths; `hash -r` forgets them (needed after you move a program to another PATH directory in the same shell) |

### 4.10 Shells compared: which one is reading your script?

The rules above are Bash's. Other shells share most of them because they all follow the POSIX shell standard, but they differ in the details that scripts trip over.

| Shell | Where you meet it | Notes for scripts |
|---|---|---|
| **Bash 5.2** | Interactive shell and `/bin/bash` on Ubuntu 24.04 (Bash 5.1 on Rocky 9) | Arrays, `[[ ]]`, `{1..3}`, `$'...'`, `mapfile`, `local`, `pipefail`; the language of this course |
| **dash** | `/bin/sh` on Ubuntu and Debian | Small and fast, close to plain POSIX; no arrays, no `[[ ]]`, no brace expansion; its `echo` interprets backslashes |
| **sh on Rocky Linux** | `/bin/sh` is a link to `bash` | Bash in POSIX mode: most Bash features still work, so a wrong `#!/bin/sh` script "works" on Rocky and breaks on Ubuntu |
| **zsh** | Default interactive shell on macOS since 10.15 | Does **not** word-split unquoted variables by default, and arrays start at 1; an unquoted `$var` that is harmless in zsh is a bug in Bash |
| **Bash 3.2** | `/bin/bash` on macOS, frozen at that version for licensing reasons | No associative arrays, no `mapfile`, no `${var,,}`; a script that must also run on a Mac has to stay inside Bash 3.2 or require a newer Bash from Homebrew |
| **BusyBox ash** | `/bin/sh` in Alpine-based containers | POSIX plus a few extensions; often there is no `bash` at all unless the image installs it |

**Why is `/bin/sh` dash on Ubuntu?** Ubuntu (from 6.10) and later Debian switched `/bin/sh` from Bash to dash because dash starts faster and uses less memory, and the system runs a very large number of short `sh` scripts during boot and package installation. A deliberate side effect: scripts that start with `#!/bin/sh` must really be POSIX instead of quietly depending on Bash.

**POSIX `sh` or Bash?** The rule for this course:

- Write **Bash** (`#!/usr/bin/env bash`) for almost all operations scripts. Bash is installed on every mainstream server distribution, and arrays, `[[ ]]` and `pipefail` prevent whole classes of bugs.
- Write **POSIX `sh`** (`#!/bin/sh`, checked with `shellcheck -s sh`) only when the script must run where Bash may not exist: container entrypoints for Alpine or other minimal images, initramfs hooks, embedded devices, or installers that run before anything else is installed. Then avoid every Bash feature, and test under `dash` or `busybox sh`, not under Bash.
- **Never** write Bash features in a file that starts with `#!/bin/sh`. It works on Rocky (where `sh` is Bash) and fails on Ubuntu (where it is dash), the hardest kind of bug to see.
- Running a script as `sh script.sh` ignores the shebang and uses dash on Ubuntu. Run scripts as `./script.sh` or `bash script.sh`.

### Key terms

- **argv**: the list of strings a program receives; the only thing that matters about a command line in the end.
- **Token / operator / word**: the pieces of a line after the first cut; operators structure the line, words become arguments.
- **Expansion**: replacing braces, tildes, parameters, command substitutions and arithmetic with text.
- **Word splitting**: cutting unquoted expansion results at IFS characters.
- **IFS**: the variable listing separator characters, by default space, tab and newline.
- **Globbing (pathname expansion)**: replacing unquoted patterns with matching file names.
- **Quote removal**: the final stage that deletes syntactic quotes.
- **xtrace**: `set -x`, printing each command after expansion with the PS4 prefix.
- **Builtin, keyword, function, alias, external command**: the five things a command name can resolve to; lookup order alias, keyword, function, builtin, PATH.
- **POSIX sh**: the standard shell language; dash and BusyBox ash implement it with few extensions.

## 5. Architecture and working principles

### 5.1 The expansion pipeline

```mermaid
%% C06-D01 Bash expansion pipeline from input line to argv
%% Used in: C06-L01. Alt text: A top-to-bottom flowchart. An input line is tokenised, parsed and brace-expanded; then tilde, parameter, command and arithmetic expansions run. Only unquoted expansion results are word-split on IFS; words with unquoted glob characters are pathname-expanded; quotes are removed; redirections are set up; the command name is looked up as alias, keyword, function, builtin or PATH file, and the argument list is handed to it.
flowchart TD
    A["Input line<br/>rm $dir/*.tmp 2>/dev/null"] --> B["1 Tokenise<br/>operators and words;<br/>quoted blanks stay inside a word"]
    B --> C["2 Parse<br/>keywords, simple and compound commands;<br/>aliases (interactive shells only)"]
    C --> D["3 Brace expansion<br/>file{A,B} becomes fileA fileB"]
    D --> E["4 Tilde, parameter, command substitution,<br/>arithmetic - one pass, left to right"]
    E --> F{"Result came from an<br/>UNQUOTED expansion?"}
    F -->|"yes"| G["5 Word splitting on IFS<br/>empty result = no word"]
    F -->|"no: quoted or literal"| H
    G --> H{"Unquoted * ? or [<br/>in the word?"}
    H -->|"yes"| I["6 Pathname expansion<br/>sorted matches; no match keeps the pattern<br/>(nullglob / failglob change this)"]
    H -->|"no"| J
    I --> J["7 Quote removal"]
    J --> K["8 Redirections performed<br/>2>/dev/null attached to the command"]
    K --> L["9 Look up the first word<br/>alias, keyword, function, builtin, PATH (hash)"]
    L --> M["argv handed to the builtin<br/>or to a new program via execve()"]
```

*Figure C06-D01: Bash expansion pipeline from input line to argv.*

How to read it:

1. Bash tokenises the line into operators (such as `2>`) and words, keeping quoted blanks inside words.
2. It parses the structure, recognising keywords and, in interactive shells, aliases.
3. Brace expansion runs first, before any variable has a value.
4. Tilde, parameter, command and arithmetic expansions run in one left-to-right pass.
5. Only results of unquoted expansions are split on IFS; an empty unquoted result disappears completely.
6. Words with unquoted glob characters are replaced by the sorted matching names, or kept as they are when nothing matches (unless `nullglob` or `failglob` is set).
7. Syntactic quotes are removed.
8. Redirections are performed. Their targets are expanded too, but a target that would become several words is an error (`ambiguous redirect`).
9. The first word is looked up, and the final list is handed to a builtin or, through the kernel's `execve()` system call, to a new program.

*Alt text: A top-to-bottom flowchart. An input line is tokenised, parsed and brace-expanded; then tilde, parameter, command and arithmetic expansions run. Only unquoted expansion results are word-split on IFS; words with unquoted glob characters are pathname-expanded; quotes are removed; redirections are set up; the command name is looked up as alias, keyword, function, builtin or PATH file, and the argument list is handed to it.*

### 5.2 Working principles

- **Think in argv.** Before running a line that deletes, moves or deploys, ask "what list of strings will this become?" When unsure, put `printargs` (or `echo`) in front of it and look.
- **Quote expansions by default:** `"$var"`, `"$(cmd)"`, `"${arr[@]}"`. Leave one unquoted only when you *want* splitting or globbing and can say why.
- **Patterns unquoted, data quoted.** `"$dir"/*.tmp` keeps the directory as data and still lets `*` glob.
- **Decide what happens when nothing matches.** Use `nullglob` in loops, or test `[[ -e $f ]]` inside them.
- **Name the interpreter honestly.** Bash features need a Bash shebang and must be run by Bash.

## 6. Real-world engineering examples

**The clean-up that met a space.** A team's nightly job ran `rm -rf $BUILD_ROOT/$branch` to delete old build folders. It worked until a developer created a branch from a ticket title, `fix login page`. The line became `rm -rf /builds/fix login page`: three arguments, one of which, `login`, was a relative path in the job's working directory. The fix was two pairs of quotes and a guard, `rm -rf "${BUILD_ROOT:?}/${branch:?}"` (the guard is explained in C06-L07). Reading the line as argv shows the bug instantly; reading it as English hides it.

**The entrypoint that only worked on one base image.** An image built on Debian ran its entrypoint with `#!/bin/sh` and used `[[ ]]` and arrays. It had been tested on a Rocky-based image, where `sh` is Bash, and failed on Debian with `[[: not found`. Moving to an Alpine image later would have broken it again with BusyBox `ash`. The team rewrote the 40-line entrypoint in plain POSIX `sh`, ran `shellcheck -s sh` on it in CI and tested it under `dash` - the right choice for a script whose job is to run in minimal images.

**The alias that was not there.** An engineer's interactive shell had `alias kubectl='kubectl --context=staging'`. A script that "worked when typed" deployed to whatever context was the default, because aliases are not expanded in scripts. `type -a kubectl` in the script would have shown only the PATH file. Explicit flags in scripts, never aliases, is the lesson.

## 7. Technical demonstration

These commands run on **ubu1** (Ubuntu 24.04, Bash 5.2). Create the `printargs` helper first; it is a POSIX `sh` script so that it also works when called from dash:

```bash
mkdir -p ~/bin ~/l01 && cd ~/l01
cat > ~/bin/printargs <<'EOF'
#!/bin/sh
# printargs - show exactly which arguments a command received
printf '%d:' "$#"
for a in "$@"; do printf ' <%s>' "$a"; done
printf '\n'
EOF
chmod +x ~/bin/printargs
export PATH="$HOME/bin:$PATH"
touch a.txt b.txt "c d.txt" notes.md .env
export LC_ALL=C     # byte-order sorting, so your glob output matches the lesson
```

> **About the outputs:** they were produced by running these exact commands with GNU Bash 5.3 and dash in Git Bash on the author's workstation, with `LC_ALL=C`, not yet on ubu1. Bash 5.2 on ubu1 gives the same results for everything shown here; your home directory path will differ.

### 7.1 Splitting and empty values

```bash
name="Ada Lovelace"; empty=""
printargs $name
printargs "$name"
printargs $empty "$empty"
```

```text
2: <Ada> <Lovelace>
1: <Ada Lovelace>
1: <>
```

The third line shows the rule that breaks `[ ]` tests: the unquoted empty variable vanished, the quoted one became an empty argument.

### 7.2 Globs, matching and not matching

```bash
pat="*.txt"
printargs *.txt
printargs "*.txt" $pat
printargs *.log
printargs .*
```

```text
3: <a.txt> <b.txt> <c d.txt>
4: <*.txt> <a.txt> <b.txt> <c d.txt>
1: <*.log>
1: <.env>
```

`c d.txt` stayed one argument: globbing produces whole file names and never splits them. `$pat` unquoted is first split (nothing to split) and then globbed. `*.log` matched nothing, so the pattern itself was passed. `.*` matched only `.env` because Bash 5.2 skips `.` and `..` (`globskipdots`); on Bash 5.1 (rocky1) you also see `<.> <..>`.

Now change the no-match behaviour:

```bash
shopt -s nullglob;  printargs *.log; shopt -u nullglob
shopt -s failglob;  printargs *.log; shopt -u failglob
shopt -s dotglob;   printargs *;     shopt -u dotglob
```

```text
0:
bash: no match: *.log
5: <.env> <a.txt> <b.txt> <c d.txt> <notes.md>
```

With `failglob` the command did not run at all. In a script (a non-interactive shell) a `failglob` error also abandons the rest of that line.

### 7.3 Brace, tilde, command substitution and arithmetic

```bash
printargs {1..3} file{A,B}.conf
printargs ~ '~' "~"
printargs $(echo "one   two") "$(echo "one   two")"
printargs $((3 + 4 * 2))
n=3; echo {1..$n}
```

```text
5: <1> <2> <3> <fileA.conf> <fileB.conf>
3: </home/learner> <~> <~>
3: <one> <two> <one   two>
1: <11>
{1..3}
```

Tilde expansion only happens unquoted. The unquoted `$( )` result was split and its extra spaces were lost; the quoted one was kept exactly. `{1..$n}` stayed literal because brace expansion ran before `$n` had a value.

### 7.4 IFS and quotes inside values

```bash
IFS=:; line="root:x:0:0"; printargs $line; v="a::b"; printargs $v; unset IFS
q='"x y"'; printargs $q
printargs "a b"c "$HOME"x '$HOME' \$HOME
```

```text
4: <root> <x> <0> <0>
3: <a> <> <b>
2: <"x> <y">
4: <a bc> </home/learnerx> <$HOME> <$HOME>
```

`unset IFS` restores the default behaviour. With a non-blank IFS, two separators in a row produce an empty field. Quotes stored in a value are ordinary characters. A word can mix quoted and unquoted parts.

### 7.5 Tracing with `set -x` and PS4

Save this as `trace-demo.sh`:

```bash
#!/usr/bin/env bash
PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '
greet() {
  local who=$1
  printargs "Hello," $who
}
set -x
greet "Ada Lovelace"
set +x
echo "finished"
```

```bash
bash trace-demo.sh
```

```text
+ trace-demo.sh:8:main: greet 'Ada Lovelace'
+ trace-demo.sh:4:greet: local 'who=Ada Lovelace'
+ trace-demo.sh:5:greet: printargs Hello, Ada Lovelace
3: <Hello,> <Ada> <Lovelace>
+ trace-demo.sh:9:main: set +x
finished
```

The trace shows the bug before you read the code: on line 5 the name arrived as two separate words. Run `shellcheck trace-demo.sh` and it reports `SC2086 (info): Double quote to prevent globbing and word splitting` for line 5, the same diagnosis.

### 7.6 What will run?

```bash
type -a echo printf [ [[ ls cd
type -t if; type -t printargs
bash -c 'echo() { builtin echo "[fn] $*"; }; echo hi; command echo plain; type -t echo'
alias ll='ls -l'; type ll; bash -c 'type ll'
hash
```

```text
echo is a shell builtin
echo is /usr/bin/echo
echo is /bin/echo
printf is a shell builtin
printf is /usr/bin/printf
printf is /bin/printf
[ is a shell builtin
[ is /usr/bin/[
[ is /bin/[
[[ is a shell keyword
ls is /usr/bin/ls
ls is /bin/ls
cd is a shell builtin
keyword
file
[fn] hi
plain
function
ll is aliased to `ls -l'
bash: line 1: type: ll: not found
hits    command
   1    /usr/bin/ls
```

The function named `echo` beat the builtin; `command echo` skipped the function. The alias exists in your interactive shell and not in the child `bash -c`, which behaves like a script. (`hash` output depends on what you have run; on a fresh shell it may say `hash: hash table empty`.)

### 7.7 The same lines under dash

```bash
dash -c 'printargs {1..3}; echo -e "x\ty"; name="Ada Lovelace"; printargs ${name// /_}'
ls -l /bin/sh
```

```text
1: <{1..3}>
-e x	y
dash: 1: Bad substitution
lrwxrwxrwx 1 root root 4 Mar 31  2024 /bin/sh -> dash
```

No brace expansion; dash's `echo` does not know `-e` (it prints it) but interprets `\t` anyway; Bash's pattern substitution is not POSIX, so dash stops with an error. The date on the symbolic link will differ on your VM. On rocky1, `ls -l /bin/sh` shows `/bin/sh -> bash`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB01_Predict_Then_Run/README.md`](../labs/LAB01_Predict_Then_Run/README.md). Summary:

- **Objective:** predict the exact argument list of 20 provided command lines (spaces, globs, empty variables, nested substitutions), then check with `printargs` and `set -x`; predict five of them again under dash.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 45 minutes; no `sudo`.
- **You will:** run `setup.sh` (creates `~/c06-lab01` with `printargs`, a sandbox and the lines), write `predictions.txt` before running anything, then run, compare and explain every miss in `misses.md`.
- **Validation:** `check.sh` runs every line with Bash (and lines 16-20 with dash) and needs at least 17 of 20 Bash predictions right plus an explanation for each miss.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `[: =: unary operator expected` | Unquoted empty variable in `[ $x = yes ]` disappeared | `[ "$x" = yes ]`, or `[[ $x == yes ]]` |
| `rm: cannot remove '*.log': No such file or directory` | No file matched, so the pattern was passed literally | Check first, or `shopt -s nullglob` in a loop |
| A loop runs once with `f='*.csv'` | Same: no match | `shopt -s nullglob` or `[[ -e $f ]] \|\| continue` |
| A path with a space became two arguments | Unquoted expansion was word-split | Quote it: `"$path"` |
| `ambiguous redirect` | A redirection target expanded to zero or several words | Quote it: `> "$logfile"`; check it is set |
| `{1..$n}` printed literally | Brace expansion runs before variables | `seq 1 "$n"` or `for ((i=1; i<=n; i++))` |
| Alias "not found" in a script | Aliases are not expanded in non-interactive shells | Write the full command or a function |
| `[[: not found`, `Bad substitution`, `Syntax error: "(" unexpected` | A Bash script run by dash (`sh script.sh` or `#!/bin/sh`) | `#!/usr/bin/env bash` and `./script.sh` |
| A program you just installed still runs the old version | Bash's hash table remembers the old path | `hash -r` |
| Glob order differs between machines | Locale collation | `LC_ALL=C` in the script |

**Debugging routine for "why did it get these arguments?":** put `printargs` in front of the command, or run the section with `set -x`; read the `+` line word by word; then ask which stage of the pipeline produced the surprise.

**Security note:** an unquoted variable that comes from outside (a file name, an HTTP header, a CSV field) can inject extra arguments, including options such as `-rf`. Quote expansions and end option lists with `--` (`rm -- "$f"`) when names might start with a dash.

## 10. Best practices

- Quote every expansion unless you can explain why it must not be quoted.
- Keep globs outside quotes and data inside: `"$dir"/*.log`.
- Use `[[ ]]` in Bash scripts and `[ ]` with quoted operands in POSIX `sh`.
- Use `set -x` with an informative PS4 before you start guessing.
- Use `command -v tool` to check for dependencies; never parse `which`.
- Choose the interpreter on purpose: Bash with `#!/usr/bin/env bash` by default; POSIX `sh` only for minimal images, tested under dash, linted with `shellcheck -s sh`.
- Never rely on aliases or interactive settings in scripts.
- Set `LC_ALL=C` when output order or byte-exact comparison matters.

## 11. Knowledge check

1. **(Multiple choice)** In which order does Bash apply these stages? a) globbing, word splitting, parameter expansion b) parameter expansion, word splitting, globbing c) word splitting, parameter expansion, globbing d) brace expansion after globbing
2. **(Practical)** With `f=""`, how many arguments does `printargs $f "$f" ''` receive, and what are they?
3. **(Scenario)** `for log in /var/log/brewbase/*.gz; do zcat "$log"; done` prints `gzip: /var/log/brewbase/*.gz: No such file or directory` on a new server. Explain why and give two fixes.
4. **(Conceptual)** Why is `cd` a builtin and not a program in `/usr/bin`, while `printf` is both?
5. **(Multiple choice)** You type `ls` and get colours, but a script running `ls` gets none. The most likely reason: a) the script uses dash b) `ls` is an alias in your interactive shell c) the hash table is stale d) PATH differs
6. **(Practical)** Write the command that shows every meaning `test` has in your shell, in lookup order, and state which one runs.
7. **(Scenario)** A colleague's entrypoint starts with `#!/bin/sh` and uses `[[ $MODE == prod ]]`. It works in the Rocky-based image and fails in the Ubuntu-based one. Explain, and give the two correct ways to fix it.
8. **(Practical)** Predict the output of `n=2; printargs {a,b}$n "$(echo "x  y")" $(echo "x  y")` and verify it with `set -x`.
9. **(Conceptual)** What does a `+` line printed by `set -x` show, and how do you make it include line numbers?

Answers with explanations: [`../exercises/L01_answers.md`](../exercises/L01_answers.md)

## 12. Practical assignment

**Write `argv-report.sh`, a teaching tool that explains a command line.**

**Context.** The Brewbase team wants a small tool new hires can use to see what a line will really pass to a program before they run it in production.

**Requirements.**

1. `argv-report.sh` is a Bash script that takes a command line as **one** argument, for example `./argv-report.sh 'rm $dir/*.tmp'`, and runs it with the first word replaced by `printargs` (so nothing is executed for real), inside a directory given by `-C DIR` (default: the current directory).
2. It prints the line with `set -x`-style tracing, then the argument list, one per line, numbered, with each argument between `<` and `>`.
3. It warns on standard error when the line contains an unquoted `$` expansion (a simple text check is enough: a `$` that is not inside double or single quotes; you may handle only simple cases) and suggests quoting.
4. It exits 2 with a usage message if no line is given, and 0 otherwise.
5. `shellcheck argv-report.sh` reports nothing.

**Acceptance criteria.**

- `./argv-report.sh 'rm "$HOME"/*.nothing'` lists `1 <$HOME expanded>/*.nothing` (no match) and gives no warning.
- `./argv-report.sh 'rm $f'` with `f="a b"` exported lists two arguments and prints a warning.
- No file is deleted or changed when you try `rm`, `mv` or `cp` lines.
- `./argv-report.sh` without arguments prints usage to standard error and exits 2.

Hints (open only after a real attempt): [`../exercises/L01_hints.md`](../exercises/L01_hints.md) · Reference solution (open last): [`../exercises/L01_solution.md`](../exercises/L01_solution.md)

## 13. Lesson summary

- A program receives only **argv**, a list of strings; quoting exists to control that list.
- Bash tokenises, parses, then expands in order: **brace, tilde/parameter/command/arithmetic, word splitting, globbing, quote removal**.
- **Only unquoted expansions are split and globbed**; an unquoted empty expansion produces no word at all.
- Globs: `*` skips dotfiles; no match keeps the pattern unless `nullglob` or `failglob`; order follows the locale.
- `set -x` with a PS4 such as `'+ ${BASH_SOURCE##*/}:${LINENO}: '` shows the expanded command.
- Command lookup: **alias, keyword, function, builtin, PATH** (remembered in the hash table); inspect with `type -a`, bypass with `command` and `builtin`.
- `/bin/sh` is dash on Ubuntu and Bash on Rocky; write Bash for operations scripts and real POSIX `sh` only where Bash may be missing.

## 14. Further learning

Optional. Our lesson is complete without these.

- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): the "Shell Expansions" and "Command Search and Execution" sections are the authoritative version of this lesson's pipeline.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the "Arguments" and "Quotes" pages and the Pitfalls list are full of argv puzzles.
- [ShellCheck (shell script linter)](https://www.shellcheck.net/) (Vidar Holen): paste a line and read the wiki page for each warning code.
- [explainshell](https://explainshell.com/) (Idan Kamara): splits a command line into words and matches each option to its manual page.
