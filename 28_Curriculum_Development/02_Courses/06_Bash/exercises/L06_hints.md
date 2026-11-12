# C06-L06 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: structure</summary>

One function `check FILE` that prints the problems for one file, a `report FILE MESSAGE` helper that prints and counts, and a `main` that loops over `"$@"`. Count problems in a global counter; remember the count before checking a file so you know whether to print `OK`.
</details>

<details><summary>Hint 2: CRLF without grep surprises</summary>

`tr -dc '\r' < "$f" | wc -c` counts carriage returns: `tr -d` deletes, `-c` complements, so it deletes everything *except* `\r`. Zero means no CRLF. (Some `grep` builds on Windows strip CR before matching; `tr` never does.)
</details>

<details><summary>Hint 3: the shebang</summary>

Read only the first line: `IFS= read -r first < "$f"`, strip a possible `\r`, then `case "$first" in '#!/usr/bin/env bash'|'#!/bin/bash') ...;; '#!/bin/sh') ...;; '#!'*) ...;; *) ...;; esac`.
</details>

<details><summary>Hint 4: Bash features in sh scripts</summary>

A single `grep -Eq` with alternatives is enough for this assignment: `\[\[`, `^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=\(`, `\$\{[A-Za-z_][A-Za-z0-9_]*(,,|\^\^|//)`, and the words `source`, `mapfile`, `declare`. It will not be perfect; ShellCheck with `#!/bin/sh` catches more.
</details>

<details><summary>Hint 5: syntax and lint</summary>

`bash -n "$f"` (or `sh -n` for sh scripts) with output discarded; `command -v shellcheck >/dev/null && ! shellcheck "$f" >/dev/null 2>&1` for findings. In `case` branches, quote assigned words that look like commands (`interp='sh'`) or ShellCheck warns SC2209.
</details>
