#!/usr/bin/env bash
# C04-LAB23 gauntlet controller. Ubuntu Server 24.04 (ubu1) with netlab. Run with sudo.
#   sudo bash gauntlet.sh start              build the Brewbase network (netlab topology brewnet23) and start its services
#   sudo bash gauntlet.sh break <fault>      inject one fault: a number 1-8, a name (see: list), 'random', 'all',
#                                            or a comma list such as 3,5
#   sudo bash gauntlet.sh restart <svc>      restart a service after editing its config: dns | dhcp | lb | apps
#   sudo bash gauntlet.sh check [name|all]   run the checks (default all); prints PASS/FAIL, exits 1 on any FAIL
#   sudo bash gauntlet.sh stop               stop services, remove the topology and all lab state
#   bash gauntlet.sh list                    list the faults
# SPOILER WARNING: this file shows how every fault is injected. Read it after you have finished.
# STATUS: draft, not yet executed on a VM or in CI.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ST=/run/c04-lab23
TOPO=brewnet23
NODES="sw1 r1 h1 h2 r2 sw2 lb1 app1 app2 h3 dns1"
FAULTS=(dns mtu asym firewall dupip dhcp healthcheck cert)

die() { echo "gauntlet: $*" >&2; exit 1; }
need_root() { [[ ${EUID:-$(id -u)} -eq 0 ]] || die "run with sudo"; }
nx() { local n=$1; shift; ip netns exec "$n" "$@"; }

netlab_run() {   # the installed netlab, or the copy in this repository
  export NETLAB_TOPOLOGY_PATH="$HERE"
  if command -v netlab >/dev/null 2>&1; then netlab "$@"; return; fi
  local repo="$HERE/../../../../../03_Practical_Labs/scenario_bank/netlab/netlab"
  [[ -f $repo ]] || die "netlab is not installed (see C04-L02) and the repository copy was not found"
  bash "$repo" "$@"
}

kill_ns() {   # stop every process running inside a namespace
  local n=$1 pids
  pids=$(ip netns pids "$n" 2>/dev/null || true)
  [[ -n $pids ]] && kill $pids 2>/dev/null || true
  sleep 0.3
  pids=$(ip netns pids "$n" 2>/dev/null || true)
  [[ -n $pids ]] && kill -9 $pids 2>/dev/null || true
  return 0
}

fault_name() {   # number or name -> name
  local f=$1
  if [[ $f =~ ^[1-8]$ ]]; then echo "${FAULTS[$((f - 1))]}"; return; fi
  for x in "${FAULTS[@]}"; do [[ $x == "$f" ]] && { echo "$x"; return; }; done
  die "unknown fault '$f' (try: bash gauntlet.sh list)"
}

