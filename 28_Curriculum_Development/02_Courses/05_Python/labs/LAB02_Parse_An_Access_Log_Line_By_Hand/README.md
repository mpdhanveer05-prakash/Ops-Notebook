# C05-LAB02 Parse an access-log line by hand

> Lesson: [C05-L02 Values, strings and types for parsing text](../../lessons/L02_Values_Strings_And_Types_For_Parsing_Text.md) · Tier: `local` · Cost: free · About 45 minutes · Status: draft (setup, solution, check and cleanup ran in Git Bash on Windows with CPython 3.13; not yet run on ubu1 or in CI)

## Objective

Given five lines from the NGINX access log in front of Brewbase, extract client IP, method, path, status and bytes using only string methods, convert the numbers, and print one formatted summary line per log line. Success: the script prints the correct fields for all five lines, including the ones whose quoted user agent contains spaces.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04 with Python 3.12+. Free. Work in `~/c05-lab02`. The in-browser Python on the lesson page runs the same exercise.

## Prerequisites

- C05-L02 sections 4.4 to 4.6 and 7.3 to 7.4.

## Tools and versions

| Tool | Version written against |
|---|---|
| CPython | 3.12.3 / 3.13 |
| Bash | 5.2 (for the lab scripts) |

## What you will build (sketch)

```text
lines.txt (5 access-log lines) --> parse_line.py lines.txt --> 5 summary lines

IP (15, left) METHOD (6, left) PATH (26, left) STATUS (3, right) BYTES (7, right, thousands ",")  first 20 chars of user agent
```

The exact layout is `f"{ip:<15} {method:<6} {path:<26} {status:>3} {size:>7,}  {agent[:20]}"` (two spaces before the agent). Trailing spaces are ignored by the check.

## Steps

1. **Set up:** `bash setup.sh`, then `cat ~/c05-lab02/lines.txt`. Note line 4 (a query string), line 5 (`-` as the size) and the user agents with spaces.
2. **Explore in the REPL:** paste line 2 into `line = '...'` (it contains double quotes, so wrap it in single quotes) and try `line.split('"')`. Count the pieces and identify which index holds the request, the status and size, and the user agent (lesson section 5.2).
3. **Write `parse_line.py`:** read the file named in `sys.argv[1]` (default `lines.txt`) with `open(path, encoding="utf-8")`, and for each line (`for line in f:` with an indented block):
   - `ip` is everything before the first space (`partition`);
   - `method`, `path` and the protocol come from splitting the request piece;
   - `status` and `size` come from the piece after the request, converted with `int`; a size of `-` is `0`;
   - `agent` is the user-agent piece;
   - print with the layout above.
4. **Run it:** `cd ~/c05-lab02 && python3 parse_line.py lines.txt`. Expected:

   ```text
   203.0.113.7     GET    /api/menu                  200   1,843  curl/8.5.0
   198.51.100.23   POST   /api/orders                201     512  BrewbaseMobile/3.2 (
   203.0.113.150   GET    /static/app.js             304       0  Mozilla/5.0 (Windows
   198.51.100.4    GET    /api/inventory?store=7     502  24,871  Mozilla/5.0 (Linux;
   203.0.113.99    DELETE /api/orders/BB-004211      404       0  Go-http-client/1.1
   ```

5. **Check:** `bash check.sh`.

## Validation

`bash check.sh` runs `python3 parse_line.py lines.txt` and checks:

- exit status 0 and exactly five output lines;
- each line equals the expected text above (trailing spaces ignored);
- a hidden sixth line in the same format (different method, protocol `HTTP/2.0`, a seven-digit size) is parsed correctly, so hard-coded output fails;
- the script does not import `re` (regular expressions come in C05-L07).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ValueError: invalid literal for int() with base 10: '-'` on line 5 | size `-` converted directly | `0 if text == "-" else int(text)` |
| `ValueError: too many values to unpack` | splitting the whole line on spaces | split on `'"'` first, then split the pieces |
| Status column shows `"200` or path includes `HTTP/1.1` | wrong piece index | print `list(enumerate(line.split('"')))` and recount |
| Columns are off by one | missing the single spaces between fields or the two before the agent | copy the layout string exactly |
| `FAIL line 2 ... got 'BrewbaseMobile/3.2 (iOS 18.1)'` | agent not cut to 20 characters | `agent[:20]` |
| An extra blank output line | the file ends with an empty line, or you print `line` with its `\n` | skip empty lines: `line = line.strip()` then `if not line: continue` |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab02`; `bash check.sh --cleaned` confirms.

## Stretch goals

- Add the request time in milliseconds as a last column (`float` of the last piece, times 1000, one decimal).
- Print a total line: number of requests and total bytes with thousands separators.
- Mark lines with status 500 or above with `!`.
