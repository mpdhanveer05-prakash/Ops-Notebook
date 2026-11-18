# C15-L20 Authentication, ServiceAccounts and RBAC: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: Sam's certificate</summary>

Follow section 7.2 with `-subj "/CN=sam/O=brewbase-support"`. Approve the CSR as the cluster admin, extract the certificate with `jsonpath='{.status.certificate}'` and build a separate kubeconfig with `--kubeconfig=sam.kubeconfig`. Check it with `KUBECONFIG=sam.kubeconfig kubectl auth whoami`.
</details>

<details>
<summary>Hint 2: what "restart a Deployment" needs</summary>

`kubectl rollout restart` patches the Deployment's Pod template annotation. Which verb on which resource is that? Try the command as Sam and read the `Forbidden` message: it names the missing verb and resource.
</details>

<details>
<summary>Hint 3: keep Secrets and exec out</summary>

Do not bind `view`, `edit` or `admin`: `edit` includes Secrets and exec. Write a Role in `brewbase-prod` with `pods` and `pods/log` (read) and `deployments` (`get`, `list`, `watch`, `patch`). Bind it to the **group** `brewbase-support`.
</details>

<details>
<summary>Hint 4: the metrics-reader ServiceAccount</summary>

Create the ServiceAccount, a Role with `get` and `list` on `pods`, and a RoleBinding with a `ServiceAccount` subject that includes `namespace`. For the Pod without a token set `automountServiceAccountToken: false` in the Pod spec and check that `/var/run/secrets/kubernetes.io/serviceaccount` is absent.
</details>

<details>
<summary>Hint 5: assert.sh</summary>

Write a function `expect yes|no "args"` that runs `kubectl auth can-i $args` and compares the output to the expectation, counts failures and exits with the count. Remember `--as-group brewbase-support` for Sam and the full `system:serviceaccount:ns:name` form for the ServiceAccount.
</details>
