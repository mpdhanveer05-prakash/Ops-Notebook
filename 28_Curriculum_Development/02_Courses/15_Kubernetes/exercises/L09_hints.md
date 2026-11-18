# C15-L09 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: creating Services for each tier</summary>

Use `kubectl expose deployment <name> --port=<port> --target-port=<port> -n brewbase` as a starting point, then save to YAML with `--dry-run=client -o yaml > svc.yaml` and edit. Ensure the selector in each Service matches the pod template labels exactly: compare `kubectl get deploy <name> -o yaml | grep -A5 selector` with `kubectl get pods --show-labels`. A mismatch produces an empty EndpointSlice.
</details>

<details>
<summary>Hint 2: creating the headless Service for PostgreSQL</summary>

Add `clusterIP: None` to the Service spec. The Service still needs a selector that matches the postgres pod labels. After applying it, run `dig postgres-headless.brewbase.svc.cluster.local +short` from a netshoot pod; you should see the actual pod IP, not a virtual address.
</details>

<details>
<summary>Hint 3: installing cloud-provider-kind for the LoadBalancer Service</summary>

Install cloud-provider-kind following the upstream instructions (see the lab README). Then create a Service with `type: LoadBalancer`. The external IP is assigned by the cloud-provider-kind controller; it appears in `kubectl get svc` under EXTERNAL-IP within about 30 seconds. Use `curl http://<external-ip>` to verify.
</details>

<details>
<summary>Hint 4: inspecting nftables rules</summary>

SSH into a kind node with `docker exec -it <node-name> bash`. Run `nft list table ip kube-proxy` to see the maps. Find the entry for your Service's ClusterIP: it maps to the set of ready pod IPs. After scaling the Deployment to zero, run the same command and confirm the set is empty.
</details>

<details>
<summary>Hint 5: resolving names with dig from a netshoot pod</summary>

Run `kubectl run -it --rm debug --image=nicolaka/netshoot -n brewbase -- bash`. Then try:
- `dig orders-api +short` (short name, same namespace)
- `dig orders-api.brewbase.svc.cluster.local +short` (FQDN)
- `cat /etc/resolv.conf` (observe the search list and ndots)
Scale the orders API Deployment to 0 and repeat the dig; the ClusterIP is returned but no ready endpoints exist. Scale back to 2 and confirm the EndpointSlice updates.
</details>
