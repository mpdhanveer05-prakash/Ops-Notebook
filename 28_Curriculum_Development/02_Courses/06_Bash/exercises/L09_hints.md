# C06-L09 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: build the regex in pieces</summary>

Write each field as its own variable and join them: `ts='[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z'`, then `re="^$ts (INFO|WARN|ERROR) orders-api ..."`. Double quotes are fine for joining because the pieces contain no `$` of their own. Test each piece with `grep -E` on one sample line before joining.
</details>

<details><summary>Hint 2: the "anything in between" part</summary>

Real lines have extra fields (`req=...`) between the service name and `method=`. Use ` .*method=` there - `.*` is acceptable *between* well-anchored labels, because the labels on both sides pin it down. Anchor the whole pattern with `^` and `$` so leading spaces or trailing junk make a line invalid.
</details>

<details><summary>Hint 3: reading lines faithfully</summary>

`while IFS= read -r line || [[ -n $line ]]; do` keeps leading spaces (`IFS=`), keeps backslashes (`-r`) and still processes a last line without a newline. Count lines yourself with `n=$((n + 1))`.
</details>

<details><summary>Hint 4: exit status without set -e surprises</summary>

A failed `[[ =~ ]]` returns 1, which `set -e` would treat as fatal in some positions. Using it as an `if` condition is always safe. End the script with `(( bad == 0 ))`: its status (0 or 1) becomes the script's exit status.
</details>

<details><summary>Hint 5: invalid samples that each break one rule</summary>

Start from one valid line and change exactly one thing per sample: a space instead of `T`, no milliseconds, `DEBUG`, another service name, `PATCH`, a path without `/`, status `600`, latency `fast`, a five-digit order ID, a leading space. If a sample passes, your regex is missing that rule.
</details>
