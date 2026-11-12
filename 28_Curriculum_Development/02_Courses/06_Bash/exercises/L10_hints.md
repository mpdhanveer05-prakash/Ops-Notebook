# C06-L10 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: counting without crashing</summary>

`total=$(wc -l < "$log")` prints only the number (no file name). For the 5xx count, remember that `grep -c` prints `0` *and* exits 1 when there is no match: `errors=$(grep -cE '" 5[0-9]{2} ' "$log" || [[ $? -eq 1 ]])`.
</details>

<details><summary>Hint 2: a percentage with one decimal using integers</summary>

Bash arithmetic is integer-only. Compute tenths of a percent: `tenths=$(( (errors * 1000 + total / 2) / total ))` (adding `total / 2` rounds to nearest). Print `$((tenths / 10)).$((tenths % 10))%`. Guard against `total` being 0.
</details>

<details><summary>Hint 3: the worst hour when there may be no errors</summary>

Inside a pipeline under `pipefail`, a grep that matches nothing fails the pipeline. Wrap it: `{ grep -E '...' "$log" || true; } | cut -d: -f2 | sort | uniq -c | sort -rn | head -n 1`. Then split the result with `read -r count hour <<< "$worst"` and handle an empty result.
</details>

<details><summary>Hint 4: paths without query strings</summary>

After extracting the path (`cut -d'"' -f2 | cut -d' ' -f2`), `cut -d'?' -f1` drops everything from the first `?`. A line without `?` is printed whole. Then `sort -u | wc -l`.
</details>

<details><summary>Hint 5: testing the no-error case</summary>

Make a log without 5xx: `grep -vE '" 5[0-9]{2} ' access.log > ok.log` and run your script on it. Then try a missing file and no argument, and check `echo $?` each time.
</details>
