# C02-L22 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: which files do you have?</summary>

`ls -l /var/log/sysstat/` (Rocky: `/var/log/sa/`). Files called `saDD` are binary data, one per day of the month; `sarDD` files, if present, are the daily text summaries written by `sysstat-summary.timer`. Run `sar -u -f /var/log/sysstat/saDD | head` on one to see the format before writing anything.
</details>

<details><summary>Hint 2: stable parsing</summary>

Set `LC_ALL=C` so times are `HH:MM:SS` (one column) and decimals use a dot. Skip the `Average:` lines when you want maxima and minima of real intervals, and skip `LINUX RESTART` lines. Find a column by its header name when its position might change (`kbavail` moved between sysstat versions); `$NF` (the last field) is safe for `%idle` and `%util`.
</details>

<details><summary>Hint 3: one awk per metric</summary>

Do not try to parse everything in one pass. A pattern that works: `sar -q -f FILE | awk '$2 ~ /^[0-9]+$/ && $1 != "Average:" { if ($2 > m) m = $2 } END { print m + 0 }'` prints the maximum run queue. Copy the pattern for each metric, changing the report option and the column.
</details>

<details><summary>Hint 4: finding the busiest interval</summary>

`sar -u -f FILE | sort -k8 -n | head -n 3` sorts by `%idle` (column 8 with `LC_ALL=C`), so the lowest idle, the busiest, comes first. Then look at that time window with `journalctl --since "YYYY-MM-DD HH:MM" --until "..."`, `last` and your own notes.
</details>
