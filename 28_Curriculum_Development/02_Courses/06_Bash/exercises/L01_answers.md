# C06-L01 Knowledge check: answers

1. **b) parameter expansion, word splitting, globbing.** Brace expansion comes first of all, then tilde, parameter, command and arithmetic expansion; splitting and globbing work on their results; quote removal is last. (d) is backwards: braces are expanded before anything else.

2. **Two arguments, both empty: `2: <> <>`.** The unquoted `$f` expanded to an empty string and, being unquoted, produced no word at all. `"$f"` is a quoted empty string, so one empty argument. `''` is a literal empty string, also one argument.

3. **No file matched `*.gz`, so Bash left the pattern unchanged and the loop ran once with `log='/var/log/brewbase/*.gz'`.** Fixes: `shopt -s nullglob` before the loop (the loop then runs zero times), or a guard as the first line of the body: `[[ -e $log ]] || continue`. (`failglob` would also stop it, as an error.)

4. **`cd` must change the current directory of the shell process itself.** A separate program runs in its own process; it could change only its own directory and then exit, leaving the shell where it was. `printf` does not need to change the shell, so it exists as a file for other programs (such as `find -exec`) and also as a builtin, because a builtin avoids starting a process.

5. **b) `ls` is an alias in your interactive shell** (Ubuntu's default `.bashrc` defines `alias ls='ls --color=auto'`). Scripts are non-interactive and do not expand aliases. Check with `type -a ls`.

6. **`type -a test`.** Output on ubu1: `test is a shell builtin`, then `test is /usr/bin/test` and `test is /bin/test`. The builtin runs, because builtins come before PATH in the lookup order (alias, keyword, function, builtin, PATH).

7. **`#!/bin/sh` is Bash (in POSIX mode) on Rocky, so `[[ ]]` works there; on Ubuntu `/bin/sh` is dash, which has no `[[` keyword and reports `[[: not found`.** Fix 1: if Bash is available in the image, make the shebang `#!/usr/bin/env bash` (and do not run it as `sh entrypoint.sh`). Fix 2: if the script must run where Bash may be missing (Alpine, minimal images), make it real POSIX: `[ "$MODE" = prod ]`, and check it with `shellcheck -s sh` and by running it under dash.

8. **`5: <a2> <b2> <x  y> <x> <y>`.** `{a,b}$n` is brace-expanded first into `a$n b$n`, then `$n` becomes 2. The quoted substitution keeps both spaces as one argument; the unquoted one is split into `x` and `y`. `set -x` shows `+ printargs a2 b2 'x  y' x y`.

9. **The command after all expansions, just before it runs, with words re-quoted so you can see their boundaries, prefixed by the expanded value of PS4.** For line numbers set `PS4='+ ${LINENO}: '` (single quotes, so it is expanded each time a trace line is printed); `'+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '` adds the file and function.
