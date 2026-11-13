#!/usr/bin/env bash
# C05-LAB18 cleanup: remove the repository, tools, builds and the lab's isolated pipx installs.
set -euo pipefail
base=${C05_LAB18_DIR:-$HOME/c05-lab18}
rm -rf "$base"
echo "removed $base (if you also ran 'pipx install' with your normal PIPX_HOME, run: pipx uninstall brewctl)"
