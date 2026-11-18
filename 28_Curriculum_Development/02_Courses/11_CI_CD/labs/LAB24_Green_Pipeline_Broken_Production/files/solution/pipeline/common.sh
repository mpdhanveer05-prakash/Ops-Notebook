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
ACCEPT='application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.docker.distribution.manifest.list.v2+json'
registry_digest() {     # the digest the registry currently holds for a tag (empty if the tag does not exist)
  curl -sI -H "Accept: $ACCEPT" "http://localhost:5000/v2/orders-api/manifests/$1" | tr -d '\r' \
    | awk -F': ' 'tolower($1)=="docker-content-digest"{print $2}'
}
verify_outside() {      # verify_outside EXPECTED_VERSION: 20 fresh requests through the public port must all agree
  local bad=0 got
  for _ in $(seq 1 20); do
    got="$(curl -fs --max-time 5 http://127.0.0.1:8080/version | sed -n 's/.*"version": "\([^"]*\)".*/\1/p')" || got=error
    [ "$got" = "$1" ] || bad=$((bad + 1))
  done
  if [ "$bad" -gt 0 ]; then echo "VERIFY FAIL: $bad of 20 requests through the router did not report $1"; return 1; fi
  echo "verified from outside: 20 of 20 requests report $1"
}