# ---------- healthy configuration ----------
write_configs() {
  mkdir -p "$ST"/{dns,dhcp,lb,fw,pki,app1,app2}
  cat >"$ST/dns/dnsmasq.conf" <<'CFG'
# dns1: DNS for brewbase.test (dnsmasq). Restart after editing: sudo bash gauntlet.sh restart dns
port=53
listen-address=10.23.3.53
bind-interfaces
no-resolv
no-hosts
local=/brewbase.test/
host-record=dns1.brewbase.test,10.23.3.53
host-record=lb1.brewbase.test,10.23.2.10
host-record=shop.brewbase.test,10.23.2.10
host-record=app1.brewbase.test,10.23.2.21
host-record=app2.brewbase.test,10.23.2.22
user=root
pid-file=/run/c04-lab23/dns/dnsmasq.pid
log-queries
log-facility=/run/c04-lab23/dns/dnsmasq.log
CFG
  cat >"$ST/dhcp/dnsmasq.conf" <<'CFG'
# r1: DHCP for the shop LAN (dnsmasq, DNS disabled). Restart after editing: sudo bash gauntlet.sh restart dhcp
port=0
interface=eth0
dhcp-range=10.23.1.100,10.23.1.149,255.255.255.0,1h
dhcp-option=option:router,10.23.1.1
dhcp-option=option:dns-server,10.23.3.53
dhcp-option=option:domain-name,brewbase.test
dhcp-authoritative
dhcp-leasefile=/run/c04-lab23/dhcp/dnsmasq.leases
no-ping
user=root
pid-file=/run/c04-lab23/dhcp/dnsmasq.pid
log-dhcp
log-facility=/run/c04-lab23/dhcp/dnsmasq.log
CFG
  : >"$ST/dhcp/dnsmasq.leases"
  cat >"$ST/lb/haproxy.cfg" <<'CFG'
# lb1: HAProxy in front of app1 and app2. Restart after editing: sudo bash gauntlet.sh restart lb
global
    daemon
    pidfile /run/c04-lab23/lb/haproxy.pid
defaults
    mode http
    timeout connect 3s
    timeout client 10s
    timeout server 10s
frontend shop
    bind 10.23.2.10:443 ssl crt /run/c04-lab23/lb/shop.pem
    bind 10.23.2.10:80
    default_backend shop_apps
backend shop_apps
    balance roundrobin
    option httpchk
    http-check send meth GET uri /healthz
    http-check expect status 200
    server app1 10.23.2.21:8080 check inter 2s fall 2 rise 2
    server app2 10.23.2.22:8080 check inter 2s fall 2 rise 2
listen stats
    bind 10.23.2.10:8404
    stats enable
    stats uri /stats
CFG
  write_fw 443
  for a in app1 app2; do
    echo ok >"$ST/$a/healthz"
    { echo "<html><body><h1>Brewbase menu (served by $a)</h1><ul>"
      for i in $(seq 1 400); do echo "<li>Item $i: flat white, oat latte, cortado, filter coffee</li>"; done
      echo "</ul></body></html>"; } >"$ST/$a/menu.html"
  done
  cp "$HERE/garp.py" "$ST/garp.py"
  # A private copy of dnsmasq: Ubuntu's AppArmor profile for /usr/sbin/dnsmasq only allows the packaged config and
  # lease paths, so the system binary could not read this lab's files in /run/c04-lab23.
  mkdir -p "$ST/bin"; install -m 755 "$(command -v dnsmasq)" "$ST/bin/dnsmasq"
  printf '#!/bin/sh\n[ "$1" = bound ] && echo "LEASE $ip"\nexit 0\n' >"$ST/udhcpc-print.sh"
  chmod 755 "$ST/udhcpc-print.sh"
  for n in h1 h2; do
    mkdir -p "/etc/netns/$n"
    printf 'nameserver 10.23.3.53\nsearch brewbase.test\n' >"/etc/netns/$n/resolv.conf"
  done
}

write_fw() {   # DC firewall on r2, default deny. $1 = the HTTPS port in the shop rule
  cat >"$ST/fw/dcfw.nft" <<CFG
# r2: data-centre firewall. Apply after editing: sudo ip netns exec r2 nft -f $ST/fw/dcfw.nft
table inet dcfw
delete table inet dcfw
table inet dcfw {
  chain forward {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    ct state invalid drop
    ip protocol icmp accept
    ip daddr 10.23.3.53 udp dport 53 accept
    ip daddr 10.23.3.53 tcp dport 53 accept
    ip saddr 10.23.1.0/24 ip daddr 10.23.2.10 tcp dport { 80, $1 } accept
    ip saddr { 10.23.2.0/24, 10.23.3.0/24 } accept
    counter drop comment "default-drop"
  }
}
CFG
  nx r2 nft -f "$ST/fw/dcfw.nft"
}

make_pki() {   # lab CA, a valid certificate and an expired one for shop.brewbase.test
  local p=$ST/pki
  mkdir -p "$p/newcerts"; : >"$p/index.txt"; echo 1000 >"$p/serial"
  cat >"$p/ca.cnf" <<'CFG'
[ ca ]
default_ca = labca
[ labca ]
dir = $ENV::LAB23_PKI
database = $dir/index.txt
new_certs_dir = $dir/newcerts
serial = $dir/serial
default_md = sha256
policy = pol_any
copy_extensions = copy
unique_subject = no
[ pol_any ]
commonName = supplied
[ req ]
distinguished_name = dn
prompt = no
[ dn ]
CN = unused
CFG
  export LAB23_PKI=$p
  openssl genrsa -out "$p/ca.key" 2048 2>/dev/null
  openssl req -config "$p/ca.cnf" -x509 -new -key "$p/ca.key" -subj "/CN=Brewbase Lab CA" -days 3650 \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -out "$p/ca.crt"
  openssl genrsa -out "$p/shop.key" 2048 2>/dev/null
  openssl req -config "$p/ca.cnf" -new -key "$p/shop.key" -subj "/CN=shop.brewbase.test" \
    -addext "subjectAltName=DNS:shop.brewbase.test" -out "$p/shop.csr"
  openssl ca -batch -config "$p/ca.cnf" -cert "$p/ca.crt" -keyfile "$p/ca.key" -in "$p/shop.csr" \
    -days 365 -notext -out "$p/shop.crt" 2>/dev/null
  openssl ca -batch -config "$p/ca.cnf" -cert "$p/ca.crt" -keyfile "$p/ca.key" -in "$p/shop.csr" \
    -startdate 20250101000000Z -enddate 20250401000000Z -notext -out "$p/shop-2025.crt" 2>/dev/null
  cat "$p/shop.crt" "$p/shop.key" >"$ST/lb/shop.pem"
}

