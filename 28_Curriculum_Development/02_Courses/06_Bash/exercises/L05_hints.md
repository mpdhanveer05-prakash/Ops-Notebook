# C06-L05 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the skeleton</summary>

Write the header (usage, options, exit table) and `readonly` constants first. Then three helpers: `usage` (prints to stdout; redirect it to stderr when it follows an error), `warn` (`printf '%s: %s\n' "$PROG" "$*" >&2`) and `usage_error` (warn, usage to stderr, exit 2).
</details>

<details><summary>Hint 2: the parser</summary>

Use the `while (($#)); do case $1 in ... esac; done` loop from section 4.6, with branches for `-n|--top`, `--top=*`, `-s|--sort`, `--sort=*`, `-h|--help`, `-V|--version`, `--`, `-*` and `*`. Each value option checks `[[ -n ${2-} ]]` before `shift 2`.
</details>

<details><summary>Hint 3: validation</summary>

After the loop: at least one DIR (`(($# > 0))`), `[[ $top =~ ^[1-9][0-9]*$ ]]`, and `[[ $key == size || $key == name ]]`.
</details>

<details><summary>Hint 4: the work function</summary>

`du -sk -- "$dir"/*/` gives one `KIB<TAB>PATH` line per subdirectory (the trailing `/` limits the glob to directories). Sort numerically, largest first, with `sort -k1,1nr`, or by name with `sort -t $'\t' -k2,2`; keep the sort options in an array so one pipeline serves both. `head -n "$top"` limits the lines.
</details>

<details><summary>Hint 5: continuing after a bad DIR</summary>

Keep a `status` variable starting at 0. For an unreadable DIR, warn, set `status=3` and `continue`. `exit "$status"` at the end.
</details>
