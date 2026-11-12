# C06-L02 Knowledge check: answers

1. **c) `title="Store 4"`.** (a) runs a command `title` with two arguments; (b) sets `title=Store` only for a command named `4`; (d) expands `$title` first, producing a word such as `=Store 4`, which Bash tries to run as a command.

2. `${f##*/}` gives `orders-2026-11-03.log.gz` (longest match of `*/` removed from the start). `${f%/*}` gives `/var/log/brewbase` (shortest `/*` removed from the end). For the bare name, remove from the first dot of the base name: `b=${f##*/}; echo "${b%%.*}"` gives `orders-2026-11-03`. (`${f%%.*}` alone would keep the directory.)

3. **`:-` only substitutes; `:=` also assigns.** After `${PORT:=8080}`, `PORT` holds 8080 for the rest of the script; after `${PORT:-8080}` it is still unset. **The colon decides whether "empty" counts as missing:** `${PORT:-8080}` gives 8080 when `PORT` is unset *or* empty; `${PORT-8080}` gives 8080 only when it is unset, and keeps an empty value.

4. **`rsync "$@"`.** `$*` unquoted joins all arguments and splits them again on IFS, so `Q4 reports` becomes two arguments. `"$@"` expands to exactly the original arguments, one word each, including spaces.

5. `: "${BB_ENV:?BB_ENV must be set}"`. The `:` builtin ignores its arguments, so the line exists only to trigger the expansion. If `BB_ENV` is unset or empty, Bash prints `BB_ENV: BB_ENV must be set` to standard error and the script exits with status 1.

6. **b).** The variable is a shell variable; only exported variables are copied into a child's environment, so `os.environ["BB_ENV"]` raises `KeyError`. Fix: `export BB_ENV=staging` or `BB_ENV=staging python3 deploy.py`.

7. Example:
   ```bash
   declare -A ports=([web]=80 [orders]=8080 [inventory]=8081)
   ports[ssh]=22
   for name in "${!ports[@]}"; do printf '%s %s\n' "$name" "${ports[$name]}"; done | sort
   ```
   Output: `inventory 8081`, `orders 8080`, `ssh 22`, `web 80`. `declare -A` is required, and `sort` is needed because associative arrays have no order.

8. **`date +%d` returns `08` and `09`; a leading zero makes Bash read the number as octal, where 8 and 9 are not valid digits** ("value too great for base"). Fix: `next=$(( 10#$day + 1 ))`, or ask `date` for an unpadded number with `date +%-d` (GNU date).

9. **When you need a literal control character or a single quote in a string.** Examples: `IFS=$'\n'` (newline only), `${line%$'\r'}` (remove a Windows carriage return), `printf '%s\n' $'col1\tcol2'` (a tab), `$'it\'s'`. It is a Bash feature; in POSIX `sh` scripts use `printf` instead.