# ---------- services ----------
daemon() {   # daemon NODE COMMAND... : start a self-daemonising program; show its errors if it fails to start
  local n=$1; shift
  if ! ip netns exec "$n" "$@" </dev/null >/dev/null 2>"$ST/start-$n.err"; then
    cat "$ST/start-$n.err" >&2; die "could not start $1 in $n"
  fi
}
svc_start() {
  local a
  case $1 in
    dns)  kill_ns dns1; daemon dns1 "$ST/bin/dnsmasq" --conf-file="$ST/dns/dnsmasq.conf" ;;
    dhcp) kill_ns r1;   daemon r1 "$ST/bin/dnsmasq" --conf-file="$ST/dhcp/dnsmasq.conf" ;;
    lb)   kill_ns lb1
          nx lb1 haproxy -c -q -f "$ST/lb/haproxy.cfg" || die "haproxy.cfg has an error (see above); fix it, then restart lb"
          daemon lb1 haproxy -f "$ST/lb/haproxy.cfg" ;;
    apps) for a in app1 app2; do
            kill_ns "$a"
            local addr=10.23.2.21; [[ $a == app2 ]] && addr=10.23.2.22
            nohup ip netns exec "$a" python3 -m http.server 8080 --bind "$addr" --directory "$ST/$a" \
              >"$ST/$a.log" 2>&1 &
          done ;;
    *) die "unknown service '$1' (dns, dhcp, lb, apps)" ;;
  esac
}

wait_for() {   # wait_for SECONDS COMMAND... : retry until the command succeeds
  local t=$1 i; shift
  for ((i = 0; i < t * 2; i++)); do "$@" >/dev/null 2>&1 && return 0; sleep 0.5; done
  return 1
}

# ---------- faults ----------
HARDENING='table inet hardening {
  chain output {
    type filter hook output priority 0; policy accept;
    icmp type echo-request accept
    icmp type echo-reply accept
    ip protocol icmp counter drop comment "CHG-4471 only ping may leave the router"
  }
}'

inject() {
  local f now i
  f=$(fault_name "$1")
  case $f in
    dns) sed -i 's/^host-record=shop.brewbase.test,.*/host-record=shop.brewbase.test,10.23.2.99/' "$ST/dns/dnsmasq.conf"
         svc_start dns ;;
    mtu) printf '%s\n' "$HARDENING" | nx r2 nft -f - ;;
    asym) ip -n r2 route replace 10.23.1.0/24 via 10.23.0.5 dev eth3 ;;
    firewall) write_fw 8443 ;;
    dupip) ip -n h3 addr add 10.23.2.10/24 dev eth0
           nohup ip netns exec h3 python3 "$ST/garp.py" eth0 10.23.2.10 >/dev/null 2>&1 & ;;
    dhcp) sed -i 's/^dhcp-range=.*/dhcp-range=10.23.1.100,10.23.1.102,255.255.255.0,1h/' "$ST/dhcp/dnsmasq.conf"
          now=$(date +%s)
          for i in 0 1 2; do
            echo "$((now + 86400)) 52:54:00:7a:00:0$i 10.23.1.10$i old-till-$i *"
          done >"$ST/dhcp/dnsmasq.leases"
          svc_start dhcp ;;
    healthcheck) sed -i 's|uri /healthz|uri /health|' "$ST/lb/haproxy.cfg"; svc_start lb ;;
    cert) cat "$ST/pki/shop-2025.crt" "$ST/pki/shop.key" >"$ST/lb/shop.pem"; svc_start lb ;;
  esac
  echo "$f" >>"$ST/faults"
  for i in h1 lb1 app1 app2 r1 r2; do ip -n "$i" route flush cache >/dev/null 2>&1 || true; done
}

# ---------- checks ----------
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

