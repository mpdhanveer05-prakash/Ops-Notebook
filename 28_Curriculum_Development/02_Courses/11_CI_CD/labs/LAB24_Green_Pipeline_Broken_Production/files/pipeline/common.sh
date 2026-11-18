# Shared helpers for the pipeline scripts. Source it: . "$(dirname "$0")/common.sh"
PIPE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PIPE/.."
mkdir -p state
REG=localhost:5000
port_of() { if [ "$1" = blue ]; then echo 3201; else echo 3202; fi; }
other()   { if [ "$1" = blue ]; then echo green; else echo blue; fi; }
active()  { cat state/active; }
write_env() { printf 'BLUE_IMAGE=%s\nGREEN_IMAGE=%s\n' "$(cat state/blue)" "$(cat state/green)" > .env; }
deploy_to() {   # deploy_to COLOUR IMAGE_REFERENCE
  echo "$2" > "state/$1"; write_env
  docker compose up -d --no-deps --force-recreate "$1" >/dev/null
}
smoke() {       # smoke COLOUR EXPECTED_VERSION
  local port; port="$(port_of "$1")"
  for _ in $(seq 1 30); do curl -fs -o /dev/null "http://127.0.0.1:$port/readyz" && break; sleep 1; done
  curl -fs -o /dev/null "http://127.0.0.1:$port/readyz" || { echo "SMOKE FAIL: $1 is not ready"; return 1; }
  curl -fs "http://127.0.0.1:$port/version" | grep -q "\"$2\"" || { echo "SMOKE FAIL: $1 does not report $2"; return 1; }
  curl -fs -o /dev/null -X POST -d '{"item":"smoke test"}' "http://127.0.0.1:$port/orders" || { echo "SMOKE FAIL: cannot create an order on $1"; return 1; }
  echo "smoke ok on $1 ($2)"
}
