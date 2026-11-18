# C15-L20 Authentication, ServiceAccounts and RBAC: knowledge check answers

1. **(a) authentication.** 401 means the API server could not establish who the caller is (expired or unknown certificate, invalid token). A missing permission is 403 from authorization (b), and admission (c) rejections carry a policy or webhook message.

2. **(b) `brewbase-dev` only.** The binding's scope decides the reach; the ClusterRole is only a template of rules here. Option (c) is wrong because a RoleBinding to a ClusterRole is valid, and (d) is wrong because a RoleBinding cannot reach cluster-scoped resources.

3. `list` (and `get`/`watch`) on Secrets returns the Secret values, which hold passwords, tokens and keys, whereas ConfigMaps hold non-sensitive configuration by convention. Credit any two of: `pods/exec` (run commands in a container and read its environment and mounted files), `pods/portforward`, `pods/attach`, `create` on Pods (mount any Secret into a new Pod), `serviceaccounts/token` create (mint tokens), `impersonate`, `nodes/proxy`.

4. Since v1.24 a token Secret is no longer auto-created for each ServiceAccount; Pods receive bound, audience-scoped, expiring tokens from the TokenRequest API through a projected volume. Outside the cluster, run `kubectl create token NAME -n NAMESPACE --duration=...`, which returns a short-lived token.

5. `--as dana` alone supplies the user name but **no groups**, so a binding written for the group `brewbase-devs` does not match. The correct test is `kubectl auth can-i get pods -n NAMESPACE --as dana --as-group brewbase-devs`, and, better, a real request with Dana's kubeconfig (`kubectl auth whoami` there shows the groups from the certificate).

6. Create a ServiceAccount (for example `ci-deployer` in a separate `brewbase-ci` namespace); a ClusterRole with `get, list, watch, create, patch, update` (and `delete` only if the pipeline prunes) on `deployments` (apps), `services` and `configmaps` (core); and a RoleBinding to that ClusterRole in each of the two namespaces naming the ServiceAccount as subject. Pipeline gets a short-lived token with `kubectl create token`. Verify with `can-i` for what must work (`patch deployments`, `get services`), for what must not (`get secrets`, anything in a third namespace, `create rolebindings`), and finally run the real pipeline step. Credit answers that avoid a ClusterRoleBinding and exclude Secrets.

7. `kubectl auth can-i --list -n brewbase-dev --as system:serviceaccount:brewbase-ci:ci-deployer`.

8. Any two: `can-i` evaluates RBAC only, so admission (Pod Security, ValidatingAdmissionPolicy, webhooks) can still reject; the object may be invalid (schema error); the impersonated identity differs from the real credential (missing groups, wrong certificate subject); the request may use a different verb, subresource or resource name than the one tested; the credential may be expired (401).

9. An aggregated ClusterRole has an `aggregationRule` with label selectors, and a controller fills its `rules` from every ClusterRole carrying a matching label. When a CRD is installed, shipping a small labelled ClusterRole (for example with `rbac.authorization.k8s.io/aggregate-to-view: "true"`) extends `view`, `edit` or your own role to the new kind without editing any binding or the base role.
