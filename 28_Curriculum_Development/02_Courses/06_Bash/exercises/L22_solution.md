# C06-L22 Practical assignment: reference solution

The lab's fixed toolkit (`labs/LAB22_Works_Here_Fails_There/files/brewbase-ops` with `files/fixes` applied) is the starting point. Additions:

## Makefile: install-units

```make
UNITDIR = /etc/systemd/system

install-units:
	@test "$$(id -u)" = 0 || { echo "install-units: run with sudo" >&2; exit 1; }
	@test "$(PREFIX)" = /usr/local || { echo "install-units: needs PREFIX=/usr/local" >&2; exit 1; }
	install -m 644 systemd/*.service systemd/*.timer $(UNITDIR)/
	systemctl daemon-reload
	systemctl enable --now $(notdir $(wildcard systemd/*.timer))
```

## README sections (outline)

Purpose; Supported platforms (Ubuntu 24.04, Rocky 9; GNU tools; not macOS or BusyBox); Dependencies (run time: bash 5, curl, systemctl, jq; tests: git, network on first run; lint: shellcheck, shfmt); Install (`make install`, or `sudo make install install-units PREFIX=/usr/local`); Configuration (option, `BB_*` environment variables, `BB_OPS_CONF` file, defaults); Commands with usage and exit codes; Uninstall.

## docs/TESTED.md (example)

```text
2026-11-12  clean1 (multipass, Ubuntu 24.04.1): apt-get install make git curl jq;
            git clone --branch v1.0.0 ...; make install test -> 7 tests, 0 failures; make uninstall -> nothing left
2026-11-12  rocky1 (Rocky 9.4): dnf install make git jq; same commands -> 7 tests, 0 failures
```

## docs/PYTHON.md (example)

| Command | Data | State | Logic | Decision |
|---|---|---|---|---|
| check-orders | exit codes, one line | none | 2 commands, 4 outcomes | Bash |
| switch-release | file names | one symlink, one state file | short, file operations | Bash |
| bb-logs | text lines | none | filters; 120 lines | Bash (watch size) |
| bb-report-json | JSON | none | mostly a jq program | Python candidate |

## Marking notes

- Units that call `~/.local/bin/...` or the repository path: fail (timers run as other users).
- `install-units` enabling services instead of timers: fail (C06-L18).
- A clean machine that had extra packages installed "to make it work" that the README does not list: fail criterion 1.
