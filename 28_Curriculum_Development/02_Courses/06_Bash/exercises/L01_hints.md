# C06-L01 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: never run the real command</summary>

Remove the first word of the line and put your own function in its place. Parameter expansion does this without any external tool: `${line#* }` deletes everything up to and including the first space. Handle the case where the line has no space at all.
</details>

<details><summary>Hint 2: let a real Bash do the expanding</summary>

Do not try to imitate expansion yourself. Hand the rewritten line to a child shell: `bash -c "...; printargs $rest"`. The child must know `printargs`: `declare -f printargs` prints a function's definition as text you can put at the start of the `-c` string.
</details>

<details><summary>Hint 3: printing empty and spaced arguments visibly</summary>

`for a in "$@"; do printf '%3d <%s>\n' "$i" "$a"; done` shows empty arguments as `<>` and keeps spaces. Print `$#` first, so zero arguments is visible too.
</details>

<details><summary>Hint 4: a small trace</summary>

Turn on `set -x` just before the call with `PS4='+ expanded: '`, and turn it off as the first thing inside the function with `{ set +x; } 2>/dev/null` so only one trace line appears.
</details>

<details><summary>Hint 5: the warning</summary>

Delete the quoted parts and look at what is left: `sed -e "s/'[^']*'//g" -e 's/"[^"]*"//g' <<<"$line"`. If a `$` remains, warn on standard error (`>&2`).
</details>
