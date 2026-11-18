# C15-LAB37: Break the cluster – the go-live review

> Tier: `local-k8s` · Cost: free · Time: 90 to 120 minutes · Lesson: [C15-L37](../../lessons/L37_A_Production_Style_Kubernetes_Environment_And_Readiness_Review.md)
> **Status:** draft. This is the capstone lab for the C15 Kubernetes course.

## Objective

Bootstrap a production-style Brewbase cluster from a GitOps repository. The cluster has ten seeded defects across availability, security, observability, cost, upgrades, and recovery. Using `kubectl`, `helm`, `readiness-check.sh`, and OpenCost (or mock data), find and fix all ten defects and produce a final readiness report.

## Prerequisites

All prior C15 modules completed, especially: [C15-LAB29](../LAB29_Brewbase_From_Git_With_Argo_CD/README.md) (Argo CD), [C15-LAB26](../LAB26_Monitor_Brewbase_And_The_Cluster/README.md) (Prometheus), [C15-LAB35](../LAB35_Break_The_Cluster_The_Control_Plane_Forgot_Everything/README.md) (etcd backup).

## Environment

An Ubuntu 24.04 machine with Docker Engine, 4+ vCPU, 8+ GB RAM, and internet access. A kind cluster with three worker nodes, Argo CD, Prometheus, cert-manager, and OpenCost (or the mock data file at `files/cost-data.json`).

## Setup

```bash
bash setup.sh   # creates the cluster and deploys the seeded Brewbase environment
```

The seeded environment has ten intentional defects. `readiness-check.sh` lists the failing checks.

## Parts

### Part 1: Baseline

```bash
bash readiness-check.sh
```

Record all failing checks. Write your priority order (Critical first, then High, then Medium, then Low) with a one-sentence reason for each.

### Part 2: Fix all defects

For each failing check:
1. Diagnose with `kubectl describe`, `kubectl get -o yaml`, `kubectl logs`, or Prometheus queries.
2. Apply the fix.
3. Verify: re-run the specific check command.
4. Record the finding in the required format (see exercises/L37_hints.md, Hint 3).

### Part 3: Final validation

```bash
bash readiness-check.sh
# All checks should pass; exit code 0
```

### Part 4: Cost section

Using OpenCost or the mock data at `files/cost-data.json`, report CPU and memory efficiency per Deployment and propose three right-sizing actions ranked by estimated monthly savings.

## Expected defect categories

| Area | Count |
|---|---|
| Availability (PDB, probes) | 2 |
| Security (PSA, container privileges) | 2 |
| Observability (alerts, certificate expiry alert) | 2 |
| Recovery (etcd backup) | 1 |
| Upgrades (node version) | 1 |
| Cost (resource over-provisioning) | 1 |
| Networking (NetworkPolicy blocks Argo CD) | 1 |

## Deliverables

- `readiness-report.md`: ten findings in the standard format (area, severity, evidence, fix, verification).
- `readiness-check.sh` exit code 0 output.
- Cost section in the report.

## Cleanup

```bash
bash cleanup.sh
```

## Honest status

Authored without Docker on a Windows machine. The seeded defects and their fixes are based on documented Kubernetes best practices and the readiness checklist in C15-L37 section 4. **Not run end to end.**
