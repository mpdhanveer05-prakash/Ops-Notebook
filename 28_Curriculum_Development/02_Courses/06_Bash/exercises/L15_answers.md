# C06-L15 Knowledge check: answers

1. `jq '.items[].sku'` outputs **three separate JSON values**, three quoted strings on three lines (a stream). `jq '[.items[].sku]'` collects the same stream into **one array** of three strings, pretty-printed over several lines. Use the array form when the next step needs one value (`length`, `sort`, `@csv`).

2. `jq -r '.items[] | select(.stock == 0) | .name' inventory.json`

3. **The shell value becomes part of the filter.** A name containing `"` or `\` ends the string early or creates an invalid filter, and a crafted value can change the filter's logic. Correct: `jq --arg name "$name" '.[] | select(.name == $name)'`.

4. **`--arg` always creates a string,** so `$limit` is `"10"`. In jq's ordering every number is less than every string, so `.stock < "10"` is true for every item. Use `--argjson limit 10` (or `($limit | tonumber)`).

5. jq prints **`null`** (with `-r`, the text `null`) and exits 0, so the script carries on with the word "null" as a version. Use `jq -er '.version' meta.json` - exit 1 when the value is null or false - and stop: `version=$(jq -er '.version' meta.json) || { echo "no version" >&2; exit 1; }`.

6. `jq -r '["id","status"], (.[] | [.id, .status]) | @csv' orders.json` - the header array and each order's array are both formatted by `@csv` (strings quoted).

7. **`"unassigned"`** - the alternative operator treats `false` like `null`. That is a problem when `false` is a meaningful value (for example `"billable": false` would turn into the default). Use an explicit test: `if .owner == null then "unassigned" else .owner end`, or `has("owner")`.

8. The shell opens `f.json` for writing (truncating it to zero bytes) **before** jq reads it, so jq reads an empty file and the data is lost. Write to a temporary file and move it: `jq '.a = 1' f.json > f.json.tmp && mv f.json.tmp f.json` (or `mktemp` in the same directory, C06-L08).
