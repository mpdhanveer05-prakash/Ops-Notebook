#!/usr/bin/env bash
# C05-LAB15 reference solution: copy core.py, cli.py (argparse) and cli_typer.py (Typer) into the project.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C05_LAB15_DIR:-$HOME/c05-lab15}
[[ -d $base/brewctl/src/brewctl ]] || { echo "run setup.sh first" >&2; exit 1; }
cp "$here"/files/solution/src/brewctl/{core,cli,cli_typer}.py "$base/brewctl/src/brewctl/"
echo "solution files copied to $base/brewctl/src/brewctl"
