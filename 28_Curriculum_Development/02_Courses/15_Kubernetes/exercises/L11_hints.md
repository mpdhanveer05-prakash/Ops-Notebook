# C15-L11 Route Brewbase through a Gateway: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the Gateway is not Programmed</summary>

`kubectl -n infra describe gateway brewbase-gw` and read the condition message. A certificate problem usually means the Certificate is not `Ready`: `kubectl -n infra describe certificate brewbase-tls`. The Secret must be in the same namespace as the Gateway.
</details>

<details>
<summary>Hint 2: the route is not Accepted</summary>

Read `kubectl -n brewbase describe httproute brewbase`: the `reason` names it. `NotAllowedByListeners` means label the namespace (`gateway-access=true`); `NoMatchingListenerHostname` means the route's hostname does not match the listener's.
</details>

<details>
<summary>Hint 3: ResolvedRefs is False</summary>

You referenced `orders-v2` in another namespace. Create a ReferenceGrant in **that** namespace allowing HTTPRoutes from `brewbase` to reference Services.
</details>

<details>
<summary>Hint 4: curl cannot verify the certificate</summary>

Extract the CA from the Secret: `kubectl -n infra get secret brewbase-tls -o jsonpath='{.data.ca\.crt}' | base64 -d > ca.crt`, and use `--cacert ca.crt --resolve brewbase.localtest.me:PORT:127.0.0.1`.
</details>

<details>
<summary>Hint 5: the split looks wrong</summary>

Send at least 300 requests; the choice is random. If you only ever see `orders-v1`, check that the second `backendRef` has `namespace`, `port` and `weight` and that the route's `ResolvedRefs` is `True`.
</details>

<details>
<summary>Hint 6: no HTTPRoute in converted.yaml</summary>

Check the flags with `ingress2gateway print --help`; the provider is `ingress-nginx` and the Ingress must carry `ingressClassName: nginx`. Warnings go to standard error.
</details>
