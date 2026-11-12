# C06-L13 Knowledge check: answers

1. **Check the regex dialect first:** `\d` is PCRE; in `grep -E` it means a literal `d`, so nothing matches (grep 3.8+ warns `stray \ before d` on stderr). Confirm by running the grep alone with `| wc -l`. Fix: `grep -E 'latency=[0-9]+'` (or `grep -P` if the rest of the pipeline does not care).

2. **Cron runs with a minimal environment and often a different locale** (or none), so `sort` uses different collation rules, and `uniq` may group differently. Make it deterministic by setting `export LC_ALL=C` at the top of the script (byte order, same everywhere).

3. **Likely cause: awk's default field separator splits on spaces as well as tabs,** and some column before the status contains spaces, so the status is not `$4`. Confirm with `awk '{print NF}' file | sort | uniq -c` (more fields than expected) and with `cat -A file | head` (tabs show as `^I`); compare with `awk -F'\t' '{print NF}'`. Fix: `-F'\t'`.

4. Make them visible with `cat -A` (`^M` before `$`), `od -c` (`\r \n`), `sed -n l` or `file` ("with CRLF line terminators"). Remove with `tr -d '\r'`, `sed 's/\r$//'`, awk `sub(/\r$/, "")`, or `dos2unix` if installed.

5. **b) and c).** (b) the command substitution's status 1 becomes the assignment's status and `set -e` exits. (c) with `pipefail`, grep's 1 makes the pipeline fail even though `wc` succeeds. (a) is safe because `if` consumes the status; (d) is safe because `|| true` turns it into 0 (also hiding status 2).

6. **grep's output goes into a pipe, so it is block-buffered:** matching lines collect in grep's buffer (several KiB) and reach the `while` loop only when the buffer fills - for a quiet service, maybe never. Fix: `tail -F app.log | grep --line-buffered ERROR | while IFS= read -r l; do notify "$l"; done` (also `-F` to survive log rotation, and `IFS= read -r` to keep the line intact).

7. A good sample contains input that **must trigger** (a burst, including the odd format that was missed - CRLF lines), input that **must not** (normal traffic, the exact threshold), and the expected result for each; it is small, deterministic and stored next to the script. Keep it to catch regressions: the next edit that reintroduces `\d` or drops the CR handling fails the sample immediately instead of in the next incident.

8. For example: (1) feed a known sample through each stage in turn with `| wc -l` to see where lines disappear; (2) inspect the data bytes (`cat -A`, `awk -F'\t' '{print NF}'`) for separators and CRs, and check the locale and awk implementation; (3) run the script with `bash -x` and without `2>/dev/null` to see startup failures and warnings - and test live with `--line-buffered`/`fflush()` in mind, since a file-based test does not reveal buffering.
