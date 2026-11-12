# C06-L07 Knowledge check: answers

1. **c).** Without `pipefail` the pipeline's status is gzip's, and gzip successfully compressed an empty stream. `set -e` sees success, `done` is printed, and `a.tgz` is a valid but empty gzip file (about 20 bytes). With `set -o pipefail` the pipeline returns tar's non-zero status and the script exits.

2. Any four of: a condition, `if grep -q x f; then`; a non-last part of a list, `false && echo x`; a negation, `! cmd`; any command inside a function called from a condition, `if f; then` with a failing line in `f`; a non-last pipeline stage without `pipefail`, `false | true`; a substitution used in an argument, `echo "$(false)"`; a substitution in `local`/`export`/`declare`, `local v=$(false)`; a non-last command inside a substitution without `inherit_errexit`, `v=$(false; echo x)`.

3. **`deploy || rollback` puts the call in an `||` list, which switches `set -e` off for every command inside `deploy`.** A failing `migrate` no longer stops the function: `restart` runs, `deploy` returns `restart`'s status (probably 0), and `rollback` never runs. Make the function check its own steps: `deploy() { build || return 1; migrate || return 1; restart || return 1; }`. Then it behaves the same whether it is called plainly, from `if`, or in a list.

4. ```bash
   local count
   [[ -r $log ]] || die 1 "cannot read $log"
   count=$(grep -c ERROR -- "$log") || [[ $count == 0 ]] || die 1 "grep failed on $log"
   ```
   Declaring first lets the assignment carry grep's status. `grep -c` prints `0` and exits 1 when nothing matches, so a status of 1 with `count` = 0 is accepted; status 2 (error) is not. The explicit readability check gives a clear message for the common case.

5. **It protects against using a variable that was never set:** a typo such as `$DEST_DRI`, a missing positional parameter, a config line that is missing entirely. **It does not protect against set-but-empty values:** `PRUNE_DIR=` in a config file passes `set -u` and still makes `rm -rf "$DEST_DIR/$PRUNE_DIR"` delete `DEST_DIR/`. Use `${PRUNE_DIR:?}` or `[[ -n $PRUNE_DIR ]]` for required values.

6. ```bash
   if ! curl -fsS "$url" | tar -xzf - -C "$dir"; then
     codes=("${PIPESTATUS[@]}")
     echo "download failed: curl exit ${codes[0]}, tar exit ${codes[1]}" >&2
   fi
   ```
   (With `pipefail` set, the `if` sees any stage's failure; `PIPESTATUS` must be copied before any other command runs.)

7. Any three of: `"${WORK_DIR:?}"` in the path; validating `WORK_DIR` at the top (non-empty, a directory, inside the expected parent such as `/srv/brewbase/tmp/*`, not `/` or `$HOME`); `--` before the paths; `set -u`; replacing the glob with a narrower `find "$WORK_DIR" -mindepth 1 -maxdepth 1 -name '*.tmp' -delete`; creating `WORK_DIR` with `mktemp -d` so its value is always known (C06-L08).

8. **For:** it turns many unnoticed failures into immediate stops, at almost no cost, and `-u` and `pipefail` catch typos and pipeline failures that are otherwise silent. **Against:** its exceptions are subtle, its behaviour changes when calls are refactored into conditions, and people stop writing explicit checks because they believe they are protected. **Position (this course):** use strict mode as a safety net in scripts, never as the error handling; check every important failure explicitly and test the failure paths.
