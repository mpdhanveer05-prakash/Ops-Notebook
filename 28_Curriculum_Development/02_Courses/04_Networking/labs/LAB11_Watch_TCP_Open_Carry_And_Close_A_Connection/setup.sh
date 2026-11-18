#!/usr/bin/env bash
# C04-LAB11 setup: install the tools, (re)build the tcp-pair topology and prepare ~/c04-lab11.
#   bash setup.sh
# Ubuntu Server 24.04 (ubu1) with netlab installed. Runs as your normal user and uses sudo. Safe to run again.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/common.sh
source "$here/files/common.sh"

need_netlab

missing=()
for p in netcat-openbsd tcpdump tshark iperf3 iproute2 ethtool python3; do
  dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p")
done
if ((${#missing[@]})); then
  echo "installing: ${missing[*]}"
  # tshark's package asks whether non-root users may capture; answer "no" in advance so apt never stops to ask.
  echo "wireshark-common wireshark-common/install-setuid boolean false" | sudo debconf-set-selections
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${missing[@]}"
fi

# Start from a clean topology every time.
if topo_running; then
  kill_in_ns h1 h2
  sudo netlab down "$TOPO"
fi
for n in h1 h2; do
  if ip netns list | awk '{print $1}' | grep -qx "$n"; then
    echo "ERROR: a namespace called $n already exists (another netlab topology is up?). Run: sudo netlab reset" >&2
    exit 1
  fi
done
sudo NETLAB_TOPOLOGY_PATH="$here/files" netlab up "$TOPO"

mkdir -p "$WORK"
[[ -f "$WORK/answers.txt" ]] || cp "$here/files/answers-template.txt" "$WORK/answers.txt"

sudo ip netns exec h1 ping -c 1 -W 2 "$SERVER_IP" >/dev/null && echo "h1 can reach h2 ($SERVER_IP)"
echo "ready: work in $WORK and record your answers in $WORK/answers.txt"
