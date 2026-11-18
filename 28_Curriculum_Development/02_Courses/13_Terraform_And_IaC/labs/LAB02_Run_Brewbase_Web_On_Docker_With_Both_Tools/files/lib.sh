# Shared helpers for the C13 labs. Sourced by setup.sh, solution.sh, check.sh and cleanup.sh.
# Pinned tool versions (override with TF_VERSION / TOFU_VERSION). Both are stable releases listed on
# releases.hashicorp.com and github.com/opentofu/opentofu/releases when this lab was written.
TF_VERSION="${TF_VERSION:-1.16.7}"
TOFU_VERSION="${TOFU_VERSION:-1.12.12}"

have() { command -v "$1" >/dev/null 2>&1; }

# Installs the pinned binaries into $HOME/.local/bin ONLY when INSTALL_TOOLS=1 (CI). Learners install tools themselves.
install_tools() {
  [ "${INSTALL_TOOLS:-0}" = "1" ] || return 0
  mkdir -p "$HOME/.local/bin"; export PATH="$HOME/.local/bin:$PATH"
  local tmp; tmp="$(mktemp -d)"
  if ! have terraform; then
    curl -fsSL -o "$tmp/tf.zip" "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip"
    unzip -o -q "$tmp/tf.zip" -d "$HOME/.local/bin" terraform
  fi
  if ! have tofu; then
    curl -fsSL -o "$tmp/tofu.zip" "https://github.com/opentofu/opentofu/releases/download/v${TOFU_VERSION}/tofu_${TOFU_VERSION}_linux_amd64.zip"
    unzip -o -q "$tmp/tofu.zip" -d "$HOME/.local/bin" tofu
  fi
  rm -rf "$tmp"
}

# TOOLS = the IaC binaries found on PATH (terraform and/or tofu); TF = the one the lab uses by default.
find_tools() {
  export PATH="$HOME/.local/bin:$PATH"
  TOOLS=""
  have terraform && TOOLS="terraform"
  have tofu && TOOLS="$TOOLS tofu"
  TOOLS="${TOOLS# }"
  if [ -z "$TOOLS" ]; then echo "ERROR: neither terraform nor tofu is on PATH (set INSTALL_TOOLS=1 to download the pinned versions)" >&2; return 1; fi
  TF="${TOOL:-${TOOLS%% *}}"
  have "$TF" || { echo "ERROR: $TF not found" >&2; return 1; }
}

need_docker() { docker info >/dev/null 2>&1 || { echo "ERROR: Docker Engine is not reachable (docker info failed)" >&2; return 1; }; }

export TF_IN_AUTOMATION=1
export TF_INPUT=0
