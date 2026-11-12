# C06-L20 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: finding every script</summary>

Executables in `bin/` usually have no `.sh` extension, so `shellcheck bin/*.sh` misses them. Use `shellcheck -x bin/* lib/*.sh`, or `shfmt -f .` which lists every file shfmt recognises as shell (by extension or shebang).
</details>

<details><summary>Hint 2: two commits</summary>

First commit: only `shfmt -w` (no behaviour change; `git diff -w` shows almost nothing). Second commit: the ShellCheck fixes. Reviewers can then trust the first one at a glance.
</details>

<details><summary>Hint 3: .shellcheckrc</summary>

```text
external-sources=true
source-path=SCRIPTDIR
```

With `source-path=SCRIPTDIR` and a library in `../lib`, add `source-path=SCRIPTDIR/../lib` too, or use `# shellcheck source=` directives per file.
</details>

<details><summary>Hint 4: one source of truth for the checks</summary>

Make the hook call `make lint` (or make both call `tools/lint.sh`). Then the hook and the Makefile cannot drift apart.
</details>

<details><summary>Hint 5: proving the hook</summary>

`printf '#!/bin/bash\nrm -rf $dir/*\n' > bin/bad.sh; git add bin/bad.sh; git commit -m test` must fail with SC2086 output. Remove the file afterwards with `git rm --cached bin/bad.sh && rm bin/bad.sh`.
</details>
