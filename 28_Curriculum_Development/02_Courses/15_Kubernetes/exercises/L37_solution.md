# C15-L37 assignment: reference solution and marking notes

## Ten seeded defects (reference categories)

The exact defect values are set by `setup.sh`; the categories and fix patterns are stable.

| # | Area | Severity | Typical defect | Fix pattern |
|---|---|---|---|---|
| 1 | Availability | High | Missing PDB on orders-api | `kubectl create pdb orders-api --selector=... --min-available=1 -n brewbase` |
| 2 | Availability | High | Missing readiness probe on inventory-api | Add `readinessProbe: httpGet` to Deployment pod template |
| 3 | Security | Critical | PSA not enforced (namespace label `warn` not `enforce`) | `kubectl label ns brewbase pod-security.kubernetes.io/enforce=restricted` |
| 4 | Security | High | react-frontend running as root | Add `runAsNonRoot: true`, `runAsUser: 1000`, `allowPrivilegeEscalation: false` |
| 5 | Observability | High | No CPU alert for orders-api | Apply PrometheusRule alerting on `rate(container_cpu_usage_seconds_total[5m])` |
| 6 | Observability | Medium | cert-manager certificate expiry alert missing | Apply a PrometheusRule on `certmanager_certificate_expiration_timestamp_seconds` |
| 7 | Recovery | Critical | etcd backup CronJob disabled (suspended: true) | `kubectl patch cronjob etcd-backup -n kube-system -p '{"spec":{"suspend":false}}'` |
| 8 | Upgrades | Medium | Node pool on N-2 minor version | Document the upgrade path; `kubeadm upgrade plan` output |
| 9 | Cost | Low | python-worker CPU request 10× higher than usage | Reduce `requests.cpu` from `500m` to `100m` after profiling |
| 10 | Availability | High | NetworkPolicy blocks Argo CD sync | Add ingress policy allowing `argocd` namespace to `brewbase` on port 8080 |

## readiness-check.sh exit-0 confirmation

After all fixes:
```bash
bash readiness-check.sh
# PASS: cluster has 3 Ready nodes
# PASS: brewbase namespace has PSA enforce=restricted
# PASS: orders-api has a PDB
# ... (all PASS)
# Exit code: 0
```

## Sample finding record (defect 7)

**Area:** Recovery  
**Severity:** Critical  
**Evidence:**
```bash
kubectl get cronjob etcd-backup -n kube-system -o jsonpath='{.spec.suspend}'
# true
```
**Fix applied:**
```bash
kubectl patch cronjob etcd-backup -n kube-system -p '{"spec":{"suspend":false}}'
```
**Verification:**
```bash
kubectl get cronjob etcd-backup -n kube-system -o jsonpath='{.spec.suspend}'
# false
kubectl create job --from=cronjob/etcd-backup etcd-backup-test -n kube-system
kubectl wait --for=condition=Complete job/etcd-backup-test -n kube-system --timeout=120s
# job.batch/etcd-backup-test condition met
```

## Cost section (mock data example)

| Deployment | CPU request | Avg CPU (7d P95) | Efficiency | Monthly saving (3-node) |
|---|---|---|---|---|
| python-worker | 500m | 45m | 9% | ~$18 |
| inventory-api | 300m | 60m | 20% | ~$8 |
| react-frontend | 200m | 55m | 28% | ~$4 |

**Top 3 right-sizing actions:**
1. Reduce python-worker `requests.cpu` from 500m to 100m (observe for 48 hours, then 60m).
2. Reduce inventory-api `requests.cpu` from 300m to 100m.
3. Reduce react-frontend `requests.cpu` from 200m to 80m.

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| `readiness-check.sh` exits 0 after all fixes | Terminal output | 3 |
| All 10 findings documented with area, severity, evidence, fix, verification | readiness-report.md | 4 |
| Cost section: efficiency per Deployment, top 3 actions ranked by savings | Cost section in report | 2 |
| Final report format matches the section 4.7 template from the lesson | Report structure | 1 |
