#!/usr/bin/env bash
# C02-LAB24 reference solution: install the reference onboard.sh as ~/lab24/onboard.sh and run it once on the
# sample CSV. Read the script before you compare it with yours; it is one good answer, not the only one.
set -euo pipefail
work="$HOME/lab24"
mkdir -p "$work"
cat >"$work/onboard.sh" <<'ONBOARD'
#!/usr/bin/env bash
# onboard.sh - create missing groups and user accounts from a CSV file.
#
# CSV format, one account per line (a header line "username,group,full name" is allowed):
#   asha,ops,Asha Rao
# Usage:   sudo ./onboard.sh users.csv
# Safe to run more than once: groups and users that already exist are skipped.
# Exit status: 0 = every line processed, 1 = usage error, 2 = at least one malformed line (others still processed)
set -u

max_days=90                       # password must be changed at least every 90 days

if [[ $# -ne 1 ]]; then
  echo "usage: $0 FILE.csv" >&2
  exit 1
fi
csv=$1
if [[ ! -f $csv ]]; then
  echo "error: file not found: $csv" >&2
  exit 1
fi
if [[ $EUID -ne 0 ]]; then
  echo "error: creating accounts needs root; run: sudo $0 $csv" >&2
  exit 1
fi

created=0
skipped=0
errors=0
line_no=0

while IFS=, read -r user group full_name extra || [[ -n $user ]]; do
  line_no=$((line_no + 1))
  full_name=${full_name%$'\r'}      # tolerate Windows line endings

  # skip the header and empty lines
  if [[ $line_no -eq 1 && $user == username ]]; then
    continue
  fi
  if [[ -z $user && -z $group && -z $full_name ]]; then
    continue
  fi

  # validate before changing anything
  if [[ -n $extra || -z $user || -z $group || -z $full_name ]]; then
    echo "error: line $line_no: expected 3 fields (username,group,full name): $user,$group,$full_name${extra:+,$extra}" >&2
    errors=$((errors + 1))
    continue
  fi
  if [[ ! $user =~ ^[a-z][a-z0-9_-]{0,31}$ || ! $group =~ ^[a-z][a-z0-9_-]{0,31}$ ]]; then
    echo "error: line $line_no: invalid user or group name: '$user' / '$group'" >&2
    errors=$((errors + 1))
    continue
  fi

  # group first, so useradd can add the user to it
  if ! getent group "$group" >/dev/null; then
    groupadd "$group" && echo "created group $group"
  fi

  if id "$user" >/dev/null 2>&1; then
    echo "skip: user $user already exists"
    skipped=$((skipped + 1))
    continue
  fi

  if useradd --create-home --shell /bin/bash --comment "$full_name" --groups "$group" "$user" &&
     chage --maxdays "$max_days" "$user"; then
    echo "created user $user ($full_name) in group $group"
    created=$((created + 1))
  else
    echo "error: line $line_no: could not create user $user" >&2
    errors=$((errors + 1))
  fi
done <"$csv"

echo "summary: $created created, $skipped skipped, $errors error(s)"
if [[ $errors -gt 0 ]]; then
  exit 2
fi
exit 0
ONBOARD
chmod +x "$work/onboard.sh"
shellcheck "$work/onboard.sh" && echo "shellcheck: no warnings"
