#!/usr/bin/env bash
# C06-LAB11 setup: ~/c06-lab11 with sample logs, three config variants and empty starter scripts.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo only to install ShellCheck
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab11"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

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
mkdir -p "$work/configs"
cp "$here/files/sample.log" "$here/files/expected/sample.redacted" "$work/"
cp "$here"/files/configs/*.ini "$work/configs/"
for s in redact.sh set-config.sh; do
  [[ -f $work/$s ]] || printf '%s\n' '#!/usr/bin/env bash' "# $s (C06-LAB11) - see the lab README for the specification" '' > "$work/$s"
done
ls -R "$work"
