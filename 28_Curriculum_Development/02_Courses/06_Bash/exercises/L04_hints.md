# C06-L04 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: read whole lines first</summary>

Read each line with `while IFS= read -r line || [[ -n $line ]]; do ... done < "$1"`, count line numbers yourself, and remove a Windows carriage return at once: `line=${line%$'\r'}`. Then a blank line is simply `[[ -z $line ]]`.
</details>

<details><summary>Hint 2: then split the fields</summary>

Split the cleaned line with a here-string: `IFS=, read -r item qty location <<<"$line"`. Splitting after cleaning avoids a `\r` hiding in the last field.
</details>

<details><summary>Hint 3: validation</summary>

`[[ -z $item || -z $location || ! $qty =~ ^[0-9]+$ ]]` catches the invalid lines. Report with `printf 'line %d skipped: %s\n' "$lineno" "$line" >&2`, count them, and `continue`.
</details>

<details><summary>Hint 4: summing per location</summary>

`declare -A total=()` before the loop. Inside: `total[$location]=$(( ${total[$location]:-0} + 10#$qty ))`. `10#` makes `05` decimal; `:-0` handles the first quantity for a location.
</details>

<details><summary>Hint 5: sorted output</summary>

Sort the keys and read them back in the current shell: `while IFS= read -r loc; do ...; done < <(printf '%s\n' "${!total[@]}" | LC_ALL=C sort)`.
</details>
