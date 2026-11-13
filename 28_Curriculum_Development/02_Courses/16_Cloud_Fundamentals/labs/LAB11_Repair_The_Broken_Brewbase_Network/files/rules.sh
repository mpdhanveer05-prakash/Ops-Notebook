#!/usr/bin/env bash
# rules.sh: firewall rule sets for C16-LAB09 (also reused, with extra rules, by C16-LAB11). Source it after netlab.sh.
#   app namespace: STATEFUL, like a security group (allows listed inbound; replies are allowed automatically)
#   router:        STATELESS, like a network ACL (every direction needs its own rule; no "ct state" matches)
# Linux picks client ports from net.ipv4.ip_local_port_range (default 32768-60999); that is the "ephemeral range" used below.

EPH="${EPH:-32768-60999}"

rules_app_stateful() {
  nl_ns "$NS_APP" nft -f - <<'N'
flush ruleset
table inet c16app {
  chain input {
    type filter hook input priority 0; policy drop;
    iifname "lo" accept
    ct state established,related accept
    ip saddr 10.10.1.10 tcp dport 3000 accept
  }
}
N
}

# rules_router_stateless: SKIP_APP_WEB_RETURN=1 leaves out the app->web reply rule (the LAB09 starting fault);
#                         WITH_DB=1 adds the database rules; SKIP_DB_APP_RETURN=1 leaves out the db->app reply rule (LAB11 fault)
rules_router_stateless() {
  nl_ns "$NS_RTR" nft delete table inet c16fw 2>/dev/null || true
  nl_ns "$NS_RTR" nft delete table inet c16acl 2>/dev/null || true
  {
    echo 'table inet c16acl {'
    echo '  chain forward {'
    echo '    type filter hook forward priority 0; policy drop;'
    echo '    # 100: web -> app, orders-api port only'
    echo '    iifname "r-web" oifname "r-app" ip saddr 10.10.1.10 ip daddr 10.10.2.10 tcp dport 3000 accept'
    if [ -z "${SKIP_APP_WEB_RETURN:-}" ]; then
      echo '    # 110: the reply, app -> web, from port 3000 to the ephemeral range'
      echo "    iifname \"r-app\" oifname \"r-web\" ip saddr 10.10.2.10 ip daddr 10.10.1.10 tcp sport 3000 tcp dport $EPH accept"
    fi
    echo '    # 200/210: internet -> web on 8080 and the reply'
    echo '    iifname "r-up" oifname "r-web" ip daddr 10.10.1.10 tcp dport 8080 accept'
    echo "    iifname \"r-web\" oifname \"r-up\" ip saddr 10.10.1.10 tcp sport 8080 tcp dport $EPH accept"
    echo '    # 300/310: web and app outbound to the pretend internet on 80, 443, 8000 and the replies'
    echo '    iifname { "r-web", "r-app" } oifname "r-up" tcp dport { 80, 443, 8000 } accept'
    echo "    iifname \"r-up\" oifname { \"r-web\", \"r-app\" } tcp sport { 80, 443, 8000 } tcp dport $EPH accept"
    if [ -n "${WITH_DB:-}" ]; then
      echo '    # 400: app -> db, PostgreSQL port only'
      echo '    iifname "r-app" oifname "r-db" ip saddr 10.10.2.10 ip daddr 10.10.3.10 tcp dport 5432 accept'
      if [ -z "${SKIP_DB_APP_RETURN:-}" ]; then
        echo '    # 410: the reply, db -> app'
        echo "    iifname \"r-db\" oifname \"r-app\" ip saddr 10.10.3.10 ip daddr 10.10.2.10 tcp sport 5432 tcp dport $EPH accept"
      fi
    fi
    echo '  }'
    echo '}'
  } > "$NL_RUN/acl.nft"
  nl_ns "$NS_RTR" nft -f "$NL_RUN/acl.nft"
}
