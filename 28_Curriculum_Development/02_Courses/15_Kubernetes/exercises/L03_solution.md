# C15-L03 assignment: reference solution and marking notes

Authoring note: written without a cluster; the manifests were schema-validated offline, the command behaviour is expected, not captured.

## Reference `orders-api.yaml` (abridged)

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
  namespace: brewbase-dev
  labels: {app.kubernetes.io/name: orders-api, app.kubernetes.io/part-of: brewbase, app.kubernetes.io/component: api}
spec:
  replicas: 2
  selector:
    matchLabels: {app.kubernetes.io/name: orders-api}
  template:
    metadata:
      labels: {app.kubernetes.io/name: orders-api, app.kubernetes.io/part-of: brewbase, app.kubernetes.io/component: api}
    spec:
      containers:
        - {name: orders-api, image: "nginx:1.30.6-alpine", ports: [{containerPort: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: orders-api, namespace: brewbase-dev}
spec:
  selector: {app.kubernetes.io/name: orders-api}
  ports: [{port: 3000, targetPort: 80}]
```

(The stand-in image serves on 80; Brewbase's real `orders-api` listens on 3000.)

Apply twice: `kubectl apply --server-side --field-manager=ci -f orders-api.yaml`. `kubectl diff --server-side -f orders-api.yaml` prints nothing afterwards (exit code 0).

## Conflict transcript (expected)

1. `kubectl -n brewbase-dev scale deploy orders-api --replicas=3`
2. Apply again: `error: Apply failed with 1 conflict: conflict with "kubectl" with subresource "scale": .spec.replicas`
3. Way A: delete `replicas` from the file, apply: succeeds, replicas stays 3, `ci` no longer owns it. Way B: restore `replicas: 2`, apply with `--force-conflicts`: replicas becomes 2, `ci` owns it.
4. For an autoscaled Deployment: **Way A**.

## Example `queries.sh` lines

```bash
kubectl get pods -A --field-selector status.phase!=Running
kubectl get pods -A --field-selector spec.nodeName=c15-lab03-worker
kubectl -n brewbase-dev get pods -o jsonpath='{range .items[*].spec.containers[*]}{.image}{"\n"}{end}'
kubectl -n brewbase-dev get all -l app.kubernetes.io/part-of=brewbase
kubectl -n brewbase-dev get events --sort-by=.metadata.creationTimestamp | tail -n 5
kubectl -n brewbase-dev get pods --sort-by='.status.containerStatuses[0].restartCount'
kubectl get svc -A -o jsonpath='{range .items[?(!@.spec.selector)]}{.metadata.namespace}/{.metadata.name}{"\n"}{end}'
kubectl -n brewbase-dev get pod -l app.kubernetes.io/name=orders-api -o jsonpath='{.items[0].metadata.ownerReferences[0].kind}/{.items[0].metadata.ownerReferences[0].name}{"\n"}'
kubectl -n brewbase-dev get pods -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.containers[*].readinessProbe}{"\n"}{end}'
kubectl -n brewbase-dev get deploy orders-api --show-managed-fields -o jsonpath='{.metadata.managedFields[*].manager}{"\n"}'
```

(The "services without selectors" JSONPath filter uses `?(!@.spec.selector)`; accept any working equivalent such as a `-o json | jq` pipeline.)

## Marking table (12 points)

| Criterion | Points |
|---|---|
| Manifest valid, labelled with recommended labels, selector stable, applied twice with SSA, `kubectl diff` empty | 3 |
| Conflict shown and resolved two ways, with the correct recommendation for autoscaling | 3 |
| `queries.sh`: ten working commands | 3 |
| Context safeguards documented and `--context`/`-n` demonstrated | 2 |
| Three deprecations with the discovery method named | 1 |

## Common errors

- Putting the version label in the selector (rejected on the next change).
- Applying without `--field-manager`: the default manager name for SSA is `kubectl`, which then cannot be told apart from `kubectl scale`; use a distinct name.
- Using `create` for the second apply, which fails with `AlreadyExists`.
- Quoting the whole JSONPath in double quotes, so the shell expands `$` or braces.
