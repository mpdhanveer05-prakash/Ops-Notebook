# C05-L07 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: two formats, one dispatcher</summary>

`s = line.strip()`. If `s.startswith("{")` use the JSON branch, otherwise the text branch. A blank line and a traceback line both fall into the text branch and simply fail to match, which gives you `None` for free.
</details>

<details><summary>Hint 2: the text pattern</summary>

Build it in pieces and keep it anchored with `fullmatch`. The line is: date, time with a comma and milliseconds, level in capitals, service, free-text message, then `order=...`, `attempt=...`, `duration=...ms`. A lazy `(?P<msg>.*?)` followed by the literal ` order=` captures the message without swallowing the fields after it. Use `\S+` for the order and `\d+` for the numbers. Test with `print(TEXT.fullmatch(line))` on the first sample line before writing anything else.
</details>

<details><summary>Hint 3: the JSON branch</summary>

`d = json.loads(s)` and read `d["ts"]`, `d["level"]`, `d["msg"]`, `d["duration_ms"]`. The hour is the first part of the timestamp: a small compiled pattern such as `(?P<date>\d{4}-\d\d-\d\d)T(?P<hour>\d\d):` gives you `"2026-11-13 10:00"` after formatting. Catch `json.JSONDecodeError` for the truncated line, and `KeyError` for a record without a field.
</details>

<details><summary>Hint 4: the same shape from both</summary>

Both branches return `{"hour": ..., "level": ..., "msg": ..., "ms": int(...)}`. Converting `ms` to `int` in `parse` means the aggregation code never sees strings that look like numbers.
</details>

<details><summary>Hint 5: aggregating</summary>

Three `Counter` objects: levels, error messages and errors per hour. Remember the slowest record with a plain variable that starts as `None`. Rank messages with `sorted(items, key=lambda kv: (-kv[1], kv[0]))[:3]` and sort the hours as text (the `YYYY-MM-DD HH:00` form sorts correctly).
</details>

<details><summary>Hint 6: proving the parser is safe</summary>

Append a line with 50,000 characters after `order=` and run the script: it should finish in well under a second. If it does not, look for nested quantifiers or a `.*` followed by another `.*` in your pattern.
</details>
