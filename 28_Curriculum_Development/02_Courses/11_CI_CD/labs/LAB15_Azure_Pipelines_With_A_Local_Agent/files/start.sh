#!/usr/bin/env bash
# Registers and runs an Azure Pipelines agent. Required: AZP_URL (https://dev.azure.com/<org>), AZP_TOKEN (a PAT with Agent Pools: Read & manage).
# Optional: AZP_POOL (default Default), AZP_AGENT_NAME, AZP_WORK.
set -euo pipefail
: "${AZP_URL:?AZP_URL is required}"
: "${AZP_TOKEN:?AZP_TOKEN is required}"
TOKEN_FILE="$(dirname "$0")/.token"
(umask 177 && printf '%s' "$AZP_TOKEN" > "$TOKEN_FILE")
unset AZP_TOKEN
export VSO_AGENT_IGNORE="AZP_TOKEN,AZP_TOKEN_FILE"   # keep the token out of the agent's capabilities

echo "1. Finding the agent package for this organisation"
PKG=$(curl -fsSL -u "user:$(cat "$TOKEN_FILE")" -H 'Accept: application/json' \
  "${AZP_URL}/_apis/distributedtask/packages/agent?platform=${TARGETARCH}&top=1" | jq -r '.value[0].downloadUrl')
[ -n "$PKG" ] && [ "$PKG" != null ] || { echo "could not find an agent package: check AZP_URL and the token scope" >&2; exit 1; }

echo "2. Downloading and extracting"
curl -fsSL "$PKG" | tar -xz

cleanup() {
  trap '' EXIT
  if [ -e ./config.sh ]; then
    echo "Removing the agent registration"
    ./config.sh remove --unattended --auth PAT --token "$(cat "$TOKEN_FILE")" || true
  fi
}
trap 'cleanup; exit 0' EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

echo "3. Configuring"
./config.sh --unattended \
  --agent "${AZP_AGENT_NAME:-$(hostname)}" \
  --url "$AZP_URL" --auth PAT --token "$(cat "$TOKEN_FILE")" \
  --pool "${AZP_POOL:-Default}" --work "${AZP_WORK:-_work}" \
  --replace --acceptTeeEula

echo "4. Running"
./run.sh "$@" &
wait $!
