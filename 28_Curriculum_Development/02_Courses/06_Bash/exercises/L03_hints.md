# C06-L03 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: start from the contract</summary>

Write the header first: usage, the two environment settings with defaults, and the table 0 OK / 1 WARNING / 2 CRITICAL / 3 UNKNOWN. Then define `readonly EXIT_OK=0 EXIT_WARN=1 EXIT_CRIT=2 EXIT_UNKNOWN=3` and use the names everywhere.
</details>

<details><summary>Hint 2: validating the limits</summary>

`[[ $WARN_HOURS =~ ^[0-9]+$ ]]` proves it is a whole number. Only then is `(( WARN_HOURS >= CRIT_HOURS ))` safe; put the regex tests first in one `if` joined with `||`, so the arithmetic is skipped when a value is not a number.
</details>

<details><summary>Hint 3: the newest file without ls</summary>

```bash
newest=""
for f in "$dir"/*; do
  [[ -f $f ]] || continue
  if [[ -z $newest || $f -nt $newest ]]; then newest=$f; fi
done
```

If the directory is empty, the glob stays literal, `-f` is false, and `newest` stays empty.
</details>

<details><summary>Hint 4: age in hours</summary>

`date +%s` is "now" in seconds since 1970; `stat -c %Y FILE` is the file's modification time in the same unit (GNU stat). `$(( (now - mtime) / 3600 ))` is whole hours. Test old files with `touch -d '30 hours ago' FILE`.
</details>

<details><summary>Hint 5: order of the decisions</summary>

Check from most to least severe: no file (critical), too old for `CRIT_HOURS` (critical), empty (warning), too old for `WARN_HOURS` (warning), otherwise OK. Each branch prints one line and exits, so the first match wins.
</details>
