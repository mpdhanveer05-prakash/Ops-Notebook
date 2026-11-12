# C02-L12 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: passing --file to every call</summary>

Build an array once and reuse it: `jc=(journalctl --no-pager -q)`, then if `--file PATH` was given, `jc+=(--file "$PATH")`. Call `"${jc[@]}" -t sshd ...`. Do the same for the time range (`--since`/`--until`), defaulting to `--since -24h`.
</details>

<details><summary>Hint 2: counting with no entries</summary>

With `set -o pipefail`, a `grep` that finds nothing fails the pipeline. `journalctl` with `-q` returns 0 even with no entries, and `wc -l` then prints 0, so prefer `journalctl -g` for matching and avoid `grep` in pipelines. Where you must use `grep`, add `|| true`.
</details>

<details><summary>Hint 3: top IP addresses</summary>

`-o cat` gives just the messages: `Failed password for root from 203.0.113.45 port 50001 ssh2`. `sed -E 's/.* from ([0-9a-f.:]+) port .*/\1/'` keeps the address; then `sort | uniq -c | sort -rn | head -n 3`.
</details>

<details><summary>Hint 4: units that failed</summary>

systemd's message is `UNIT: Failed with result '...'.` Select with `-g "Failed with result"`, keep the part before the first colon with `sed 's/:.*//'`, and count.
</details>

<details><summary>Hint 5: boots and disk usage with --file</summary>

`journalctl --file PATH --list-boots` and `journalctl --file PATH --disk-usage` both work. Count boot lines with `grep -cE '^ *-?[0-9]+ +[0-9a-f]{32}'` (the header line, if present, does not match).
</details>

<details><summary>Hint 6: time zones</summary>

Run the test with `TZ=UTC ./morning-report.sh --file ... --since "2026-11-09 00:00" --until "2026-11-11 00:00"` so the times you pass are read as UTC.
</details>
