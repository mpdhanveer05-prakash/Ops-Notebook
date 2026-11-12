#!/usr/bin/env bash
# C06-LAB16 setup: install mikefarah yq v4 (pinned), yamllint and PyYAML, and copy the sample Brewbase
# repository and the action-majors mapping into ~/c06-lab16 (always a fresh copy of the repository).
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9), x86_64 or arm64; uses sudo
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab16"
YQ_VERSION=v4.44.3          # pinned; change deliberately, the checksum is verified below
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

if ! command -v yamllint >/dev/null || ! python3 -c 'import yaml' 2>/dev/null; then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} == ubuntu || ${ID:-} == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq yamllint python3-yaml curl
  else
    as_root dnf install -y -q epel-release
    as_root dnf install -y -q yamllint python3-pyyaml curl
  fi
fi

# Two different programs are called "yq". We need Mike Farah's Go implementation, version 4.
if ! yq --version 2>/dev/null | grep -q 'mikefarah.*v4'; then
  case $(uname -m) in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) echo "unsupported CPU" >&2; exit 1 ;; esac
  dl=$(mktemp -d)
  base="https://github.com/mikefarah/yq/releases/download/$YQ_VERSION"
  curl -fsSL -o "$dl/yq" "$base/yq_linux_$arch"
  curl -fsSL -o "$dl/checksums" "$base/checksums"
  curl -fsSL -o "$dl/order" "$base/checksums_hashes_order"
  # checksums has one line per file and one column per hash type; the order file names the columns.
  col=$(( $(grep -n -x 'SHA-256' "$dl/order" | cut -d: -f1) + 1 ))
  want=$(awk -v f="yq_linux_$arch" -v c="$col" '$1 == f { print $c }' "$dl/checksums")
  got=$(sha256sum "$dl/yq" | cut -d' ' -f1)
  [[ -n $want && $want == "$got" ]] || { echo "yq checksum mismatch (want $want, got $got)" >&2; exit 1; }
  as_root install -m 0755 "$dl/yq" /usr/local/bin/yq
  rm -rf "$dl"
fi
yq --version
yamllint --version

mkdir -p "$work"
rm -rf "$work/repo"
cp -a "$here/files/repo" "$work/repo"
cp "$here/files/action-majors.yaml" "$work/"
[[ -f $work/bump.sh ]] || printf '%s\n' '#!/usr/bin/env bash' '# bump.sh REPO_DIR NEW_TAG [MAJORS_FILE] (C06-LAB16)' '' > "$work/bump.sh"
(cd "$work" && find repo -type f | sort)
