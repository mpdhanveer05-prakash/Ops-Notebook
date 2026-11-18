#!/usr/bin/env bash
# C04-LAB01 setup: copy the capture and a blank answer sheet into a work folder.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="${LAB_WORKDIR:-$HOME/c04-lab01}"
command -v python3 >/dev/null || { echo "python3 is required (sudo apt-get install -y python3)"; exit 1; }
mkdir -p "$work"
cp "$here/files/brewbase-menu.pcap" "$here/files/read_capture.py" "$work/"
if [[ ! -f "$work/answers.txt" ]]; then
  cp "$here/files/answers-template.txt" "$work/answers.txt"
fi
echo "Lab ready in $work: open brewbase-menu.pcap in Wireshark and fill in answers.txt"
