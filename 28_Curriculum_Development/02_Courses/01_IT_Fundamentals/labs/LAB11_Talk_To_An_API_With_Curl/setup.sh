#!/usr/bin/env bash
# C01-LAB11 setup: prepare ~/c01-lab11 and start two local servers on 127.0.0.1:
#   port 8000  python3 -m http.server serving static JSON files from ~/c01-lab11/site
#   port 8080  brewbase-mini (the shared copy in labs/_shared/brewbase-mini/v1), used here as a black box
# Safe to run more than once. Ubuntu 24.04. Installs curl with apt if it is missing (needs sudo).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mini="$here/../_shared/brewbase-mini/v1/brewbase_mini.py"
work="$HOME/c01-lab11"

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

start_bg() { # start_bg <name> <port> <command...>: run a server in the background, log and pid in $work
  local name=$1 port=$2
  shift 2
  if [[ -f "$work/$name.pid" ]] && kill -0 "$(cat "$work/$name.pid")" 2>/dev/null && port_open "$port"; then
    echo "$name is already running on port $port (pid $(cat "$work/$name.pid"))"
    return
  fi
  if port_open "$port"; then
    echo "ERROR: something else already listens on port $port. Stop it first (see the lab's Troubleshooting)." >&2
    exit 1
  fi
  nohup "$@" >"$work/$name.log" 2>&1 </dev/null &
  echo $! >"$work/$name.pid"
  for _ in $(seq 50); do port_open "$port" && break; sleep 0.1; done
  if ! port_open "$port"; then
    echo "ERROR: $name did not start; last lines of $work/$name.log:" >&2
    tail -n 5 "$work/$name.log" >&2
    exit 1
  fi
  echo "started $name on 127.0.0.1:$port (pid $(cat "$work/$name.pid"), log $work/$name.log)"
}

if ! command -v curl >/dev/null 2>&1; then
  echo "curl is not installed: installing it with apt (sudo may ask for your password)"
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq curl
fi
[[ -f "$mini" ]] || { echo "ERROR: $mini not found. Copy the whole labs folder, not just LAB11." >&2; exit 1; }

mkdir -p "$work/site"
cp "$here/files/site/"*.json "$work/site/"
[[ -f "$work/requests.txt" ]] || cp "$here/files/requests-template.txt" "$work/requests.txt"

start_bg static-json 8000 python3 -u -m http.server 8000 --bind 127.0.0.1 --directory "$work/site"
start_bg brewbase-mini 8080 env BREWBASE_HOST=127.0.0.1 BREWBASE_PORT=8080 python3 -u "$mini"

echo "ready: record your requests in $work/requests.txt"
