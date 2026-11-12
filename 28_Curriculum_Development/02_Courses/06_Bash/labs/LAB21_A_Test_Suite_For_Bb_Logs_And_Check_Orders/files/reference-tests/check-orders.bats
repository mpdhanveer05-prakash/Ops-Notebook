#!/usr/bin/env bats
# check-orders: healthy, degraded and down paths with systemctl and curl replaced by stubs (C06-LAB21 reference).

setup() {
  load test_helper
  common_setup
  make_stub systemctl
  make_stub curl
  export STUB_CURL_OUT='{"status": "ok", "service": "brewbase-orders"}'
}

@test "healthy: service active and /healthz ok -> exit 0, OK line" {
  run "$TOOLKIT/bin/check-orders"
  assert_success
  assert_output --partial "OK: brewbase-orders active"
}

@test "asks systemctl about the configured service" {
  ORDERS_SERVICE=brewbase-orders-canary run "$TOOLKIT/bin/check-orders"
  run cat "$STUBS/systemctl.calls"
  assert_output "is-active --quiet brewbase-orders-canary"
}

@test "passes the timeout and URL to curl" {
  ORDERS_TIMEOUT=5 ORDERS_URL=http://127.0.0.1:9999/healthz run "$TOOLKIT/bin/check-orders"
  run cat "$STUBS/curl.calls"
  assert_output --partial "--max-time 5"
  assert_output --partial "http://127.0.0.1:9999/healthz"
}

@test "down: service inactive -> exit 2 and curl never called" {
  export STUB_SYSTEMCTL_RC=3
  run "$TOOLKIT/bin/check-orders"
  assert_failure 2
  assert_output --partial "DOWN: brewbase-orders is not active"
  [ ! -e "$STUBS/curl.calls" ]
}

@test "degraded: curl times out (exit 28) -> exit 1" {
  export STUB_CURL_RC=28 STUB_CURL_OUT=''
  run "$TOOLKIT/bin/check-orders"
  assert_failure 1
  assert_output --partial "did not answer within 2s"
}

@test "down: connection refused (curl exit 7) -> exit 2" {
  export STUB_CURL_RC=7 STUB_CURL_OUT=''
  run "$TOOLKIT/bin/check-orders"
  assert_failure 2
  assert_output --partial "curl exit 7"
}

@test "down: HTTP 500 (curl -f exit 22) -> exit 2" {
  export STUB_CURL_RC=22 STUB_CURL_OUT=''
  run "$TOOLKIT/bin/check-orders"
  assert_failure 2
}

@test "degraded: answer without status ok -> exit 1" {
  export STUB_CURL_OUT='{"status": "starting"}'
  run "$TOOLKIT/bin/check-orders"
  assert_failure 1
  assert_output --partial "without status ok"
}

@test "an unknown option -> exit 3 with usage on stderr" {
  run --separate-stderr "$TOOLKIT/bin/check-orders" --verbose
  assert_failure 3
  [[ $stderr == *"Usage: check-orders"* ]]
}

@test "prints exactly one line" {
  run "$TOOLKIT/bin/check-orders"
  [ "${#lines[@]}" -eq 1 ]
}
