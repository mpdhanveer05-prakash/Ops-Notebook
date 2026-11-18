#!/usr/bin/env bash
# C04-LAB23 reference solution: the fix for every fault that setup.sh injected, as a learner would type it.
# Ubuntu Server 24.04 (ubu1), run with sudo. SPOILER WARNING. STATUS: draft, not yet executed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then exec sudo bash "$here/solution.sh" "$@"; fi
ST=/run/c04-lab23
G="$here/files/gauntlet.sh"
[[ -f $ST/faults ]] || { echo "solution: the lab is not running; run setup.sh first" >&2; exit 1; }

fix_dns() {          # the A record for shop.brewbase.test pointed at the retired address 10.23.2.99
  sed -i 's/^host-record=shop.brewbase.test,.*/host-record=shop.brewbase.test,10.23.2.10/' "$ST/dns/dnsmasq.conf"
  bash "$G" restart dns
}
fix_mtu() {          # r2 dropped every ICMP message except ping, including 'fragmentation needed'
  ip netns exec r2 nft insert rule inet hardening output icmp type '{ destination-unreachable, time-exceeded }' accept
}
fix_asym() {         # r2 sent replies to the shop over the backup link; r1's reverse-path filter dropped them
  ip -n r2 route replace 10.23.1.0/24 via 10.23.0.1 dev eth0
}
fix_firewall() {     # the shop rule allowed tcp/8443 instead of tcp/443
  sed -i 's/tcp dport { 80, 8443 }/tcp dport { 80, 443 }/' "$ST/fw/dcfw.nft"
  ip netns exec r2 nft -f "$ST/fw/dcfw.nft"
}
fix_dupip() {        # the technician laptop h3 had been given lb1's address
  ip -n h3 addr del 10.23.2.10/24 dev eth0 2>/dev/null || true
  sleep 2                                   # let the last announcement pass, then forget the wrong MAC
  ip -n r2 neigh flush dev eth1
}
fix_dhcp() {         # the pool had been cut to three addresses, all leased to old tills
  sed -i 's/^dhcp-range=.*/dhcp-range=10.23.1.100,10.23.1.149,255.255.255.0,1h/' "$ST/dhcp/dnsmasq.conf"
  bash "$G" restart dhcp
}
fix_healthcheck() {  # HAProxy checked /health; the apps serve /healthz
  sed -i 's|uri /health$|uri /healthz|' "$ST/lb/haproxy.cfg"
  bash "$G" restart lb
}
fix_cert() {         # lb1 served the certificate that expired on 1 April 2025; deploy the current one
  cat "$ST/pki/shop.crt" "$ST/pki/shop.key" >"$ST/lb/shop.pem"
  bash "$G" restart lb
}

sort -u "$ST/faults" | while read -r f; do
  [[ -n $f ]] || continue
  echo "== fixing: $f"
  "fix_$f"
done
echo "solution: done. Run: sudo bash check.sh"
