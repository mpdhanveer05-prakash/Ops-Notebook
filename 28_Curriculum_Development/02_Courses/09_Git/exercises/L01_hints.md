# C09-L01 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: test without changing your real settings</summary>

Git reads its global file from the path in the `GIT_CONFIG_GLOBAL` environment variable when it is set (Git 2.32 and later). While developing, run `export GIT_CONFIG_GLOBAL=/tmp/test-gitconfig` so your script writes there, and `unset GIT_CONFIG_GLOBAL` when you are done.
</details>

<details><summary>Hint 2: checking the arguments</summary>

`$#` holds the number of arguments. `if [[ $# -ne 2 ]]; then echo "usage: ..." >&2; exit 2; fi` at the top of the script. Quote `"$1"` and `"$2"` everywhere: names contain spaces.
</details>

<details><summary>Hint 3: why the script is already idempotent</summary>

`git config --global key value` *replaces* the existing value of `key`. It only adds a second value if you use `--add`. So running the script twice gives the same file. Prove it: `git config --global --list | sort | uniq -d` prints nothing when there are no duplicates.
</details>

<details><summary>Hint 4: which operating system am I on?</summary>

`uname -s` prints `Linux` on ubu1, `Darwin` on macOS, and something starting with `MINGW64_NT` (or `MSYS_NT`) in Git Bash on Windows. A `case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ... ;; *) ... ;; esac` covers all of them.
</details>

<details><summary>Hint 5: does VS Code exist?</summary>

`command -v code >/dev/null 2>&1` succeeds only if the `code` command is on the PATH. Remember `--wait`.
</details>

<details><summary>Hint 6: testing the .gitattributes</summary>

In a scratch repository: `git check-attr text eol -- x.sh x.ps1 x.png Makefile` (the files do not need to exist). A pattern without a slash, like `Makefile`, matches that name in any folder. `binary` sets `text` to `unset`. Then create a CRLF file with `printf 'echo hi\r\n' > t.sh`, `git add t.sh` and `git ls-files --eol t.sh`.
</details>
