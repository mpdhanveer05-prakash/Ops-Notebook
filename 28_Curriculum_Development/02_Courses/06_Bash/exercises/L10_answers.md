# C06-L10 Knowledge check: answers

1. **b) `grep -rl --include='*.conf' proxy_pass /etc/nginx`.** `-r` recurses, `-l` prints file names only, `--include` limits the search to `.conf` files. (a) fails because `/etc/nginx` is a directory and `-c` prints counts; (c) prints non-matching lines; (d) looks for *files named* `proxy_pass`.

2. **The script exits at that line.** `grep -c` prints `0` and returns 1 when nothing matches; the command substitution's status becomes the assignment's status, and `set -e` stops the script - on the best day. Fix that still fails on a missing file: `n=$(grep -c 'ERROR' "$log" || [[ $? -eq 1 ]])`. Status 1 is accepted (and `0` was already printed), while status 2 makes `[[ ]]` false, so the script still stops. Checking `[[ -r $log ]]` first is a good addition.

3. **`uniq` only merges adjacent equal lines.** Without `sort` first, the same IP appears in many separate runs, each counted separately, so the counts are fragments and the same address can appear several times in the "top" list. Correct: `cut -d' ' -f1 access.log | sort | uniq -c | sort -rn | head`.

4. `cut -d'"' -f2 access.log | cut -d' ' -f2 | sort | uniq -c | sort -rn | head -n 5` - the request is quoted field 2 (`GET /menu HTTP/1.1`); its second space-separated word is the path.

5. **Different locales.** `sort` and `uniq` follow the locale's collation; one machine may use `en_US.UTF-8` and the other `C.UTF-8` or `C`. Ties and non-ASCII or mixed-case values then sort differently. Fix: `export LC_ALL=C` in the script (or before the pipeline) on both machines.

6. `-t,` makes the comma the field separator; `-k3,3n` sorts numerically by field 3 *only*. `-k3n` sorts by a key running from field 3 to the end of the line - for numeric sorting the number at the start of that key decides, but ties are then broken by the rest of the line instead of the whole line, so results can differ; `-k3,3n` states exactly what is meant.

7. **xargs splits its input at blanks and treats quotes specially**, so a file such as `/srv/logs/web 1.log` becomes the two arguments `/srv/logs/web` and `1.log`, and a name with an apostrophe makes xargs abort. Safe: `find /srv/logs -name '*.log' -print0 | xargs -0 grep -l timeout` (or `find /srv/logs -name '*.log' -exec grep -l timeout {} +`).

8. `comm -13 <(LC_ALL=C sort -u ips-yesterday.txt) <(LC_ALL=C sort -u ips-today.txt)` - `comm` needs sorted input; `-1` hides lines only in yesterday's list, `-3` hides lines in both, leaving lines only in today's list. Running `comm` itself with `LC_ALL=C` (export it) avoids order warnings.
