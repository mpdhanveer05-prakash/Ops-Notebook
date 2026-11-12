# C06-L20 Practical assignment: reference solution

## Layout

```text
brewbase-ops/
  .editorconfig  .shellcheckrc  Makefile  CONTRIBUTING.md
  bin/bb-logs  bin/check-orders  bin/bb-nightly-summary
  lib/common.sh
  tools/lint.sh  tools/pre-commit
```

`.shellcheckrc`:

```text
external-sources=true
source-path=SCRIPTDIR
source-path=SCRIPTDIR/../lib
```

`.editorconfig`:

```ini
root = true
[*]
end_of_line = lf
insert_final_newline = true
[{*.sh,bin/*}]
indent_style = space
indent_size = 2
switch_case_indent = true
```

`tools/lint.sh`:

```bash
#!/usr/bin/env bash
# lint.sh - the one definition of "clean" for this repository; used by make lint and the hook.
set -euo pipefail
cd -- "$(dirname -- "$0")/.."
mapfile -t files < <(shfmt -f bin lib tools)
shellcheck -x "${files[@]}"
shfmt -d "${files[@]}"
echo "lint: ${#files[@]} file(s) clean"
```

`tools/pre-commit` (install with `ln -s ../../tools/pre-commit .git/hooks/pre-commit`):

```bash
#!/usr/bin/env bash
set -euo pipefail
exec "$(git rev-parse --show-toplevel)/tools/lint.sh"
```

`Makefile` (recipe lines start with a tab):

```make
.PHONY: lint fmt
lint:
	tools/lint.sh
fmt:
	shfmt -w bin lib tools
```

## Commits

```text
a1b2c3d Fix ShellCheck findings (quoting, local/assign, cd checks)
9f8e7d6 Format all scripts with shfmt (2 spaces, indented case); no behaviour change
1a2b3c4 Import brewbase-ops scripts
```

## CONTRIBUTING.md (excerpt)

- `#!/usr/bin/env bash` and `set -euo pipefail` in every executable; libraries start with `# shellcheck shell=bash`.
- Executables in `bin/` without extension, libraries in `lib/*.sh`.
- Functions and locals `lower_snake_case`; `UPPER_CASE` only for exported variables and `readonly` constants.
- Order: helpers, work functions, `main`, then `[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"`.
- Errors to stderr as `prog: what failed (what to do)`; exit 0 ok, 1 runtime, 2 usage.
- `make lint` must pass; suppressions are scoped and carry a reason.

## Marking notes

- The hook running a different command from `make lint` (for example without `-x`): criterion 4 fails.
- A global `disable=` in `.shellcheckrc`: counts as more than one suppression.
- Formatting and fixes in one commit: criterion 2 fails, even if the result is clean.
