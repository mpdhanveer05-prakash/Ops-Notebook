# C06-L02 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: required and optional settings</summary>

Put the checks at the very top: `: "${BB_ENV:?BB_ENV must be set}"` stops the script when it is missing. Optional values use defaults: `domain=${BB_DOMAIN:-brewbase.test}` and `prefix=${BB_PREFIX:-}` (the empty default keeps ShellCheck and later `set -u` happy).
</details>

<details><summary>Hint 2: splitting NAME=PORT without cut</summary>

`${pair%%=*}` removes the first `=` and everything after it, leaving the name. `${pair#*=}` removes everything up to the first `=`, leaving the port. If `pair` contains no `=` at all, both give the whole string back, so test `[[ $pair == *=* ]]` first.
</details>

<details><summary>Hint 3: validating the port</summary>

Check that it is digits only: `[[ $port =~ ^[0-9]+$ ]]` (a preview of C06-L03; a glob alternative is `[[ -n $port && $port != *[!0-9]* ]]`). Then compare as a number with `10#$port` so `08080` is decimal: `(( 10#$port >= 1 && 10#$port <= 65535 ))`.
</details>

<details><summary>Hint 4: sorted output from an associative array</summary>

`printf '%s\n' "${!ports[@]}" | sort` lists the keys in order. Read them into a normal array with `mapfile -t names < <(printf '%s\n' "${!ports[@]}" | sort)` (C06-L04 explains `mapfile` and `< <( )`), or loop over the sorted keys directly with `while read -r name`.
</details>

<details><summary>Hint 5: the table</summary>

`printf '%-10s %5d  %s\n' "$name" "${ports[$name]}" "$url"` pads the name to 10 characters (left-aligned) and the port to 5 (right-aligned). `${BB_ENV^^}` upper-cases the environment for the summary.
</details>
