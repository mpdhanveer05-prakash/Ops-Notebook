#!/usr/bin/env bash
# C06-LAB14 setup: install jq, yamllint and PyYAML, and copy the ten broken files (with the error each
# tool printed) into ~/c06-lab14. Always restores the broken versions.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo to install packages
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab14"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

if ! command -v jq >/dev/null || ! command -v yamllint >/dev/null || ! python3 -c 'import yaml' 2>/dev/null; then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} == ubuntu || ${ID:-} == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq jq yamllint python3-yaml
  else
    as_root dnf install -y -q epel-release          # yamllint comes from EPEL on Rocky 9
    as_root dnf install -y -q jq yamllint python3-pyyaml
  fi
fi
jq --version
yamllint --version
mkdir -p "$work/configs" "$work/errors"
cp "$here"/files/broken/* "$work/configs/"
cp "$here"/files/errors/* "$work/errors/"
ls "$work/configs"
echo "Each file's error is in $work/errors/<name>.txt. Fix the files in place, then: bash check.sh"
