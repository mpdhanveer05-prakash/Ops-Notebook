# C05-L07 Knowledge check: answers

1. `re.search` finds the pattern anywhere in the string; `re.match` requires it to match at the **start** (but not necessarily to the end); `re.fullmatch` requires the **whole** string to match. To check that a whole line has the shape of an access-log line, use `fullmatch`: it rejects lines that fit only partly, so you never process half-parsed garbage. (Objective 1.)

2. A backslash is special in ordinary strings (`"\n"` is a newline, and `"\d"` is an invalid escape that produces a warning), so the regex engine would not receive the pattern you wrote. In a raw string the backslash is kept literally, so `r"\d+"` reaches `re` unchanged. `len(r"\n")` is `2` (a backslash and an `n`), while `len("\n")` is `1`.

3. ```python
   import re
   pat = re.compile(r"Failed password for (?P<user>\S+) from (?P<ip>\d+\.\d+\.\d+\.\d+) port \d+")
   m = pat.search(line)
   rec = m.groupdict() if m else None     # {'user': 'admin', 'ip': '198.51.100.7'}
   ```
   `search` is used because the real line begins with a timestamp and a host name; `groupdict()` returns the named groups as a dictionary.

4. `re.findall(r'"(.*)"', s)` returns `['b c" "d e']`: the greedy `.*` runs to the **last** quote on the line, so it swallows everything between the first and last quotes. `re.findall(r'"([^"]*)"', s)` returns `['b c', 'd e']`: the negated class `[^"]` cannot match a quote, so each group stops at the next quote. (`.*?`, the lazy form, gives the same result here.)

5. (a) A string method: `"timeout" in line`, because the question is only "does it contain a word". (b) `json.loads(line)` per line and read `rec["latency_ms"]`, because JSON has a real parser that handles types and escaping, and a regex on JSON breaks on nesting and escaped quotes. (c) A regular expression with named groups (`fullmatch`), because the line has a repeating shape with mixed delimiters and spaces inside quoted fields, which `split()` cannot handle. (Objective 2.)

6. `LOG.fullmatch(line)` returned `None` for line 998 (for example a binary probe or a truncated line), and the code called `.groupdict()` on it. Fix: make `parse` return `None` when there is no match, have the loop count that as malformed and `continue`, and print the number of malformed lines in the report. (Objective 4.)

7. ```python
   ips = Counter(rec["ip"] for rec in records)
   top3 = sorted(ips.items(), key=lambda kv: (-kv[1], kv[0]))[:3]
   print(top3)
   ```
   The key `(-count, ip)` orders by count descending and then by IP ascending, so ties are resolved the same way every run. (`most_common(3)` also works but resolves ties by first appearance.) (Objective 3.)

8. Ask how many requests the minute contained (a rate of 1 error out of 1 request is 100 % and means nothing) and what the baseline is for that endpoint and time of day, and check that "error" is defined as 5xx rather than all non-2xx. Add a minimum-request rule, ignoring periods with fewer than a set number of requests (the lab uses 20), and print counts beside the percentage (for example `8/35 = 22.9 %`).

9. The pattern has a quantified group (`(\w+\s?)+`) in which the inner part can match the same characters in many different ways (the optional space makes the split points ambiguous). When the overall match fails, for example on a long run of letters ending in an odd character, the engine backtracks through exponentially many splits: catastrophic backtracking (ReDoS). A safer pattern with no nesting: `^[\w\s]+$`, ideally with a limit on the input length.

10. (1) Look at a sample of the malformed lines (the report keeps a few) and compare them with the pattern: has a field changed (a new column, a different time format, quoting)? (2) Check whether the failures begin at a point in time (first malformed line number or timestamp) matching the deployment, and whether all malformed lines share one shape. (3) Write the new sample lines into a test for `parse`, see it fail, adjust the pattern (or add a second format with a dispatcher), and rerun the report, checking the malformed share falls. Only then change code; never loosen the pattern blindly to `.*`.
