# C06-L12 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the hour</summary>

The timestamp is field 1, `2026-11-10T08:00:00.485Z`. Characters 12 and 13 are the hour: `substr($1, 12, 2)`.
</details>

<details><summary>Hint 2: finding status and latency</summary>

Loop over the fields from 4 to `NF` and match prefixes: `if ($i ~ /^status=/) status = substr($i, 8)`. If either value is still empty after the loop, the line is not a request line: count it in `skipped` and `next`.
</details>

<details><summary>Hint 3: the option</summary>

Use `getopts ':t:'` in Bash, check `OPTARG` is digits with `[[ $OPTARG =~ ^[0-9]+$ ]]`, then pass it with `awk -v limit="$limit"`.
</details>

<details><summary>Hint 4: stable output</summary>

Print the header with `printf` *before* the awk command, and pipe only awk's output into `sort`, so the header stays on top. Print the skipped count to `"/dev/stderr"` in the `END` block - it does not go through `sort`.
</details>

<details><summary>Hint 5: proving it</summary>

Add up the requests and errors columns (awk again: `NR > 1 { r += $2; e += $3 }`) and compare with `grep -c` on the log. Then run the script with `awk` pointing to mawk and to gawk and `diff` the outputs.
</details>
