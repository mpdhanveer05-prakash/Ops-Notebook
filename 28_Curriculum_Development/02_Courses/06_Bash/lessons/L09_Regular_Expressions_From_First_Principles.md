---
id: C06-L09
course: C06
module: C06-M4
title: Regular expressions from first principles
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L03]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2", "GNU grep 3.11 (Ubuntu 24.04) / 3.6 (Rocky 9)", "Optional: regex101.com in a browser"]
diagrams: []
labs: [C06-LAB09]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Regular expressions from first principles

## 1. Lesson introduction

At 02:10 the Brewbase on-call engineer is paged: customers say orders are failing. The orders-api log on ubu1 has 400,000 lines. She types `grep 500 orders.log` and gets 9,000 lines back - most of them are orders whose ID happens to contain `500`, or responses that were 1,500 bytes long. She tries `grep ' 5.. '` and now gets lines with `5ms` latency in them. Twenty minutes later she still does not know how many requests actually failed.

The tool was fine. The *pattern* was vague. A **regular expression** (regex) is a small language for describing exactly which text you mean: "a space, then the digit 5, then exactly two more digits, then the end of the line". Written precisely, it answers the question in one command; written loosely, it produces confident, wrong answers - the worst kind in an incident.

Regular expressions are everywhere in operations work: `grep`, `sed` and `awk` (the next three lessons), log queries in Loki and Elasticsearch, alert rules, NGINX `location` blocks, CI branch filters, input validation in scripts, and Python's `re` module. All of them share the same core ideas, with a few dialect differences that cause real outages.

**The problem this lesson solves:** you will learn to build regular expressions from small pieces, test them against examples that *should* and *should not* match before you trust them, know which dialect each tool expects, and use them inside Bash scripts with `[[ =~ ]]` to pull values out of a line.

## 2. Prerequisites

- You can run commands, pipes and redirection at the Bash prompt, and `grep` a file for a fixed word (C02-L03, C02-L05).
- You understand quoting: single quotes stop the shell from touching special characters (C06-L02, C06-L03).
- You can write a script with `if` and a `while read` loop (C02-L24, C06-L03).
- ubu1 running (or the in-browser Linux terminal for this lesson).

**Self-check:** what does `echo 'a*b'` print, and why might `echo a*b` print something else? (Single quotes prevent pathname expansion; unquoted, the shell may replace `a*b` with matching file names. That is a *glob*, not a regex - section 4.9 explains the difference.)

## 3. Learning objectives

By the end of this lesson you can:

1. Write regular expressions using literals, character classes, anchors, quantifiers, groups and alternation.
2. Distinguish BRE, ERE and PCRE syntax and choose the flavour each tool expects.
3. Test regular expressions against positive and negative samples before using them.
4. Match and capture parts of a string in Bash with `=~` and `BASH_REMATCH`.

## 4. Conceptual explanation

### 4.1 What a regular expression is

A regular expression is a **pattern** that a regex engine compares with text. The engine answers "does this text contain a match?" and, if asked, "which part matched?". Tools like `grep` apply the pattern to each line separately and print the lines that contain a match anywhere.

Two kinds of characters make up a pattern:

