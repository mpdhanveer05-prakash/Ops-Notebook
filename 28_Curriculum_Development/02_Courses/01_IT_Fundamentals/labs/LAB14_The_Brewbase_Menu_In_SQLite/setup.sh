#!/usr/bin/env bash
# C01-LAB14 setup: make sure the sqlite3 shell is installed, then prepare ~/c01-lab14
# with the menu and orders CSV files and an empty answers/ folder.
# Re-running setup deletes ~/c01-lab14/brewbase.db so you can start again; your answers/ files are kept.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$HOME/c01-lab14"

if ! command -v sqlite3 > /dev/null 2>&1; then
  echo "Installing the sqlite3 command-line shell (needs sudo)..."
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq sqlite3
fi

mkdir -p "$WORK/answers"
cp "$LAB_DIR/files/menu.csv" "$WORK/menu.csv"
cp "$LAB_DIR/files/orders.csv" "$WORK/orders.csv"
rm -f "$WORK/brewbase.db"

echo "sqlite3 version: $(sqlite3 --version | cut -d' ' -f1)"
echo "Lab files are ready in $WORK:"
ls -l "$WORK"
