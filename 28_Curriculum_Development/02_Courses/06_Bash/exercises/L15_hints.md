# C06-L15 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: fetch once, query many times</summary>

Store the response in a variable (`orders=$(curl -fsS "$base/orders.json")`) and feed it to each jq call with `<<< "$orders"`. `curl -f` makes the fetch fail on HTTP errors; handle that with exit 2.
</details>

<details><summary>Hint 2: the shape check</summary>

`jq -e 'type == "array" and all(.[]; has("status") and has("total_cents") and has("created_at"))'` exits 0 only if every order has the three keys. Redirect its `true` to `/dev/null`.
</details>

<details><summary>Hint 3: an optional time filter in one expression</summary>

Pass the option even when empty: `--arg since "$since"`, then `map(select($since == "" or .created_at >= $since))`. Save the filtered array with `jq -c` and use it for every report.
</details>

<details><summary>Hint 4: counts sorted by size</summary>

`group_by(.status) | map([.[0].status, length]) | sort_by(-.[1])[] | @tsv`, then `column -t` for alignment.
</details>

<details><summary>Hint 5: euros with two decimals</summary>

jq has no `printf`. With cents in `.`: `"\(. / 100 | floor).\(. % 100 | tostring | if length < 2 then "0" + . else . end)"`. Guard against no paid orders with `add // 0`.
</details>
