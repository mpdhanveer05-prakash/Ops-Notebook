# C15-L12 Break the cluster: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where do I start?</summary>

Pick the path with the most informative status code. `/api/orders` returns 404: run `kubectl -n brewbase describe httproute orders` and read the parent conditions. For the two 503s, check `kubectl get endpointslices -A` and compare it with `kubectl get svc -A`.
</details>

<details>
<summary>Hint 2: the web 503 has endpoints</summary>

If the endpoints exist, the pods are Ready but connections are refused. Compare the Service's `targetPort` with the port the container listens on (its args show the listen address).
</details>

<details>
<summary>Hint 3: the inventory 503 has no endpoints</summary>

Print the Service selector and the pod labels side by side (`get svc -o wide`, `get pods --show-labels`). Look closely at the spelling.
</details>

<details>
<summary>Hint 4: orders changes from 404 to 500</summary>

Good. The route now attaches. Read `ResolvedRefs`: the backend lives in another namespace. Who must grant permission, and in which namespace does the grant live?
</details>

<details>
<summary>Hint 5: orders returns 502</summary>

The proxy reached `orders-api`, which could not reach its upstream. From a debug pod run `nslookup inventory.brewbase.svc.cluster.local` and `nslookup kubernetes.default`. If both fail, read the CoreDNS logs and the `coredns` ConfigMap in `kube-system`.
</details>

<details>
<summary>Hint 6: the incident note fails the check</summary>

It needs the five `##` headings, at least 150 words and the five causes named: selector, `targetPort`, the listener or `sectionName`, `ReferenceGrant`, and CoreDNS/Corefile. Put the evidence (command and output line) under Causes.
</details>
