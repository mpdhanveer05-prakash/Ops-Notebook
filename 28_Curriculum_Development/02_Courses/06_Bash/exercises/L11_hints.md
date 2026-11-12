# C06-L11 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: decide first, edit second</summary>

Three cases: the exact line `KEY=VALUE` already exists (print `unchanged`, touch nothing), an uncommented `KEY=` line exists (change it), or neither (append). `grep -qxF -- "$key=$value" "$file"` tests the first case literally; `grep -q "^$key=" "$file"` the second (the key is validated, so it contains no regex characters).
</details>

<details><summary>Hint 2: which characters break a substitution</summary>

In `s|pattern|replacement|`, the replacement treats `\` and `&` specially, and `|` ends it. Escape exactly those three in the value: `esc=$(printf '%s' "$value" | sed -e 's/[\|&]/\\&/g')`. Inside a bracket expression the backslash is literal, so `[\|&]` matches any of the three; the replacement `\\&` puts a backslash before the match.
</details>

<details><summary>Hint 3: one backup only</summary>

`cp -p -- "$file" "$file.bak"` right before a real change, then edit with plain `sed -i` (no suffix). The backup always holds the previous version, and there is never more than one.
</details>

<details><summary>Hint 4: proving idempotence</summary>

Run the script three times in a loop and print `sha256sum < file` after each run. The first run may change the file; runs 2 and 3 must print `unchanged` and the same checksum.
</details>
