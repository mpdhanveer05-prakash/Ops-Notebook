#!/usr/bin/env bash
# Shared helpers for the C15 kind labs (same file in every lab folder). Sourced by setup.sh, solution.sh, check.sh, cleanup.sh.
# Pinned: kind v0.33.0 (default node image = Kubernetes v1.37.0), kubectl v1.37.0.
KIND_VERSION="${KIND_VERSION:-v0.33.0}"
K8S_VERSION="${K8S_VERSION:-v1.37.0}"
NODE_IMAGE="${NODE_IMAGE:-kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5}"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
export PATH="$BIN_DIR:$PATH"

say() { printf '%s\n' "$*"; }

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing required tool: $1" >&2; exit 1; }; }

ensure_tools() {
  need docker; need curl
  docker info >/dev/null 2>&1 || { echo "the Docker daemon is not reachable" >&2; exit 1; }
  mkdir -p "$BIN_DIR"
  local arch; arch=$(uname -m)
  case "$arch" in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; esac
  if ! command -v kind >/dev/null 2>&1; then
    say "Installing kind ${KIND_VERSION} into ${BIN_DIR}"
    curl -fsSL -o "$BIN_DIR/kind" "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${arch}" && chmod +x "$BIN_DIR/kind"
  fi
  if ! command -v kubectl >/dev/null 2>&1; then
    say "Installing kubectl ${K8S_VERSION} into ${BIN_DIR}"
    curl -fsSL -o "$BIN_DIR/kubectl" "https://dl.k8s.io/release/${K8S_VERSION}/bin/linux/${arch}/kubectl" && chmod +x "$BIN_DIR/kubectl"
  fi
  need kind; need kubectl
}

# cluster_up NAME CONFIG_FILE [--no-wait]   (reuses an existing cluster of that name)
cluster_up() {
  local name="$1" cfg="$2" wait="${3:-wait}"
  if kind get clusters 2>/dev/null | grep -qx "$name"; then
    say "cluster $name already exists; reusing it"
  elif [ "$wait" = "--no-wait" ]; then
    kind create cluster --name "$name" --image "$NODE_IMAGE" --config "$cfg"
  else
    kind create cluster --name "$name" --image "$NODE_IMAGE" --config "$cfg" --wait 180s
  fi
  kubectl config use-context "kind-$name" >/dev/null
}

cluster_down() { kind delete cluster --name "$1" >/dev/null 2>&1 || true; }

# retry TRIES SECONDS command...   (true as soon as the command succeeds)
retry() {
  local tries="$1" delay="$2"; shift 2
  local i
  for i in $(seq 1 "$tries"); do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep "$delay"
  done
  return 1
}

# ---- check.sh helpers: PASS/FAIL lines, non-zero exit when anything failed ----
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
expect() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$d"; else fail "$d"; fi; }
expect_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$d"; else pass "$d"; fi; }
finish() {
  echo "---"
  if [ "$FAILS" -eq 0 ]; then echo "RESULT: all checks passed"; else echo "RESULT: $FAILS check(s) failed"; fi
  [ "$FAILS" -eq 0 ]
}