e2e_ok() {
  local out
  out=$(nx h1 curl --cacert "$ST/pki/ca.crt" -s -o /dev/null -w '%{http_code} %{size_download}' --max-time 8 \
        https://shop.brewbase.test/menu.html 2>/dev/null || true)
  [[ ${out%% *} == 200 && ${out##* } -ge 20000 ]]
}

drop_count() {
  nx r2 nft list chain inet dcfw forward 2>/dev/null | grep 'default-drop' | grep -o 'packets [0-9]*' | awk '{print $2}' || true
}

check_one() {
  local a f r b n m1 m2 l s o p owners=""
  case $1 in
    dns)
      a=$(nx r2 dig +short +time=2 +tries=1 @10.23.3.53 shop.brewbase.test 2>/dev/null || true)
      if [[ $a == 10.23.2.10 ]]; then pass "dns: shop.brewbase.test resolves to the load balancer 10.23.2.10"
      else fail "dns: shop.brewbase.test resolves to '${a:-nothing}', not 10.23.2.10"; fi ;;
    mtu)
      ip -n lb1 route flush cache
      nx lb1 ping -M do -s 1472 -c 2 -W 1 10.23.0.1 >/dev/null 2>&1 || true
      o=$(ip -n lb1 route get 10.23.0.1 2>/dev/null || true)
      r=$( { nx r1 nft list ruleset; nx r2 nft list ruleset; } 2>/dev/null || true)
      if grep -q 'mtu 1400' <<<"$o"; then
        pass "mtu: path MTU discovery works across the 1400-byte WAN link"
      elif grep -q 'maxseg size set' <<<"$r"; then
        pass "mtu: TCP MSS clamping is configured on a WAN router"
      else
        fail "mtu: lb1 never learns the 1400-byte path MTU and no MSS clamp is configured"
      fi ;;
    asym)
      f=$(ip -n r1 route get 10.23.2.10 2>/dev/null | grep -o 'via [0-9.]*' | awk '{print $2}' || true)
      r=$(ip -n r2 route get 10.23.1.11 2>/dev/null | grep -o 'via [0-9.]*' | awk '{print $2}' || true)
      if [[ $f == 10.23.0.2 && $r == 10.23.0.1 ]] || [[ $f == 10.23.0.6 && $r == 10.23.0.5 ]]; then
        pass "asym: shop->DC (via $f) and DC->shop (via $r) use the same WAN link"
      else fail "asym: shop->DC goes via ${f:-?} but DC->shop returns via ${r:-?}"; fi ;;
    firewall)
      o=$(nx r2 nft list chain inet dcfw forward 2>/dev/null || true)
      if ! grep -q 'policy drop' <<<"$o"; then
        fail "firewall: r2's dcfw forward chain is missing or no longer default-deny"; return 0; fi
      b=$(drop_count)
      if [[ -z $b ]]; then fail "firewall: keep the counted default-drop rule in dcfw"; return 0; fi
      for p in 80 443; do nx h1 timeout 3 bash -c "exec 3<>/dev/tcp/10.23.2.10/$p" >/dev/null 2>&1 || true; done
      a=$(drop_count)
      if [[ $a == "$b" ]]; then pass "firewall: r2 lets the shop reach lb1 on tcp/80 and tcp/443"
      else fail "firewall: r2's default-drop rule dropped $((a - b)) shop packets to lb1 during the test"; fi ;;
    dupip)
      for n in $NODES; do ip -n "$n" -4 -o addr show 2>/dev/null | grep -q ' 10.23.2.10/' && owners+="$n "; done
      if [[ $owners != "lb1 " ]]; then fail "dupip: 10.23.2.10 is configured on: ${owners:-no node}"; return 0; fi
      nx r2 ping -c 1 -W 1 10.23.2.10 >/dev/null 2>&1 || true
      m1=$(ip -n r2 neigh show 10.23.2.10 dev eth1 2>/dev/null | awk '{print $3}' || true)
      m2=$(ip -n lb1 -o link show eth0 | grep -o 'link/ether [0-9a-f:]*' | awk '{print $2}' || true)
      if [[ $m1 == "$m2" ]]; then pass "dupip: only lb1 owns 10.23.2.10 and r2's ARP entry points at lb1 ($m2)"
      else fail "dupip: r2's ARP entry for 10.23.2.10 is '${m1:-none}' but lb1's MAC is $m2"; fi ;;
    dhcp)
      l=$(timeout 15 ip netns exec h2 busybox udhcpc -i eth0 -f -q -n -t 3 -T 2 -s "$ST/udhcpc-print.sh" 2>/dev/null \
          | grep -o 'LEASE 10\.23\.1\.[0-9]*' || true)
      if [[ -n $l ]]; then pass "dhcp: a new till (h2) is offered an address (${l#LEASE })"
      else fail "dhcp: a new till (h2) gets no address from the shop DHCP server"; fi ;;
    healthcheck)
      for _ in $(seq 1 12); do
        s=$(nx lb1 curl -s --max-time 2 'http://10.23.2.10:8404/stats;csv' 2>/dev/null \
            | awk -F, '$1=="shop_apps" && ($2=="app1"||$2=="app2") {print $2"="$18}' | paste -sd' ' || true)
        [[ $s == "app1=UP app2=UP" ]] && break
        sleep 1
      done
      if [[ $s == "app1=UP app2=UP" ]]; then pass "healthcheck: HAProxy reports app1 and app2 UP"
      else fail "healthcheck: HAProxy backend state is '${s:-unknown}'"; fi ;;
    cert)
      o=$(nx r2 timeout 5 openssl s_client -connect 10.23.2.10:443 -servername shop.brewbase.test \
          -CAfile "$ST/pki/ca.crt" -verify_return_error </dev/null 2>&1 || true)
      if grep -q 'Verify return code: 0 (ok)' <<<"$o"; then pass "cert: lb1 presents a valid certificate for shop.brewbase.test"
      else fail "cert: TLS verification of shop.brewbase.test fails"; fi ;;
    e2e)
      if e2e_ok; then pass "e2e: h1 loads https://shop.brewbase.test/menu.html (HTTP 200, full page)"
      else fail "e2e: h1 cannot load https://shop.brewbase.test/menu.html"; fi ;;
  esac
}

