# C15-L28 assignment: reference solution and marking notes

## Priority order (before touching anything)

1. **DNS (CoreDNS fault)** — affects all workloads simultaneously; restoring DNS unblocks the most things with one fix.
2. **Webhook fault** — blocks new deployments and updates across all namespaces in scope; a quick `failurePolicy: Ignore` patch contains it immediately while the Service is restored.
3. **NotReady node** — reduces cluster capacity and may cause pod evictions; workloads on other nodes continue; fix after the foundation is stable.

## Lab fault restorations and fixes

### Fault 1: CoreDNS pods CrashLoopBackOff (bad Corefile)

**Diagnostic:**
```bash
kubectl get pods -n kube-system -l k8s-app=kube-dns
# NAME                      READY   STATUS             RESTARTS   AGE
# coredns-5dd5756b68-abc12  0/1     CrashLoopBackOff   3          4m

kubectl logs -n kube-system coredns-5dd5756b68-abc12
# [ERROR] Corefile parse: ...
```

**Fix:**
```bash
kubectl edit configmap coredns -n kube-system
# Restore the correct Corefile entry (remove the injected syntax error)
kubectl rollout restart deployment coredns -n kube-system
kubectl wait --for=condition=Available deployment/coredns -n kube-system --timeout=60s
```

**Verification:**
```bash
kubectl run -it --rm dns-test --image=busybox:1.36 -- nslookup kubernetes.default.svc.cluster.local
```

### Fault 2: Webhook Service deleted

**Diagnostic:**
```bash
kubectl get mutatingwebhookconfigurations
# NAME                     WEBHOOKS   AGE
# brewbase-admission       1          2d
kubectl get svc -n kube-system brewbase-webhook
# Error from server (NotFound): services "brewbase-webhook" not found
```

**Contain:**
```bash
kubectl patch mutatingwebhookconfiguration brewbase-admission \
  --type='json' -p='[{"op":"replace","path":"/webhooks/0/failurePolicy","value":"Ignore"}]'
```

**Restore Service:**
```bash
kubectl apply -f /lab/files/webhook-service.yaml
kubectl patch mutatingwebhookconfiguration brewbase-admission \
  --type='json' -p='[{"op":"replace","path":"/webhooks/0/failurePolicy","value":"Fail"}]'
```

### Fault 3: NotReady node (kubelet stopped)

**Diagnostic:**
```bash
kubectl get nodes
# NAME                       STATUS     ROLES    AGE
# c15-lab28-worker2          NotReady   <none>   2d

docker exec c15-lab28-worker2 systemctl status kubelet
# Active: failed
```

**Fix:**
```bash
docker exec c15-lab28-worker2 systemctl start kubelet
kubectl wait --for=condition=Ready node/c15-lab28-worker2 --timeout=120s
```

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| Priority order written before any fix command, with reasons | Written scoping notes | 2 |
| Each fault diagnosed with exact command + output | Diagnostic section in notes | 3 |
| Each fix applied and verified with a confirmation command | Fix section in notes | 3 |
| Postmortem draft: five headings, timeline with times, action items with owners | postmortem.md | 2 |

## Three monitoring/policy changes

1. **CoreDNS alert:** Prometheus alert `kube_deployment_status_replicas_ready{deployment="coredns",namespace="kube-system"} < 2` with severity critical; fires within 2 minutes of a pod failure.
2. **Webhook exclusion:** Add `namespaceSelector: matchExpressions: [{key: kubernetes.io/metadata.name, operator: NotIn, values: [kube-system, argocd]}]` to all MutatingWebhookConfigurations so a webhook failure cannot block system operations.
3. **Node condition CI check:** Add a GitHub Actions step that runs `kubectl get nodes -o json | jq '.items[] | select(.status.conditions[] | select(.type=="Ready" and .status!="True")) | .metadata.name'` and fails the pipeline if any node is not Ready.
