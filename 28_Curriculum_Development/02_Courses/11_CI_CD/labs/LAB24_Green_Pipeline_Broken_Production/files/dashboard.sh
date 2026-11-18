#!/usr/bin/env bash
# A dashboard client: holds an event stream open through the router, reconnects when it ends,
# and logs the version of every tick it receives to dashboard.log. Stop it with Ctrl-C or kill.
cd "$(dirname "$0")"
while true; do
  curl -sN --max-time 400 "http://127.0.0.1:8080/events?n=600" | sed -un 's/.*"version": "\([^"]*\)".*/\1/p' >> dashboard.log || true
  sleep 1
done
