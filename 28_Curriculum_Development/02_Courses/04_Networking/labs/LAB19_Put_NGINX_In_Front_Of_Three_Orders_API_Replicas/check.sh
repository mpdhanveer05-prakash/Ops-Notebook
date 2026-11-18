#!/usr/bin/env bash
# C04-LAB19 check: is NGINX a working TLS-terminating reverse proxy and load balancer for the three replicas?
#   bash check.sh            check your work
#   bash check.sh --cleaned  confirm cleanup.sh removed everything
# Ubuntu 24.04 with Docker Engine and Compose v2. Prints PASS/FAIL lines; exits 0 only if everything passes.
# Note: the failover test stops orders-2 for a few seconds, then starts it again and reloads NGINX.
set -euo pipefail

work="${LAB_DIR:-$HOME/c04-lab19}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e "$work" ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  left=$( (docker ps -aq --filter label=com.docker.compose.project=c04-lab19 2>/dev/null || true) | wc -l)
  if [[ $left -eq 0 ]]; then pass "no c04-lab19 containers remain"; else fail "$left c04-lab19 container(s) remain"; fi
  for p in 8080 8443; do
    if port_open "$p"; then fail "something still listens on port $p"; else pass "nothing listens on port $p"; fi
  done
  if [[ $fails -eq 0 ]]; then exit 0; else exit 1; fi
fi

if [[ ! -f "$work/compose.yaml" ]]; then echo "FAIL $work/compose.yaml not found (run setup.sh first)"; exit 1; fi
cd "$work"
host=shop.brewbase.test
ca="$work/certs/ca.crt"
https() { curl -sS --max-time 8 --cacert "$ca" --resolve "$host:8443:127.0.0.1" "$@"; }
field() { python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get(sys.argv[1], ""))' "$1"; }

# 1. All four containers are running.
running=$(docker compose ps --status running --services 2>/dev/null | sort | tr '\n' ' ')
if [[ $running == "nginx orders-1 orders-2 orders-3 " ]]; then pass "nginx and three orders-api replicas are running"
else fail "expected nginx orders-1 orders-2 orders-3 running, found: ${running:-none}"; fi

# 2. The configuration passes nginx -t.
if docker compose exec -T nginx nginx -t >/dev/null 2>&1; then pass "nginx -t: the configuration test is successful"
else fail "nginx -t reports an error (run: docker compose exec nginx nginx -t)"; fi