# ---------- commands ----------
cmd=${1:-help}; shift || true
case $cmd in
  start)
    need_root
    [[ -d $ST ]] && die "the lab is already running (sudo bash gauntlet.sh stop first)"
    for t in dnsmasq haproxy openssl dig curl python3 busybox nft; do
      command -v "$t" >/dev/null || die "missing tool: $t (run setup.sh, which installs it)"
    done
    netlab_run up "$TOPO"
    mkdir -p "$ST"; write_configs; make_pki
    svc_start dns; svc_start dhcp; svc_start apps; svc_start lb
    wait_for 15 e2e_ok || die "the healthy network did not come up (sudo bash gauntlet.sh stop, then start again)"
    : >"$ST/faults"
    echo "gauntlet: Brewbase network is up and healthy" ;;
  break)
    need_root; [[ -f $ST/faults ]] || die "start the lab first"
    sel=${1:-random}
    case $sel in
      all) sel="1,2,3,4,5,6,7,8" ;;
      random) sel=$((RANDOM % 8 + 1)) ;;
    esac
    IFS=, read -ra list <<<"$sel"
    for f in "${list[@]}"; do inject "$f"; done
    echo "gauntlet: ${#list[@]} fault(s) injected. Finding the symptom is your job." ;;
  restart) need_root; svc_start "${1:?usage: restart dns|dhcp|lb|apps}"; echo "gauntlet: $1 restarted" ;;
  check)
    need_root
    if [[ ! -d $ST ]]; then echo "FAIL the lab is not running (run setup.sh)"; exit 1; fi
    what=${1:-all}
    if [[ $what == all ]]; then for f in "${FAULTS[@]}" e2e; do check_one "$f"; done
    elif [[ $what == e2e ]]; then check_one e2e
    else check_one "$(fault_name "$what")"; fi
    echo "----"
    if [[ $fails -eq 0 ]]; then echo "All checks passed."; exit 0; fi
    echo "$fails check(s) failed."; exit 1 ;;
  stop)
    need_root
    for n in $NODES; do kill_ns "$n"; done
    netlab_run down "$TOPO" >/dev/null 2>&1 || true
    rm -rf "$ST" /etc/netns/h1 /etc/netns/h2
    echo "gauntlet: stopped and removed" ;;
  status) if [[ -f $ST/faults ]]; then echo "running; faults injected: $(paste -sd' ' "$ST/faults")"; else echo "not running"; fi ;;
  list) for i in "${!FAULTS[@]}"; do echo "$((i + 1)) ${FAULTS[$i]}"; done ;;
  *) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
