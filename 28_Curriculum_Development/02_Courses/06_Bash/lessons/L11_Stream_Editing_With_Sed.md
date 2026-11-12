---
id: C06-L11
course: C06
module: C06-M4
title: Stream editing with sed
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C06-L10]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU sed 4.9 (Ubuntu 24.04) / 4.8 (Rocky 9)", "GNU grep, diff", "ShellCheck"]
diagrams: []
labs: [C06-LAB11]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Stream editing with sed

## 1. Lesson introduction

Brewbase is about to share a week of orders-api logs with an outside consultant. Legal has one condition: no customer email addresses, no payment card numbers and no access tokens may leave the company. The logs are 3 GB. Nobody is going to open them in an editor.

The same week, the team needs to change `workers` from 2 to 4 in the orders-api config on twelve servers - and add a `timeout` setting where it is missing - without breaking the files and without creating duplicate lines if the script runs twice.

Both jobs are **stream edits**: read text, change it by rule, write it out. `sed` (the *stream editor*) has done exactly that on every Unix-like system since the 1970s. It reads input line by line, applies a short script of editing commands, and prints the result, so it handles files of any size and fits in pipelines next to grep and cut.

**The problem this lesson solves:** you will use sed to substitute, delete, print and insert lines selected by number or pattern; edit configuration files in place safely and idempotently; avoid the GNU-vs-BSD differences that break scripts on macOS; and recognise when sed is the wrong tool - YAML, JSON, and anything across a fleet.

## 2. Prerequisites

- Regular expressions, BRE vs ERE, capture groups (C06-L09).
- grep, pipelines and exit statuses (C06-L10).
- Quoting and variables in scripts (C06-L02, C06-L03).
- INI-style configuration files with sections and `key = value` lines (seen in C02-L11 and C02-L21).

**Self-check:** what does `grep -E '^port *='` match? (Lines that start with `port`, optional spaces, then `=`.)

## 3. Learning objectives

By the end of this lesson you can:

1. Substitute, delete and print lines with sed using addresses, ranges, flags and capture groups.
2. Edit configuration files in place safely and idempotently, keeping a backup.
3. Explain GNU vs BSD sed differences that break portable scripts.
4. Decide when a task needs a structured-data tool (jq, yq, a config manager) instead of sed.

## 4. Conceptual explanation

### 4.1 How sed works

sed keeps one line at a time in a buffer called the **pattern space**. For each input line it:

1. reads the line into the pattern space (without its newline);
2. runs every command of the script, top to bottom, on the pattern space - commands may change it, delete it or print it;
3. at the end of the script, prints the pattern space (unless `-n` was given) and moves on to the next line.

A sed **script** is one or more commands, separated by `;` or newlines, passed with `-e 'script'`, as the first argument, or from a file with `-f file.sed`. Each command can be preceded by an **address** that selects which lines it applies to. Without an address a command applies to every line.

### 4.2 Substitution: `s/regex/replacement/flags`

The command you will use 90% of the time:

```text
s/old/new/        replace the first match on each line
s/old/new/g       replace every match on the line (global)
s/old/new/2       replace only the 2nd match; 2g = the 2nd and all later ones
s/old/new/I       case-insensitive match (GNU)
s/old/new/p       print the line if a substitution happened (useful with -n)
```

The regex is **BRE** by default; `sed -E` switches to **ERE**, which you should prefer for the same reasons as `grep -E`. In the replacement:

