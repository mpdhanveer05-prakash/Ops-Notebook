# brewbase-ops

Operations scripts for Brewbase: log queries (`bb-logs`), health checks (`check-orders`), nightly summaries
(`bb-nightly-summary`, `bb-report-json`), settings (`bb-config`) and release switching (`switch-release`).

## Supported platforms

Linux with GNU coreutils and GNU sed: tested on Ubuntu 24.04 and Rocky Linux 9. Not supported: macOS, BSD,
Alpine/BusyBox.

## Dependencies

Run time: bash 5, curl, systemctl, jq (listed in `DEPENDENCIES`). Tests: git and network access on the first
`make test` (pinned bats-core v1.11.1, bats-support v0.3.0, bats-assert v2.1.0). Lint: shellcheck, shfmt.

## Use

    make test                     run the tests (fetches pinned bats on first run)
    make install                  install to ~/.local; PREFIX=/usr/local with sudo for all users
    make uninstall
    BB_OPS_CONF=/etc/brewbase/ops.conf bb-config     use another configuration file
