# C15-L21 Pod security: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the hardened inventory-api</summary>

Start from the hardened `orders-api` in `files/hardened.yaml`, change the port to 8080 and add a second `emptyDir` volume with a second `volumeMounts` entry for `/var/cache/inventory`. Check with `kubectl label --dry-run=server --overwrite ns brewbase pod-security.kubernetes.io/enforce=restricted`: silence means compliant.
</details>

<details>
<summary>Hint 2: the DaemonSet in the baseline namespace</summary>

`hostNetwork: true` is in the list of things `baseline` forbids (host namespaces). The namespace labels are `enforce=baseline` and `warn=restricted`. Create the DaemonSet and read both the error (enforce) and what you would have to fix for `restricted` (warn). Do the Pods get created? Read `kubectl describe ds`.
</details>

<details>
<summary>Hint 3: require-owner-label</summary>

The match constraint is for `apps/v1` `deployments` (`CREATE`, `UPDATE`). The expression can be `has(object.metadata.labels) && 'team' in object.metadata.labels`. Bind it with `validationActions: ["Warn"]` first, create a Deployment without the label and read the warning, then edit the binding to `["Deny"]`.
</details>

<details>
<summary>Hint 4: the policy seems to do nothing</summary>

Is there a binding? Does its `namespaceSelector` match the namespace label `kubernetes.io/metadata.name`? Is `validationActions` `Warn` rather than `Deny`? Wait a few seconds after creating the binding.
</details>
