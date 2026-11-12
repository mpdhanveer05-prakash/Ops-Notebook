# lib/config.sh - load brewbase-ops settings. Source it; do not run it.
# shellcheck shell=bash

BB_OPS_CONF=/home/admin/brewbase-ops/etc/ops.conf

# load_config: read KEY=value lines from $BB_OPS_CONF into BB_* variables.
load_config() {
  local key value
  [[ -r $BB_OPS_CONF ]] || die "cannot read configuration $BB_OPS_CONF" 1
  while IFS='=' read -r key value; do
    [[ -z $key || $key == \#* ]] && continue
    printf -v "BB_${key^^}" '%s' "$value"
  done <"$BB_OPS_CONF"
}
