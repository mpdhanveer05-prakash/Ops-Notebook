# C06-L04 Knowledge check: answers

1. **c).** `IFS=` keeps leading and trailing blanks, `-r` keeps backslashes, and the redirect after `done` feeds the file to the loop. (a) iterates over words and globs them; (b) strips leading blanks and eats backslashes; (d) is not valid as written (a `for` loop does not read standard input).

2. **The `while` loop is the last part of a pipeline, so it runs in a subshell; `total` is updated in that child and the parent's `total` stays 0.** Fixes: `while read -r size _; do ...; done < <(du -s /srv/*)`; or `shopt -s lastpipe` in a script; or collect first with `mapfile -t lines < <(du -s /srv/*)` and loop over the array. (Also: `du -s /srv/* | awk '{s+=$1} END {print s}'`.)

3. ```bash
   while IFS= read -r line || [[ -n $line ]]; do
     printf '%s\n' "$line"
   done < notes.txt
   ```
   `read` returns non-zero at end of file even when it read a partial last line into `line`; `|| [[ -n $line ]]` keeps that iteration.

4. **A Linux file name may contain every byte except `/` and `\0`,** including spaces, tabs and newlines. Any visible separator can appear inside a name and make the list ambiguous; `\0` cannot, because the kernel uses it to end strings.

5. `find /srv/brewbase/logs -type f -name '*.log' -mtime +7 -exec gzip -- {} +`. Each name is passed as a separate argument, never split. (`... -print0 | xargs -0 gzip --` is equally correct.)

6. **`ssh` reads its standard input, which is the loop's input, so it consumes the remaining lines of `hosts.txt`;** the next `read` finds end of file. Fix: `ssh -n "$host" df -h /` (stdin from `/dev/null`), or `ssh "$host" df -h / < /dev/null`, or read the loop from another descriptor: `while read -r host <&3; do ...; done 3< hosts.txt`.

7. **b) `y,z`.** With two names, the first gets the first field and the last name gets the rest of the line, separators included.

8. Any two of: names with spaces or newlines are split into pieces; `ls` replaces or quotes unusual characters depending on the terminal; its format depends on locale, options and aliases; it is slower and adds a process. To count: `shopt -s nullglob; files=("$dir"/*); echo "${#files[@]}"` (add `dotglob` to include hidden files), or `find "$dir" -mindepth 1 -maxdepth 1 -printf . | wc -c`.
