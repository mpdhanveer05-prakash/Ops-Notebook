#!/usr/bin/env bash
# The imperative version: steps, run top to bottom, written for a clean machine.
# It deliberately has no "set -e" and no checks, like most first-draft provisioning scripts.
ROOT="${1:?usage: brewbase.sh <directory>}"
NET="${2:-c13-lab01-script}"

mkdir "$ROOT/site"
mkdir "$ROOT/site/conf"
echo "listen_port=8080" >> "$ROOT/site/conf/brewbase.conf"
echo "Welcome to Brewbase" > "$ROOT/site/motd.txt"
docker network create "$NET"
