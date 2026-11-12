# C06-L04 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3) on the author's workstation; the output below comes from that run.

## stock-summary.sh

```bash
#!/usr/bin/env bash
# stock-summary.sh - total stock quantity per location from a Brewbase stock CSV.
# Usage:   stock-summary.sh FILE        (FILE lines: item,qty,location; first line may be a header)
# Output:  "location<TAB>total" sorted by location, then "ALL<TAB>total"; bad lines reported on stderr
# Exit status: 0 = all lines valid, 1 = some lines skipped, 2 = usage error
if [[ $# -ne 1 || ! -r $1 ]]; then
  printf 'usage: %s FILE\n' "${0##*/}" >&2
  exit 2
fi

declare -A total=()
lineno=0 bad=0 all=0
while IFS= read -r line || [[ -n $line ]]; do
  lineno=$((lineno + 1))
  line=${line%$'\r'}                                      # tolerate Windows line endings
  IFS=, read -r item qty location <<<"$line"
  [[ $lineno -eq 1 && $item == item ]] && continue        # header
  [[ -z $line ]] && continue                              # blank line
  if [[ -z $item || -z $location || ! $qty =~ ^[0-9]+$ ]]; then
    printf 'line %d skipped: %s,%s,%s\n' "$lineno" "$item" "$qty" "$location" >&2
    bad=$((bad + 1))
    continue
  fi
  total[$location]=$(( ${total[$location]:-0} + 10#$qty ))
  all=$((all + 10#$qty))
done <"$1"

while IFS= read -r location; do
  printf '%s\t%d\n' "$location" "${total[$location]}"
done < <(printf '%s\n' "${!total[@]}" | LC_ALL=C sort)
printf 'ALL\t%d\n' "$all"
((bad == 0)) || exit 1
exit 0
```

## Test run

```text
$ ./stock-summary.sh stock.csv; echo rc=$?
line 5 skipped: cups,x,Central
Central	30
Store 4	17
ALL	47
rc=1
```

## Notes

- Cleaning the line before splitting means the carriage return can never end up inside `location`, and a blank Windows line (`\r` alone) becomes truly empty.
- The output loop reads the sorted keys through `< <( )`, so it runs in the current shell and can read the associative array (a piped loop could read it too, but would lose anything it set).
- `LC_ALL=C sort` gives byte order: capital letters before lower case, so `Central` sorts before `Store 4` everywhere.

## Marking notes

| Criterion | Marks |
|---|---|
| Correct line loop: `IFS=`, `-r`, unterminated last line, CRLF | 3 |
| Validation with line numbers on stderr, exit 1 | 2 |
| Associative-array totals with `10#`, computed in the current shell | 3 |
| Sorted tab-separated output, usage exit 2 | 1 |
| ShellCheck clean | 1 |