- **Literals** match themselves. The pattern `error` matches the five letters e-r-r-o-r, anywhere in the line, including inside `errors` and `terror`.
- **Metacharacters** have special meaning: `. [ ] ^ $ * + ? { } ( ) | \`. They describe *sets* of text ("any digit", "one or more", "start of line").

To match a metacharacter literally, **escape** it with a backslash: `\.` means a real dot, `\$` a real dollar sign. Inside a bracket expression most metacharacters lose their meaning, so `[.]` is also a literal dot.

Always put a regex in **single quotes** on the command line. The shell treats `*`, `?`, `[`, `$`, `|` and `\` specially; single quotes hand the pattern to `grep` untouched.

### 4.2 One character at a time: `.` and bracket expressions

| Pattern | Matches one character that is... |
|---|---|
| `.` | any character at all (line-based tools never see the newline) |
| `[abc]` | `a`, `b` or `c` |
| `[^abc]` | anything *except* `a`, `b` or `c` (`^` first inside brackets means "not") |
| `[a-z]` | a range: here a lowercase ASCII letter (in the C locale) |
| `[0-9A-Fa-f]` | a hexadecimal digit (several ranges in one bracket) |
| `[[:digit:]]` | a digit - POSIX class, same as `[0-9]` |
| `[[:space:]]` | a space, tab, carriage return, newline, vertical tab or form feed |
| `[[:alpha:]]`, `[[:alnum:]]`, `[[:upper:]]`, `[[:lower:]]`, `[[:punct:]]` | letters, letters or digits, upper, lower, punctuation |

Two details trip people up. First, **the POSIX classes go inside a bracket expression**: `[[:digit:]]` is a bracket containing the class `[:digit:]`. Writing `[:digit:]` alone is a bracket that matches `:`, `d`, `i`, `g` or `t` (GNU grep refuses it with an error to save you). Second, **ranges depend on the locale**: in some non-C locales `[a-z]` has matched uppercase letters too. `[[:lower:]]` or running with `LC_ALL=C` removes the doubt; C06-L13 shows a pipeline that broke on locale effects.

The unescaped `.` is the most common regex bug in operations work. `10.0.0.1` as a pattern matches `10.0.0.1`, but also `10a0b0c1`, because each `.` is "any character". Write `10\.0\.0\.1`.

### 4.3 Anchors and word boundaries

Anchors match a *position*, not a character:

- `^` - the start of the line. `^ERROR` matches lines that begin with ERROR.
- `$` - the end of the line. ` 503$` matches lines ending in a space and 503.
- `\b` - a word boundary (GNU tools and PCRE): the point between a word character (letter, digit, underscore) and a non-word character. `\bcat\b` matches `cat` but not `catalog` or `concat`.
- `\<` and `\>` - start and end of a word (GNU extension, same idea).

Anchors are what turn "contains 500 somewhere" into "the status field is 500". Without them most log patterns over-match.

### 4.4 Quantifiers: how many

A quantifier applies to the item immediately before it (one character, a bracket expression or a group):

| Quantifier | Meaning | Example | Matches |
|---|---|---|---|
| `*` | zero or more | `ab*c` | `ac`, `abc`, `abbbc` |
| `+` | one or more | `ab+c` | `abc`, `abbbc` (not `ac`) |
| `?` | zero or one | `colou?r` | `color`, `colour` |
| `{n}` | exactly n | `[0-9]{3}` | three digits |
| `{n,m}` | n to m | `[0-9]{1,3}` | one to three digits |
| `{n,}` | at least n | `x{2,}` | `xx`, `xxx`, ... |

Quantifiers are **greedy**: they match as much as possible while still letting the whole pattern succeed. On `<b>bold</b><i>it</i>`, the pattern `<.+>` matches the *whole* string, from the first `<` to the last `>`. PCRE (Perl-compatible) engines add **lazy** quantifiers - `*?`, `+?`, `??` - that match as little as possible, so `<.+?>` matches `<b>`, then `</b>`, and so on. POSIX tools (grep without `-P`, sed, awk) have no lazy quantifiers; the portable fix is a negated class: `<[^>]+>` means "a `<`, then characters that are not `>`, then `>`". Negated classes are usually faster and clearer than laziness anyway.

### 4.5 Groups, alternation and backreferences

- **Groups** `( )` treat several items as one unit: `(ab)+` matches `ab`, `abab`, ... A quantifier after a group repeats the whole group.
- **Alternation** `|` means "either side": `GET|POST`. It has the lowest precedence, so `^GET|POST$` means "`GET` at the start *or* `POST` at the end". Group it to say what you mean: `^(GET|POST) `.
- **Capture**: each group also remembers what it matched. Groups are numbered from 1 by counting opening parentheses from the left. sed uses them in replacements (`\1`, C06-L11); Bash exposes them in `BASH_REMATCH` (section 4.8).
- **Backreferences** `\1` *inside the pattern* match the same text again: `(abc|xy)\1` matches `abcabc` and `xyxy` but not `abcxy`. GNU grep (BRE and ERE) and PCRE support them, but they make matching slow and are rarely needed for logs.

### 4.6 Three dialects: BRE, ERE and PCRE

The same idea is spelled differently in different tools. This is the source of most "my regex works on regex101 but not in my script" problems.

| Feature | BRE (`grep`, `sed`) | ERE (`grep -E`, `sed -E`, `awk`, `[[ =~ ]]`) | PCRE (`grep -P`, Python, most web testers) |
|---|---|---|---|
| one or more | `\+` (GNU extension) | `+` | `+` |
| zero or one | `\?` (GNU) | `?` | `?` |
| interval | `\{2,3\}` | `{2,3}` | `{2,3}` |
| group | `\( \)` | `( )` | `( )` |
| alternation | `\|` (GNU) | `\|` | `\|` |
| digit shorthand | no | no | `\d`, `\w`, `\s` |
| lazy quantifiers | no | no | `*?`, `+?` |
| lookahead `(?=...)` | no | no | yes |

- **BRE (Basic Regular Expressions)** is what plain `grep` and `sed` use. Repetition and grouping characters need a backslash to become special, which is why BRE patterns look like `5[0-9]\{2\}`.
- **ERE (Extended Regular Expressions)** removes those backslashes. Use `grep -E` and `sed -E` by default; patterns are easier to read and the same syntax works in `awk` and Bash.
- **PCRE** adds shorthand classes, lazy quantifiers and lookaround. GNU grep supports it with `-P` (the Ubuntu and Rocky packages are built with PCRE). sed and awk do not.

**Why `\d` fails in `grep -E`:** `\d` is a PCRE shorthand. ERE does not define it, and GNU grep treats `\d` as a plain `d`. So `grep -E ' 5\d\d$'` searches for "space, 5, d, d" and finds nothing - silently, with exit status 1. Since grep 3.8 you also get a hint on standard error (`grep: warning: stray \ before d`), but in a script that warning is easy to miss, and Rocky 9's grep 3.6 prints nothing at all. Use `[0-9]` or `[[:digit:]]` in ERE.

### 4.7 Testing a regex: positive and negative samples

A regex is code, and code needs tests. The habit that prevents most regex bugs:

1. Write down **should-match** samples: real lines, plus edge cases (smallest and largest values, unusual but valid forms).
2. Write down **should-not-match** samples: near misses that a loose pattern would accept (`5ms` for a status code, `999.1.1.1` for an IP address, an order ID with too few digits).
3. Run the pattern against both files. Every should-match line must match; no should-not-match line may match.
4. Keep the files next to the script. When someone "improves" the regex later, rerun the test.

Web testers such as regex101 show what each token matches and are excellent for learning - but choose the flavour in their settings. PCRE2 is the default and there is no POSIX ERE option, so avoid `\d`, lazy quantifiers and lookaround if the pattern is going into `grep -E`, `sed -E` or `awk`. The final test always runs with the real tool, which is what the lab's test bench does.

### 4.8 Regular expressions in Bash: `[[ string =~ regex ]]`

Bash's `[[ ]]` has a regex operator. The right-hand side is an **ERE**. When it matches, the exit status is 0 and Bash fills the array `BASH_REMATCH`: element 0 holds the whole match, element 1 the first group, and so on.

Two rules make it reliable:

- **Put the regex in a variable and use it unquoted**: `re='^([0-9]{4})-'; [[ $line =~ $re ]]`. If you quote the right-hand side (`"$re"`), Bash matches it as a *literal string*, not a regex. The variable also saves you from escaping spaces and parentheses for the `[[ ]]` parser.
- **Copy `BASH_REMATCH` immediately**; the next `=~` overwrites it.

A failed match returns 1, an invalid regex returns 2.

### 4.9 Regex vs glob

Globs (`*.log`, `file?.txt`, `[ab]*`) are the shell's pathname patterns, used by `ls *.log`, `case` and `[[ $x == pattern ]]`. They look similar but mean different things:

| | Glob | Regex |
|---|---|---|
| `*` | any string | zero or more of the *previous* item |
| `?` | any one character | the previous item is optional |
| `.` | a literal dot | any character |
| anchoring | the whole string must match | matches anywhere unless anchored |

So `*.log` (glob) corresponds to `^.*\.log$` (regex). Use `==` with globs and `=~` with regexes inside `[[ ]]`.

### 4.10 What regex cannot do well

Regular expressions describe *text shapes*, not meaning:

- `([0-9]{1,3}\.){3}[0-9]{1,3}` has the shape of an IPv4 address but accepts `999.1.1.1`. You can write a regex that restricts each part to 0-255, but it is long and hard to review; checking the numbers in code (or with a real parser such as Python's `ipaddress`) is better.
- An ISO 8601 timestamp regex accepts `2026-02-31`. The calendar is not a text shape.
- Email addresses: a practical pattern like `[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}` catches what log searches and redaction need, but no readable regex implements the full address standard.
- Nested structures (JSON, YAML, HTML) need a parser. C06-L14 to L16 cover jq and yq.

Use regex to **find and extract**; use real parsing to **validate meaning**.

### Key terms

- **Regular expression (regex):** a pattern describing a set of strings.
- **Literal / metacharacter:** a character that matches itself / one with special meaning.
- **Bracket expression (character class):** `[...]`, matches one character from a set.
- **Anchor:** `^`, `$`, `\b` - match a position, not a character.
- **Quantifier:** `* + ? {n,m}`, how many times the previous item repeats; **greedy** by default.
- **Group / capture / backreference:** `( )`; the text it matched; `\1` reusing that text.
- **BRE / ERE / PCRE:** the dialects used by `grep`/`sed`, by `grep -E`/`awk`/Bash, and by `grep -P`/Python.
- **`BASH_REMATCH`:** Bash array holding the match and groups after `[[ =~ ]]`.

## 5. Architecture and working principles

### 5.1 How a regex engine looks for a match

When `grep -E 'status=5[0-9]{2} '` reads a line, the engine does roughly this:

1. Try to match the pattern starting at the first character of the line. `s` must match `s`, `t` must match `t`, and so on.
2. If any item fails, give up on that starting position and try again one character further right.
3. When an item is a quantifier, try the greedy choice first (as many repetitions as possible); if the rest of the pattern then fails, give some back (**backtracking**) and try again.
4. The first starting position at which the whole pattern succeeds is the match. For `grep` that is enough to print the line; `grep -o` prints just the matched text and continues searching after it.

Two practical consequences follow. A pattern without anchors is tried at every position of every line - fine for logs, but avoid patterns like `(.*)*` that give the engine millions of ways to backtrack. And "leftmost wins": `grep -oE '[0-9]+'` on `status=503 latency_ms=5` prints `503` first because it starts further left.

GNU grep, sed and gawk compile POSIX patterns into fast automata and need little backtracking; PCRE engines backtrack more and support more features. Either way, regex search over a few million lines takes seconds.

### 5.2 Who interprets what

A regex on a command line passes through two interpreters:

1. **The shell** parses the line first. Inside single quotes nothing is changed; inside double quotes `$`, backticks and `\` are still special; unquoted, `*`, `?` and `[` trigger globbing and spaces split words.
2. **The tool** receives the pattern as one argument and compiles it in its own dialect (BRE, ERE or PCRE).

`grep -E "price=\$[0-9]+"` and `grep -E 'price=\$[0-9]+'` therefore mean different things: in double quotes the shell turns `\$` into `$`, so grep sees `price=$[0-9]+` where `$` is an end-of-line anchor. Single quotes avoid the guessing.

In `[[ $s =~ $re ]]` there is no external tool: Bash compiles `$re` with the C library's ERE engine (`regcomp`). That is why the syntax is ERE and why it behaves like `grep -E` (GNU extensions such as `\b` work with glibc on Linux, but are not portable to other systems).

### 5.3 Working principles

- **Default to ERE** (`grep -E`, `sed -E`, `awk`, Bash). Reach for PCRE (`grep -P`) only when you need lookaround or lazy matching, and remember sed and awk cannot follow you there.
- **Anchor and delimit.** Include the surrounding context (`status=`, a space, `^`, `$`) so the pattern cannot match inside another field.
- **Escape every literal dot.**
- **Prefer explicit classes** (`[0-9]`, `[^ ]+`) over `.*`.
- **Test with both kinds of samples** before using a pattern in a script, an alert or a redaction filter.
- **Regex for shape, code for meaning.**

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The alert that counted latency.** A team alerts when `grep -c ' 5'` on the last minute of access log exceeds 50. During a traffic spike the alert fires constantly: responses that took `0.5` seconds and sizes like `5120` match. Anchoring to the status field (`" [0-9]+ ` followed by `5[0-9]{2} ` in the NGINX format) fixes it. The lesson is section 5.3's "anchor and delimit".
- **The firewall allow-list.** A script checks that a client address belongs to `10.20.0.0/16` with `[[ $ip =~ 10.20. ]]`. It also accepts `10.200.1.1` and `110.20.5.5`. The fix is `^10\.20\.` - and better still, real address arithmetic (C04 covers CIDR).
- **The CI branch filter.** A pipeline should deploy only from `release/x.y` branches; the rule is `release/.*`, which also matches `old-release/test`. The tool matched anywhere in the string. `^release/[0-9]+\.[0-9]+$` says what was meant.
- **The regex that worked on the website.** An engineer builds `\d{6}` on a web tester for order IDs, pastes it into a `grep -E` in a cron job, and the report is empty every night with exit status 1 - which the script ignores. Dialect matters (section 4.6), and so does checking exit status (C06-L10).
- **Validation in a deployment script.** A release script accepts a version argument and must refuse anything that is not `MAJOR.MINOR.PATCH`. `[[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "bad version" >&2; exit 2; }` blocks `1.2`, `v1.2.3` and `1.2.3; rm -rf /` alike.

## 7. Technical demonstration

All commands run in Bash on ubu1 (Ubuntu 24.04, GNU grep 3.11); they behave the same on rocky1 except that Rocky's grep 3.6 prints no "stray \" warning. Outputs below were produced with GNU grep and Bash on the sample file shown.

### 7.1 A sample log

Create a small orders-api log to experiment with:

```bash
mkdir -p ~/c06-l09 && cd ~/c06-l09
cat > demo.log <<'EOF'
2026-11-10T08:00:00.121Z INFO orders-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:02.006Z INFO orders-api method=POST path=/api/orders status=201 latency_ms=500 order=BB-500120
2026-11-10T08:00:03.526Z ERROR orders-api method=POST path=/api/orders status=503 latency_ms=5 order=BB-301194
2026-11-10T08:00:04.910Z WARN orders-api method=GET path=/api/inventory status=200 latency_ms=1520 order=BB-077301
2026-11-10T08:00:05.044Z ERROR orders-api method=GET path=/api/orders status=500 latency_ms=88 order=BB-004211
EOF
```

### 7.2 From vague to precise

```bash
grep -c 500 demo.log
```

```text
2
```

Two lines contain `500`, but only one is a failed request: line 2 matched because of `latency_ms=500` and `BB-500120`. Now say exactly what you mean - the status field, a 5, two digits, then a space:

```bash
grep -E 'status=5[0-9]{2} ' demo.log | cut -c1-60
```

```text
2026-11-10T08:00:03.526Z ERROR orders-api method=POST path=/
2026-11-10T08:00:05.044Z ERROR orders-api method=GET path=/a
```

(`cut -c1-60` only shortens the lines for this page.) The same pattern in BRE needs backslashes on the interval:

```bash
grep 'status=5[0-9]\{2\} ' demo.log | wc -l
```

```text
2
```

### 7.3 The `\d` trap

```bash
grep -E 'status=5\d\d ' demo.log; echo "exit=$?"
grep -P 'status=5\d\d ' demo.log | wc -l
```

```text
grep: warning: stray \ before d
grep: warning: stray \ before d
exit=1
2
```

With `-E`, `\d` is a literal `d`, nothing matches and the exit status is 1. With `-P` the same pattern works. On grep older than 3.8 (Rocky 9) the warnings are not printed - only the empty result tells you.

### 7.4 Extracting with `-o`

`-o` prints only the matched part, one match per line:

```bash
grep -oE 'latency_ms=[0-9]{4,}' demo.log
grep -oE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}' demo.log | head -2
grep -E ' (ERROR|WARN) ' demo.log | grep -oE 'order=BB-[0-9]{6}'
```

```text
latency_ms=1520
2026-11-10T08:00:00
2026-11-10T08:00:02
order=BB-301194
order=BB-077301
order=BB-004211
```

`{4,}` means "four or more digits", so only latencies of 1,000 ms and above. The grouped alternation `(ERROR|WARN)` with spaces around it selects the level field.

### 7.5 Precedence of `|`

```bash
grep -E '^ERROR|WARN$' demo.log | wc -l
```

```text
0
```

The pattern means "ERROR at the very start of the line, or WARN at the very end" - neither occurs. Alternation binds more loosely than anything else; group it.

### 7.6 Greedy, lazy and negated classes

```bash
echo '<b>bold</b><i>it</i>' | grep -oE '<.+>'
echo '<b>bold</b><i>it</i>' | grep -oP '<.+?>'
echo '<b>bold</b><i>it</i>' | grep -oE '<[^>]+>'
```

```text
<b>bold</b><i>it</i>
<b>
</b>
<i>
</i>
<b>
</b>
<i>
</i>
```

The greedy `.+` swallowed everything up to the last `>`. The lazy PCRE form and the portable negated class both stop at the first `>`.

### 7.7 Shapes are not meanings

```bash
echo '10.0.0.1 and 999.1.1.1' | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}'
echo '10a0b0c1' | grep -E '10.0.0.1'
echo 'catalog cat concat' | grep -oE '\bcat\b'
```

```text
10.0.0.1
999.1.1.1
10a0b0c1
cat
```

The IP-shaped pattern accepts `999.1.1.1`; the unescaped dots accept `10a0b0c1`; the word boundaries pick out only the standalone word.

### 7.8 Capturing in Bash with `BASH_REMATCH`

`parse.sh` prints the time, status and latency of requests that failed or took over a second, and reports lines it could not parse:

```bash
#!/usr/bin/env bash
# parse.sh - print timestamp, status and latency of slow or failed requests from an orders-api log
set -euo pipefail
re='^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8})[.0-9]*Z [A-Z]+ .* status=([0-9]{3}) latency_ms=([0-9]+) '
while IFS= read -r line; do
  if [[ $line =~ $re ]]; then
    ts=${BASH_REMATCH[1]} status=${BASH_REMATCH[2]} ms=${BASH_REMATCH[3]}
    if (( status >= 500 || ms > 1000 )); then
      printf '%s status=%s latency=%sms\n' "$ts" "$status" "$ms"
    fi
  else
    printf 'unparsed: %s\n' "$line" >&2
  fi
done < "${1:?usage: parse.sh LOGFILE}"
```

```bash
echo 'garbage line' >> demo.log
bash parse.sh demo.log
```

```text
2026-11-10T08:00:03 status=503 latency=5ms
2026-11-10T08:00:04 status=200 latency=1520ms
2026-11-10T08:00:05 status=500 latency=88ms
unparsed: garbage line
```

Points to notice: the regex lives in `re` and is used unquoted; group 1 is the timestamp without milliseconds because `[.0-9]*Z` sits outside the group; the values are copied out of `BASH_REMATCH` at once. ShellCheck reports nothing for this script. To see the quoting trap, change `$re` to `"$re"`: every line is then "unparsed", because Bash now looks for the regex text literally.

### 7.9 A tiny test bench

`bench.sh` checks one ERE against two sample files - the core of this lesson's lab:

```bash
#!/usr/bin/env bash
# bench.sh - test one ERE against should-match and should-not-match sample files
# Usage: bench.sh REGEX MATCH_FILE NOMATCH_FILE     Exit: 0 all correct, 1 some wrong, 2 usage
set -uo pipefail
(( $# == 3 )) || { echo "usage: $0 REGEX MATCH_FILE NOMATCH_FILE" >&2; exit 2; }
re=$1 bad=0
while IFS= read -r s; do
  [[ $s =~ $re ]] || { echo "MISSED   $s"; bad=1; }
done < "$2"
while IFS= read -r s; do
  [[ $s =~ $re ]] && { echo "WRONGLY  $s"; bad=1; }
done < "$3"
(( bad == 0 )) && echo "OK: all samples classified correctly"
exit "$bad"
```

```bash
printf '%s\n' 200 404 503 > status.yes
printf '%s\n' 5ms 2000 20 abc > status.no
bash bench.sh '[0-9]{3}' status.yes status.no; echo "exit=$?"
bash bench.sh '^[1-5][0-9]{2}$' status.yes status.no; echo "exit=$?"
```

```text
WRONGLY  2000
exit=1
OK: all samples classified correctly
exit=0
```

The first pattern looked right on the positive samples; only the negative sample `2000` exposed that it is unanchored. The script deliberately does not use `set -e`: a failed `[[ ]]` is an expected result here, not an error.

## 8. Hands-on lab

The full lab is in [`../labs/LAB09_A_Regex_Test_Bench/README.md`](../labs/LAB09_A_Regex_Test_Bench/README.md). Summary:

- **Objective:** write EREs for eight Brewbase log fields - ISO timestamp, IPv4 address, HTTP method and path, status code, latency in ms, order ID, log level and email address - and a test bench script that checks each against provided should-match and should-not-match files.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes.
- **You will:** run `setup.sh` (creates `~/c06-lab09` with `samples/<field>.match` and `samples/<field>.nomatch` and an empty `patterns.conf`), write one pattern per field in `patterns.conf`, build `bench.sh` from section 7.9 so it loops over all fields, and iterate until every sample is classified correctly.
- **Validation:** `check.sh` runs your patterns against the provided samples *and* against hidden extra samples of the same kind, checks that `bench.sh` exits 0 for your patterns and 1 for a deliberately wrong one, and runs ShellCheck.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal, with the same check.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pattern matches far too many lines | Unanchored; unescaped `.`; `.*` crossing field boundaries | Add context (`status=`, spaces, `^`, `$`); escape dots; use `[^ ]+` instead of `.*` |
| `grep -E` finds nothing for a pattern that works on a website | PCRE-only syntax: `\d`, `\w`, `\s`, lazy `*?`, lookaround | Use `[0-9]`, `[[:alnum:]_]`, `[[:space:]]`; or `grep -P` if you truly need PCRE |
| `grep: Unmatched ( or \(` | In BRE `(` is literal but `\(` opens a group; or a stray `\(` in ERE | Use `-E` and plain parentheses; count them |
| `grep: character class syntax is [[:space:]], not [:space:]` | Class written without the outer brackets | `[[:space:]]` |
| `+` or `?` treated literally | Plain `grep`/`sed` use BRE | Add `-E`, or write `\+` (GNU BRE) |
| `[[ $s =~ "$re" ]]` never matches | Quoted right-hand side is a literal string | Store in a variable; use `$re` unquoted |
| `[[ $s =~ ^a b$ ]]`: syntax error | Spaces in an inline regex | Put the regex in a variable |
| `BASH_REMATCH` holds an old value | Another `=~` ran in between | Copy the elements right after the match |
| Pattern behaves differently on another machine | Locale-dependent ranges (`[a-z]`), different grep version | Use POSIX classes, set `LC_ALL=C` in scripts, test with the target's tools |
| `grep -E 'a|b'` in double quotes acts oddly | Shell expanded `$`, `\` or backticks | Use single quotes |

**Debugging a pattern that does not match:** shorten it from the right until it matches, then add pieces back one at a time. The piece you just added is the problem. `grep -o` shows *what* matched, which often reveals greediness.

## 10. Best practices

- Use **ERE** (`grep -E`, `sed -E`) everywhere you can; keep PCRE for problems that really need it.
- Write regexes in **single quotes**, or in a variable for `[[ =~ ]]`.
- **Anchor** patterns and include field labels or delimiters; escape literal dots.
- Prefer **negated classes** (`[^ ]+`, `[^"]*`) to `.*`.
- Keep **should-match and should-not-match samples** next to every important pattern, and run them in CI.
- **Comment** non-obvious patterns in scripts: say which field and which dialect.
- Do not validate meaning with regex: check numeric ranges, dates and addresses in code.
- Set `LC_ALL=C` in scripts that rely on byte-wise classes and ranges.

## 11. Knowledge check

1. Which `grep -E` pattern matches lines whose status field is a 4xx code in lines like `... status=404 latency_ms=12 ...`?
   a) `4..` b) `status=4[0-9]{2} ` c) `status=4\d\d ` d) `status=4*`
