#!/usr/bin/env bash
# C05-LAB14 setup: create ~/c05-lab14 with a virtual environment (Flask, requests), copy the chat sink,
# the delivery simulator, sample payloads and the starter receiver.py, and start the sink on 8142.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab14"
PY="${PYTHON:-python3}"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
mkdir -p "$work"
cp "$here/files/chat_sink.py" "$here/files/send_event.py" "$here/files/acceptance.py" "$here/files/push.json" \
   "$here/files/workflow_run.json" "$here/files/requirements.txt" "$work/"
[[ -f $work/receiver.py ]] || cp "$here/files/receiver_starter.py" "$work/receiver.py"
if [[ ! -x $work/.venv/bin/python && ! -x $work/.venv/Scripts/python ]]; then
  if ! "$PY" -m venv "$work/.venv" 2> /dev/null; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv
    rm -rf "$work/.venv"; "$PY" -m venv "$work/.venv"
  fi
fi
vpy="$work/.venv/bin/python"; [[ -x $vpy ]] || vpy="$work/.venv/Scripts/python"
"$vpy" -m pip install --quiet --disable-pip-version-check -r "$work/requirements.txt"
pidfile="$work/sink.pid"
if [[ -f $pidfile ]]; then kill "$(cat "$pidfile")" 2> /dev/null || true; rm -f "$pidfile"; fi
nohup "$vpy" "$work/chat_sink.py" --port 8142 > "$work/sink.log" 2>&1 &
echo $! > "$pidfile"
for _ in $(seq 1 50); do
  if "$vpy" -c 'import urllib.request; urllib.request.urlopen("http://127.0.0.1:8142/healthz", timeout=1)' 2> /dev/null; then break; fi
  sleep 0.1
done
echo "Chat sink running on http://127.0.0.1:8142/hook (messages: GET /messages)."
echo "Edit $work/receiver.py, then run it with:"
echo "  cd $work && WEBHOOK_SECRET=lab-webhook-secret .venv/bin/python receiver.py"
