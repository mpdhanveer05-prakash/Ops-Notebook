# C06-L20 Knowledge check: answers

1. If `cd` fails (the directory does not exist, or `$ROOT` contains a space so `cd` gets too many arguments), the script stays in the current directory and `rm -f *.old` deletes matching files **there**: wherever the user ran it, possibly `/` for a root cron job. Fixed:

   ```bash
   cd -- "$ROOT/$1/log" || return 1
   rm -f -- ./*.old
   ```

   Better still, avoid `cd`: `rm -f -- "$ROOT/$1/log"/*.old`.

2. **b).** `local` (like `declare`, `export`, `readonly`) returns its own status, 0, hiding the command substitution's status. Declaring first and assigning on a separate line lets `set -e` or an explicit check see a failure. (a) only adds quotes; (c) has the same problem; (d) hides it.

3. `-S warning` hides `info` and `style` findings, and **SC2086** (unquoted expansion, the source of most real shell bugs) is `info`. The script would "pass" while keeping exactly the bugs that break on spaces and globs.

4. For example, directly above the assignment:

   ```bash
   # shellcheck disable=SC2034  # read by bin/* scripts that source this library
   BB_LOG_FORMAT=text
   ```

   Alternatives: `export` it if child processes need it, or let ShellCheck see the use by linting the callers with `-x`.

5. Check: `shfmt -i 2 -ci -d bin/`. Apply: `shfmt -i 2 -ci -w bin/`. (`-l bin/` lists the files that differ.)

6. Possible reasons: the hook was never installed in their clone (hooks are not cloned); it is not executable; they used `git commit --no-verify`; their ShellCheck version differs. Fix that does not depend on laptops: run the same checks in CI as a required status check, and keep the hook definition in the repository (`tools/pre-commit` or `.pre-commit-config.yaml` with pinned versions) so installing it is one command.

7. SC1091 means ShellCheck did not follow a sourced file, either because it was not passed as input or `-x` was not given. Fix: add a `# shellcheck source=SCRIPTDIR/../lib/common.sh` directive (or `source-path=` in `.shellcheckrc`) and run `shellcheck -x` (or `external-sources=true`). Then the library's functions and variables are known and checked in context.

8. A file named `my notes.txt` becomes two words, `my` and `notes.txt`, and `cp` fails for both (or copies the wrong files); a name with `*` is globbed; `ls` may also mangle unusual characters. Corrected:

   ```bash
   for f in "$dir"/*; do
     [[ -e $f ]] || continue          # empty directory: the pattern stays literal
     cp -- "$f" /backup/
   done
   ```
