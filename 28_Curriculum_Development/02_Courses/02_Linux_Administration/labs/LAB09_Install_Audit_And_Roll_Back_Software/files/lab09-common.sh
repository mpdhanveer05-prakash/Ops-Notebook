# C02-LAB09 shared settings and helpers, sourced by setup.sh, solution.sh, check.sh and cleanup.sh.
# Update K8S_MINOR and K8S_TESTED together when the v1.36 stream leaves support (https://kubernetes.io/releases/).
K8S_MINOR=v1.36          # Kubernetes minor-version stream on pkgs.k8s.io used as the example vendor repository
K8S_TESTED=1.36.0        # the "tested" kubectl version that rocky1 rolls back to (must exist in the stream)

STATE=/var/lib/c02-lab09
APT_SOURCES=/etc/apt/sources.list.d/kubernetes.sources
APT_KEYRING=/etc/apt/keyrings/kubernetes-$K8S_MINOR.gpg
DNF_REPO=/etc/yum.repos.d/kubernetes.repo

# distro: prints "debian" for Ubuntu/Debian and "rhel" for Rocky/RHEL-family; fails otherwise.
distro() {
  local id like
  id=$(. /etc/os-release && echo "${ID:-}")
  like=$(. /etc/os-release && echo "${ID_LIKE:-}")
  case " $id $like " in
    *" ubuntu "*|*" debian "*) echo debian ;;
    *" rhel "*|*" rocky "*|*" fedora "*|*" centos "*) echo rhel ;;
    *) echo "unsupported distribution: $id" >&2; return 1 ;;
  esac
}

# installed PKG: true if the package is installed (dpkg or rpm).
installed() {
  if [[ $(distro) == debian ]]; then
    [[ $(dpkg-query -W -f='${Status}' "$1" 2>/dev/null) == "install ok installed" ]]
  else
    rpm -q "$1" >/dev/null 2>&1
  fi
}

# booted_with_systemd: true on a real VM; false in a plain container.
booted_with_systemd() { [[ -d /run/systemd/system ]]; }

export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
