# C15-L20 Authentication, ServiceAccounts and RBAC: reference solution and marking notes

The commands below were not executed against a cluster during authoring (no Docker or kubectl was available on the authoring machine); marking should focus on reasoning and on the assertions passing on a real cluster.

## Reference commands

```bash
kubectl create namespace brewbase-prod
# 1. certificate user (steps from section 7.2 with CN=sam, O=brewbase-support), then:
kubectl create role support-ops -n brewbase-prod \
  --verb=get,list,watch --resource=pods,pods/log
kubectl create role support-restart -n brewbase-prod \
  --verb=get,list,watch,patch --resource=deployments.apps
kubectl create rolebinding sam-support -n brewbase-prod --role=support-ops --group=brewbase-support
kubectl create rolebinding sam-restart -n brewbase-prod --role=support-restart --group=brewbase-support
# 2. ServiceAccount
kubectl create serviceaccount metrics-reader -n brewbase-prod
kubectl create role pod-reader -n brewbase-prod --verb=get,list --resource=pods
kubectl create rolebinding metrics-reader -n brewbase-prod --role=pod-reader --serviceaccount=brewbase-prod:metrics-reader
```

## Assertions (assert.sh)

Yes: `get pods`, `get pods/log`, `list pods`, `patch deployments`, `get deployments` as Sam in `brewbase-prod`. No: `get secrets`, `create pods/exec`, `delete pods`, `get pods -n brewbase-dev`, `create rolebindings` as Sam. The ServiceAccount: yes `list pods -n brewbase-prod`; no `get secrets`. `kubectl rollout restart deployment/orders-api -n brewbase-prod` with Sam's kubeconfig must succeed (it patches the Deployment).

## Marking notes

- Full marks require **no use of `edit`, `admin` or a ClusterRoleBinding** for Sam and no Secret or exec access.
- A binding to the **user** `sam` instead of the group is acceptable if the reasoning is stated, but groups are preferred.
- Section 4.9 reasoning: a good answer names `pods/exec` (excluded because it runs code in workloads and reaches their Secrets), `secrets` (excluded), `impersonate`/`escalate`/`bind` (not needed for restarts), and explains that restart needs only `patch` on Deployments.
- Common errors: omitting `--as-group` in the assertions (false negatives); granting `pods` but not `pods/log`; using `resourceNames` on `list`.
