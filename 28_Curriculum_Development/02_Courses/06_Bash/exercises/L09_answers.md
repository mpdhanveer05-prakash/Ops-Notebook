# C06-L09 Knowledge check: answers

1. **b) `status=4[0-9]{2} `.** It names the field, requires a 4 and exactly two more digits, and ends at the space that separates fields. (a) `4..` matches any 4 followed by two characters anywhere, including inside `latency_ms=412` or `BB-004211`. (c) `\d` is PCRE syntax; in `grep -E` it is a literal `d`, so nothing matches. (d) `4*` means "zero or more 4s", which matches `status=` on every line.

2. `grep '^[0-9]\+\.[0-9]\+$'` - in GNU BRE `+` needs a backslash to mean "one or more" (portable BRE: `[0-9][0-9]*`). The escaped dot is a literal dot in both dialects; `^` and `$` are anchors in both.

3. **`\d` is not part of ERE.** GNU grep treats `\d` as the letter `d`, so the pattern means "a `v` followed by one or more `d`s". No line contains that, so grep prints nothing and returns 1 ("no lines selected"). grep 3.8 and later also warn `stray \ before d` on standard error. Fix: `grep -E 'v[0-9]+'`, or `grep -P 'v\d+'`.

4. **Quantifiers are greedy:** `.*` extends as far as possible, so the match runs from the first `"` to the *last* `"` on the line. The portable fix is a negated class: `grep -o '"[^"]*"'` - "a quote, any characters that are not quotes, a quote" - which prints `"GET /menu HTTP/1.1"` as the first match. (`grep -oP '".*?"'` also works but needs PCRE.)

5. **The regex is quoted**, so Bash compares the branch name with the literal text `^release/[0-9]+$`, which never matches. Fix: `re='^release/[0-9]+$'; [[ $branch =~ $re ]]`. The variable avoids quoting problems and keeps the right-hand side unquoted.

6. Example:
   ```bash
   re='order=BB-([0-9]{6})'
   if [[ $line =~ $re ]]; then
     id=${BASH_REMATCH[1]}
     echo "$id"
   else
     echo "no order"
   fi
   ```
   Group 1 holds just the digits; `BASH_REMATCH[0]` would be `order=BB-301194`. Tested with the line `... order=BB-301194`, it prints `301194`.

7. Good should-not-match samples include: `999.1.1.1` (part over 255), `10.0.0` (only three parts), `10.0.0.1.5` (five parts, if the pattern is anchored), `10a0b0c1` (letters where dots belong, catches unescaped dots), `1.2.3.04x`. A regex checks the *shape* (four groups of one to three digits separated by dots); checking that each number is 0-255 - and whether the address is in the right network - is a numeric question better answered in code or with a real parser (for example Python's `ipaddress`).

8. In a glob `*` means "any string of characters" on its own. In a regex `*` means "zero or more of the previous item", so `a*` is "zero or more `a`s". The glob `*.log` is the regex `^.*\.log$`: anchored at both ends (globs must match the whole name), `.*` for "anything" and an escaped dot.
