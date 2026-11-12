# C06-L03 Knowledge check: answers

1. **c) 0.** Without an explicit `exit`, a script's status is that of the last command it ran, here a successful `echo`. The text `CRITICAL` means nothing to a monitoring system. End every path with an explicit `exit N`.

2. `[[ -f /etc/brewbase/check.conf && -r /etc/brewbase/check.conf ]] || { echo "config missing" >&2; exit 3; }`. The braces group the two commands in the current shell (parentheses would create a subshell whose `exit` does not end the script). `-r` alone would also be true for a readable directory, hence `-f`.

3. **`<` and `>` inside `[[ ]]` compare strings in sort order, not numbers.** `"9" > "90"` is true as text, `"100" > "90"` is false. Use arithmetic: `(( used > 90 ))` or `[[ $used -gt 90 ]]`, after making sure `used` is a plain integer (strip the `%` with `${used%\%}`).

4. **Without `--fail`, curl exits 0 for any HTTP answer, including 503,** because the transfer itself worked. Use `curl --fail --silent --show-error --max-time 2 http://127.0.0.1:3000/healthz && echo healthy`; curl then exits 22 for 4xx/5xx and 28 on timeout.

5. **b).** An unquoted right side of `==` inside `[[ ]]` is a glob pattern, and the left side is not split. (a) compares with the literal text `*.tar.gz`. (c) splits `$f` into two words and globs the pattern against files in the current directory; it errors or gives nonsense. (d) is arithmetic, not string matching.

6. **If the migration succeeds but the notification fails, `restore-db.sh` runs and restores the database over a successful migration.** `a && b || c` runs `c` when either `a` or `b` fails. Rewrite:
   ```bash
   if ./migrate.sh; then
     ./notify.sh || echo "warning: notification failed" >&2
   else
     ./restore-db.sh
   fi
   ```

7. Example:
   ```bash
   case $code in
     200)  level=ok ;;
     5??)  level=degraded ;;
     *)    level=unknown ;;
   esac
   ```
   `5??` is a glob: `5` followed by exactly two characters. (`5[0-9][0-9]` is stricter.)

8. Any two of: **nothing runs until the whole file has been read**, so a partially written or partially downloaded file cannot execute half its logic; **functions can be tested individually** by sourcing the file (C06-L21); **variables can be `local`** to `main` instead of global; **the order of the file no longer matters** for readability (helpers above, entry point last).

9. **If `cd` fails (directory missing, no permission), the script continues in the current directory**, so later relative commands such as `rm -f ./*.old` act on the wrong files. Fix: `cd /var/backups || exit 1` (or `|| die "..."`).
