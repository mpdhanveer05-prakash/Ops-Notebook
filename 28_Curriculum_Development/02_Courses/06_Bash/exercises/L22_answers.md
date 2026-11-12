# C06-L22 Knowledge check: answers

1. The scripts need their `lib/` and `etc/` next to them. Keeping the toolkit's own tree in `$(PREFIX)/lib/brewbase-ops/{bin,lib,etc}` preserves that structure; scripts resolve the symlink in `$(PREFIX)/bin` with `readlink -f` and find `../lib`. Copying `bin/*` into `$(PREFIX)/bin` would leave `../lib` pointing at `$(PREFIX)/lib`, mixing the toolkit's files with everything else installed there, and making uninstall guesswork.

2. Ubuntu's default `awk` is **mawk**, which lacks gawk extensions such as `asorti`; Rocky's `awk` is gawk, so it works there. Fixes: rewrite in POSIX awk and sort with `sort(1)` (the lab's fix); or call `gawk` explicitly and declare it in `DEPENDENCIES` and the README (and check it with `need_cmd gawk`).

3. ```bash
   need_cmd() {
     local c
     for c in "$@"; do
       command -v "$c" >/dev/null 2>&1 || { echo "${0##*/}: missing dependency '$c' (install it, then retry)" >&2; exit 4; }
     done
   }
   need_cmd jq curl
   ```

   A distinct code (4, documented with 0 ok, 1 runtime, 2 usage) lets callers and monitoring tell "not installed" from "failed", and `command -v` is a POSIX builtin that runs nothing.

4. `tests/test_helper/` exists only in your clone: it was installed by hand or is listed in `.gitignore`, so a fresh clone does not have it. Fixes: make `make test` depend on a `test-deps` target that clones the pinned tags when missing; or vendor them (commit `tests/test_helper/`, or use Git submodules pinned to commits).

5. **c) `~/.local`.** It needs no root and affects only that user; `~/.local/bin` is on `PATH` on Ubuntu and Rocky. `/usr/local` is right for all users and system timers (with `sudo`); `/usr/bin` belongs to the package manager; `/opt` needs a `PATH` change.

6. The script used BSD syntax `sed -i '' 's/.../.../' file`. GNU sed's `-i` takes an optional suffix attached to it, so the separate `''` became the **script** (empty) and `'s/^current=...'` became the first **file name**, which does not exist. Fixes: use GNU syntax `sed -i 's/.../.../' file` and declare "Linux with GNU tools" in the README; or make it portable by writing to a temporary file and `mv`-ing it over the original.

7. Update the code and tests; bump the version in each script's `-V` (1.0.0 to 1.1.0: a new option is a backwards-compatible feature); add `## 1.1.0 - DATE` to CHANGELOG.md; `make lint test`; test from a fresh clone on the clean machines; `git commit -am "Release 1.1.0"`; `git tag -a v1.1.0 -m "brewbase-ops 1.1.0"`; `git push origin main v1.1.0`; on servers, `git fetch --tags && git checkout v1.1.0 && sudo make install PREFIX=/usr/local`.

8. `check-orders`: **stay in Bash**: it runs two commands and maps exit codes to a message, short and text-only. `bb-report-json`: **candidate for Python**: its logic is JSON shaping, mostly a `jq` program embedded in Bash, which is hard to test and read. The reconcile tool: **Python**: it needs structured data from two sources, retries with backoff, long-lived state and unit-testable matching logic, all on the section 4.8 list.
