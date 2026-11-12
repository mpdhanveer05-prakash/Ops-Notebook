#!/usr/bin/env bash
# C06-LAB09 setup: create ~/c06-lab09 with the sample files, an empty patterns.conf and a starter bench.sh.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo only to install ShellCheck
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab09"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

echo "== 1/2 ShellCheck"
if ! command -v shellcheck >/dev/null; then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} == ubuntu || ${ID:-} == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq shellcheck
  else
    as_root dnf install -y -q epel-release
    as_root dnf install -y -q ShellCheck
  fi
fi
shellcheck --version | sed -n 2p

echo "== 2/2 work folder $work"
mkdir -p "$work/samples"
cp "$here"/files/samples/* "$work/samples/"
if [[ ! -f $work/patterns.conf ]]; then
  cat > "$work/patterns.conf" <<'EOF'
# One ERE per field: NAME=REGEX (everything after the first = is the regex). Anchor with ^ and $.
timestamp=
ipv4=
request=
status=
latency=
order=
level=
email=
EOF
fi
if [[ ! -f $work/bench.sh ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# bench.sh - test every pattern in patterns.conf against samples/<name>.match and .nomatch (C06-LAB09)' '' > "$work/bench.sh"
  chmod +x "$work/bench.sh"
fi
grep -c '' "$work"/samples/* | sed "s|$work/||"
echo "Edit $work/patterns.conf and $work/bench.sh, then run: bash check.sh"
