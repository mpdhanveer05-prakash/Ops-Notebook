#!/usr/bin/env bash
# Shared helpers for the C15 kind labs. Sourced by setup.sh, solution.sh, check.sh and cleanup.sh; not run directly.
# Versions are pinned here so that a lab behaves the same next month. Override with environment variables.
KIND_VERSION="${KIND_VERSION:-v0.33.0}"
KUBECTL_VERSION="${KUBECTL_VERSION:-v1.37.2}"
HELM_VERSION="${HELM_VERSION:-v4.3.2}"
# kind v0.33.0 release notes list this image for Kubernetes v1.37.0; the digest pins it.
NODE_IMAGE="${NODE_IMAGE:-kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5}"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
mkdir -p "$BIN_DIR"
export PATH="$BIN_DIR:$PATH"

FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
finish() { if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; else echo "$FAILS check(s) failed."; exit 1; fi; }

ensure_tools() {
  command -v docker >/dev/null 2>&1 || { echo "docker is required (Docker Engine or a compatible runtime)"; exit 1; }
  local arch os=linux
  case "$(uname -m)" in x86_64|amd64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) echo "unsupported CPU $(uname -m)"; exit 1 ;; esac
  if ! command -v kind >/dev/null 2>&1; then
    curl -fsSL -o "$BIN_DIR/kind" "https://github.com/kubernetes-sigs/kind/releases/download/${KIND_VERSION}/kind-${os}-${arch}"
    chmod +x "$BIN_DIR/kind"
  fi
  if ! command -v kubectl >/dev/null 2>&1; then
    curl -fsSL -o "$BIN_DIR/kubectl" "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/${os}/${arch}/kubectl"
    chmod +x "$BIN_DIR/kubectl"
  fi
  if ! command -v helm >/dev/null 2>&1; then
    local tmp; tmp="$(mktemp -d)"
    curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-${os}-${arch}.tar.gz" | tar xz -C "$tmp"
    mv "$tmp/${os}-${arch}/helm" "$BIN_DIR/helm"; rm -rf "$tmp"
  fi
}

# usage: make_cluster NAME [kind-config-file]
make_cluster() {
  local name="$1" cfg="${2:-}"
  if kind get clusters 2>/dev/null | grep -qx "$name"; then
    echo "kind cluster $name already exists; reusing it"
  elif [ -n "$cfg" ]; then
    kind create cluster --name "$name" --image "$NODE_IMAGE" --config "$cfg" --wait 0s
  else
    kind create cluster --name "$name" --image "$NODE_IMAGE" --wait 120s
  fi
}

# wait_for DESCRIPTION SECONDS COMMAND...   retries the command every 3 s until it succeeds
wait_for() {
  local what="$1" secs="$2"; shift 2
  local end=$((SECONDS + secs))
  until "$@" >/dev/null 2>&1; do
    if [ "$SECONDS" -ge "$end" ]; then echo "timed out waiting for $what"; return 1; fi
    sleep 3
  done
}
