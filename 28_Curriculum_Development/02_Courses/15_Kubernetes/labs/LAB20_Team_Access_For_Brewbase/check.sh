#!/usr/bin/env bash
# C15-LAB20 check: 20 can-i assertions plus real requests with the real credentials.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
source "$HERE/files/kc.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab20}"
kubectl config use-context kind-c15-lab20 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab20 not found; run setup.sh"; exit 1; }

DANA=(--as dana --as-group brewbase-devs)
OMAR=(--as omar --as-group brewbase-oncall)
CI=(--as system:serviceaccount:brewbase-ci:ci-deployer)
ADA=(--as ada --as-group brewbase-auditors)
yes_() { local d="$1"; shift; if [ "$(kubectl auth can-i "$@" 2>/dev/null)" = "yes" ]; then pass "$d"; else fail "$d"; fi; }
no_()  { local d="$1"; shift; if [ "$(kubectl auth can-i "$@" 2>/dev/null)" = "no" ]; then pass "$d"; else fail "$d"; fi; }

yes_ "dana can get pods in brewbase-dev"            get pods -n brewbase-dev "${DANA[@]}"
yes_ "dana can read pod logs in brewbase-dev"       get pods/log -n brewbase-dev "${DANA[@]}"
yes_ "dana can delete pods in brewbase-dev"         delete pods -n brewbase-dev "${DANA[@]}"
yes_ "dana can patch deployments in brewbase-dev"   patch deployments.apps -n brewbase-dev "${DANA[@]}"
no_  "dana cannot read secrets in brewbase-dev"     get secrets -n brewbase-dev "${DANA[@]}"
no_  "dana cannot exec into pods"                   create pods/exec -n brewbase-dev "${DANA[@]}"
no_  "dana cannot get pods in brewbase-staging"     get pods -n brewbase-staging "${DANA[@]}"
yes_ "omar can exec into pods in staging"           create pods/exec -n brewbase-staging "${OMAR[@]}"
yes_ "omar can patch deployments in dev"            patch deployments.apps -n brewbase-dev "${OMAR[@]}"
no_  "omar cannot read secrets in dev"              get secrets -n brewbase-dev "${OMAR[@]}"
yes_ "omar can list nodes"                          list nodes "${OMAR[@]}"
yes_ "ci-deployer can patch deployments in dev"     patch deployments.apps -n brewbase-dev "${CI[@]}"
yes_ "ci-deployer can create services in staging"   create services -n brewbase-staging "${CI[@]}"
no_  "ci-deployer cannot read secrets in dev"       get secrets -n brewbase-dev "${CI[@]}"
no_  "ci-deployer cannot deploy to the default ns"  create deployments.apps -n default "${CI[@]}"
yes_ "auditor can list pods in dev"                 list pods -n brewbase-dev "${ADA[@]}"
yes_ "auditor can list BrewRecipes (aggregated)"    list brewrecipes.brewbase.dev -n brewbase-dev "${ADA[@]}"
no_  "auditor cannot read secrets"                  get secrets -n brewbase-dev "${ADA[@]}"
no_  "auditor cannot delete pods"                   delete pods -n brewbase-dev "${ADA[@]}"
no_  "auditor cannot create deployments"            create deployments.apps -n brewbase-dev "${ADA[@]}"

# ---- real requests with the real credentials ----
if [ -f "$LAB_DIR/dana.kubeconfig" ]; then
  expect     "real request: dana lists pods in brewbase-dev"  kubectl --kubeconfig "$LAB_DIR/dana.kubeconfig" get pods -n brewbase-dev
  expect_not "real request: dana is denied secrets"           kubectl --kubeconfig "$LAB_DIR/dana.kubeconfig" get secrets -n brewbase-dev
  who=$(kubectl --kubeconfig "$LAB_DIR/dana.kubeconfig" auth whoami 2>/dev/null || true)
  if echo "$who" | grep -q "brewbase-devs"; then pass "dana's certificate carries group brewbase-devs"; else fail "dana's certificate has no brewbase-devs group"; fi
else
  fail "no $LAB_DIR/dana.kubeconfig (create the certificate user first)"
fi
TOKEN=$(kubectl create token ci-deployer -n brewbase-ci --duration=10m 2>/dev/null || true)
if [ -n "$TOKEN" ]; then
  TKC=$(mktemp)
  mk_kc "$TKC" --token="$TOKEN"
  expect     "real request: ci-deployer token lists deployments in dev" kubectl --kubeconfig "$TKC" get deployments -n brewbase-dev
  expect_not "real request: ci-deployer token is denied secrets"        kubectl --kubeconfig "$TKC" get secrets -n brewbase-dev
  rm -f "$TKC"
else
  fail "ci-deployer ServiceAccount missing (kubectl create token failed)"
fi
finish
