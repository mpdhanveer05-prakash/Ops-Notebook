# C15-LAB19: Break the cluster – the release that will not upgrade

> Tier: `local-k8s` · Cost: free · Time: 60 minutes · Lesson: [C15-L19](../../lessons/L19_Debugging_Releases_And_Safe_Upgrades.md)
> **Status:** draft. This lab requires a Helm-managed Brewbase release from C15-LAB18.

## Objective

A `helm upgrade` returns non-zero. The release state is `pending-upgrade`. A previous hook Job never completed, Helm's history Secrets were manually deleted, and a label selector in the new chart version is incompatible with the existing Deployment. Work through these three failure modes, diagnose each with Helm and kubectl, and restore the release to a clean `deployed` state.

## Prerequisites

Completed [C15-LAB18](../LAB18_Write_The_Brewbase_Helm_Chart/README.md): a kind cluster with the Brewbase Helm chart installed at version `0.1.0` as release `brewbase-dev` in namespace `brewbase-dev`.

## Environment

An Ubuntu 24.04 machine with Docker Engine, `helm` v3.17+, `kubectl` v1.37.0, and `kind` v0.33.0.

## Failure modes

### Fault 1: `pending-upgrade` state

A previous `helm upgrade` was interrupted and left the release in `pending-upgrade`. Running another upgrade fails with `another operation is in progress`.

**Diagnose:**
```bash
helm list -n brewbase-dev
helm history brewbase-dev -n brewbase-dev
```

**Fix:** roll back to the last `deployed` revision to clear the stuck state, then re-upgrade.

### Fault 2: stuck pre-upgrade hook Job

A `pre-upgrade` hook Job exits with code 1 and blocks the upgrade. Helm waits for the Job to succeed; it never does.

**Diagnose:**
```bash
kubectl get jobs -n brewbase-dev
kubectl logs -n brewbase-dev job/<hook-job-name>
```

**Fix:** delete the failed Job, fix the hook command, roll back the failed revision, then re-upgrade.

### Fault 3: Deployment selector change

A new chart version changed a label in `spec.selector`. The upgrade fails with HTTP 422: `field is immutable`.

**Diagnose:**
```bash
helm diff upgrade brewbase-dev oci://localhost:5001/charts/brewbase --version 0.2.0 \
  -n brewbase-dev --plain-http
```

**Fix:** delete the existing Deployment with `--cascade=orphan` to preserve pods and PVCs, then upgrade.

## Validation

After all three faults are resolved:

```bash
helm list -n brewbase-dev
# STATUS should be deployed
helm history brewbase-dev -n brewbase-dev
# Latest revision should be deployed
kubectl get pods -n brewbase-dev
# All pods Running
```

## Cleanup

```bash
kind delete cluster --name c15-lab19
```

## Honest status

Authored without Docker. Fault scenarios are based on documented Helm release state machine behaviour. **Not run end to end.**