# 3. Plain HTTP is redirected to HTTPS.
out=$(curl -sS -o /dev/null --max-time 5 -w '%{http_code} %{redirect_url}' -H "Host: $host" http://127.0.0.1:8080/menu 2>/dev/null || true)
if [[ $out == "301 https://$host:8443/menu" ]]; then pass "http://$host:8080/menu redirects with 301 to https://$host:8443/menu"
else fail "expected '301 https://$host:8443/menu' from port 8080, got '$out'"; fi

# 4. HTTPS works with a certificate the lab CA vouches for, and serves the web front end.
page=$(https -f "https://$host:8443/" 2>/dev/null || true)
if grep -q "Brewbase shop" <<<"$page"; then
  pass "https://$host:8443/ serves the web front end with a certificate trusted by the lab CA"
else fail "https://$host:8443/ did not return the web page with a trusted certificate (try: curl -v --cacert certs/ca.crt ...)"; fi

# 5. HTTP/2 is negotiated (ALPN) on the TLS listener.
ver=$(https -o /dev/null --http2 -w '%{http_version}' "https://$host:8443/" 2>/dev/null || true)
if [[ $ver == 2 ]]; then pass "HTTP/2 is negotiated on port 8443"; else fail "expected HTTP version 2, got '${ver:-none}'"; fi

# 6. Requests are spread over all three replicas.
declare -A seen=([orders-1]=0 [orders-2]=0 [orders-3]=0)
ok=0
for _ in $(seq 30); do
  if inst=$(https -f "https://$host:8443/api/whoami" 2>/dev/null | field instance) && [[ -n $inst ]]; then
    ok=$((ok + 1))
    seen[$inst]=$(( ${seen[$inst]:-0} + 1 ))
  fi
done
summary="orders-1=${seen[orders-1]} orders-2=${seen[orders-2]} orders-3=${seen[orders-3]}"
if [[ $ok -eq 30 && ${seen[orders-1]} -ge 5 && ${seen[orders-2]} -ge 5 && ${seen[orders-3]} -ge 5 ]]; then
  pass "30/30 requests succeeded and every replica answered at least 5 ($summary)"
else fail "load is not balanced over three replicas: $ok/30 succeeded ($summary)"; fi

# 7. The API is told who the client is and which scheme it used.
who=$(https -f -H 'X-Forwarded-For: 203.0.113.50' "https://$host:8443/api/whoami" 2>/dev/null || echo '{}')
real=$(field x_real_ip <<<"$who"); peer=$(field peer <<<"$who")
xfp=$(field x_forwarded_proto <<<"$who"); xhost=$(field host <<<"$who"); xff=$(field x_forwarded_for <<<"$who")
if [[ $xfp == https ]]; then pass "X-Forwarded-Proto is https"
else fail "X-Forwarded-Proto is '$xfp', expected https (proxy_set_header X-Forwarded-Proto \$scheme)"; fi
if [[ $xhost == "$host" ]]; then pass "the Host header $host reaches the API"
else fail "the API received Host '$xhost' (proxy_set_header Host \$host)"; fi
if [[ -n $real && $real != "$peer" ]]; then pass "X-Real-IP ($real) is the client, not the proxy ($peer)"
else fail "X-Real-IP is missing or equals the proxy address (proxy_set_header X-Real-IP \$remote_addr)"; fi
if [[ -n $real && $xff == "203.0.113.50, $real" ]]; then pass "X-Forwarded-For appends the client address to the list it received"
else fail "X-Forwarded-For is '$xff', expected '203.0.113.50, $real' (\$proxy_add_x_forwarded_for)"; fi

# 8. Order creation is rate limited; reading orders is not.
c201=0; c429=0
for _ in $(seq 20); do
  code=$(https -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' -d '{"item_id": 1}' \
           "https://$host:8443/api/orders" 2>/dev/null || true)
  if [[ $code == 201 ]]; then c201=$((c201 + 1)); fi
  if [[ $code == 429 ]]; then c429=$((c429 + 1)); fi
done
if [[ $c201 -ge 3 && $c429 -ge 5 ]]; then pass "20 rapid POST /api/orders: $c201 accepted (201), $c429 rejected (429)"
else fail "expected some 201 and at least 5 429 answers to 20 rapid POSTs, got $c201 x 201 and $c429 x 429"; fi
g200=0
for _ in $(seq 10); do
  code=$(https -o /dev/null -w '%{http_code}' "https://$host:8443/api/orders" 2>/dev/null || true)
  if [[ $code == 200 ]]; then g200=$((g200 + 1)); fi
done
if [[ $g200 -eq 10 ]]; then pass "GET /api/orders is not rate limited (10/10 answered 200)"
else fail "GET /api/orders was limited or failed ($g200/10 answered 200)"; fi

# 9. Failover: with orders-2 stopped, every request still succeeds.
restore() {
  docker compose start orders-2 >/dev/null 2>&1 || true
  sleep 1
  docker compose exec -T nginx nginx -s reload >/dev/null 2>&1 || true   # re-resolve orders-2 (its address may change)
}
trap restore EXIT
docker compose stop -t 2 orders-2 >/dev/null 2>&1 || true
ok=0; from2=0
for _ in $(seq 15); do
  if inst=$(https -f "https://$host:8443/api/whoami" 2>/dev/null | field instance) && [[ -n $inst ]]; then
    ok=$((ok + 1))
    if [[ $inst == orders-2 ]]; then from2=$((from2 + 1)); fi
  fi
done
if [[ $ok -eq 15 && $from2 -eq 0 ]]; then pass "with orders-2 stopped, 15/15 requests succeeded on the other replicas"
else fail "with orders-2 stopped only $ok/15 requests succeeded (check proxy_next_upstream and proxy_connect_timeout)"; fi
restore
trap - EXIT

# 10. Timeouts are set explicitly.
conf=$(docker compose exec -T nginx nginx -T 2>/dev/null || true)
if grep -q 'proxy_read_timeout' <<<"$conf" && grep -q 'proxy_connect_timeout' <<<"$conf"; then
  pass "proxy_connect_timeout and proxy_read_timeout are set explicitly"
else fail "set proxy_connect_timeout and proxy_read_timeout explicitly"; fi

echo
if [[ $fails -eq 0 ]]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) failed."
exit 1