- `\1` ... `\9` insert the text matched by group 1-9;
- `&` inserts the whole match (`s/[0-9]+/<&>/` wraps numbers in angle brackets);
- a literal `&`, `\` or delimiter must be escaped: `\&`, `\\`, `\/`.

**Alternative delimiters.** Any character after `s` becomes the delimiter. Paths are full of slashes, so `s|/usr/local|/opt|` is easier to read than `s/\/usr\/local/\/opt/`. Choose a character that cannot occur in your data.

### 4.3 Addresses and ranges

| Address | Selects |
|---|---|
| `5` | line 5 |
| `$` | the last line |
| `/regex/` | lines matching the regex |
| `3,7` | lines 3 to 7 |
| `/start/,/end/` | from a line matching `start` to the next line matching `end`, inclusive (repeats if `start` matches again) |
| `/start/,$` | from `start` to the end of input |
| `addr!` | lines *not* selected by addr |

Ranges are how sed handles **sections**: `/^\[database\]/,/^\[/` covers the `[database]` header up to and including the next section header. A command limited to that range changes `port` in `[database]` and leaves `port` in `[server]` alone.

### 4.4 Printing, deleting, inserting

- **`-n` with `p`**: `-n` turns off automatic printing; `p` prints explicitly. `sed -n '10,20p'` prints lines 10-20; `sed -n '/ERROR/p'` behaves like grep.
- **`d`** deletes the pattern space and starts the next cycle: `sed '/^#/d; /^$/d'` removes comments and blank lines.
- **`i\`, `a\`, `c\`** insert text before the line, append text after it, or change (replace) the whole line. GNU sed also accepts the one-line form `a text`; the portable form puts the text on the next line after `a\`.
- **`q`** quits: `sed 5q` prints the first five lines, like `head -n 5`.

### 4.5 In-place editing with `-i`

By default sed writes to standard output and never changes the file. `-i` edits "in place": sed writes the result to a temporary file in the same directory and then renames it over the original. Consequences you should know:

- The file gets a **new inode**. Hard links to the old file keep the old content, and ownership/permissions are copied by GNU sed, but a symlinked file is replaced by a regular file unless you use `--follow-symlinks` (GNU).
- **Backups:** `-i.bak` keeps the original as `file.bak`. Use it whenever a mistake would hurt.
- **No undo.** A wrong regex with `-i` and no backup destroys data. Run without `-i` first and `diff` the output.

### 4.6 GNU vs BSD sed

macOS and the BSDs ship a different sed. Scripts written on Linux often break there:

| Feature | GNU sed (Linux) | BSD sed (macOS) |
|---|---|---|
| In place, no backup | `sed -i 's/a/b/' f` | `sed -i '' 's/a/b/' f` (empty suffix is a separate, required argument) |
| In place with backup | `sed -i.bak ...` | `sed -i.bak ...` - **the one form both accept** |
| ERE | `-E` (also `-r`) | `-E` |
| `I` flag, `\b`, `\+`, `\t` in regex | yes | no / partly |
| One-line `a text` | yes | needs `a\` and a newline |

On Linux servers this rarely matters; for scripts that also run on developer Macs, use `-E`, `-i.bak`, POSIX classes and the multi-line `a\` form - or require GNU sed (`gsed` from Homebrew) explicitly.

### 4.7 Idempotent edits

An **idempotent** edit leaves the file in the same state whether it runs once or ten times. Configuration scripts must be idempotent, because they are re-run after failures and on machines in unknown states. The pattern for "make sure `key = value` is set":

1. If the key exists (in the right section), **change** it with `s///`.
2. If it does not, **add** it (after the section header, or at the end).
3. Never blindly append: running `echo 'workers = 4' >> app.ini` twice creates two lines, and which one wins depends on the program reading the file.

Checking first (`grep -q`) and then choosing between "change" and "add" is the core of every configuration-management tool; C14 (Ansible) does the same with `lineinfile` and much more care.

### 4.8 Redacting secrets and personal data

Before logs leave a system - to a vendor, a ticket, a chat channel - remove what should not travel: email addresses, tokens, passwords, card numbers, sometimes IP addresses. A sed redaction filter is a list of substitutions that replace sensitive values with a marker such as `[REDACTED-EMAIL]`. Rules for writing one:

- Replace with a **label**, not an empty string, so readers know something was there.
- Keep the **context word** (`Bearer`, `password=`) and replace only the value.
- Test with **tricky samples** (mixed case, plus signs in addresses, numbers with spaces or dashes) *and* with lines that must stay unchanged (order IDs, timestamps, IPs if they are allowed).
- Redaction by pattern is a safety net, not a guarantee. The real fix is not logging secrets in the first place (C17 covers application logging).

### 4.9 Where sed stops

sed sees lines, not structure:

- **YAML and JSON** are trees. `sed 's/image: .*/image: orders-api:1.5/'` changes *every* `image:` line in a Compose file, including other services, and cannot tell a key from the same text in a comment or a multi-line string. jq and yq (C06-L15, C06-L16) edit by path: `.services.orders.image`.
- **Multi-line constructs** (an XML element across lines, a block in NGINX config) need sed's advanced hold-space commands - hard to read; use a real parser or a template.
- **Fleets.** A `sed -i` loop over `ssh` to fifty servers has no inventory, no dry run, no report of what changed and no rollback. Configuration management (C14) exists for that.

Use sed for line-oriented text you understand: logs, INI and `key=value` files, simple templates.

### Key terms

- **Pattern space:** the buffer holding the current line.
- **Address / range:** a line selector / `start,end`.
- **Flags:** modifiers after `s///` - `g`, `I`, a number, `p`.
- **In-place edit:** `-i`, writes a new file and renames it over the old.
- **Idempotent:** the same result however often it runs.
- **Redaction:** replacing sensitive values with labels.

## 5. Architecture and working principles

### 5.1 One cycle, step by step

Take `sed -E '/^\[database\]/,/^\[/ s/^port *=.*/port = 5432/' app.ini` on a file whose `[server]` section has `port = 8080`:

1. Line `[server]`: the range start `/^\[database\]/` does not match, so the range is inactive; `s` does not run; the line is printed unchanged.
2. Line `port = 8080`: still outside the range; printed unchanged.
3. Line `[database]`: matches the start; the range becomes active for this line and those after it. `s` runs but `[database]` does not match `^port`.
4. Line `host = db.internal`: inside the range; no match; printed.
5. If a `port` line follows, it is inside the range and is rewritten.
6. The next line starting with `[` closes the range (it is still included). After that, `port` lines are untouched again.

The range is evaluated per line with a little state ("am I inside?"), which is all sed knows about structure.

### 5.2 What `-i` does on disk

```text
app.ini (inode 1201)  --read-->  sed  --write-->  ./sedAb12Cd (new inode 1388)
                                                       |
                                     rename ./sedAb12Cd -> app.ini  (atomic on one filesystem)
with -i.bak:     app.ini (inode 1201) is renamed to app.ini.bak first
```

Because the final step is a rename, a program reading `app.ini` sees either the old file or the new one, never half of each. A program that holds the old file open keeps reading the old content until it reopens.

### 5.3 Working principles

- **Preview, then apply.** Run the command without `-i`, pipe into `diff -u file -`, read the diff, then add `-i.bak`.
- **Anchor substitutions** to whole keys (`^port *=`) so `export_port` or a comment is not changed.
- **Scope with ranges** when keys repeat across sections.
- **Escape values** you insert: `/` (or your delimiter), `&` and `\` in replacements.
- **Check, then change or add** for idempotence.
- **Keep sed scripts in files** (`-f redact.sed`) with comments once they exceed one line.
- **Structure means a structured tool.**

## 6. Real-world engineering examples

Illustrative scenarios:

- **Sharing logs with a vendor.** A support case needs a day of API logs. The engineer runs `zcat api.log.gz | sed -E -f redact.sed | gzip > api-redacted.log.gz`, then greps the result for `@` and for long digit runs to confirm nothing slipped through before uploading.
- **Container entrypoints.** Many images render a config template at start: `sed -e "s|__API_URL__|$API_URL|" nginx.conf.tpl > /etc/nginx/conf.d/app.conf`. The `|` delimiter matters because URLs contain `/`; a value containing `|` or `&` would still break it, so production images often use `envsubst` instead.
- **The duplicate setting.** A provisioning script appended `MaxSessions 20` to `sshd_config` on every run. After a year, servers had fifteen copies, and a later attempt to change the value edited only the first one - the one sshd uses was a different line. The fix was an idempotent change-or-add edit (and eventually Ansible, C14).
- **The global image bump.** Someone ran `sed -i 's/image: .*:1.4/image: orders:1.5/' docker-compose.yml` and changed the image of three services that also happened to be on 1.4, including a database. C06-L16 does the same job safely with yq.
- **Mac vs Linux.** A Makefile used `sed -i 's/.../.../' version.txt`. On a developer's Mac, BSD sed treated the script as the backup suffix and failed with a confusing message. `sed -i.bak` works on both.

## 7. Technical demonstration

Commands for ubu1 or rocky1 (GNU sed). The outputs were produced with GNU sed 4.9 on the files shown.

### 7.1 A sample config

```bash
mkdir -p ~/c06-l11 && cd ~/c06-l11
cat > app.ini <<'EOF'
# orders-api settings
[server]
port = 8080
workers=2
;timeout = 30

[database]
host = db.internal
EOF
```

### 7.2 Substitution basics

```bash
sed 's/8080/9090/' app.ini | grep port
echo '/usr/local/bin' | sed 's|/usr/local|/opt|'
echo 'Error error ERROR' | sed 's/error/WARN/Ig'
echo 'a-a-a-a' | sed 's/a/b/2'
echo 'a-a-a-a' | sed 's/a/b/2g'
echo 'id=42 price=350' | sed -E 's/[0-9]+/<&>/g'
```

```text
port = 9090
/opt/bin
WARN WARN WARN
a-b-a-a
a-b-b-b
id=<42> price=<350>
```

### 7.3 Capture groups with -E

Reformat an orders-api line: date and time separated by a space, latency with a unit.

```bash
echo '2026-11-10T08:00:04.910Z WARN orders-api status=200 latency_ms=1520' \
  | sed -E 's/latency_ms=([0-9]+)/latency=\1ms/; s/^([0-9-]+)T([0-9:]+)\.[0-9]+Z/\1 \2/'
```

```text
2026-11-10 08:00:04 WARN orders-api status=200 latency=1520ms
```

Two commands separated by `;`. In the second, group 1 is the date, group 2 the time; the milliseconds and `Z` are matched but not kept.

### 7.4 Addresses, ranges, -n and d

```bash
sed -n '2,4p' app.ini
sed -n '/^\[database\]/,/^\[/p' app.ini
sed '/^[#;]/d; /^$/d' app.ini
```

```text
[server]
port = 8080
workers=2
```

```text
[database]
host = db.internal
```

```text
[server]
port = 8080
workers=2
[database]
host = db.internal
```

The third command removes comment lines (starting with `#` or `;`) and empty lines - a quick way to see the effective settings of a heavily commented file.

### 7.5 Insert, append, change

```bash
sed '/^\[server\]/i\# managed by set-key.sh' app.ini | sed -n '2,3p'
sed '/^port/c\port = 9090' app.ini | grep port
sed '$a\# end of file' app.ini | tail -n 1
```

```text
# managed by set-key.sh
[server]
port = 9090
# end of file
```

### 7.6 Preview, then edit in place with a backup

```bash
sed -E 's/^workers *= *2$/workers = 4/' app.ini | diff -u app.ini - | tail -n +3
```

```text
@@ -1,7 +1,7 @@
 # orders-api settings
 [server]
 port = 8080
-workers=2
+workers = 4
 ;timeout = 30
 
 [database]
```

The diff shows exactly one changed line, so apply it:

```bash
sed -i.bak -E 's/^workers *= *2$/workers = 4/' app.ini
ls app.ini*
```

```text
app.ini
app.ini.bak
```

(`diff` exits 1 when the files differ; that is information, not an error.)

### 7.7 An idempotent change-or-add script

`set-key.sh FILE SECTION KEY VALUE` makes sure `KEY = VALUE` is set inside `[SECTION]`: it changes the key if present, adds it after the header if not, and adds the section if it is missing. ShellCheck reports nothing for it.

```bash
#!/usr/bin/env bash
# set-key.sh - set KEY = VALUE inside [SECTION] of an INI-style file, idempotently, keeping a backup.
# Usage: set-key.sh FILE SECTION KEY VALUE     Exit: 0 done (changed or already set), 2 usage error
set -euo pipefail
(( $# == 4 )) || { echo "usage: $0 FILE SECTION KEY VALUE" >&2; exit 2; }
file=$1 section=$2 key=$3 value=$4
[[ -f $file && -w $file ]] || { echo "$file: not a writable file" >&2; exit 2; }
[[ $section =~ ^[A-Za-z0-9_.-]+$ && $key =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "bad section or key name" >&2; exit 2; }
[[ $value != *$'\n'* ]] || { echo "value must be one line" >&2; exit 2; }

# Escape the value for sed. In an s/// replacement \ / and & are special; in a\ text only \ is.
esc_s=$(printf '%s' "$value" | sed -e 's/[\/&]/\\&/g')
esc_a=$(printf '%s' "$value" | sed -e 's/\\/\\\\/g')
header="^\\[$section\\][[:space:]]*\$"
range="/$header/,/^\\[/"

if ! grep -q "$header" "$file"; then
  printf '\n[%s]\n%s = %s\n' "$section" "$key" "$value" >> "$file"     # no section: append section and key
elif sed -n "${range}p" "$file" | grep -qE "^[[:space:]]*${key}[[:space:]]*="; then
  sed -i.bak -E "${range}s/^[[:space:]]*${key}[[:space:]]*=.*/$key = $esc_s/" "$file"    # change in place
else
  sed -i.bak "/$header/a\\
$key = $esc_a" "$file"                                                     # add right after the header
fi
```

Points to notice: the section and key are validated so they cannot inject regex characters; the value is escaped differently for `s///` (where `\`, `/` and `&` are special) and for `a\` text (where only `\` is); the existence check uses the same range as the edit, so a `workers` key in another section does not count.

Run it three times on a fresh copy of `app.ini` and compare checksums:

```bash
cp app.ini.bak d.ini
for i in 1 2 3; do
  bash set-key.sh d.ini server workers 4
  bash set-key.sh d.ini server timeout 30
  bash set-key.sh d.ini cache ttl 60
  sha256sum d.ini | cut -c1-16
done
cat d.ini
```

```text
93cc0b8de5ddbd4e
93cc0b8de5ddbd4e
93cc0b8de5ddbd4e
# orders-api settings
[server]
timeout = 30
port = 8080
workers = 4
;timeout = 30

[database]
host = db.internal

[cache]
ttl = 60
```

Identical checksums after every run: the first run changed `workers`, added `timeout` and created `[cache]`; the later runs changed nothing. The commented `;timeout = 30` stays as it was, because the key pattern requires the line to start with the key name.

### 7.8 A redaction filter

`redact.sed`, used as `sed -E -f redact.sed`:

```text
# redact.sed - mask personal data and secrets in Brewbase logs. Use: sed -E -f redact.sed
# 1. bearer tokens (any case), keep the scheme word so readers know what was there
s/([Bb][Ee][Aa][Rr][Ee][Rr])[ =:]+[A-Za-z0-9._~+\/-]+=*/\1 [REDACTED-TOKEN]/g
# 2. email addresses
s/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/[REDACTED-EMAIL]/g
# 3. card-like numbers: 13-19 digits, optionally in groups separated by single spaces or dashes
s/(^|[^0-9A-Za-z-])[0-9]{4}([ -]?[0-9]{4}){2}[ -]?[0-9]{1,7}([^0-9]|$)/\1[REDACTED-CARD]\3/g
```

Test input with tricky cases, and lines that must not change:

```text
2026-11-10T08:00:00.121Z INFO orders-api login ok user=ana.lopez@example.com ip=203.0.113.7
2026-11-10T08:00:01.002Z INFO orders-api Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiI0MiJ9.dGVzdA-_x order=BB-938274
2026-11-10T08:00:02.000Z WARN orders-api payment declined card=4111 1111 1111 1111 for OPS.Team+alerts@Example.CO.UK
2026-11-10T08:00:03.000Z WARN orders-api card 5500-0000-0000-0004 and 4012888888881881 retried, token bearer=abc123==
2026-11-10T08:00:04.000Z INFO orders-api version 1.2.3 latency_ms=1520 order=BB-500120 req=99dd251d
```

```bash
sed -E -f redact.sed in.txt
```

```text
2026-11-10T08:00:00.121Z INFO orders-api login ok user=[REDACTED-EMAIL] ip=203.0.113.7
2026-11-10T08:00:01.002Z INFO orders-api Authorization: Bearer [REDACTED-TOKEN] order=BB-938274
2026-11-10T08:00:02.000Z WARN orders-api payment declined card=[REDACTED-CARD] for [REDACTED-EMAIL]
2026-11-10T08:00:03.000Z WARN orders-api card [REDACTED-CARD] and [REDACTED-CARD] retried, token bearer [REDACTED-TOKEN]
2026-11-10T08:00:04.000Z INFO orders-api version 1.2.3 latency_ms=1520 order=BB-500120 req=99dd251d
```

What the rules handle: a token with dots, dashes and underscores (a JWT), the lowercase `bearer=` form, an uppercase address with `+` and a two-part domain, cards written with spaces, with dashes and as 16 plain digits. What stays: the order IDs, IP address, version number, latency and hex request ID. The card rule requires a non-digit, non-letter, non-dash character (or the line edge) on both sides, so `BB-938274` and the date `2026-11-10` cannot match; because sed does not support lookaround, the surrounding characters are captured and put back with `\1` and `\3`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB11_Redact_And_Reconfigure/README.md`](../labs/LAB11_Redact_And_Reconfigure/README.md). Summary:

- **Objective:** write `redact.sh`, a filter that masks email addresses, bearer tokens and card-like numbers in Brewbase logs, and `set-config.sh`, which sets `workers = 4` and `timeout = 30` in `[server]` and `ttl = 60` in `[cache]` of an INI file whether or not the keys or sections exist.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes.
- **You will:** run `setup.sh` (creates `~/c06-lab11` with a sample log, its expected redacted version and three config variants), build both scripts with sed, compare with `diff`, and run them repeatedly.
- **Validation:** `check.sh` compares your redaction of the sample and of hidden tricky lines with the expected output, runs `set-config.sh` three times on each variant and requires identical files, parses the result with Python's `configparser` (which rejects duplicate keys), checks that same-named keys in other sections and comments are untouched, and runs ShellCheck.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `sed: -e expression #1, char N: unknown option to 's'` | The delimiter appears in the pattern or replacement (often `/` in a path) | Use another delimiter (`s|..|..|`) or escape it |
| `+`, `?`, `{}` or `()` do nothing | BRE without `-E` | Add `-E` |
| `\1` inserts nothing, or `invalid reference \1 on s command's RHS` | No group in the regex, or BRE group written as `( )` | Use `-E` with `( )`, or `\( \)` in BRE |
| Replacement contains the matched text where `&` should be | `&` in the replacement means "the match" | Escape it: `\&` |
| Every line changed, not only one section | No range | Prefix the command with `/^\[section\]/,/^\[/` |
| Config file has duplicate keys after several runs | Blind append | Change-or-add: check with `grep -q` (in the same range) first |
| `sed: 1: "file": invalid command code` on macOS | BSD `-i` took the script as the suffix | `sed -i.bak ...` (works with both) |
| A symlinked config became a regular file | `-i` replaced the link | GNU `--follow-symlinks`, or edit the target path |
| Redaction missed `ANA@EXAMPLE.COM` or a card with spaces | Patterns too narrow | Add tricky samples and widen the class; test both directions |
| Redaction changed an order ID or a date | Card pattern without boundaries | Require a non-digit/letter/dash (or line edge) on both sides |

## 10. Best practices

- Prefer `sed -E`; keep multi-rule scripts in a commented `.sed` file or in named shell variables.
- Preview every in-place edit (`sed ... | diff -u file -`), then use `-i.bak`.
- Anchor keys (`^key *=`) and scope by section ranges.
- Make configuration edits idempotent; test by running three times and comparing checksums.
- Validate and escape any value you insert into a sed script.
- Redact with labelled replacements, test with tricky positive and negative samples, and verify the output with an independent grep.
- Use `-i.bak` and POSIX features if a script must also run on macOS.
- Do not edit YAML, JSON or XML with sed; use jq, yq or a parser. Do not manage fleets with `sed` over `ssh`; use configuration management (C14).

## 11. Knowledge check

1. What does `sed -n '/^\[database\]/,/^\[/p' app.ini` print?
2. Write a sed command that changes every `http://` to `https://` in `links.txt` and keeps a backup as `links.txt.orig`.
3. Explain why `sed 's/price=\([0-9]*\)/price=\1 EUR & more/'` might surprise you, and what `&` does there.
4. Which form of in-place editing works with both GNU sed and BSD sed? a) `sed -i 's/a/b/' f` b) `sed -i '' 's/a/b/' f` c) `sed -i.bak 's/a/b/' f` d) `sed --in-place 's/a/b/' f`
5. A provisioning script runs `echo 'MaxSessions 20' >> /etc/ssh/sshd_config` every time. What goes wrong over time, and how would you make the change idempotent with sed and grep?
6. Your redaction rule `s/[0-9]{16}/[CARD]/g` passes a test with `4111111111111111`. Give two inputs it handles incorrectly.
7. A colleague proposes `sed -i 's/image: .*/image: orders-api:1.5/' docker-compose.yml` to bump one service's image. Give two reasons this is risky and name the better tool.
8. What does `sed '/^#/d; /^$/d' nginx.conf` output, and why is it useful when reading an unfamiliar config?

