#!/usr/bin/env bash
# Shared helpers for the C15 kind labs. Sourced by setup.sh, solution.sh, check.sh and cleanup.sh.
# Versions are pinned: record any change in the lab README.
#   kind v0.33.0 (released 2026-08-26); node image Kubernetes v1.37.0 (the default image of that kind release)
#   kubectl v1.37.0 (within one minor of the cluster, as the version skew policy requires)

KIND_VERSION="${KIND_VERSION:-v0.33.0}"
K8S_VERSION="${K8S_VERSION:-v1.37.0}"
NODE_IMAGE="${NODE_IMAGE:-kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5}"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
export PATH="$BIN_DIR:$PATH"

say()  { printf '%s\n' "$*"; }
pass() { printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*"; FAILED=1; }

need_docker() {
  command -v docker >/dev/null 2>&1 || { echo "docker is required" >&2; exit 1; }
  docker info >/dev/null 2>&1 || { echo "the docker daemon is not reachable" >&2; exit 1; }
}

ensure_tools() {
  need_docker
  mkdir -p "$BIN_DIR"
  if ! command -v kind >/dev/null 2>&1 || ! kind version 2>/dev/null | grep -q "${KIND_VERSION}"; then
    say "Installing kind ${KIND_VERSION} into ${BIN_DIR}"
    curl -fsSL -o "$BIN_DIR/kind" "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64"
    chmod +x "$BIN_DIR/kind"
  fi
  if ! command -v kubectl >/dev/null 2>&1 || ! kubectl version --client 2>/dev/null | grep -q "${K8S_VERSION}"; then
    say "Installing kubectl ${K8S_VERSION} into ${BIN_DIR}"
    curl -fsSL -o "$BIN_DIR/kubectl" "https://dl.k8s.io/release/${K8S_VERSION}/bin/linux/amd64/kubectl"
    chmod +x "$BIN_DIR/kubectl"
  fi
}

# create_cluster <name> <kind-config-file>   (no-op if the cluster already exists)
create_cluster() {
  local name="$1" cfg="$2"
  if kind get clusters 2>/dev/null | grep -qx "$name"; then
    say "Cluster $name already exists"
  else
    kind create cluster --name "$name" --config "$cfg" --wait 120s
  fi
  kubectl config use-context "kind-$name" >/dev/null
}

delete_cluster() {
  kind delete cluster --name "$1" >/dev/null 2>&1 || true
}

# wait_rollout <namespace> <deployment> [timeout]
wait_rollout() { kubectl -n "$1" rollout status "deploy/$2" --timeout="${3:-120s}"; }
