#!/usr/bin/env bash
# C05-LAB14 cleanup: stop the chat sink and any receiver you left running, delete ~/c05-lab14.
set -euo pipefail
work="$HOME/c05-lab14"
if [[ -f $work/sink.pid ]]; then kill "$(cat "$work/sink.pid")" 2> /dev/null || true; fi
if [[ -f $work/receiver.pid ]]; then kill "$(cat "$work/receiver.pid")" 2> /dev/null || true; fi
rm -rf "${HOME:?}/c05-lab14"
echo "C05-LAB14 removed ~/c05-lab14"
