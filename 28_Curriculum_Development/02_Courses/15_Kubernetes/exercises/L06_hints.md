# C15-L06 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: a projected volume with a Secret file</summary>

Add a `secret` source under `projected.sources` with `items: [{key: password, path: db-password, mode: 0400}]`. Containers that run as non-root need the file to be readable by their group: set `securityContext.fsGroup` on the pod or use `defaultMode`, and check with `kubectl exec ... -- ls -l /config` and `id`.
</details>

<details>
<summary>Hint 2: the memory limit as a value</summary>

`resourceFieldRef` needs `containerName` (for env vars) and a `divisor` such as `1Mi`. Set a limit on the container first, for example `resources.limits.memory: 64Mi`, so the number is 64.
</details>

<details>
<summary>Hint 3: the four behaviours in demo.sh</summary>

(a) patch the ConfigMap and loop `wget` on the file until it changes; (b) read the env var in the same loop; (c) mount the same key a second time with `subPath` at another path and show it stays old; (d) compute `kubectl get cm brewbase-config -o jsonpath='{.data}' | sha256sum`, write it into the pod template annotation with `kubectl patch`, and observe `kubectl rollout status`.
</details>

<details>
<summary>Hint 4: no-creds.sh</summary>

```bash
kubectl -n lab06 get deploy,cm -o yaml | grep -q 'lab-only-not-a-real-secret' && { echo "FAIL: credential found"; exit 1; } || echo "PASS"
```
Run it against the before-state (it must print FAIL) and then against your final state. Remember that Secrets are not scanned: they are supposed to hold the value.
</details>

<details>
<summary>Hint 5: who can read the Secret</summary>

Use `kubectl auth can-i get secret/brewbase-db -n lab06 --as=...` for your admin user, the namespace's `default` service account (`system:serviceaccount:lab06:default`) and a made-up user. State that kind's admin identity is cluster-admin, so the answer for it is always yes.
</details>
