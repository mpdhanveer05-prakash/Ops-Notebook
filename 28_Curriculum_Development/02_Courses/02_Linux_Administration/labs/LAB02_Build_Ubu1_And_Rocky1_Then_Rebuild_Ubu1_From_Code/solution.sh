#!/usr/bin/env bash
# C02-LAB02 reference solution for the in-guest steps (Parts D and F of the README).
# Installing the VMs, the hypervisor networks, snapshots and the rebuild itself are manual (see README).
#   Both servers: installs the lab baseline packages with apt or dnf.
#   Ubuntu only:  fills the placeholders in ~/c02-lab02/*.yaml and builds seed.iso with cloud-localds.
# Optional inputs: C02_LAB02_PUBKEY=<file.pub>  C02_LAB02_PASSWORD=<password for learner>
set -euo pipefail
LAB="${C02_LAB02_DIR:-$HOME/c02-lab02}"
SUDO=""; [[ $EUID -eq 0 ]] || SUDO="sudo"

# shellcheck disable=SC1091
. /etc/os-release
family=other
case " ${ID:-} ${ID_LIKE:-} " in
  *" debian "*|*" ubuntu "*) family=debian ;;
  *" rhel "*|*" fedora "*)   family=redhat ;;
esac

echo "== Baseline packages ($family)"
if [[ $family == debian ]]; then
  $SUDO apt-get update -qq
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq tree bash-completion vim jq tldr
elif [[ $family == redhat ]]; then
  $SUDO dnf install -y -q tree bash-completion vim-enhanced jq man-pages
else
  echo "FAIL unsupported distribution: ${PRETTY_NAME:-unknown}" >&2; exit 1
fi

if [[ $family != debian ]]; then
  echo "== rocky1 has no rebuild step in this lab; done."
  exit 0
fi

[[ -e "$LAB/.c02-lab02" ]] || { echo "FAIL $LAB not found: run setup.sh first" >&2; exit 1; }
cd "$LAB"

echo "== SSH public key for learner"
pub="${C02_LAB02_PUBKEY:-}"
if [[ -z $pub ]]; then
  for candidate in "$HOME/c02_lab.pub" "$HOME/.ssh/c02_lab.pub"; do
    [[ -r $candidate ]] && { pub=$candidate; break; }
  done
fi
if [[ -z $pub ]]; then
  # CI or a quick test: make a throwaway key. Learners use the key they made on the host (README A5).
  [[ -e throwaway_ed25519 ]] || ssh-keygen -q -t ed25519 -N "" -C "c02-lab02-throwaway" -f throwaway_ed25519
  pub="$LAB/throwaway_ed25519.pub"
fi
key=$(head -n 1 "$pub")
echo "using $pub"

echo "== Password hash for learner"
if grep -q REPLACE_WITH_PASSWORD_HASH ubu1-autoinstall.yaml ubu1-user-data.yaml; then
  password="${C02_LAB02_PASSWORD:-}"
  if [[ -z $password ]]; then
    password=$(head -c 12 /dev/urandom | base64 | tr -d '/+=')
    ( umask 077; printf '%s\n' "$password" > .throwaway-password )
    echo "generated a random password in $LAB/.throwaway-password (mode 600)"
  fi
  hash=$(printf '%s\n' "$password" | openssl passwd -6 -stdin)
  sed -i "s|REPLACE_WITH_PASSWORD_HASH|$hash|" ubu1-autoinstall.yaml ubu1-user-data.yaml
fi
sed -i "s|REPLACE_WITH_PUBLIC_KEY|$key|" ubu1-autoinstall.yaml ubu1-user-data.yaml

echo "== Network interface names"
nat_nic=$(ip -o route show default 2>/dev/null | awk '{print $5; exit}')
hostonly_nic=$(ip -o -4 addr show 2>/dev/null | awk '$4 ~ /^192\.168\.56\./ {print $2; exit}')
nat_nic=${nat_nic:-enp0s3}
hostonly_nic=${hostonly_nic:-enp0s8}
echo "NAT: $nat_nic  host-only: $hostonly_nic"
sed -i "s|REPLACE_NAT_NIC|$nat_nic|; s|REPLACE_HOSTONLY_NIC|$hostonly_nic|" ubu1-autoinstall.yaml

echo "== Validate the files"
if command -v cloud-init >/dev/null; then
  cloud-init schema --config-file ubu1-user-data.yaml
  cloud-init schema --config-file ubu1-autoinstall.yaml
else
  python3 -c 'import sys, yaml; [yaml.safe_load(open(f)) for f in sys.argv[1:]]' ubu1-user-data.yaml ubu1-autoinstall.yaml
  echo "YAML parses (cloud-init not installed, schema not checked)"
fi

echo "== Build the NoCloud seed ISO"
command -v cloud-localds >/dev/null || $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq cloud-image-utils
cloud-localds seed.iso ubu1-autoinstall.yaml meta-data
file seed.iso
echo "Done. Copy seed.iso and the two YAML files to your host (README Part F)."
