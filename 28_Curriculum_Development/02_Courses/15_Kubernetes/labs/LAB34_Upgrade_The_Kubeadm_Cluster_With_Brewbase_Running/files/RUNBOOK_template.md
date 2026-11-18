# Upgrade runbook: <cluster> from <current> to <target>

## Scope and window
- Cluster, nodes, current and target versions (exact patches), expected impact, approver, communication, window.

## Pre-checks
| Check | Command | Expected |
|---|---|---|
| Nodes Ready | `kubectl get nodes` | all Ready |
| etcd snapshot taken and verified | `sudo ./etcd-snapshot.sh <file>` | table with hash, revision, keys |
| Deprecated APIs | `kubent --target-version <target>.0` | none |
| PDBs and replicas | `kubectl get pdb -A` | every production workload covered |
| Certificates | `sudo kubeadm certs check-expiration` | more than the window left |
| Add-on compatibility | vendor release notes | target minor supported |
| Repository | `apt-cache madison kubeadm` | target patch visible |

## Steps
1. (node, command, expected result) ...

## Verification
- After each node and at the end: versions, pods, smoke test, load loop result, certificate expiry.

## Rollback limits
- What can be undone, what cannot (control-plane minor), snapshot location, decision point.

## After
- Record versions and date; schedule the next minor; follow-ups.
