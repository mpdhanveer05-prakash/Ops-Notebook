#!/usr/bin/env bash
# C16-LAB06 reference solution: measures the process, measures the container if Docker exists, writes the ADR.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c16-lab06}"
PYTHON="${PYTHON:-python3}"
"$PYTHON" -c "" >/dev/null 2>&1 || PYTHON=python
export PYTHON
rm -f "$LAB_DIR/measurements.csv"
"$PYTHON" "$LAB_DIR/measure.py" process "$LAB_DIR/measurements.csv"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  bash "$LAB_DIR/measure_container.sh" "$LAB_DIR/measurements.csv" || echo "container measurement skipped"
else
  echo "Docker not available: container row skipped"
fi
START=$(awk -F, '$1=="process"{print $2}' "$LAB_DIR/measurements.csv")
MEM=$(awk -F, '$1=="process"{print $3}' "$LAB_DIR/measurements.csv")
cat > "$LAB_DIR/adr.md" <<'N'
# ADR 0001: Compute model for each Brewbase component

Status: accepted

## Context

Brewbase has a lunch peak and an idle night, a team of three and a small budget. The orders-api stand-in became ready in @START@ s and used @MEM@ MB as a plain process on this machine (see measurements.csv); the container row, if present, shows the same service with image and runtime overhead. Numbers from a laptop only compare runtimes; they are not a production sizing.

## Decision

| Component | Compute model | Why (scaling unit, cost shape) |
|---|---|---|
| `web` | container on a managed container service behind a load balancer | stateless, scales by adding copies; per-second cost while running (static files may later move to object storage plus CDN) |
| `orders-api` | container on a managed container service | stateless, same image in every environment; scales by copies; always-on cost with a small minimum |
| `inventory-api` | container on a managed container service | same reasons; scales independently of orders-api |
| `worker` | container (long-running consumer), scaled on queue length | needs continuous consumption; a function would meet execution limits on slow batches |
| `postgres` | managed service (managed PostgreSQL) | state, backups and failover are the operational burden we pay to remove |
| `cache` | managed service (managed Valkey or Redis-compatible) | small and cheap to delegate; patching is the provider's job |
| `queue` | managed service (managed broker or provider queue; revisit) | operating a broker teaches little and costs on-call time |

## Alternatives considered

1. Everything on VMs: simplest to start and cheapest at tiny scale, but the team patches and scales machines by hand; rejected for the stateless tiers, kept as the fallback.
2. Managed Kubernetes for everything: rich scaling and rollout features but a large operational burden for three services and a small team; rejected until there are many services (C15 covers it).
3. Functions for the API: scale to zero suits the night, but cold starts, execution limits and per-request cost at the lunch peak do not suit a steady API; functions are kept for small event tasks such as a nightly report.

## Consequences

Easier: one image everywhere, scaling by copies, no operating-system patching on the stateless tiers. Harder: a container build pipeline (C11, C12), per-service cost visibility, a managed-service bill that grows with usage. Operational burden: the team is paged for application failures only; the provider patches the data services. Revisit when the service count passes about ten, when cache or queue cost passes the VM equivalent, or after the first cost review.
N
sed -i "s/@START@/$START/; s/@MEM@/$MEM/" "$LAB_DIR/adr.md"
echo "Wrote $LAB_DIR/adr.md"
