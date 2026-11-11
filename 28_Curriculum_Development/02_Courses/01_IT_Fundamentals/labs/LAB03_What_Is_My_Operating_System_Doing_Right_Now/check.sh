#!/usr/bin/env bash
# C01-LAB03 check (Linux host path).
# Compares os-profile.txt with what this machine reports. Prints PASS/FAIL lines.
# Usage: ./check.sh            check the profile
#        ./check.sh --cleaned  check that cleanup.sh removed the lab folder
set -euo pipefail

LAB_DIR="${C01_LAB03_DIR:-$HOME/c01-lab03}"
PROFILE="$LAB_DIR/os-profile.txt"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/os-facts.sh
. "$HERE/files/os-facts.sh"
fails=0

pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  if [ -e "$LAB_DIR" ]; then fail "lab folder still exists: $LAB_DIR"; else pass "lab folder removed"; fi
  exit $(( fails > 0 ? 1 : 0 ))
fi

if [ ! -f "$PROFILE" ]; then
  echo "FAIL profile missing: $PROFILE (run setup.sh, then fill it in)"
  exit 1
fi
pass "profile exists: $PROFILE"

get() { tr -d '\r' < "$PROFILE" | sed -n "s/^$1:[[:space:]]*//p" | head -n 1 | sed 's/[[:space:]]*$//'; }
is_int() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

for key in os_name os_version kernel_release architecture process_count users_logged_in network_driver storage_driver last_update support_end supported; do
  if [ -n "$(get "$key")" ]; then pass "profile has $key"; else fail "profile field $key is missing or empty"; fi
done

# ---------- name, version, kernel, architecture ----------
want_name="$(osrel_get NAME)"
want_vid="$(osrel_get VERSION_ID)"
v="$(get os_name)"
if [ -n "$want_name" ] && [[ "$(lower "$v")" == *"$(lower "$want_name")"* ]]; then pass "os_name matches /etc/os-release ($want_name)"; else fail "os_name '$v' does not contain '$want_name' from /etc/os-release"; fi
v="$(get os_version)"
if [ -n "$want_vid" ] && [[ "$v" == *"$want_vid"* ]]; then pass "os_version contains $want_vid"; else fail "os_version '$v' does not contain VERSION_ID '$want_vid'"; fi
v="$(get kernel_release)"
if [ "$v" = "$(uname -r)" ]; then pass "kernel_release matches uname -r"; else fail "kernel_release '$v' but uname -r says '$(uname -r)'"; fi
v="$(get architecture)"
if [ "$v" = "$(uname -m)" ]; then pass "architecture matches uname -m"; else fail "architecture '$v' but uname -m says '$(uname -m)'"; fi

# ---------- processes and users (these change, so allow a margin) ----------
now="$(process_count)"
v="$(get process_count)"
margin=$(( now / 2 > 30 ? now / 2 : 30 ))
if is_int "$v" && [ "$v" -ge $(( now - margin )) ] && [ "$v" -le $(( now + margin )) ]; then
  pass "process_count $v is close to the $now processes running now"
else
  fail "process_count '$v' is not within $margin of the $now processes running now (ps -e --no-headers | wc -l)"
fi
now="$(user_count)"
v="$(get users_logged_in)"
if is_int "$v" && [ "$v" -ge $(( now > 2 ? now - 2 : 0 )) ] && [ "$v" -le $(( now + 2 )) ]; then
  pass "users_logged_in $v is close to the $now user(s) who reports"
else
  fail "users_logged_in '$v' is not within 2 of the $now user(s) reported by who"
fi

# ---------- drivers ----------
check_driver() { # key, list of valid drivers (newline separated), description
  local key=$1 valid=$2 what=$3 v
  v="$(get "$key")"
  if [ -z "$valid" ]; then
    if [ "$(lower "$v")" = "none" ]; then pass "$key: none (this machine has no $what device in /sys)"; else fail "$key '$v': this machine shows no $what device; write none"; fi
  elif printf '%s\n' "$valid" | grep -qxF "$v"; then
    pass "$key $v is a driver in use for the $what device"
  else
    fail "$key '$v' is not one of the drivers in use for the $what device: $(printf '%s' "$valid" | paste -sd ',' -)"
  fi
}
check_driver network_driver "$(net_drivers)" "network"
check_driver storage_driver "$(storage_drivers)" "root disk"

# ---------- updates and support ----------
want_last="$(last_apt_date)"
v="$(get last_update)"
if [ -n "$want_last" ]; then
  if [ "$v" = "$want_last" ]; then pass "last_update matches the latest apt history entry ($want_last)"; else fail "last_update '$v' but the latest Start-Date in $APT_LOG is $want_last"; fi
else
  if [[ "$v" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ || "$(lower "$v")" == "none" ]]; then pass "last_update '$v' accepted (no apt history on this machine)"; else fail "last_update '$v' should be YYYY-MM-DD or none"; fi
fi

want_end="$(support_end_for "$want_vid")"
end="$(get support_end)"
if [ -n "$want_end" ]; then
  if [ "$end" = "$want_end" ]; then pass "support_end $end matches the Ubuntu release cycle for $want_vid"; else fail "support_end '$end' but standard support for Ubuntu $want_vid ends $want_end (YYYY-MM)"; fi
elif [[ "$end" =~ ^[0-9]{4}-[0-9]{2}$ ]]; then
  pass "support_end $end has the right format (not an Ubuntu LTS release this check knows; confirm it with your distribution)"
else
  fail "support_end '$end' should be YYYY-MM from your distribution's lifecycle page"
fi

sup="$(lower "$(get supported)")"
this_month="$(date +%Y-%m)"
if [[ "$end" =~ ^[0-9]{4}-[0-9]{2}$ ]]; then
  if [[ "$end" > "$this_month" || "$end" == "$this_month" ]]; then expect=yes; else expect=no; fi
  if [ "$sup" = "$expect" ]; then pass "supported: $sup is consistent with support_end $end"; else fail "supported '$sup' but support_end $end means '$expect' in $this_month"; fi
else
  fail "supported cannot be judged until support_end is a YYYY-MM date"
fi

if [ "$fails" -eq 0 ]; then
  echo "All checks passed."
  exit 0
fi
echo "$fails check(s) failed."
exit 1
