# Shared settings for this lab's scripts. Sourced by setup.sh, solution.sh, check.sh and cleanup.sh; not run on its own.
# Expects LAB_DIR to be set by the calling script.

# Namespaces need root: re-run the calling script with sudo if we are not root yet.
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  exec sudo bash "$0" "$@"
fi

LAB_FILES="$LAB_DIR/files"
LAB_RUN=/run/lab06
TOPOLOGY=dualstack
NODES=(r1 h1 h2)
export NETLAB_TOPOLOGY_PATH="$LAB_FILES"

# Use the installed netlab (C04-L02) if there is one, otherwise the copy in this repository.
if command -v netlab >/dev/null 2>&1; then
  NETLAB=(netlab)
else
  NETLAB=(bash "$LAB_DIR/../../../../03_Practical_Labs/scenario_bank/netlab/netlab")
fi

# lab_need cmd:package ... : install any package whose command is missing.
lab_need() {
  local missing=() pair
  for pair in "$@"; do
    command -v "${pair%%:*}" >/dev/null 2>&1 || missing+=("${pair#*:}")
  done
  if ((${#missing[@]})); then
    echo "Installing missing packages: ${missing[*]}"
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq "${missing[@]}" >/dev/null
  fi
}

# lab_kill_ns node ... : stop every process running inside the given namespaces.
# Deleting a namespace does NOT stop its processes, so always do this before netlab down.
lab_kill_ns() {
  local n
  for n in "$@"; do
    ip netns pids "$n" 2>/dev/null | xargs -r kill 2>/dev/null || true
  done
}

# ns_runs node command-name : true if a process with that name runs inside the namespace.
ns_runs() {
  local p
  for p in $(ip netns pids "$1" 2>/dev/null); do
    [[ $(cat "/proc/$p/comm" 2>/dev/null) == "$2" ]] && return 0
  done
  return 1
}

FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
