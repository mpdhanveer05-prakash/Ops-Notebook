# C15-L03 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: the manifest</summary>

Generate: `kubectl -n brewbase-dev create deployment orders-api --image=nginx:1.30.6-alpine --replicas=2 --dry-run=client -o yaml`. Create the namespace first (`kubectl create namespace brewbase-dev`). Replace the generated `app: orders-api` label with the three recommended labels (`name`, `part-of`, `component`) in **both** the Deployment metadata and the pod template, and keep the selector to the stable `app.kubernetes.io/name` label. Add the Service with the same selector. Use `---` between the two documents.
</details>

<details>
<summary>Hint 2: two ways out of a conflict</summary>

Way one: delete `replicas` from the file and apply again with the same manager; the field ownership of `ci` for `replicas` is dropped and the other manager keeps its value. Way two: keep `replicas: 2` and add `--force-conflicts`. For a future HPA the first is correct, because two controllers writing `replicas` will fight forever.
</details>

<details>
<summary>Hint 3: the ten queries</summary>

Some starting points: `--field-selector status.phase!=Running`; `--field-selector spec.nodeName=<node>`; `-o jsonpath='{range .items[*].spec.containers[*]}{.image}{"\n"}{end}'`; `kubectl get all -l app.kubernetes.io/part-of=brewbase`; `kubectl get events --sort-by=.metadata.creationTimestamp | tail -n 5`; `--sort-by='.status.containerStatuses[0].restartCount'`; services with no selector have an empty `.spec.selector`; owner: `-o jsonpath='{.metadata.ownerReferences[0].name}'`; readiness probe missing: look for containers where `.readinessProbe` is empty; managers: `--show-managed-fields -o jsonpath='{.metadata.managedFields[*].manager}'`.
</details>

<details>
<summary>Hint 4: contexts</summary>

`kubectl config set-context brewbase-dev --cluster=kind-c15-lab03 --user=kind-c15-lab03 --namespace=brewbase-dev` creates a context from the existing cluster and user entries. In a script use `kubectl --context brewbase-dev -n brewbase-dev ...` so that the current-context never matters.
</details>

<details>
<summary>Hint 5: deprecations</summary>

Run `kubectl get endpoints -n kube-system` and read the warning; run `kubectl api-versions` and look for `v1beta1` and `v1alpha1` entries; read the release notes and the deprecated API migration guide for your version. Name the tool or command that found each item.
</details>