## 12. Practical assignment

**Task: a safe `env` file updater.** Many Brewbase services read a `.env` file of `KEY=value` lines (no spaces around `=`, `#` comments). Write `set-env.sh FILE KEY VALUE` that:

1. Validates that `KEY` matches `^[A-Z_][A-Z0-9_]*$` and that `VALUE` is one line; exits 2 otherwise.
2. Changes `KEY=...` if the key exists (uncommented), or appends `KEY=VALUE` at the end if not. A commented line `# KEY=old` must stay as it is.
3. Works for values containing `/`, `&`, `|`, `\`, spaces and `=` (for example `postgres://u:p@db/x?ssl=true&x=1`).
4. Keeps exactly one backup of the previous version as `FILE.bak`, and prints `changed`, `added` or `unchanged`.
5. Is idempotent (three runs give an identical file) and passes ShellCheck.

**Acceptance criteria:** demonstrated with a sample `.env` and the tricky value above; `unchanged` on the second run; the commented line survives.

Hints: [`../exercises/L11_hints.md`](../exercises/L11_hints.md) · Reference solution: [`../exercises/L11_solution.md`](../exercises/L11_solution.md) · Knowledge-check answers: [`../exercises/L11_answers.md`](../exercises/L11_answers.md)

## 13. Lesson summary

- sed reads a line into the pattern space, runs its commands, prints, and repeats - so it streams files of any size.
- `s/regex/replacement/flags` with `g`, `I`, numbers and `p`; `-E` for ERE; `\1` and `&` in replacements; any delimiter.
- Addresses select lines: numbers, `$`, `/regex/`, ranges `a,b`, negation `!`. Ranges are how sed handles INI sections.
- `-n` + `p` prints selectively; `d` deletes; `i\`, `a\`, `c\` insert, append, change.
- `-i.bak` edits in place via a temporary file and rename, keeping a backup; it is the one `-i` form GNU and BSD share.
- Idempotent edits check first, then change or add.
- Redaction filters replace sensitive values with labels and must be tested both ways.
- For YAML/JSON use jq/yq; for many servers use configuration management.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Linux Command Line (William Shotts)](https://linuxcommand.org/) (William Shotts, LinuxCommand.org): the text-processing chapter has further sed examples with addresses and the hold space.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): short sed and in-place editing tips among the data-processing one-liners.
- [regex101](https://regex101.com/) (regex101): useful for drafting the regex part of a substitution - then test in sed with `-E`.