2. Rewrite `^[0-9]+\.[0-9]+$` for plain `grep` (BRE, GNU).
3. Explain why `grep -E 'v\d+'` returns exit status 1 on a file full of lines such as `version v12`.
4. You must match `"GET /menu HTTP/1.1"` but not the whole `"GET /menu HTTP/1.1" 200 1843 "-" "curl/8.5.0"` when using `grep -o '".*"'`. Why does the greedy pattern fail, and what portable pattern fixes it?
5. A colleague's script checks `[[ $branch =~ "^release/[0-9]+$" ]]` and never deploys. What is wrong, and how do you fix it?
6. Write a Bash snippet that extracts the `order=BB-123456` ID number (just the six digits) from a line into a variable `id`, printing `no order` if there is none.
7. Name three should-not-match samples you would write for an IPv4 address pattern, and explain why a regex alone is not enough to validate an address.
8. What is the difference between `*` in the glob `*.log` and in the regex `a*`? Give the regex equivalent of the glob.

## 12. Practical assignment

**Task: a log-line validator.** Brewbase's ingestion pipeline drops lines that do not follow the orders-api format. Write `validate-lines.sh LOGFILE` that:

1. Reads the file line by line and uses a single ERE with `[[ =~ ]]` to check the format `TIMESTAMP LEVEL orders-api ... method=METHOD path=PATH status=CODE latency_ms=N order=BB-NNNNNN`, where TIMESTAMP is `YYYY-MM-DDTHH:MM:SS.mmmZ`, LEVEL is one of INFO, WARN, ERROR, METHOD one of GET, POST, PUT, DELETE, PATH starts with `/`, CODE has three digits starting 1-5, and N is one or more digits.
2. Prints `BAD <line number>: <line>` for each invalid line on standard output.
3. Prints a summary `checked=N bad=M` on standard error.
4. Exits 0 when all lines are valid, 1 when any is invalid, 2 on usage errors (no argument, unreadable file).
5. Comes with `valid.samples` (at least 5 lines) and `invalid.samples` (at least 8 lines, each breaking a different rule) and a one-line command that proves the validator classifies both files correctly.
6. Passes ShellCheck with no findings.

