#!/usr/bin/env bash
# C16-LAB09 setup: rebuilds the LAB08 network, applies stateful rules on app and an INCOMPLETE stateless rule set on the router.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab09}"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
need=()
for pair in ip:iproute2 nft:nftables curl:curl python3:python3; do
  command -v "${pair%%:*}" >/dev/null 2>&1 || need+=("${pair##*:}")
done
if [ "${#need[@]}" -gt 0 ]; then sudo apt-get update -qq && sudo apt-get install -y -qq "${need[@]}"; fi
mkdir -p "$LAB_DIR"
cp "$HERE/files/netlab.sh" "$HERE/files/rules.sh" "$LAB_DIR/"
sudo env NL_RUN="$NL_RUN" HERE="$HERE" bash -c '
  set -euo pipefail
  source "$HERE/files/netlab.sh"; source "$HERE/files/rules.sh"
  nl_up
  mkdir -p "$NL_RUN/app2"; echo "not for web" > "$NL_RUN/app2/x"
  nl_bg app2 "$NS_APP" python3 -m http.server 3001 --bind 10.10.2.10 --directory "$NL_RUN/app2"
  rules_app_stateful
  SKIP_APP_WEB_RETURN=1 rules_router_stateless
'
echo "Network up. App has stateful rules; the router has stateless rules."
echo "Test: sudo ip netns exec c16-web curl -m 3 http://10.10.2.10:3000/healthz"