**Acceptance criteria:** all valid samples pass and every invalid sample is reported; exit statuses are as specified; the regex is in a variable; the script survives lines with backslashes and leading spaces (`IFS= read -r`).

Hints: [`../exercises/L09_hints.md`](../exercises/L09_hints.md) · Reference solution: [`../exercises/L09_solution.md`](../exercises/L09_solution.md) · Knowledge-check answers: [`../exercises/L09_answers.md`](../exercises/L09_answers.md)

## 13. Lesson summary

- A regular expression is a precise description of text: literals match themselves, metacharacters describe sets, positions and repetition.
- Bracket expressions (`[0-9]`, `[^ ]`, `[[:digit:]]`) match one character; anchors (`^`, `$`, `\b`) match positions; quantifiers (`* + ? {n,m}`) are greedy.
- Groups and alternation structure a pattern and capture parts of the match; `|` has the lowest precedence.
- Three dialects: BRE (`grep`, `sed`), ERE (`grep -E`, `sed -E`, `awk`, Bash `=~`) and PCRE (`grep -P`, Python). `\d` and lazy quantifiers are PCRE only; in `grep -E` they fail silently.
- Test every important pattern against should-match and should-not-match samples using the real tool.
- In Bash, keep the regex in an unquoted variable and read groups from `BASH_REMATCH` immediately.
- Globs and regexes look alike but differ; regex checks shape, not meaning.

## 14. Further learning

Optional. This lesson is complete without these.

- [regex101](https://regex101.com/) (regex101): paste a pattern and sample lines to see each token explained; set the flavour carefully (section 4.7).
- [RegexOne: Learn Regular Expressions](https://regexone.com/) (RegexOne): short interactive exercises that drill the basics from section 4.
- [The Linux Command Line (William Shotts)](https://linuxcommand.org/) (William Shotts, LinuxCommand.org): the free book's chapter on regular expressions covers POSIX classes and BRE vs ERE with further examples.
